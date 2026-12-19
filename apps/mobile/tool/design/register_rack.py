"""Cuts the registration screen's clothes rack out of the owner's mockup.

Usage: python3 -I tool/design/register_rack.py design/m8-register-short.jpg \
         assets/illustrations/register_rack.webp PREVIEW_PREFIX

The mockup (design/m8-register-short.jpg) is the only copy of the drawing.
The crop keeps a soft glow behind the rack and fades every edge to
transparent, so it sits on the screen's violet backdrop without a seam.
"""
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter
src, out, preview = sys.argv[1], sys.argv[2], sys.argv[3]
im = Image.open(src).convert('RGB')
box = (176, 168, 684, 432)
c = im.crop(box)
w, h = c.size
# Background colour: the corners of the crop.
px = c.load()
corners = [px[2, 2], px[w - 3, 2], px[2, h - 3], px[w - 3, h - 3]]
bg = tuple(sum(p[i] for p in corners) // 4 for i in range(3))
# Alpha: how far a pixel is from the page colour (the lavender blob stays).
diff = ImageChops.difference(c, Image.new('RGB', c.size, bg)).convert('L')
alpha = diff.point(lambda v: min(255, v * 10))
# Soft rectangular edge, so nothing ends in a hard line.
edge = Image.new('L', c.size, 0)
m = 18
edge.paste(255, (m, m, w - m, h - m))
edge = edge.filter(ImageFilter.GaussianBlur(10))
# A soft opaque glow behind the rack keeps the white shirt solid.
glow = Image.new('L', c.size, 0)
ImageDraw.Draw(glow).ellipse((int(w * 0.14), int(h * 0.06), int(w * 0.86), int(h * 0.98)), fill=255)
glow = glow.filter(ImageFilter.GaussianBlur(22))
alpha = ImageChops.lighter(alpha, glow)
alpha = ImageChops.multiply(alpha, edge)
alpha = alpha.filter(ImageFilter.GaussianBlur(0.6))
rgba = c.convert('RGBA')
rgba.putalpha(alpha)
rgba.save(out, 'WEBP', quality=90, method=6)
print('bg', bg, 'size', rgba.size)
# Preview on the app's backdrop and on white.
for name, col in (('lav', (235, 225, 255)), ('white', (255, 255, 255))):
    p = Image.new('RGBA', (w, h), col + (255,))
    p.alpha_composite(rgba)
    p.convert('RGB').resize((w * 2, h * 2)).save(f'{preview}-{name}.png')
