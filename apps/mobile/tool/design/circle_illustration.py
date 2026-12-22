"""Cuts the auth screens' circle pictures out of the owner's mockups.

Usage: python3 -I tool/design/circle_illustration.py NAME OUT PREVIEW_PREFIX

NAME is one of the pictures below. The mockups are the only copies of the
drawings: a 3D violet object on a lavender circle, with sparkles at either
side. Every output is 384×264 and has two layers:
- the circle, redrawn as a faint violet tint (on the mockup's page it gives
  the mockup's circle colour back; on the app's lavender backdrop it stays a
  shade darker than the backdrop, as on the mockup);
- the object and the sparkles, cut from the mockup against the colour around
  them (the circle inside it, the page outside), with the JPEG noise of the
  flat areas left out.

`sparkles` keeps only the circle and the sparkles of the SMS mockup, for a
screen whose object has no mockup: the app draws a Lucide glyph on it.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

PICTURES = {
    # The SMS code's chat bubble with three dots.
    'sms_bubble': dict(src='design/m8-sms-code-error.jpg', box=(236, 236, 620, 500),
                       page=(248, 245, 252), disc=(242, 233, 254), circle=(427, 370, 117), keep_object=True),
    # The password reset's envelope.
    'reset_envelope': dict(src='design/m8-password-reset-code.jpg', box=(236, 206, 620, 470),
                           page=(250, 247, 254), disc=(239, 229, 253), circle=(427, 340, 106), keep_object=True),
    # The SMS mockup's circle and sparkles without the bubble.
    'sparkles': dict(src='design/m8-sms-code-error.jpg', box=(236, 236, 620, 500),
                     page=(248, 245, 252), disc=(242, 233, 254), circle=(427, 370, 117), keep_object=False),
}

name, out, preview = sys.argv[1], sys.argv[2], sys.argv[3]
spec = PICTURES[name]
box = spec['box']
c = Image.open(spec['src']).convert('RGB').crop(box)
w, h = c.size
page = np.array(spec['page'], dtype=np.float64)   # the mockup's page
disc = np.array(spec['disc'], dtype=np.float64)   # the mockup's circle
cx, cy, r = spec['circle'][0] - box[0], spec['circle'][1] - box[1], spec['circle'][2]

# Where the circle is (soft edge), and the colour behind each pixel.
mask = Image.new('L', c.size, 0)
ImageDraw.Draw(mask).ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
mask = mask.filter(ImageFilter.GaussianBlur(1.5))
inside = np.asarray(mask, dtype=np.float64)[..., None] / 255.0
behind = page * (1 - inside) + disc * inside

# The object and the sparkles: opacity from the distance to the colour behind,
# smoothed a little and with the flat areas' noise (a few levels) dropped.
p = np.asarray(c, dtype=np.float64)
dist = np.max(np.abs(p - behind), axis=2)
dist = np.asarray(Image.fromarray(dist.clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)),
                  dtype=np.float64)
a = np.clip((dist - 7.0) / 40.0, 0.0, 1.0)
# Light details (the bubble's white dots) are close to the circle's colour,
# so they came out half transparent: whatever an outline encloses is solid.
solid = Image.fromarray(np.where(a > 0.5, 255, 0).astype(np.uint8)).copy()  # floodfill needs its own buffer
ImageDraw.floodfill(solid, (0, 0), 128)
enclosed = Image.fromarray(np.where(np.asarray(solid) == 0, 255, 0).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
a = np.maximum(a, np.asarray(enclosed, dtype=np.float64) / 255.0)
if not spec['keep_object']:
    # Everything inside the circle (the object and its shadow) goes; the
    # sparkles sit outside it.
    a = a * (1 - np.asarray(mask.filter(ImageFilter.GaussianBlur(2)), dtype=np.float64) / 255.0)
safe = np.where(a == 0, 1.0, a)[..., None]
colour = np.clip((p - behind * (1 - a[..., None])) / safe, 0, 255)

# The circle as a violet tint: tint * t + page * (1 - t) ≈ the circle colour.
tint = np.array((150, 60, 255), dtype=np.float64)
t = 0.07
disc_alpha = inside[..., 0] * t

# The object over the tint ("over" operator, straight alpha).
out_a = a + disc_alpha * (1 - a)
safe_out = np.where(out_a == 0, 1.0, out_a)[..., None]
out_rgb = (colour * a[..., None] + tint * (disc_alpha * (1 - a))[..., None]) / safe_out
rgba = Image.fromarray(np.dstack([out_rgb, out_a * 255]).round().clip(0, 255).astype(np.uint8), 'RGBA')
rgba.save(out, 'WEBP', quality=92, method=6)
print('size', rgba.size)

# Previews: on the mockup's page (should look like the mockup), on the app's
# backdrop, and on white.
for label, col in (('page', spec['page']), ('lav', (235, 225, 255)), ('white', (255, 255, 255))):
    pv = Image.new('RGBA', (w, h), tuple(col) + (255,))
    pv.alpha_composite(rgba)
    pv.convert('RGB').resize((w * 2, h * 2)).save(f'{preview}-{label}.png')
