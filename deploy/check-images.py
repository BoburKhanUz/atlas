#!/usr/bin/env python3
"""Unpacks and checks the images the Deploy workflow sends, before Docker sees them
(deploy/remote-deploy.sh runs it as nobody; ADR 0022).

  check-images.py <full commit id> <most bytes> < images.tar.gz > images.tar

Exit 0: standard output holds the whole archive, which is safe to give to
`docker load`: it names exactly lookly-api, lookly-web and lookly-backup, each
tagged with that commit, and nothing else. The last line on standard error is then
"check-images: total <bytes>": the archive and what Docker writes when it unpacks
the layers, together at most <most bytes>. Exit 1: refused, the reason on standard
error; the output is not to be used.

A few kilobytes can fill a disk: a layer is compressed (gzip), its tar can hold
"sparse" files whose size is only a number, and an image can use one layer many
times. So every layer is unpacked here, thrown away and counted, once for each use.

An archive names its images in more than one place, and which one counts depends
on Docker's image store: manifest.json for the classic one, the annotations of
index.json for containerd's. Both are checked. What another program could read
differently is refused rather than interpreted: any tar entry that is not a plain
file or directory in the plain ustar form, a name twice, a JSON key twice in any
letter case (Go takes the last one, whatever its case). Standard library only.
"""

import gzip
import json
import re
import sys
import zlib

BLOCK = 512
JSON_LIMIT = 4 * 1024 * 1024
# Three images have some 60 entries; Docker allows about 125 layers in one.
ENTRIES = 1000
# What the smallest file or directory of a layer takes on the disk.
DISK_BLOCK = 4096
NAMES = ("lookly-api", "lookly-web", "lookly-backup")
METADATA = ("manifest.json", "index.json", "oci-layout", "repositories")
BLOB = re.compile(r"blobs/sha256/[0-9a-f]{64}")
DIRECTORIES = ("blobs/", "blobs/sha256/")


class Refused(Exception):
    pass


class Budget:
    """The bytes the archive and its unpacked layers may still take."""

    def __init__(self, most):
        self.most, self.spent = most, 0

    def spend(self, size):
        self.spent += size
        if self.spent > self.most:
            raise Refused("the unpacked archive and layers are larger than allowed")


class Copy:
    """Reads the compressed input and writes what it read to the output."""

    def __init__(self, source, sink, budget):
        self.source, self.sink, self.budget, self.size = source, sink, budget, 0

    def read(self, size):
        """Exactly size bytes, in pieces."""
        while size:
            piece = self.some(min(size, 1 << 20))
            if not piece:
                raise Refused("the archive is cut short")
            size -= len(piece)
            yield piece

    def some(self, size):
        piece = self.source.read(size)
        self.budget.spend(len(piece))
        self.size += len(piece)
        self.sink.write(piece)
        return piece


class Layer:
    """Reads one layer's tar as Docker (Go's archive/tar) does and counts what it
    takes on the disk: its bytes, and a block for each entry. What makes a file
    larger than its data in the tar is refused."""

    def __init__(self, budget):
        self.budget, self.size, self.ended = budget, 0, False
        self.expect_header()

    def expect_header(self):
        self.part, self.left, self.held = "header", BLOCK, bytearray()

    def count(self, size):
        self.budget.spend(size)
        self.size += size

    def feed(self, data):
        self.count(len(data))
        at = 0
        while at < len(data) and not self.ended:
            step = min(self.left, len(data) - at)
            if self.held is not None:
                self.held += data[at : at + step]
            self.left -= step
            at += step
            if self.left == 0:
                self.part_read()

    def part_read(self):
        if self.part == "header":
            if not any(self.held):
                self.ended = True
                return
            self.entry(bytes(self.held))
            if self.left:
                return
        elif self.part == "extended" and (b"GNU.sparse" in self.held or b" size=" in self.held):
            raise Refused("a layer with a file whose size is not that of its data")
        self.expect_header()

    def entry(self, header):
        if octal(header[148:156], "checksum") != sum(header[:148]) + 8 * 32 + sum(header[156:]):
            raise Refused("a layer that is not a plain or gzip tar")
        kind = header[156:157]
        if kind not in (b"0", b"1", b"2", b"3", b"4", b"5", b"6", b"7", b"x", b"g", b"L", b"K"):
            raise Refused("a layer with an unusual kind of file")
        self.count(DISK_BLOCK)
        # A link, a device and a directory have no data, whatever their header says.
        size = 0 if kind in b"123456" else octal(header[124:136], "size")
        self.part, self.held = "data", None
        if kind in b"xg":
            if size > 1 << 20:
                raise Refused("a layer with too large an extended header")
            self.part, self.held = "extended", bytearray()
        self.left = size + -size % BLOCK

    def finish(self):
        if not self.ended and (self.part != "header" or self.left != BLOCK):
            raise Refused("a layer is cut short")


