"""Makes the dark-look copy of the language screen's illustration.

Usage: python3 -I tool/design/language_dark.py design/m3-language-illustration.png \
         assets/illustrations/language_dark.webp [PREVIEW_PREFIX]

The owner's picture (design/m3-language-illustration.png, 1448x1086) is
painted on near-white (#FDFDFD). On the dark page that white would stand as
a bright rectangle, which the owner turned down on 2026-12-23. This removes
the white around the drawing and keeps everything inside it (the lavender
circle, the podiums, the cream sweater, the white sneakers).

"Whiteness" below is 255 minus a pixel's darkest channel: the background is
0-2, the lavender circle about 30, fading to about 12 at its lower sides.

- The background is a flood fill from the picture's edges over pixels whiter
  than FLOOD, so white inside the drawing, which the circle and the podiums
  enclose, is never reached. Channels narrower than about 7 px are cut off
  (an opening), so the fill cannot creep along a podium's light rim.
- Inside it, a pixel is read as a colour mixed with white: its opacity grows
  with its whiteness and reaches 1 where the fill stops, and its colour is
  the one that, mixed with white in that share, gives the pixel. Where the
  whiteness changes slowly, a slightly smoothed picture is read, so fades
  have no grain; at sharp edges the picture itself.
- Inside the lavender circle (DISC, fitted to its sharp upper edge) the
  circle's lower sides fade into the white. There the colour is laid over the
  circle's lightest lavender instead of the page, so the circle keeps its
  round edge; it fades out only beside the left podium, towards the floor.
- The drawing's anti-aliased rim next to the cleared area (a sparkle's edge,
  the rack's ends) is read against the drawing's own colour, so it does not
  stay as a light outline.
- The podiums' soft floor shadows (below FLOOR_TOP) would turn into a light
  glow on a dark page. They become a dark shadow instead, as deep as the grey
  was: SHADOW_ALPHA at the darkest. Under a podium the shadow reaches its dark
  bottom edge; beside it, only the shadow's own grey, so its lit side stays.
- The edge is softened by about a pixel (premultiplied: no hard, stepped
  edge and no dark fringe).

The result is scaled to the light asset's size (1170x878) with premultiplied
alpha and saved as WebP with alpha. PREVIEW_PREFIX, when given, also writes the
result on the dark page colour and zoomed crops of its edges and of the white
garments, for review.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_SIZE = (1170, 878)  # assets/illustrations/language.webp
NOISE = 3  # whiteness at or below: the background's own noise, transparent
FLOOD = 16  # the background fill spreads over pixels at or below this
OPENING = 7  # px: channels of the fill narrower than this are cut off
FLOOR_TOP = 830  # px: below, the background is the floor with the shadows (white at
#   this row beside the podiums, so the two treatments meet unseen)
FLOOR_FLOOD = 40  # under a podium the floor fill reaches up to its dark bottom edge
SIDE_FLOOD = 22  # beside a podium only its shadow's grey: the lit side stays
FLOOR_EDGE = 36  # the darkest shadow grey; whiter than this on the floor is floor
EDGE = 5  # px: the width of the drawing's rim read against its own colour
PODIUM = 45  # whiteness above this on the floor rows: a podium, not a shadow
SHADOW = (14, 10, 22)  # a shadow's colour: AtlasDarkColors.background, darker
SHADOW_ALPHA = 0.55  # a shadow's opacity where its grey was darkest
# The lavender circle, fitted to its sharp upper edge (centre x, y; radius).
# Its lower sides fade into the white; on the dark page they keep the
# circle's lightest lavender instead, up to the circle's edge.
DISC = (715.2, 717.2, 609.4)
DISC_LIGHT = (246, 239, 254)  # the circle where it is FLOOD white
DISC_FADE = (760, FLOOR_TOP)  # px: rows over which the disc fades out at the floor
SMOOTH = 2  # px: the radius the slow fades are smoothed over
DARK_PAGE = (0x1E, 0x1A, 0x29)  # AtlasDarkColors.surface


def box_blur(a, r):
    """Mean over a (2r+1) square, edges clamped; three passes ~ a Gaussian."""
    for _ in range(3):
        for axis in (0, 1):
            pad = [(0, 0)] * a.ndim
            pad[axis] = (r + 1, r)
            c = np.cumsum(np.pad(a, pad, mode='edge'), axis=axis)
            n = a.shape[axis]
            hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
            lo = np.take(c, np.arange(0, n), axis=axis)
            a = (hi - lo) / (2 * r + 1)
    return a


def flood(passable):
    """The passable pixels connected to the picture's edges."""
    h, w = passable.shape
    # A one-pixel passable frame joins every edge to one fill.
    m = np.zeros((h + 2, w + 2), np.uint8)
    m[1:-1, 1:-1] = np.where(passable, 0, 255)
    # A copy: Pillow may share the array's memory, which floodfill must not write.
    img = Image.fromarray(m).copy()
    ImageDraw.floodfill(img, (0, 0), 128, thresh=0)
    return (np.asarray(img) == 128)[1:-1, 1:-1]


