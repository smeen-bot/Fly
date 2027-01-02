"""Paints the decals of the airbase in assets/textures/decals: stains, tyre marks, stripes and signs.
Run: uv run --with numpy --with pillow python tools/textures/paint_decals.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).parents[2]
OUT = ROOT / "assets/textures/decals"
FONT = str(ROOT / "assets/fonts/ShareTechMono-Regular.ttf")
rng = np.random.default_rng(7)


def clouds(size, cells):
    """Soft noise from 0 to 1."""
    total = np.zeros(size[::-1])
    for octave in range(5):
        n = cells * 2 ** octave
        small = Image.fromarray((rng.random((n, n)) * 255).astype(np.uint8))
        total += np.asarray(small.resize(size, Image.BICUBIC), float) / 255 / 2 ** octave
    return (total - total.min()) / (total.max() - total.min())


def save(name, colour, alpha):
    picture = np.dstack([np.broadcast_to(np.array(colour, float), (*alpha.shape, 3)) if np.ndim(colour) == 1 else colour, np.clip(alpha, 0, 1) * 255])
    Image.fromarray(picture.astype(np.uint8), "RGBA").save(OUT / f"{name}.png")


def oil(name):
    n = 512
    y, x = np.mgrid[-1:1:n * 1j, -1:1:n * 1j]
    far = np.hypot(x, y) + (clouds((n, n), 4) - 0.5) * 0.9
    alpha = np.clip((0.62 - far) * 3.5, 0, 1) * 0.62 + np.clip((0.35 - far) * 5, 0, 1) * 0.25
    for _ in range(45):  # drips around it
        cx, cy, r = *rng.normal(0, 0.42, 2), rng.uniform(0.006, 0.03)
        alpha = np.maximum(alpha, np.clip((r - np.hypot(x - cx, y - cy)) / 0.006, 0, 1) * 0.6)
    save(name, (17, 15, 13), alpha * np.clip((0.98 - np.hypot(x, y)) * 8, 0, 1))


def tyres():
    """Two wheels of a turning jet or cart: a quarter circle from the lower left corner up and right."""
    n = 512
    y, x = np.mgrid[1:0:n * 1j, 0:1:n * 1j]
    far, angle = np.hypot(x - 1.0, y), np.arctan2(y, 1.0 - x)
    alpha = np.zeros((n, n))
    for radius in (0.72, 0.9):
        alpha += np.clip((0.011 - np.abs(far - radius)) / 0.004, 0, 1)
    along = np.clip(angle / 0.25, 0, 1) * np.clip((np.pi / 2 - angle) / 0.35, 0, 1)
    save("tyres", (12, 12, 13), alpha * along * (0.25 + 0.6 * clouds((n, n), 9)))


def stripes():
    w, h = 1024, 64
    y, x = np.mgrid[0:h, 0:w]
    yellow = ((x + y) // 48) % 2 == 0
    colour = np.where(yellow[..., None], (176, 128, 24), (22, 22, 22))
    worn = np.clip((clouds((w, h), 12) - 0.34) * 9, 0, 1)
    save("stripes", colour, worn * 0.95)


def sign(name, size, lines, ground, ink, border=None, wear=0.0):
    """Lines of writing, as large as fits. No ground means paint straight on the wall."""
    w, h = size[0] * 2, size[1] * 2
    picture = Image.new("RGBA", (w, h), (*ground, 255) if ground else (*ink, 0))
    draw = ImageDraw.Draw(picture)
    if border:
        draw.rectangle((h // 24, h // 24, w - h // 24, h - h // 24), outline=(*border, 255), width=h // 20)
    room = h * (0.78 if ground else 0.98) / len(lines)
    high = int(room)
    while max(draw.textlength(line, ImageFont.truetype(FONT, high)) for line in lines) > w * (0.86 if ground else 0.98):
        high -= 2
    font = ImageFont.truetype(FONT, high)
    for i, line in enumerate(lines):
        draw.text((w / 2, h / 2 + (i - (len(lines) - 1) / 2) * room), line, font=font, fill=(*ink, 255), anchor="mm", stroke_width=high // 40, stroke_fill=(*ink, 255))
    picture = np.array(picture.resize(size, Image.LANCZOS), float)
    if wear:
        picture[..., 3] *= np.clip((clouds(size, 10) - wear) * 10, 0, 1)
    Image.fromarray(picture.astype(np.uint8), "RGBA").save(OUT / f"{name}.png")


OUT.mkdir(parents=True, exist_ok=True)
oil("oil_1")
oil("oil_2")
tyres()
stripes()
WHITE, BLACK, RED, YELLOW = (205, 205, 198), (20, 20, 20), (134, 24, 22), (196, 148, 28)
for number in ("21", "22", "23", "24"):
    sign("shelter_" + number, (256, 192), [number], None, WHITE, wear=0.25)
sign("no_smoking", (384, 192), ["RØYKING", "FORBUDT"], WHITE, RED, RED)
sign("fire_station", (1024, 96), ["BRANNSTASJON"], None, BLACK)
sign("station", (1024, 96), ["SOLA FLYSTASJON"], None, WHITE, wear=0.12)
sign("runway", (352, 128), ["10-28"], RED, WHITE)
sign("taxi", (352, 128), ["TWY A"], YELLOW, BLACK, BLACK)
