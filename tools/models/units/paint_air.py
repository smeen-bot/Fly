"""The aircraft's drawn paint, laid on from above, below and the side, with its joints, rivets and small hatches."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

Image.MAX_IMAGE_PIXELS = None
OUT = Path(__file__).resolve().parent / "out"
# Width of the drawing in its own units, and metres to a unit.
DRAWN = {"mig29": (2048, .9525 / 92), "tu95": (960, .0526)}


def spots(picture, p, n, tags):
    """Where each place is on the drawing, in the drawing's units."""
    x, y, z = p.T
    if picture == "mig29":
        x, y, z = x / .9525, y / .9525, z / .9525
        across = np.where(n[:, 1] > .5, 550 + x * 92, np.where(n[:, 1] < -.5, 1104 + np.abs(x) * 92, 1931.4 - y * 92))
        return 920 + z * 92, across
    x, y, z = x / .0526, y / .0526, z / .0526
    wing, engine = tags == "wing", tags == "engine"
    side = np.where(engine, np.where(np.abs(x) < 176, 1206, 1249) - y, 1150 - y)
    limit = np.where(wing, np.where(np.abs(n[:, 0]) < .7, 0, 1), .5)
    return 440 + z, np.where(n[:, 1] > limit, np.abs(x), np.where(n[:, 1] < -limit, 480 + np.abs(x), side))


def _pick(image, u, v, scale):
    return ndimage.map_coordinates(image, (v * scale - .5, u * scale - .5), order=1, mode="nearest")


def colours(picture, u, v):
    image = np.asarray(Image.open(OUT / f"{picture}_color.png").convert("RGB"), np.float32) / 255
    scale = image.shape[1] / DRAWN[picture][0]
    return np.stack([_pick(image[..., i], u, v, scale) for i in range(3)], 1)


def joints(picture, u, v, texel):
    """How deep in a joint and how much on a rivet each place is, 0 to 1, and how near a joint."""
    wide, unit = DRAWN[picture]
    lines = np.asarray(Image.open(OUT / f"{picture}_lines.png").getchannel("A"), np.float32) / 255
    scale = lines.shape[1] / wide  # pixels to a unit
    metre = scale / unit
    lines = lines / max(lines.max(), .1) > .4
    # Small hatches wherever there is room for them.
    rng, sheet = np.random.default_rng(29), Image.fromarray((lines * 255).astype(np.uint8))
    draw, room = ImageDraw.Draw(sheet), ndimage.distance_transform_edt(~lines)
    h, w = lines.shape
    for _ in range(5000):
        a, b = rng.uniform(.06, .32, 2) * metre * (1 if picture == "mig29" else 2.2)
        x, y = rng.uniform(a + 9, w - a - 9), rng.uniform(b + 9, h - b - 9)
        if room[int(y), int(x)] < np.hypot(a, b) + .05 * metre:
            continue
        draw.rounded_rectangle((x - a, y - b, x + a, y + b), radius=.03 * metre, outline=255, width=1)
        y0, y1, x0, x1 = (int(max(0, t)) for t in (y - 2 * metre, y + 2 * metre, x - 2 * metre, x + 2 * metre))
        room[y0:y1, x0:x1] = np.minimum(room[y0:y1, x0:x1], np.hypot(*np.meshgrid(np.arange(y0, min(y1, h)) - y, np.arange(x0, min(x1, w)) - x, indexing="ij")) - np.hypot(a, b) - .25 * metre)
    away = ndimage.distance_transform_edt(np.asarray(sheet) < 128).astype(np.float32)
    gy, gx = np.gradient(ndimage.gaussian_filter(away, 2))
    s = _pick(away, u, v, scale) / metre
    gx, gy = _pick(gx, u, v, scale), _pick(gy, u, v, scale)
    along = (u * -gy + v * gx) * unit / np.maximum(np.hypot(gx, gy), .2)
    gap, r = (.055, .0055) if picture == "mig29" else (.12, .010)
    d = np.hypot(s - gap * .45, (along / gap - np.round(along / gap)) * gap)
    return np.clip((.004 + texel * .6 - s) / texel, 0, 1) * .8, np.clip((r + texel * .5 - d) / texel, 0, 1), s