class Gzip:
    """Unpacks a gzip layer, which can be several gzip streams in a row."""

    def __init__(self, layer):
        self.layer, self.stream = layer, None

    def feed(self, data):
        while data:
            self.stream = self.stream or zlib.decompressobj(31)
            self.layer.feed(self.stream.decompress(data, 1 << 20))
            data = self.stream.unconsumed_tail
            if self.stream.eof:
                data, self.stream = self.stream.unused_data, None

    def finish(self):
        if self.stream:
            raise Refused("a layer is cut short")
        self.layer.finish()


def compressed_otherwise(start):
    """bzip2, xz and zstd (with its skippable frames), which Docker would unpack."""
    return start.startswith((b"BZh", b"\xfd7zXZ", b"\x28\xb5\x2f\xfd")) or start[1:4] == b"\x2a\x4d\x18"


def blob(pieces, size, budget):
    """A blob is one of the images' JSON documents (returned) or a layer (its size
    on the disk is returned)."""
    layer = reader = text = None
    for piece in pieces:
        if text is None and reader is None:
            if compressed_otherwise(piece):
                raise Refused("a layer that is compressed otherwise than with gzip")
            if piece.startswith(b"{"):
                if size > JSON_LIMIT:
                    raise Refused("a JSON blob is too large")
                text = []
            else:
                layer = reader = Layer(budget)
                if piece.startswith(b"\x1f\x8b"):
                    reader = Gzip(layer)
        if text is None:
            reader.feed(piece)
        else:
            text.append(piece)
    if text is not None:
        return parsed(b"".join(text), "a blob", dict)
    if reader is None:
        raise Refused("an empty blob")
    reader.finish()
    return layer.size


def octal(field, what):
    if not re.fullmatch(rb"[0-7]{1,12}[\0 ]*", field):
        raise Refused(f"a tar header with an unusual {what}")
    return int(field.rstrip(b"\0 "), 8)


def entry(header):
    """The name, type and size of a header block, in the one form docker save writes."""
    if header[257:265] != b"ustar\x0000":
        raise Refused("a tar entry that is not in the plain ustar form")
    if octal(header[148:156], "checksum") != sum(header[:148]) + 8 * 32 + sum(header[156:]):
        raise Refused("a tar header with a wrong checksum")
    name = header[:100].rstrip(b"\0")
    if header[345:500].strip(b"\0") or not re.fullmatch(rb"[a-z0-9./-]+", name):
        raise Refused("a tar entry with an unexpected name")
    return name.decode("ascii"), header[156:157], octal(header[124:136], "size")


def unpack(copy):
    """Copies the whole archive; returns its metadata files and its blobs."""
    seen, metadata, blobs = set(), {}, {}
    while True:
        header = b"".join(copy.read(BLOCK))
        if not header.strip(b"\0"):
            break
        name, kind, size = entry(header)
        if name in seen:
            raise Refused(f"{name} is in the archive twice")
        seen.add(name)
        if len(seen) > ENTRIES:
            raise Refused(f"more than {ENTRIES} entries")
        if kind == b"5" and name in DIRECTORIES and size == 0:
            continue
        if kind != b"0" or not (name in METADATA or BLOB.fullmatch(name)):
            raise Refused(f"an entry docker save does not write: {name}")
        if name in METADATA and size > JSON_LIMIT:
            raise Refused(f"{name} is too large")
        if name in METADATA:
            metadata[name] = b"".join(copy.read(size))
        else:
            blobs[name] = blob(copy.read(size), size, copy.budget)
        if any(b"".join(copy.read(-size % BLOCK))):
            raise Refused(f"data hidden after {name}")
    while piece := copy.some(1 << 20):
        if any(piece):
            raise Refused("data after the end of the archive")
    return metadata, blobs


def unique(pairs):
    keys = [key.lower() for key, _ in pairs]
    if len(set(keys)) != len(keys) or not all(key.isascii() for key in keys):
        raise Refused("a JSON key that could be read two ways")
    return dict(pairs)


def document(metadata, name, kind):
    return parsed(metadata[name], name, kind)


def parsed(text, name, kind):
    try:
        value = json.loads(text.decode("utf-8"), object_pairs_hook=unique)
    except (ValueError, RecursionError):
        raise Refused(f"{name} is not JSON") from None
    if not isinstance(value, kind):
        raise Refused(f"{name} has an unexpected form")
    return value


