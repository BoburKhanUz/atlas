"""Draws the round flags of the language screen (docs/plan/M3.md).

Usage: python3 -I tool/design/flags.py OUT_DIR

The owner's mockup (`design/m3-language-screen.jpg`) shows a round flag
beside each language (owner decision 2026-11-28: the flags stay). The
mockup's flags are too small to cut out, so they are drawn here from the
flags' own colours and proportions, four times larger than needed and scaled
down (smooth edges), in a circle with a transparent outside: `uz.webp`
(Uzbekistan: the crescent and twelve stars moved inside the circle, as round
flag icons do), `en.webp` (the United Kingdom) and `ru.webp` (Russia).
144 px each: a 48 pt circle at 3×. WebP with alpha, lossless.
"""
import math
import os
import sys

from PIL import Image, ImageDraw

SIZE = 144
SCALE = 4

# The flags' official colours.
UZ_BLUE = (0, 153, 181)
UZ_GREEN = (30, 181, 58)
UZ_RED = (206, 17, 38)
UK_BLUE = (1, 33, 105)
UK_RED = (200, 16, 46)
RU_BLUE = (0, 57, 166)
RU_RED = (213, 43, 30)
WHITE = (255, 255, 255)


def star(draw, cx, cy, r, fill):
    points = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.4
        points.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    draw.polygon(points, fill=fill)


def uzbekistan(n):
    img = Image.new('RGB', (n, n), WHITE)
    d = ImageDraw.Draw(img)
    # Stripes 10 : 1 : 10 : 1 : 10 (blue, red, white, red, green), the red
    # ones thin.
    unit = n / 32
    d.rectangle([0, 0, n, 10 * unit], fill=UZ_BLUE)
    d.rectangle([0, 10 * unit, n, 11 * unit], fill=UZ_RED)
    d.rectangle([0, 21 * unit, n, 22 * unit], fill=UZ_RED)
    d.rectangle([0, 22 * unit, n, n], fill=UZ_GREEN)
    # The crescent: a white disc with a blue one over its right side.
    cx, cy, r = 0.27 * n, 0.18 * n, 0.105 * n
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=WHITE)
    o = 0.3 * r
    d.ellipse([cx - r + o, cy - r * 0.95, cx + r + o, cy + r * 1.05], fill=UZ_BLUE)
    # Twelve stars in three rows (3, 4, 5), right of the crescent.
    sr = 0.022 * n
    gap = 0.062 * n
    rows = [(3, 0.09), (4, 0.165), (5, 0.24)]
    right = 0.78 * n
    for count, y in rows:
        for i in range(count):
            star(d, right - i * gap, y * n, sr, WHITE)
    return img


def united_kingdom(n):
    # A 2:1 flag; the circle shows its middle square.
    w, h = 2 * n, n
    img = Image.new('RGB', (w, h), UK_BLUE)
    d = ImageDraw.Draw(img)
    t = h / 30  # the flag's unit (60 × 30)

    def band(width, fill):
        d.line([(0, 0), (w, h)], fill=fill, width=int(width))
        d.line([(0, h), (w, 0)], fill=fill, width=int(width))

    band(6 * t, WHITE)
    band(2 * t, UK_RED)
    d.rectangle([w / 2 - 5 * t, 0, w / 2 + 5 * t, h], fill=WHITE)
    d.rectangle([0, h / 2 - 5 * t, w, h / 2 + 5 * t], fill=WHITE)
    d.rectangle([w / 2 - 3 * t, 0, w / 2 + 3 * t, h], fill=UK_RED)
    d.rectangle([0, h / 2 - 3 * t, w, h / 2 + 3 * t], fill=UK_RED)
    return img.crop((n // 2, 0, n // 2 + n, n))


def russia(n):
    img = Image.new('RGB', (n, n), WHITE)
    d = ImageDraw.Draw(img)
    d.rectangle([0, n / 3, n, 2 * n / 3], fill=RU_BLUE)
    d.rectangle([0, 2 * n / 3, n, n], fill=RU_RED)
    return img


def round_flag(img):
    n = img.size[0]
    mask = Image.new('L', (n, n), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, n - 1, n - 1], fill=255)
    out = img.convert('RGBA')
    out.putalpha(mask)
    return out.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    n = SIZE * SCALE
    for name, draw in (('uz', uzbekistan), ('en', united_kingdom), ('ru', russia)):
        round_flag(draw(n)).save(os.path.join(out, f'{name}.webp'), 'WEBP', lossless=True, method=6)


main()
