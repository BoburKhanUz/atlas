#!/usr/bin/env python3
"""Unpacks and checks the images the Deploy workflow sends, before Docker sees them
(deploy/remote-deploy.sh runs it as nobody; ADR 0022).

  check-images.py <full commit id> <most bytes> < images.tar.gz > images.tar

Exit 0: standard output holds the whole archive, which is safe to give to
`docker load`: it names exactly lookly-api, lookly-web and lookly-backup, each
tagged with that commit, and nothing else. Exit 1: refused, the reason on standard
error; the output is not to be used.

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
NAMES = ("lookly-api", "lookly-web", "lookly-backup")
METADATA = ("manifest.json", "index.json", "oci-layout", "repositories")
BLOB = re.compile(r"blobs/sha256/[0-9a-f]{64}")
DIRECTORIES = ("blobs/", "blobs/sha256/")


class Refused(Exception):
    pass


class Copy:
    """Reads the compressed input and writes what it read to the output."""

    def __init__(self, source, sink, most):
        self.source, self.sink, self.left = source, sink, most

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
        self.left -= len(piece)
        if self.left < 0:
            raise Refused("the unpacked archive is larger than allowed")
        self.sink.write(piece)
        return piece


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
    """Copies the whole archive; returns its metadata files."""
    seen, metadata = set(), {}
    while True:
        header = b"".join(copy.read(BLOCK))
        if not header.strip(b"\0"):
            break
        name, kind, size = entry(header)
        if name in seen:
            raise Refused(f"{name} is in the archive twice")
        seen.add(name)
        if kind == b"5" and name in DIRECTORIES and size == 0:
            continue
        if kind != b"0" or not (name in METADATA or BLOB.fullmatch(name)):
            raise Refused(f"an entry docker save does not write: {name}")
        if name in METADATA and size > JSON_LIMIT:
            raise Refused(f"{name} is too large")
        kept = [] if name in METADATA else None
        for piece in copy.read(size):
            if kept is not None:
                kept.append(piece)
        if any(b"".join(copy.read(-size % BLOCK))):
            raise Refused(f"data hidden after {name}")
        if kept is not None:
            metadata[name] = b"".join(kept)
    while piece := copy.some(1 << 20):
        if any(piece):
            raise Refused("data after the end of the archive")
    return metadata


def unique(pairs):
    keys = [key.lower() for key, _ in pairs]
    if len(set(keys)) != len(keys) or not all(key.isascii() for key in keys):
        raise Refused("a JSON key that could be read two ways")
    return dict(pairs)


def document(metadata, name, kind):
    try:
        value = json.loads(metadata[name].decode("utf-8"), object_pairs_hook=unique)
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


def check(metadata, commit):
    wanted = [f"{name}:{commit}" for name in NAMES]
    if "manifest.json" not in metadata:
        raise Refused("the archive has no manifest.json: it is not docker save's")
    tags = []
    for image in document(metadata, "manifest.json", list):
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
            full.append(notes.get("io.containerd.image.name"))
            short.append(notes.get("org.opencontainers.image.ref.name"))
        only(full, [f"docker.io/library/{name}" for name in wanted], "index.json")
        only(short, [commit] * len(wanted), "index.json")
    if "repositories" in metadata:
        images = document(metadata, "repositories", dict)
        names = [f"{name}:{tag}" for name, tags in images.items() for tag in (tags if isinstance(tags, dict) else [None])]
        only(names, wanted, "repositories")


def main(argv):
    if len(argv) != 2 or not re.fullmatch(r"[0-9a-f]{40}", argv[0]) or not re.fullmatch(r"[1-9][0-9]*", argv[1]):
        print("usage: check-images.py <full commit id> <most bytes> < images.tar.gz > images.tar", file=sys.stderr)
        return 2
    try:
        with gzip.GzipFile(fileobj=sys.stdin.buffer, mode="rb") as source:
            check(unpack(Copy(source, sys.stdout.buffer, int(argv[1]))), argv[0])
        sys.stdout.buffer.flush()
    except Refused as why:
        print(f"check-images: refused: {why}", file=sys.stderr)
        return 1
    except (OSError, EOFError, zlib.error) as err:
        print(f"check-images: the archive cannot be read: {type(err).__name__}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
