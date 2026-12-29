#!/usr/bin/env python3
"""The photos and the requests of deploy/worker-memory-test.sh. Standard library only.

  worker-memory.py upload <API address> <jpeg|png|cutout|large>  registers an account, uploads
      four photos, two at a time (httpapi.MaxUploadsPerUser), prints the account's
      access token
  worker-memory.py refuse <API address>               uploads four pictures made to cost
      memory, two at a time; the API must refuse each and go on
  worker-memory.py crowd <API address> <access tokens>  the most uploads the API lets
      in at once (httpapi.MaxUploadsInFlight): two from each token's account and from new
      accounts up to eight (an address may register ten in an hour), of the heaviest
      kind; each is taken, or answered "busy"
  worker-memory.py wait <API address> <access token>  waits until the worker has
      made an item of each of the four

The photos are made here (a pattern with noise), so no picture has to be kept in the
repository. Of 12 megapixels: a JPEG as a phone's camera writes it (baseline, 4:2:0,
about 4 MB), and a PNG, which decodes to four bytes a pixel. "large" is the heaviest
kind the API was measured to take (ADR 0009): such a JPEG of 40 megapixels, on its side.
"cutout" has the size of the garments the app cuts out of their background, and a
transparency of noise, which costs the WebP encoder the most.
The costly picture is an interlaced PNG of 1.2 MB: its passes repeat one row of noise,
and the picture they make does not compress at all.
"""

import concurrent.futures
import json
import random
import struct
import sys
import time
import urllib.error
import urllib.request
import uuid
import zlib

PHONE, CUTOUT, LARGE = (4000, 3000), (2048, 2048), (8000, 5000)
PHOTOS = 4
IN_FLIGHT, PER_USER = 16, 2
MOBILE = {"X-Atlas-Client": "mobile"}


def light(x, y):
    """A checked pattern, coarse enough to stay sharp when made small."""
    return (x // 400 + y // 400) % 2


def jpeg(rng, size=PHONE, orientation=1):
    width, height = size

    def segment(marker, body):
        return bytes([0xFF, marker]) + struct.pack(">H", len(body) + 2) + body

    quant = bytes([8] + [2] * 63)
    # DC: the categories 0 to 11 with the standard code lengths. AC: "0" is one
    # coefficient of three bits, "10" ends the block.
    dc_lengths = [0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0]
    dc_codes = ["00", "010", "011", "100", "101", "110", "1110", "11110", "111110", "1111110", "11111110", "111111110"]
    exif = b"Exif\0\0MM\0\x2a" + struct.pack(">IHHHIHHI", 8, 1, 0x0112, 3, 1, orientation, 0, 0)
    head = (b"\xff\xd8" + segment(0xE1, exif) + segment(0xDB, b"\0" + quant)
            + segment(0xC0, struct.pack(">BHHB", 8, height, width, 3) + bytes([1, 0x22, 0, 2, 0x11, 0, 3, 0x11, 0]))
            + segment(0xC4, b"\0" + bytes(dc_lengths) + bytes(range(12)))
            + segment(0xC4, b"\x10" + bytes([1, 1] + [0] * 14) + b"\x03\x00")
            + segment(0xDA, bytes([3, 1, 0, 2, 0, 3, 0, 0, 63, 0])))

    def dc(diff):
        size = abs(diff).bit_length()
        return dc_codes[size] + (format(diff if diff > 0 else diff + (1 << size) - 1, f"0{size}b") if size else "")

    # Half the noise for a large one: the API takes files of up to 8 MB.
    noise = ["".join("0" + format(rng.getrandbits(3), "03b") for _ in range(24 if size == PHONE else 12)) + "10" for _ in range(512)]
    bits = []
    last = 0
    for y in range(0, height, 16):
        for x in range(0, width, 16):
            level = 90 if light(x, y) else -90
            bits.append(dc(level - last) + rng.choice(noise))
            last = level
            bits.extend("00" + rng.choice(noise) for _ in range(5))  # 3 more of brightness, 2 of colour
    text = "".join(bits)
    text += "1" * (-len(text) % 8)
    data = int(text, 2).to_bytes(len(text) // 8, "big").replace(b"\xff", b"\xff\x00")
    return head + data + b"\xff\xd9"


def large(rng):
    return jpeg(rng, LARGE, 6)


def png_file(size, colour, interlaced, data):
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", *size, 8, colour, 0, 0, interlaced))
            + chunk(b"IDAT", data) + chunk(b"IEND", b""))


def costly(rng):
    width, height = LARGE
    packer = zlib.compressobj(6)
    data = b""
    for x0, y0, dx, dy in ((0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4), (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)):
        row = b"\0" + rng.randbytes(len(range(x0, width, dx)) * 4)
        for _ in range(y0, height, dy):
            data += packer.compress(row)
    return png_file(LARGE, 6, 1, data + packer.flush())


def cutout(rng):
    width, height = CUTOUT
    packer = zlib.compressobj(1)
    data = b""
    for y in range(height):
        row = bytearray(4 * width)
        shade = bytes(210 if light(x, y) else 40 for x in range(width))
        row[0::4], row[1::4], row[2::4], row[3::4] = shade, shade, shade, rng.randbytes(width)
        data += packer.compress(b"\0" + bytes(row))
    return png_file(CUTOUT, 6, 0, data + packer.flush())


def png(rng):
    width, height = PHONE
    noise = [bytes(v + rng.getrandbits(1) for _ in range(400 * 3)) for v in (40, 210) for _ in range(64)]
    packer = zlib.compressobj(6)
    rows = bytearray()
    for y in range(height):
        rows += b"\0" + b"".join(rng.choice(noise[64 * light(x, y):][:64]) for x in range(0, width, 400))
    data = packer.compress(bytes(rows)) + packer.flush()
    return png_file(PHONE, 2, 0, data)


def request(method, url, headers, body=None):
    req = urllib.request.Request(url, data=body, method=method, headers={**MOBILE, **headers})
    try:
        with urllib.request.urlopen(req, timeout=120) as res:
            return res.status, json.loads(res.read())
    except urllib.error.HTTPError as err:
        return err.code, err.read()[:300]


def expect(status, want, what, answer):
    if status != want:
        sys.exit(f"{what}: {status}, not {want}: {answer!r}")


def sign_up(base):
    """Registers an account; returns its access token."""
    status, legal = request("GET", base + "/api/v1/legal", {})
    expect(status, 200, "the legal version", legal)
    account = {"name": "Memory", "email": f"memory-{uuid.uuid4().hex[:12]}@example.test", "password": "memory-Check-Passw0rd!",
               "acceptedLegalVersion": legal["version"], "ageConfirmed": True, "birthDate": "1990-05-17",
               "aiProcessingConsent": True, "crossBorderConsent": True}
    status, answer = request("POST", base + "/api/v1/auth/register", {"Content-Type": "application/json"}, json.dumps(account).encode())
    expect(status, 201, "sign-up", answer)
    return answer["accessToken"]


def post_photo(base, token, photo, mime):
    boundary = uuid.uuid4().hex
    body = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="photo"\r\nContent-Type: {mime}\r\n\r\n'.encode()
            + photo + f"\r\n--{boundary}--\r\n".encode())
    return request("POST", base + "/api/v1/wardrobe/items",
                   {"Authorization": f"Bearer {token}", "Content-Type": f"multipart/form-data; boundary={boundary}"}, body)


