"""Cuts the SMS code screen's chat bubble out of the owner's mockup.

Usage: python3 -I tool/design/sms_bubble.py design/m8-sms-code-error.jpg \
         assets/illustrations/sms_bubble.webp PREVIEW_PREFIX

The mockup (design/m8-sms-code-error.jpg) is the only copy of the drawing:
the 3D violet bubble with three dots on a lavender circle, with sparkles at
either side. The output has two layers:
- the circle, redrawn as a faint violet tint (on the mockup's page it gives
  the mockup's circle colour back; on the app's lavender backdrop it stays a
  shade darker than the backdrop, as on the mockup);
- the bubble and the sparkles, cut from the mockup against the colour around
  them (the circle inside it, the page outside), with the JPEG noise of the
  flat areas left out.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

src, out, preview = sys.argv[1], sys.argv[2], sys.argv[3]
im = Image.open(src).convert('RGB')
box = (236, 236, 620, 500)
c = im.crop(box)
w, h = c.size
page = np.array((248, 245, 252), dtype=np.float64)   # the mockup's page
disc = np.array((242, 233, 254), dtype=np.float64)   # the mockup's circle
cx, cy, r = 427 - box[0], 370 - box[1], 117          # the circle on the mockup

# Where the circle is (soft edge), and the colour behind each pixel.
mask = Image.new('L', c.size, 0)
ImageDraw.Draw(mask).ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
mask = mask.filter(ImageFilter.GaussianBlur(1.5))
inside = np.asarray(mask, dtype=np.float64)[..., None] / 255.0
behind = page * (1 - inside) + disc * inside

# The bubble and the sparkles: opacity from the distance to the colour behind,
# smoothed a little and with the flat areas' noise (a few levels) dropped.
p = np.asarray(c, dtype=np.float64)
dist = np.max(np.abs(p - behind), axis=2)
dist = np.asarray(Image.fromarray(dist.clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)),
                  dtype=np.float64)
a = np.clip((dist - 7.0) / 40.0, 0.0, 1.0)
# The white dots are close to the circle's colour, so they came out half
# transparent: whatever the bubble's outline encloses is solid.
solid = Image.fromarray(np.where(a > 0.5, 255, 0).astype(np.uint8)).copy()  # floodfill needs its own buffer
ImageDraw.floodfill(solid, (0, 0), 128)
enclosed = Image.fromarray(np.where(np.asarray(solid) == 0, 255, 0).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
a = np.maximum(a, np.asarray(enclosed, dtype=np.float64) / 255.0)
safe = np.where(a == 0, 1.0, a)[..., None]
colour = np.clip((p - behind * (1 - a[..., None])) / safe, 0, 255)

# The circle as a violet tint: tint * t + page * (1 - t) ≈ the circle colour.
tint = np.array((150, 60, 255), dtype=np.float64)
t = 0.07
disc_alpha = inside[..., 0] * t

# The bubble over the tint ("over" operator, straight alpha).
out_a = a + disc_alpha * (1 - a)
safe_out = np.where(out_a == 0, 1.0, out_a)[..., None]
out_rgb = (colour * a[..., None] + tint * (disc_alpha * (1 - a))[..., None]) / safe_out
rgba = Image.fromarray(np.dstack([out_rgb, out_a * 255]).round().clip(0, 255).astype(np.uint8), 'RGBA')
rgba.save(out, 'WEBP', quality=92, method=6)
print('size', rgba.size)

# Previews: on the mockup's page (should look like the mockup), on the app's
# backdrop, and on white.
for name, col in (('page', (248, 245, 252)), ('lav', (235, 225, 255)), ('white', (255, 255, 255))):
    pv = Image.new('RGBA', (w, h), col + (255,))
    pv.alpha_composite(rgba)
    pv.convert('RGB').resize((w * 2, h * 2)).save(f'{preview}-{name}.png')