def opened(mask):
    """The mask without its parts narrower than OPENING, still edge-connected."""
    img = Image.fromarray(np.where(mask, 255, 0).astype(np.uint8)).copy()
    img = img.filter(ImageFilter.MinFilter(OPENING)).filter(ImageFilter.MaxFilter(OPENING))
    return flood((np.asarray(img) == 255) & mask)


def cut(src):
    rgb = np.asarray(Image.open(src).convert('RGB')).astype(np.float64)
    smooth_rgb = box_blur(rgb, SMOOTH)
    white = 255 - rgb.min(axis=2)
    smooth = 255 - smooth_rgb.min(axis=2)
    # Where the whiteness changes slowly (the circle fading into the white,
    # the shadows), the smoothed picture is read, so the fade has no grain;
    # at a sharp edge the picture itself, so the edge stays crisp.
    gy, gx = np.gradient(smooth)
    sharp = np.clip((np.hypot(gx, gy) - 0.5) / 1.5, 0, 1)
    whiteness = sharp * white + (1 - sharp) * smooth
    picture = sharp[..., None] * rgb + (1 - sharp[..., None]) * smooth_rgb

    rows = np.arange(white.shape[0])[:, None]
    floor = rows >= FLOOR_TOP

    def fill(limit, where):
        return opened(flood((white <= limit) & where)) | opened(flood((smooth <= limit) & where))

    background = fill(FLOOD, ~floor)
    # Below each column's lowest podium pixel the shadow may be as grey as
    # FLOOR_FLOOD; higher up (beside a podium) only SIDE_FLOOD.
    solid = floor & (white > PODIUM)
    height = white.shape[0]
    lowest = np.where(solid.any(axis=0), height - 1 - np.argmax(solid[::-1], axis=0), -1)
    limit = np.where(rows > lowest[None, :], FLOOR_FLOOD, SIDE_FLOOD)
    shadows = fill(limit, floor)

    # The background: a colour mixed with white.
    share = np.clip((whiteness - NOISE) / (FLOOD - NOISE), 0, 1)
    a = np.maximum(share, 1e-3)[..., None]
    unmixed = np.clip(255 - (255 - picture) / a, 0, 255)
    # The floor: a dark shadow as deep as the grey.
    depth = np.clip((whiteness - NOISE) / (FLOOR_FLOOD - NOISE), 0, 1)
    # Greyer than any shadow: the edge of the floor between the podiums,
    # which keeps its own colour more and more up to where the fill stops.
    own = np.clip((whiteness - FLOOR_EDGE) / (FLOOR_FLOOD - FLOOR_EDGE), 0, 1)
    shade = SHADOW_ALPHA * depth * (1 - own)
    floor_alpha = own + shade
    floor_colour = (own[..., None] * picture + shade[..., None] * np.array(SHADOW)) \
        / np.maximum(floor_alpha, 1e-3)[..., None]

    # Inside the circle the background is the circle's light lavender: a
    # pixel's colour is laid over it rather than over the dark page.
    cx, cy, r = DISC
    ys, xs = np.mgrid[0:white.shape[0], 0:white.shape[1]]
    inside = np.clip(r - np.hypot(xs - cx, ys - cy) + 0.5, 0, 1)
    top, bottom = DISC_FADE
    inside *= np.clip((bottom - ys) / (bottom - top), 0, 1)

    def laid_over_disc(a, c):
        over = a + inside * (1 - a)
        mixed = (a[..., None] * c + (inside * (1 - a))[..., None] * np.array(DISC_LIGHT)) \
            / np.maximum(over, 1e-3)[..., None]
        return over, mixed

    over, laid = laid_over_disc(share, unmixed)

    # The drawing's own anti-aliased rim next to the cleared area (a sparkle's
    # edge, the rack's ends): a mix of the drawing and white, so it is read
    # against the drawing's colour within EDGE px, not kept as a light outline.
    cleared = background | shadows
    near = np.asarray(Image.fromarray(np.where(cleared, 255, 0).astype(np.uint8)).copy()
                      .filter(ImageFilter.MaxFilter(EDGE))) == 255
    rim = near & ~cleared & (sharp > 0.5)
    peak = np.asarray(Image.fromarray(white.astype(np.uint8)).copy()
                      .filter(ImageFilter.MaxFilter(EDGE))).astype(np.float64)
    rim_share = np.clip((white - NOISE) / np.maximum(0.9 * (peak - NOISE), 1.0), 0, 1)
    a = np.maximum(rim_share, 1e-3)[..., None]
    rim_over, rim_laid = laid_over_disc(rim_share, np.clip(255 - (255 - rgb) / a, 0, 255))

    alpha = np.ones_like(white)
    alpha[background] = over[background]
    alpha[shadows] = floor_alpha[shadows]
    alpha[rim] = rim_over[rim]
    colour = rgb.copy()
    colour[background] = laid[background]
    colour[shadows] = floor_colour[shadows]
    colour[rim] = rim_laid[rim]
    # Soften the edge by about a pixel (premultiplied, so a nearly clear
    # pixel's colour does not count); the drawing itself stays opaque.
    edge = cleared | rim
    soft = box_blur(alpha, 1)
    soft_colour = box_blur(colour * alpha[..., None], 1) / np.maximum(soft, 1e-6)[..., None]
    alpha = np.where(edge, soft, alpha)
    colour = np.where(edge[..., None], soft_colour, colour)
    out = np.dstack([colour, alpha * 255]).round().clip(0, 255).astype(np.uint8)
    return Image.fromarray(out).copy()