def send_all(base, make, mime, want):
    """Uploads PHOTOS pictures, two at a time, from a new account; returns its token."""
    token = sign_up(base)

    def send(n):
        photo = make(random.Random(n))
        status, answer = post_photo(base, token, photo, mime)
        expect(status, want, f"photo {n} ({len(photo)} bytes)", answer)
        return len(photo)

    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        sizes = list(pool.map(send, range(PHOTOS)))
    print(f"{PHOTOS} pictures ({make.__name__}, {min(sizes) / 1e6:.1f} to {max(sizes) / 1e6:.1f} MB): each answered {want}", file=sys.stderr)
    return token


def upload(base, kind):
    make, mime = {"jpeg": (jpeg, "image/jpeg"), "png": (png, "image/png"), "cutout": (cutout, "image/png"), "large": (large, "image/jpeg")}[kind]
    print(send_all(base, make, mime, 202))


def refuse(base):
    send_all(base, costly, "image/png", 422)


def crowd(base, *tokens):
    tokens = [*tokens, *(sign_up(base) for _ in range(IN_FLIGHT // PER_USER - len(tokens)))]
    # As large as the API takes: what follows a JPEG's end is not looked at.
    photo = large(random.Random(0))
    photo += bytes(8 * 1024 * 1024 - len(photo))
    with concurrent.futures.ThreadPoolExecutor(IN_FLIGHT) as pool:
        answers = list(pool.map(lambda token: post_photo(base, token, photo, "image/jpeg"), tokens * PER_USER))
    taken = sum(status == 202 for status, _ in answers)
    for status, answer in answers:
        if status != 202:
            expect(status, 503, "an upload in the crowd", answer)
    if not taken:
        sys.exit("no upload of the crowd was taken")
    print(f"{len(answers)} uploads of 8 MB at once: {taken} taken, {len(answers) - taken} answered busy", file=sys.stderr)


def wait(base, token):
    auth = {"Authorization": f"Bearer {token}"}
    deadline = time.time() + 180
    while time.time() < deadline:
        status, answer = request("GET", base + "/api/v1/wardrobe/uploads", auth)
        expect(status, 200, "the uploads", answer)
        states = [f"{u['state']} ({u['reason']})" for u in answer["uploads"]]
        if not states:
            break
        if not any(s.startswith("analysing") for s in states):
            sys.exit(f"the worker did not make an item of every photo: {states}")
        time.sleep(1)
    else:
        sys.exit("the worker did not finish within 3 minutes")
    status, answer = request("GET", base + "/api/v1/wardrobe/items", auth)
    expect(status, 200, "the items", answer)
    if len(answer["items"]) != PHOTOS:
        sys.exit(f"{len(answer['items'])} items, not {PHOTOS}")
    print(f"the worker made an item of each of the {PHOTOS} photos")


if __name__ == "__main__":
    commands = {"upload": (upload, 4), "refuse": (refuse, 3), "crowd": (crowd, 6), "wait": (wait, 4)}
    command, words = commands.get(sys.argv[1] if len(sys.argv) > 1 else "", (None, 0))
    if len(sys.argv) != words:
        sys.exit(__doc__)
    command(sys.argv[2].rstrip("/"), *sys.argv[3:])
