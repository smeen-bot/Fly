"""Paints the repeating materials of every building and road: assets/textures/buildings. All drawn from nothing but noise.

Run: uv run --with numpy --with pillow python tools/textures/paint_buildings.py   then import the project.
surfaces_color.png holds LAYERS side by side, COLUMNS in a row: RGB is the colour around a mean of half (linear), so that the shaders can
multiply any paint with it, and A is the height. surfaces_relief.png: RG is the normal (y up), B the roughness and A how much sky it sees.
wear.png: R clouds, G chips, B streaks that run down, A spots. asphalt_height.png and concrete_height.png come from the scans' normal maps.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

N = 1024
ASSETS = Path(__file__).resolve().parents[2] / "assets"
OUT = ASSETS / "textures/buildings"
COLUMNS = 4
# Metres that one layer is wide. SIZES in src/world/surfaces.gdshaderinc has the same.
LAYERS = {"concrete": 6.0, "cladding": 2.0, "steel": 3.0, "boards": 2.0, "plaster": 4.0, "tiles": 2.4, "felt": 4.0, "upright_boards": 2.0}
V, U = np.mgrid[0:N, 0:N] / N


def noise(seed, low, high, slope=1.0, stretch=(1.0, 1.0)):
    """Seamless noise from 0 to 1 whose waves go low to high times into the picture; stretch squeezes them along x and y."""
    rng = np.random.default_rng(seed)
    spectrum = np.fft.fft2(rng.standard_normal((N, N)))
    fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")
    f = np.hypot(fx * stretch[0], fy * stretch[1])
    keep = np.where((f >= low) & (f <= high), np.maximum(f, 1e-6) ** -slope, 0.0)
    field = np.fft.ifft2(spectrum * keep).real
    return np.clip(field / field.std() / 5.0 + 0.5, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(field, pixels):
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(N), np.fft.fftfreq(N), indexing="ij"))
    return np.fft.ifft2(np.fft.fft2(field) * np.exp(-2 * (np.pi * f * pixels) ** 2)).real


def line(x, count, width):
    """1 on thin lines, count of them, at whole steps of x; width as a share of the picture."""
    off = np.abs((x * count + 0.5) % 1.0 - 0.5) / count
    return 1 - step(width * 0.5, width * 0.5 + 1.5 / N, off)


def finish(height, metres, depth, colour, rough):
    """height 0 to 1, depth metres from lowest to highest."""
    scale = depth / (metres / N)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * scale
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * scale
    length = np.sqrt(dx * dx + dy * dy + 1)
    hollow = np.clip((blur(height, 10) - height) * depth / 0.02 * 0.9, 0, 0.75)
    if colour.ndim == 2:
        colour = np.repeat(colour[..., None], 3, 2)
    colour = colour / colour.mean((0, 1)) * 0.5
    srgb = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.clip(colour, 1e-6, 1) ** (1 / 2.4) - 0.055)
    relief = np.dstack([-dx / length * 0.5 + 0.5, dy / length * 0.5 + 0.5, rough, 1 - hollow])
    return np.dstack([srgb, height]), relief


def concrete():
    """Cast against plywood sheets of 3 by 1.5 m, with the holes of the ties and bubbles."""
    seams = np.maximum(line(U, 2, 0.0022), line(V, 4, 0.0022))
    ties = np.zeros((N, N))
    for x in (0.125, 0.375, 0.625, 0.875):
        for y in np.arange(8) / 8 + 0.0625:
            ties = np.maximum(ties, 1 - step(0.0028, 0.0042, np.hypot(U - x, V - y)))
    bubbles = step(0.80, 0.86, noise(3, 90, 300, 0.4)) * step(0.45, 0.6, noise(4, 2, 9))
    sheet = np.random.default_rng(5).uniform(-1, 1, (4, 2))[(V * 4).astype(int) % 4, (U * 2).astype(int) % 2]
    grain = noise(1, 40, 500, 0.5)
    height = 0.8 + 0.06 * sheet * 0.5 + (grain - 0.5) * 0.10 - 0.35 * seams - 0.7 * ties - 0.4 * bubbles
    clouds = noise(2, 1, 40, 1.3)
    colour = 1 + 0.10 * sheet + 0.45 * (clouds - 0.5) + 0.22 * (grain - 0.5) - 0.35 * seams - 0.5 * ties - 0.25 * bubbles
    return finish(np.clip(height, 0, 1), 6.0, 0.02, colour, np.clip(0.82 + 0.25 * (clouds - 0.5) + 0.1 * ties, 0, 1))


def cladding():
    """Trapezoid steel sheets, five ribs to the picture, screwed through the valleys, one sheet over the next."""
    rib = np.abs((U * 5) % 1.0 - 0.5) * 2
    ribs = step(0.35, 0.55, rib)
    lap = line(U + 0.1, 1, 0.003)
    screws = np.zeros((N, N))
    for x in np.arange(5) / 5 + 0.1:
        for y in (0.25, 0.75):
            screws = np.maximum(screws, 1 - step(0.0035, 0.0045, np.hypot(U - x, V - y)))
    dents = noise(7, 2, 10, 1.0)
    height = 0.05 + 0.85 * ribs + 0.05 * (dents - 0.5) - 0.1 * lap + 0.14 * screws
    runs = noise(8, 6, 200, 0.9, (1.0, 14.0))
    colour = 1 + 0.16 * (runs - 0.5) - 0.12 * (1 - ribs) - 0.35 * lap - 0.25 * screws
    return finish(np.clip(height, 0, 1), 2.0, 0.045, colour, np.clip(0.44 + 0.3 * (runs - 0.5) + 0.1 * (1 - ribs), 0, 1))


def steel():
    """Painted plate: brush marks, scratches, and a seam with rivets every 1.5 m."""
    seams = np.maximum(line(U, 2, 0.002), line(V, 2, 0.002))
    rivets = np.zeros((N, N))
    for k in range(24):
        for s in (0.0, 0.5):
            for off in (0.011, -0.011):
                a = np.abs((U - s - off + 0.5) % 1 - 0.5)
                b = np.abs((V - k / 24 - 0.02 + 0.5) % 1 - 0.5)
                rivets = np.maximum(rivets, 1 - step(0.0024, 0.0036, np.hypot(a, b)))
    buckle = noise(11, 1, 5, 1.0)
    brush = noise(12, 20, 400, 0.6, (1.0, 6.0))
    height = 0.6 + 0.3 * (buckle - 0.5) + 0.04 * (brush - 0.5) - 0.4 * seams + 0.25 * rivets
    clouds = noise(13, 1, 30, 1.3)
    colour = 1 + 0.22 * (clouds - 0.5) + 0.08 * (brush - 0.5) - 0.4 * seams - 0.1 * rivets
    return finish(np.clip(height, 0, 1), 3.0, 0.012, colour, np.clip(0.5 + 0.35 * (clouds - 0.5), 0, 1))


def boards(upright):
    """Painted weatherboards, 12 to a picture: lapped ones lying, or the broad and narrow ones of a Norwegian barn standing."""
    a, b = (U, V) if upright else (V, U)
    squeeze = (1.0, 12.0) if upright else (12.0, 1.0)
    grain = noise(21 + upright, 12, 400, 0.6, squeeze)
    rows = 12
    k = (a * rows).astype(int) % rows
    across = (a * rows) % 1.0
    tone = np.random.default_rng(23).uniform(-1, 1, rows)[k]
    if upright: # every other board lies on top of its neighbours
        wide = 0.5 + 0.5 * np.cos(a * np.pi * 2 * rows / 2)
        shape = 0.25 + 0.55 * step(0.60, 0.66, wide)
        gap = 1 - step(0.0, 0.05, np.abs(wide - 0.63))
    else: # thickest at its foot, and v runs down the wall
        shape = 0.25 + 0.6 * across
        gap = 1 - step(0.0, 0.05, across)
    shift = np.random.default_rng(25).uniform(0, 1, rows)[k]
    butt = 1 - step(0.0012, 0.0026, np.abs((b + shift + 0.5) % 1 - 0.5))
    height = shape + 0.10 * (grain - 0.5) - 0.2 * gap - 0.3 * butt
    clouds = noise(26, 2, 40, 1.2)
    colour = 1 + 0.06 * tone + 0.20 * (grain - 0.5) + 0.2 * (clouds - 0.5) - 0.45 * gap - 0.35 * butt
    return finish(np.clip(height, 0, 1), 2.0, 0.022, colour, np.clip(0.7 + 0.25 * (grain - 0.5), 0, 1))


def plaster():
    """Rendered walls with hairline cracks."""
    grain = noise(31, 60, 500, 0.3)
    clouds = noise(32, 1, 30, 1.3)
    cracks = (1 - step(0.0, 0.006, np.abs(noise(33, 2, 30, 1.2) - 0.5))) * step(0.5, 0.62, noise(34, 1, 5))
    height = 0.7 + 0.25 * (grain - 0.5) + 0.2 * (clouds - 0.5) - 0.5 * cracks
    return finish(np.clip(height, 0, 1), 4.0, 0.008, 1 + 0.3 * (clouds - 0.5) + 0.1 * (grain - 0.5) - 0.3 * cracks,
                  np.clip(0.88 + 0.12 * (clouds - 0.5), 0, 1))


def tiles():
    """Curved roof tiles, 10 across and 8 down, each row over the one below. v runs down the roof."""
    row = (V * 8).astype(int) % 8
    column = (U * 10).astype(int) % 10
    down = (V * 8) % 1.0
    wave = 0.5 + 0.5 * np.cos(((U * 10) % 1.0) * 2 * np.pi)
    tone = np.random.default_rng(41).uniform(-1, 1, (8, 10))[row, column]
    grain = noise(42, 50, 500, 0.4)
    lip = 1 - step(0.0, 0.06, down)
    height = 0.12 + 0.5 * wave + 0.3 * down + 0.05 * (grain - 0.5) + 0.03 * tone - 0.12 * lip
    moss = step(0.55, 0.75, noise(43, 2, 60, 1.0)) * (1 - wave * 0.6)
    grey = 1 + 0.13 * tone + 0.14 * (grain - 0.5) - 0.5 * lip - 0.18 * (1 - wave)
    colour = np.dstack([grey * (1 - 0.35 * moss), grey * (1 - 0.15 * moss), grey * (1 - 0.5 * moss)])
    return finish(np.clip(height, 0, 1), 2.4, 0.07, colour, np.clip(0.66 + 0.25 * moss + 0.1 * (grain - 0.5), 0, 1))


def felt():
    """Roofing felt in metre-wide strips, with grit."""
    seam = line(U, 4, 0.006)
    grit = noise(51, 150, 512, 0.0)
    clouds = noise(52, 1, 20, 1.3)
    height = 0.5 + 0.25 * (grit - 0.5) + 0.3 * seam + 0.25 * (clouds - 0.5)
    return finish(np.clip(height, 0, 1), 4.0, 0.010, 1 + 0.4 * (clouds - 0.5) + 0.25 * (grit - 0.5) - 0.3 * seam,
                  np.clip(0.9 - 0.3 * step(0.6, 0.8, clouds), 0, 1))


def sheet(pictures):
    rows = (len(pictures) + COLUMNS - 1) // COLUMNS
    whole = np.zeros((rows * N, COLUMNS * N, 4))
    for i, picture in enumerate(pictures):
        y, x = i // COLUMNS * N, i % COLUMNS * N
        whole[y:y + N, x:x + N] = picture
    return Image.fromarray((np.clip(whole, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def wear():
    clouds = noise(61, 1, 120, 1.25)
    chips = noise(62, 8, 300, 0.75)
    streaks = noise(63, 3, 300, 0.8, (1.0, 22.0))
    spots = step(0.72, 0.84, noise(64, 20, 90, 0.5))
    even = lambda f: np.argsort(np.argsort(f.ravel())).reshape(N, N) / (N * N - 1.0)  # so that a limit of 0.9 is a tenth of the picture
    return Image.fromarray((np.dstack([even(clouds), even(chips), even(streaks), spots]) * 255).astype(np.uint8), "RGBA")


def height_of(scan):
    """The height whose slopes are those of a normal map, 0 to 1."""
    picture = np.asarray(Image.open(ASSETS / f"textures/airbase/{scan}_normal.jpg").convert("RGB").resize((N, N), Image.LANCZOS), float) / 127.5 - 1
    gx, gy = -picture[..., 0] / np.maximum(picture[..., 2], 0.2), picture[..., 1] / np.maximum(picture[..., 2], 0.2)
    fy, fx = np.meshgrid(np.fft.fftfreq(N), np.fft.fftfreq(N), indexing="ij")
    bottom = np.maximum(fx ** 2 + fy ** 2, (3 / N) ** 2)  # without slow waves, which a scan's normals make up
    height = np.fft.ifft2((-1j * fx * np.fft.fft2(gx) - 1j * fy * np.fft.fft2(gy)) / bottom).real
    low, high = np.percentile(height, [1, 99])
    return Image.fromarray((np.clip((height - low) / (high - low), 0, 1) * 255).astype(np.uint8), "L")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    made = [concrete(), cladding(), steel(), boards(False), plaster(), tiles(), felt(), boards(True)]
    assert len(made) == len(LAYERS)
    sheet([m[0] for m in made]).save(OUT / "surfaces_color.png")
    sheet([m[1] for m in made]).save(OUT / "surfaces_relief.png")
    wear().save(OUT / "wear.png")
    for scan in ("asphalt", "concrete"):
        height_of(scan).save(OUT / f"{scan}_height.png")