def main():
    src, out = sys.argv[1], sys.argv[2]
    preview = sys.argv[3] if len(sys.argv) > 3 else None
    full = cut(src)
    # Scale with premultiplied alpha, so no white leaks into the edge.
    small = full.convert('RGBa').resize(OUT_SIZE, Image.LANCZOS).convert('RGBA')
    small.save(out, 'WEBP', quality=85, alpha_quality=100, method=6)
    a = np.asarray(small)[..., 3]
    print('size', small.size, 'transparent', round(float((a == 0).mean()), 3),
          'partial', round(float(((a > 0) & (a < 255)).mean()), 3))
    if preview:
        page = Image.new('RGBA', OUT_SIZE, DARK_PAGE + (255,))
        page.alpha_composite(Image.open(out).convert('RGBA'))
        page = page.convert('RGB')
        page.save(f'{preview}-dark.png')
        w, h = OUT_SIZE
        crops = {
            'circle-left': (0.05, 0.40, 0.30, 0.72),
            'circle-top': (0.25, 0.08, 0.50, 0.25),
            'podium-right': (0.75, 0.48, 0.98, 0.70),
            'floor-left': (0.03, 0.76, 0.43, 0.93),
            'floor-right': (0.57, 0.76, 0.97, 0.93),
            'sweater': (0.44, 0.22, 0.64, 0.64),
            'sneakers': (0.40, 0.66, 0.62, 0.86),
            'sparkles': (0.76, 0.12, 0.88, 0.24),
        }
        for name, (l, t, r, b) in crops.items():
            box = (int(l * w), int(t * h), int(r * w), int(b * h))
            c = page.crop(box)
            c.resize((c.width * 3, c.height * 3), Image.NEAREST).save(f'{preview}-{name}.png')


if __name__ == '__main__':
    main()
