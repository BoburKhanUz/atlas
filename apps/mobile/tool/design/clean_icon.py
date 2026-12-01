#!/usr/bin/env python3
"""Prepares an icon the owner made with ChatGPT for apps/mobile/design.

  python3 -I tool/design/clean_icon.py <in.png> <out.png> [--fill 0.74 | --weight 0.5]

ChatGPT's "transparent" PNGs carry faint specks in the empty area (nearly
transparent, but visible on a dark viewer and in the file's size). This keeps
the drawing and its soft edge, drops everything else, and centres the drawing
on a 1024x1024 transparent square, sized one of two ways:

  --fill F    the drawing's longest side is F of the square (default 0.74);
  --weight W  the drawing covers as much of the square as a W x W square
              would, its longest side at most 0.86: a set of drawings with
              different shapes (a wide handshake, a square briefcase) then
              looks the same size side by side.

Requires Pillow.
"""

import math
import sys

from PIL import Image, ImageChops, ImageFilter

SIZE = 1024
MAX_FILL = 0.86


def _drawing(src: Image.Image) -> Image.Image:
    im = src.convert("RGBA")
    r, g, b, a = im.split()
    # The drawing: its solid pixels, grown a little to keep the soft edge and shadow.
    solid = a.point(lambda v: 255 if v >= 200 else 0)
    keep = solid.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(3))
    alpha = ImageChops.multiply(a, keep).point(lambda v: 0 if v < 24 else v)
    im = Image.merge("RGBA", (r, g, b, alpha))
    box = alpha.point(lambda v: 255 if v >= 128 else 0).getbbox()
    if box is None:
        raise SystemExit("no drawing found")
    return im.crop(box)


def _covered(drawing: Image.Image) -> int:
    return sum(drawing.split()[3].point(lambda v: 1 if v >= 128 else 0).histogram()[1:2])


def clean(src: Image.Image, fill: float | None = 0.74, weight: float | None = None) -> Image.Image:
    drawing = _drawing(src)
    longest = max(drawing.size)
    if weight is not None:
        scale = weight * SIZE / math.sqrt(_covered(drawing))
        scale = min(scale, MAX_FILL * SIZE / longest)
    else:
        scale = (fill or 0.74) * SIZE / longest
    drawing = drawing.resize((round(drawing.width * scale), round(drawing.height * scale)), Image.LANCZOS)
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.alpha_composite(drawing, ((SIZE - drawing.width) // 2, (SIZE - drawing.height) // 2))
    return out


def main(argv: list[str]) -> None:
    if len(argv) == 2:
        result = clean(Image.open(argv[0]))
    elif len(argv) == 4 and argv[2] == "--fill":
        result = clean(Image.open(argv[0]), fill=float(argv[3]))
    elif len(argv) == 4 and argv[2] == "--weight":
        result = clean(Image.open(argv[0]), fill=None, weight=float(argv[3]))
    else:
        raise SystemExit(__doc__)
    result.save(argv[1])


if __name__ == "__main__":
    main(sys.argv[1:])
