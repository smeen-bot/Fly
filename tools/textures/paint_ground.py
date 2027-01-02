"""Paints the repeating materials of the land, and the tufts that stand on it: assets/textures/ground. All drawn from nothing but noise.

Run: uv run --with numpy --with pillow python tools/textures/paint_ground.py   then import the project.
colours.png holds the LAYERS below each other: RGB is the colour around a mean of half (linear), so that ground.gdshader can
multiply the map's colour with it, and A is the height. reliefs.png: RG is the normal (y up), B the roughness and A how much sky it
sees. wear.png: R clouds, G streaks that run down, B blotches of lichen. tufts.png: grass and heather side by side.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

N = 1024
OUT = Path(__file__).resolve().parents[2] / "assets/textures/ground"
# Metres that one layer is wide. SIZES in src/world/ground.gdshader has the same.
LAYERS = {"rock": 32.0, "turf": 8.0, "heath": 16.0, "stones": 8.0}
V, U = np.mgrid[0:N, 0:N] / N


def noise(seed, low, high, slope=1.0, stretch=(1.0, 1.0)):
    """Seamless noise from 0 to 1 whose waves go low to high times into the picture; stretch squeezes them along x and y."""
    spectrum = np.fft.fft2(np.random.default_rng(seed).standard_normal((N, N)))
    fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")
    f = np.hypot(fx * stretch[0], fy * stretch[1])
    field = np.fft.ifft2(spectrum * np.where((f >= low) & (f <= high), np.maximum(f, 1e-6) ** -slope, 0.0)).real
    return np.clip(field / field.std() / 5.0 + 0.5, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(field, pixels):
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(N), np.fft.fftfreq(N), indexing="ij"))
    return np.fft.ifft2(np.fft.fft2(field) * np.exp(-2 * (np.pi * f * pixels) ** 2)).real


def cells(seed, across, down, warp=0.0):
    """Seamless cells around scattered points: how far each pixel is from its border (in cells), from its point (x, y),
    and three chances of its own. warp bends the borders by about as many cells."""
    rng = np.random.default_rng(seed)
    points = rng.uniform(0.08, 0.92, (down, across, 2))
    luck = rng.uniform(0, 1, (down, across, 3))
    x = U * across + warp * (noise(seed + 50, across / 3, across * 3, 1.5) - 0.5)
    y = V * down + warp * (noise(seed + 51, across / 3, across * 3, 1.5) - 0.5)
    column, row = np.floor(x).astype(int), np.floor(y).astype(int)
    first, second = np.full((N, N), 9.0), np.full((N, N), 9.0)
    away, chance = np.zeros((N, N, 2)), np.zeros((N, N, 3))
    for i in range(-1, 2):
        for j in range(-1, 2):
            at = (row + j) % down, (column + i) % across
            d = np.dstack([x - column - i - points[at][..., 0], y - row - j - points[at][..., 1]])
            far = np.hypot(d[..., 0], d[..., 1])
            nearest = far < first
            second = np.where(nearest, first, np.minimum(second, far))
            first = np.where(nearest, far, first)
            away[nearest], chance[nearest] = d[nearest], luck[at][nearest]
    return second - first, away, chance


def finish(height, metres, depth, colour, rough):
    """height 0 to 1, depth metres from lowest to highest."""
    scale = depth / (metres / N)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * scale
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * scale
    length = np.sqrt(dx * dx + dy * dy + 1)
    hollow = np.clip((blur(height, 12) - height) * 2.2, 0, 0.8)
    colour = np.clip(colour, 0.02, None)
    colour = colour / colour.mean((0, 1)) * 0.5
    srgb = np.where(colour <= 0.0031308, colour * 12.92, 1.055 * np.clip(colour, 1e-6, 1) ** (1 / 2.4) - 0.055)
    relief = np.dstack([-dx / length * 0.5 + 0.5, dy / length * 0.5 + 0.5, np.clip(rough, 0, 1), 1 - hollow])
    return np.dstack([srgb, height]), relief


def tint(amount, colour):
    return amount[..., None] * np.array(colour)


def normed(field):
    low, high = np.percentile(field, (0.3, 99.7))
    return np.clip((field - low) / (high - low), 0, 1)


def rock():
    """Gneiss: slabs broken along its layers, each tilted its own way, with worn edges, cracks and lichen."""
    slabs = np.zeros((N, N))
    cracks = np.zeros((N, N))
    for seed, across, down, much in ((10, 4, 6, 1.0), (20, 9, 15, 0.5), (30, 22, 40, 0.2)):
        border, away, chance = cells(seed, across, down, 0.5)
        slabs += much * (0.6 * chance[..., 0] + 0.7 * (away[..., 0] * (chance[..., 1] - 0.5) + away[..., 1] * (chance[..., 2] - 0.5)))
        cracks = np.maximum(cracks, (1 - step(0.0, 0.05 + 0.03 / much, border)) * (0.35 + 0.4 * much) * step(0.35, 0.6, noise(seed + 5, 2, 12)))
    swirl = noise(1, 1, 14, 1.5)
    bands = np.sin((V * 26 + swirl * 9) * 2 * np.pi) * 0.5 + 0.5  # the layers of the gneiss
    grain = noise(2, 60, 512, 0.5)
    lumps = noise(3, 5, 120, 1.2)
    height = normed(slabs + 0.35 * lumps + 0.06 * bands + 0.07 * grain - 0.5 * cracks)
    worn = step(0.02, 0.14, height - blur(height, 9))  # edges that stand out are scoured pale
    lichen = step(0.62, 0.7, noise(4, 8, 200, 0.9)) * step(0.45, 0.65, noise(5, 2, 9))
    black = step(0.66, 0.74, noise(6, 10, 260, 0.8))
    shade = 1 + 0.28 * (bands - 0.5) * step(0.4, 0.7, noise(7, 1, 8)) + 0.5 * (lumps - 0.5) + 0.3 * (grain - 0.5) + 0.4 * worn - 0.75 * cracks - 0.3 * black
    colour = shade[..., None] * np.array((1.0, 0.99, 0.97)) + tint(lichen, (0.16, 0.19, 0.06)) + tint(noise(8, 1, 10) - 0.5, (0.12, 0.0, -0.10))
    return finish(height, LAYERS["rock"], 1.6, colour, 0.74 + 0.2 * (grain - 0.5) + 0.12 * lichen - 0.08 * worn + 0.1 * cracks)


def turf():
    """Winter grass in tufts, greener between the straw."""
    _, away, chance = cells(40, 56, 56, 0.8)
    dome = 1 - step(0.0, 0.85, np.hypot(away[..., 0], away[..., 1]))
    blades = np.maximum(noise(41, 60, 512, 0.35, (1.0, 0.22)), noise(42, 60, 512, 0.35, (0.25, 1.0)))
    swell = noise(43, 2, 20, 1.3)
    height = normed(0.55 * dome * (0.5 + chance[..., 0]) + 0.55 * blades + 0.5 * swell)
    straw = step(0.45, 0.75, noise(44, 3, 60, 0.9)) * 0.6 + 0.35 * chance[..., 1]
    shade = 0.55 + 0.75 * height + 0.4 * (blades - 0.5)
    colour = shade[..., None] * (1 + tint(straw - 0.4, (0.22, 0.14, 0.02)))
    return finish(height, LAYERS["turf"], 0.14, colour, 0.86 - 0.1 * height)


def heath():
    """Cushions of heather and crowberry with moss between them, and needles and twigs on the floor of the woods."""
    border, away, chance = cells(60, 26, 26, 0.9)
    bush = step(0.0, 0.45, border) * (0.5 + 0.5 * chance[..., 0]) * step(0.25, 0.5, chance[..., 1] + 0.3 * noise(61, 2, 20))
    sprigs = noise(62, 90, 512, 0.25)
    twigs = np.maximum(noise(63, 30, 400, 0.5, (1.0, 0.12)), noise(64, 30, 400, 0.5, (0.12, 1.0)))
    height = normed(0.8 * bush + 0.35 * sprigs * (0.4 + bush) + 0.3 * noise(65, 3, 30, 1.2) + 0.15 * twigs)
    moss = (1 - bush) * step(0.5, 0.7, noise(66, 3, 40, 1.0))
    shade = 0.5 + 0.7 * height + 0.7 * (sprigs - 0.5) + 0.25 * step(0.72, 0.8, twigs) * (1 - bush)
    colour = shade[..., None] * (1 + tint(moss, (-0.08, 0.14, -0.1)) + tint(bush * (chance[..., 2] - 0.4), (0.14, 0.02, 0.05)))
    return finish(height, LAYERS["heath"], 0.45, colour, 0.9 - 0.12 * moss)


def stones():
    """Cobbles of several sizes in gravel, as on a shore, a river bank or below a cliff."""
    height = 0.16 * noise(80, 60, 400, 0.4)
    shade = 0.75 + 0.5 * (noise(81, 60, 512, 0.3) - 0.5)
    hue = np.zeros((N, N))
    for seed, count, tall, kept in ((90, 44, 0.3, 0.9), (91, 20, 0.55, 0.6), (92, 9, 1.0, 0.42)):
        border, away, chance = cells(seed, count, count, 0.35)
        flat = np.clip(border / 0.42, 0, 1)
        lump = np.sqrt(1 - (1 - flat) ** 2) * tall * (0.55 + 0.45 * chance[..., 0]) + 0.25 * tall * (away[..., 0] * (chance[..., 1] - 0.5)) * flat
        here = (chance[..., 2] < kept) & (border > 0.04) & (lump > height)
        height = np.where(here, lump, height)
        shade = np.where(here, 0.75 + 0.6 * chance[..., 1], shade * (0.72 + 0.28 * step(0.0, 0.25, border)))
        hue = np.where(here, chance[..., 0] - 0.5, hue)
    height = normed(height + 0.05 * noise(82, 40, 512, 0.6))
    shade = shade * (0.8 + 0.4 * noise(83, 20, 512, 0.5))
    colour = shade[..., None] * (1 + tint(hue, (0.16, 0.0, -0.14)))
    return finish(height, LAYERS["stones"], 0.35, colour, 0.68 + 0.25 * (noise(84, 10, 200) - 0.5))


def tufts():
    """Grass and heather as they stand, cut out: blades from the foot up, leaning outwards."""
    size = 512
    sheet = Image.new("RGBA", (size * 2, size))
    rng = np.random.default_rng(7)
    for kind in range(2):
        picture = Image.new("RGBA", (size * 2, size * 2), (128, 128, 128, 0) if kind else (150, 150, 110, 0))
        draw = ImageDraw.Draw(picture)
        for i in range(190 if kind == 0 else 130):
            x = size * (1 + rng.uniform(-0.62, 0.62))
            lean = (x / size - 1) * rng.uniform(0.3, 1.0) + rng.normal(0, 0.16)
            tall = size * (rng.uniform(0.8, 1.9) if kind == 0 else rng.uniform(0.7, 1.7)) * (1 - 0.35 * abs(x / size - 1))
            pale = rng.uniform(0.55, 1.15) * (0.7 + 0.3 * i / 190)
            path = [(x + lean * size * 0.55 * t ** 1.8, size * 2 - tall * t * (1 - 0.1 * t)) for t in np.linspace(0, 1, 14)]
            for k in range(13):
                t = k / 13
                light = pale * (0.45 + 0.65 * t)
                straw = np.array((205, 196, 128) if i % 3 else (150, 172, 92)) if kind == 0 else np.array((128, 104, 92))
                fill = tuple(int(c) for c in np.clip(straw * light, 0, 255)) + (255,)
                draw.line([path[k], path[k + 1]], fill=fill, width=max(2, int((11 if kind == 0 else 6) * (1 - t) ** 0.7) + 2))
                if kind and k > 3:  # the sprigs' scaly leaves and dry bells
                    for _ in range(5):
                        px, py = path[k][0] + rng.normal(0, 13), path[k][1] + rng.normal(0, 13)
                        leaf = np.array((96, 112, 70) if rng.random() < 0.65 else (150, 112, 118)) * light * rng.uniform(0.8, 1.3)
                        draw.ellipse([px - 7, py - 9, px + 7, py + 9], fill=tuple(int(c) for c in np.clip(leaf, 0, 255)) + (255,))
        sheet.paste(picture.resize((size, size), Image.LANCZOS), (kind * size, 0))
    return sheet


def save(name, picture):
    Image.fromarray((np.clip(picture, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT / name, optimize=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    painted = [globals()[layer]() for layer in LAYERS]
    save("colours.png", np.vstack([colour for colour, _ in painted]))
    save("reliefs.png", np.vstack([relief for _, relief in painted]))
    streaks = noise(100, 6, 220, 0.9, (1.0, 14.0)) * 0.7 + noise(101, 3, 60, 1.0, (1.0, 8.0)) * 0.3
    save("wear.png", np.dstack([normed(noise(102, 1, 200, 1.25)), normed(streaks), normed(noise(103, 6, 300, 0.9))])[::2, ::2])
    tufts().save(OUT / "tufts.png")
