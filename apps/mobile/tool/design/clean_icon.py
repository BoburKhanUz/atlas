#!/usr/bin/env python3
"""Prepares an icon the owner made with ChatGPT for apps/mobile/design.

  python3 -I tool/design/clean_icon.py <in.png> <out.png> [--fill 0.74]

ChatGPT's "transparent" PNGs carry faint specks in the empty area (nearly
transparent, but visible on a dark viewer and in the file's size). This keeps
the drawing and its soft edge, drops everything else, and centres the drawing
on a 1024x1024 transparent square so that it fills the same share of it as
the other icons of its set (the longest side of the drawing / 1024).
Requires Pillow.
"""

import sys

from PIL import Image, ImageChops, ImageFilter

SIZE = 1024


def clean(src: Image.Image, fill: float) -> Image.Image:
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
    drawing = im.crop(box)
    scale = fill * SIZE / max(drawing.size)
    drawing = drawing.resize((round(drawing.width * scale), round(drawing.height * scale)), Image.LANCZOS)
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.alpha_composite(drawing, ((SIZE - drawing.width) // 2, (SIZE - drawing.height) // 2))
    return out


def main(argv: list[str]) -> None:
    if len(argv) not in (2, 4) or (len(argv) == 4 and argv[2] != "--fill"):
        raise SystemExit(__doc__)
    fill = float(argv[3]) if len(argv) == 4 else 0.74
    clean(Image.open(argv[0]), fill).save(argv[1])


if __name__ == "__main__":
    main(sys.argv[1:])