def only(names, wanted, where):
    """Each wanted name once and nothing else. A name of the archive is never
    printed: it is the sender's text."""
    if not all(isinstance(name, str) for name in names) or sorted(names) != sorted(wanted):
        raise Refused(f"{where} does not name exactly the three images of this commit")


def layers_size(blobs, manifest):
    """What the layers take on the disk, each counted for every use: Docker unpacks
    a layer again on top of other ones. Which list counts depends on the image
    store (above), so it is the larger of the two."""
    classic = [name for image in manifest for name in image["Layers"]]
    containerd = []
    for value in blobs.values():
        if not isinstance(value, dict):
            continue
        listed = {key.lower(): part for key, part in value.items()}.get("layers") or []
        for part in listed if isinstance(listed, list) else [None]:
            digest = {key.lower(): text for key, text in part.items()}.get("digest") if isinstance(part, dict) else None
            if not isinstance(digest, str):
                raise Refused("an image manifest has an unexpected form")
            containerd.append("blobs/" + digest.replace(":", "/", 1))
    # One the archive lacks could be a large one the server has.
    if not all(name in blobs for name in classic + containerd):
        raise Refused("an image uses a layer that is not in the archive")
    # A JSON document in the place of a layer (an attestation's) is not unpacked.
    return max(sum(blobs[name] for name in names if isinstance(blobs[name], int)) for names in (classic, containerd))


def check(metadata, blobs, commit):
    wanted = [f"{name}:{commit}" for name in NAMES]
    if "manifest.json" not in metadata:
        raise Refused("the archive has no manifest.json: it is not docker save's")
    tags = []
    manifest = document(metadata, "manifest.json", list)
    for image in manifest:
        if not isinstance(image, dict) or not isinstance(image.get("RepoTags"), list) or len(image["RepoTags"]) != 1:
            raise Refused("manifest.json has an image without exactly one name")
        tags += image["RepoTags"]
        layers = image.get("Layers")
        parts = [image.get("Config"), *(layers if isinstance(layers, list) else [None])]
        if not all(isinstance(part, str) and BLOB.fullmatch(part) for part in parts):
            raise Refused("manifest.json points outside the archive's blobs")
    only(tags, wanted, "manifest.json")
    if ("index.json" in metadata) != ("oci-layout" in metadata):
        raise Refused("index.json and oci-layout come together")
    if "index.json" in metadata:
        images = document(metadata, "index.json", dict).get("manifests")
        if not isinstance(images, list):
            raise Refused("index.json has an unexpected form")
        full, short = [], []
        for image in images:
            notes = image.get("annotations") if isinstance(image, dict) else None
            if not isinstance(notes, dict):
                raise Refused("index.json has an image without a name")
            digest = image.get("digest")
            # Docker would take one the archive lacks from what the server has.
            if not isinstance(digest, str) or "blobs/" + digest.replace(":", "/", 1) not in blobs:
                raise Refused("index.json names an image that is not in the archive")
            full.append(notes.get("io.containerd.image.name"))
            short.append(notes.get("org.opencontainers.image.ref.name"))
        only(full, [f"docker.io/library/{name}" for name in wanted], "index.json")
        only(short, [commit] * len(wanted), "index.json")
    if "repositories" in metadata:
        images = document(metadata, "repositories", dict)
        names = [f"{name}:{tag}" for name, tags in images.items() for tag in (tags if isinstance(tags, dict) else [None])]
        only(names, wanted, "repositories")
    return manifest


def main(argv):
    if len(argv) != 2 or not re.fullmatch(r"[0-9a-f]{40}", argv[0]) or not re.fullmatch(r"[1-9][0-9]*", argv[1]):
        print("usage: check-images.py <full commit id> <most bytes> < images.tar.gz > images.tar", file=sys.stderr)
        return 2
    try:
        with gzip.GzipFile(fileobj=sys.stdin.buffer, mode="rb") as source:
            copy = Copy(source, sys.stdout.buffer, Budget(int(argv[1])))
            metadata, blobs = unpack(copy)
        total = Budget(int(argv[1]))
        total.spend(copy.size + layers_size(blobs, check(metadata, blobs, argv[0])))
        sys.stdout.buffer.flush()
        print(f"check-images: total {total.spent}", file=sys.stderr)
    except Refused as why:
        print(f"check-images: refused: {why}", file=sys.stderr)
        return 1
    except (OSError, EOFError, zlib.error) as err:
        print(f"check-images: the archive cannot be read: {type(err).__name__}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
