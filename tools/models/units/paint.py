"""Paints one vehicle or aircraft from what build.py wrote about every texel: colour, relief, and sky seen, roughness and metal in one picture.
  uv run --with numpy --with pillow --with scipy python paint.py NAME
Everything is drawn here from scratch: wear on the edges, dirt in the corners, rain streaks, dust, mud, joints, bolts, patterns and markings."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "f16am_665")]
sys.dont_write_bytecode = True

from paint_marks import draw_mark

GAME = HERE.parents[2] / "assets/models/units"
DUST, MUD, PRIMER, STEEL = (np.array(c, np.float32) for c in ((.47, .42, .33), (.27, .225, .175), (.36, .25, .20), (.50, .49, .47)))
CAMO = {"plain": [], "norwegian": ["#2c312b", "#67705a"], "finnish": ["#23261f", "#6a6653"], "splinter": ["#2f3b2e", "#7d8562", "#1d211e"]}
name = sys.argv[1]
about = json.loads((HERE / f"out/{name}.json").read_text())
look, names = about["look"], list(about["kinds"])
aircraft = look.get("aircraft", False)
rng = np.random.default_rng(sum(map(ord, name)))
GRID = rng.random((64, 64, 64), np.float32)


def noise(p, scale):
    """Smooth, 0 to 1, about one bump every scale metres, which may differ by axis."""
    q = p / np.array(scale, np.float32) + 1000.37
    i = np.floor(q).astype(np.int32)
    f = q - i
    f = f * f * (3 - 2 * f)
    i, j = i & 63, (i + 1) & 63
    total = 0
    for cx, wx in ((i[:, 0], 1 - f[:, 0]), (j[:, 0], f[:, 0])):
        for cy, wy in ((i[:, 1], 1 - f[:, 1]), (j[:, 1], f[:, 1])):
            total = total + wx * wy * (GRID[cx, cy, i[:, 2]] * (1 - f[:, 2]) + GRID[cx, cy, j[:, 2]] * f[:, 2])
    return total


def cloudy(p, scale, octaves=3):
    total, weight = 0, 0
    for i in range(octaves):
        total, weight = total + noise(p + i * 7.3, np.array(scale) / 2.1 ** i) * .55 ** i, weight + .55 ** i
    return total / weight


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(text):
    return np.array([int(text[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)


def over(below, above, cover):
    return below + (above - below) * cover[:, None]


with np.load(HERE / f"out/{name}.npz") as got:
    kind_map, place, normal, mask = got["kind"], got["place"], got["normal"], got["mask"]
size = kind_map.shape[0]
inside = kind_map[..., 2] > .5
kind = np.round(kind_map[..., 0][inside]).astype(np.int8)
owner = np.round(kind_map[..., 1][inside]).astype(np.int32)
p, n = place[inside], normal[inside].astype(np.float32)
# The bake leaves grain in the masks, so they are smoothed a little within their own piece.
weight = ndimage.gaussian_filter(inside.astype(np.float32), 1.0)
sky, bend, near = (np.where(inside, ndimage.gaussian_filter(np.where(inside, mask[..., i].astype(np.float32), 0), 1.0) / np.maximum(weight, 1e-3), 0)[inside] for i in range(3))
across = np.linalg.norm(np.diff(place, axis=1), axis=2)[inside[:, 1:] & inside[:, :-1]]
metre = 1 / max(float(np.median(across)), 1e-6)  # texels to a metre
texel = 1 / metre
is_ = {k: kind == i for i, k in enumerate(names)}
far = is_["belt"]
sky[far], near[far], bend[far] = .55, .8, 1
count = len(p)

# --- Base colours ---
table = np.array([about["kinds"][k][0] for k in names], np.float32)
metal = np.array([about["kinds"][k][1] for k in names], np.float32)[kind]
rough = np.array([about["kinds"][k][2] for k in names], np.float32)[kind]
base = rgb(look["paint"]) * (.80 if not aircraft else 1)  # paint this pale would look bleached in the sun
table[names.index("paint")], table[names.index("paint2")] = base, base * .9
colour = table[kind]
painted = is_["paint"] | is_["paint2"]
skin = painted | is_["radome"]
metal[painted] = 0
camo = look.get("camo", "plain")
if "picture" in look:  # the aircraft's drawn paint, seen from above, below and the side
    import paint_air
    drawn = paint_air.spots(look["picture"], p[painted], n[painted], np.array(about["tags"])[owner[painted]])
    colour[painted] = paint_air.colours(look["picture"], *drawn)
elif camo == "splinter":
    low, high = np.array(about["low"]), np.array(about["high"])
    seeds = (low + rng.random((70, 3)) * (high - low)).astype(np.float32)
    shade = np.concatenate([[base], [rgb(c) * .85 for c in CAMO[camo]]])[rng.choice(4, 70, p=[.34, .28, .22, .16])]
    from scipy.spatial import cKDTree
    stretch = np.array([1, 1.7, .8], np.float32)
    where = cKDTree(seeds * stretch).query(p[painted] * stretch)[1]
    colour[painted] = shade[where]
elif CAMO[camo]:
    q = p[painted]
    soft = .012
    for i, c in enumerate(CAMO[camo]):
        blot = cloudy(q + 31.7 * (i + 1), (1.5, 1.1, 1.3), 2) + (noise(q, .22) - .5) * .05
        colour[painted] = over(colour[painted], rgb(c) * .85, step(.56 - soft, .56 + soft, blot))

# --- Markings, under the dirt ---
relief = np.zeros(count, np.float32)  # metres
groove, seam_dirt, seam_wear = (np.zeros(count, np.float32) for _ in range(3))
for d in about["decals"]:
    f = np.array(d["facing"], np.float32)
    f /= np.linalg.norm(f)
    up = np.array(d.get("up") or ((0, 0, -1) if abs(f[1]) > .9 else (0, 1, 0)), np.float32)
    right = np.cross(up, f)
    right /= np.linalg.norm(right)
    up = np.cross(f, right)
    picture = draw_mark(d["what"], d.get("colour"))  # RGBA, 0 to 1, top row first
    high = d["size"]
    wide = high * picture.shape[1] / picture.shape[0]
    from_it = p - np.array(d["at"], np.float32)
    s, t, deep = from_it @ right, from_it @ up, from_it @ f
    at = np.nonzero((np.abs(s) < wide / 2) & (np.abs(t) < high / 2) & (np.abs(deep) < d.get("depth", .3)) & (n @ f > .35) & skin)[0]
    if not len(at):
        print("PAINTED nothing of decal", d["what"], "on", name)
        continue
    if np.array(about["mirrored"])[owner[at]].mean() > .02:
        sys.exit(f"{name}: {d['what']} would be back to front on the other side, on a part with a mirrored twin")
    at = at[~np.array(about["mirrored"])[owner[at]]]
    shrink = max(1, int(picture.shape[0] / (high * metre)))
    if shrink > 1:
        picture = ndimage.uniform_filter(picture, (shrink, shrink, 0))
    s, t = s[at], t[at]
    v = (.5 - t / high) * picture.shape[0] - .5
    u = (.5 + s / wide) * picture.shape[1] - .5
    ink = np.stack([ndimage.map_coordinates(picture[..., i], (v, u), order=1, mode="constant") for i in range(4)], 1)
    worn = ink[:, 3] * d.get("strength", .93) * (1 - .55 * step(.60, .75, noise(p[at], .05)))
    colour[at] = over(colour[at], ink[:, :3] / np.maximum(ink[:, 3:], 1e-3), worn)

# --- Joints, welds and bolts ---
axis = {"x": 0, "y": 1, "z": 2}
for m in about["marks"]:
    points = np.array(m["points"], np.float32)
    flat = [i for i in range(3) if m["drop"] is None or i != axis[m["drop"]]]
    reach = max(m["width"] * 3, .05)
    low, high = points.min(0) - reach, points.max(0) + reach
    chosen = skin.copy()
    for i in flat:
        chosen &= (p[:, i] > low[i]) & (p[:, i] < high[i])
    if m["box"]:
        for i in range(3):
            chosen &= (p[:, i] > m["box"][0][i]) & (p[:, i] < m["box"][1][i])
    if m["facing"]:
        chosen &= n @ np.array(m["facing"], np.float32) > .4
    at = np.nonzero(chosen)[0]
    if not len(at):
        continue
    q = p[at][:, flat]
    best, far_along, run = np.full(len(at), 9., np.float32), np.zeros(len(at), np.float32), 0.
    for a, b in zip(points[:-1, flat], points[1:, flat]):
        long = float(np.linalg.norm(b - a)) or 1e-6
        t = np.clip((q - a) @ (b - a) / long ** 2, 0, 1)
        away = np.linalg.norm(q - a - t[:, None] * (b - a), axis=1)
        closer = away < best
        best[closer], far_along[closer] = away[closer], run + t[closer] * long
        run += long
    if m["weld"]:
        bead = np.clip(1 - (best / m["width"]) ** 2, 0, 1)
        relief[at] += bead * .006 * (.75 + .25 * np.sin(far_along * 420))
        seam_dirt[at] = np.maximum(seam_dirt[at], np.exp(-(best / .03) ** 2) * .35)
        continue
    cut = np.clip((m["width"] / 2 + texel * .5 - best) / texel, 0, 1) * m["deep"] * min(1, m["width"] * metre * .8 + .25)
    groove[at] = np.maximum(groove[at], cut)
    seam_dirt[at] = np.maximum(seam_dirt[at], (np.exp(-(best / .016) ** 2) * .5 + np.exp(-best / .05) * .18) * m["deep"])
    if m["rivets"]:
        gap = m["rivets"]
        d = np.hypot(best - .022, (far_along / gap - np.round(far_along / gap)) * gap)
        head = np.clip((m["r"] + texel * .5 - d) / texel, 0, 1)
        groove[at] = np.maximum(groove[at], head * .45)
        seam_wear[at] = np.maximum(seam_wear[at], np.exp(-((best - .022) / .014) ** 2) * .4)

if "picture" in look:
    cut, rivet, away = paint_air.joints(look["picture"], *drawn, texel)
    groove[painted] = np.maximum(groove[painted], np.maximum(cut, rivet * .5))
    seam_dirt[painted] = np.maximum(seam_dirt[painted], np.exp(-(away / .012) ** 2) * .2 + np.exp(-away / .09) * .12)
    seam_wear[painted] = np.exp(-((away - .025) / .02) ** 2) * .35
for low, high in look.get("black", []):
    colour[np.all((p > np.array(low)) & (p < np.array(high)), axis=1) & painted] = .03

# --- Weather ---
fine, mid, big = noise(p, .012), cloudy(p, .09), cloudy(p, 1.1)
rain = noise(p, (.05, 1.3, .05) if not aircraft else (.05, .05, 1.6))
up = np.clip(n[:, 1], 0, 1)
side = 1 - np.abs(n[:, 1])
tone = 1 + (big - .5) * .22 + (mid - .5) * .10 + (fine - .5) * .05
tone += (rain - .5) * .16 * (side if not aircraft else 1)
# Parts that were painted at another time, each with a shade of its own.
parts = (1 + (rng.random(owner.max() + 1) - .5) * (.08 if not aircraft else .03)).astype(np.float32)
colour *= (tone * np.where(skin, parts[owner], 1))[:, None]
pale = skin * up * step(.35, .75, big) * look.get("faded", .22)
colour = over(colour, colour.mean(1, keepdims=True) * .55 + np.array([.20, .20, .155], np.float32), pale)
relief += (noise(p, .03) - .5) * .0006 + (fine - .5) * .00035
relief -= groove * .0035

corner = np.clip((1 - near) * 1.5, 0, 1)
convex = step(.008, .07, 1 - bend) * step(.55, .85, near)
wear = look.get("wear", 1.0)
colour = over(colour, colour * 1.25 + .035, convex * skin * .55 * wear)  # edges rubbed pale before they are rubbed bare
scuffed = convex * .80 + (mid - .5) * 1.5 + (fine - .5) * .55
chips = step(.70, .80, scuffed + seam_wear * .25 - (1 - wear) * .3) * (convex + seam_wear > .12)
spots = step(.80, .84, noise(p + 5, .035) * .65 + big * .27 + mid * .16) * wear * .8  # stone chips out on the plates
bare = np.clip(chips + spots * .6, 0, 1) * skin
ring_ = np.clip(step(.52, .68, scuffed) * (convex > .12) * skin - bare, 0, 1)
colour = over(colour, colour * .6 + PRIMER * .4 if not aircraft else colour * .8 + .2 * np.array([.55, .56, .45], np.float32), ring_ * .55 * wear)
steel = STEEL * (1 if not aircraft else 1.25) * (.55 + .6 * fine[:, None])
colour = over(colour, steel, bare * .85)
metal, rough = metal + (np.float32(.8) - metal) * bare, rough + (np.float32(.45) - rough) * bare
relief -= bare * .0004
# Corners of bare metal and rubber shine or pale with handling.
rubbed = convex * (is_["steel"] | is_["track"] | is_["dark"] | is_["blade"] | is_["burnt"])
colour = over(colour, colour * 1.0 + .22, rubbed * (.35 + .5 * mid))
rough -= rubbed * .15
rust = (is_["track"] | is_["steel"] | is_["burnt"] | far) * step(.5, .72, mid * .6 + big * .4)
colour = over(colour, np.array([.25, .15, .09], np.float32), rust * .55)
metal *= 1 - rust * .6
rough = rough + (.85 - rough) * rust * .7

grime = np.clip(corner * .75 + (1 - sky) * .55 * (.5 + big) + seam_dirt + groove * .7, 0, 1) * look.get("grime", .8)
streak = step(.56, .8, rain) * side * (.35 + .65 * step(.45, .8, mid)) * (.42 if not aircraft else .14)
dirt = np.array([.115, .10, .08], np.float32) if not aircraft else np.array([.16, .155, .145], np.float32)
loose = ~(is_["optic"] | is_["lamp"] | is_["glass"])
colour = over(colour, dirt, np.clip(grime * .8 + streak, 0, .92) * loose)
rough = rough + (.88 - rough) * np.clip(grime * .6 + streak * .7, 0, 1) * loose
metal *= 1 - np.clip(grime, 0, 1) * .6 * loose
if not aircraft:
    dust = look.get("dust", .5)
    lying = dust * np.clip(up * (.25 + .75 * step(.35, .7, big)) * (1.1 - convex) + corner * .35 * up, 0, 1)
    height = p[:, 1] - about["low"][1]
    splash = step(1.25, .25, height + (cloudy(p, (.35, .2, .35)) - .5) * 1.5) * (.45 + .55 * step(.35, .6, mid))
    clean = is_["optic"] | is_["lamp"]
    film = np.clip(dust * step(1.9, .2, height) * .5 + lying * .62, 0, .8) * np.where(clean, .3, 1)
    colour = over(colour, DUST, film * (1 - bare * .7))
    thick = np.clip(splash * dust * 1.5, 0, .8) * np.where(clean, 0, np.where(is_["rubber"], .6, 1)) * (1 - rubbed * .5)
    colour = over(colour, MUD * (.75 + .5 * mid[:, None]), thick)
    relief += step(.3, .9, thick) * (mid * .006 + fine * .002)
    dull = np.clip(film + thick, 0, 1)
    rough, metal = rough + (.95 - rough) * dull, metal * (1 - dull)
    stripes = .5 + .5 * np.sin((p[:, 2] * np.abs(n[:, 1]) + p[:, 1] * (1 - np.abs(n[:, 1]))) * 2 * np.pi / .15)
    colour[far] *= (.55 + .6 * stripes[far])[:, None]
    relief[far] += stripes[far] * .008
for spot, radius in look.get("soot", []):
    away = np.linalg.norm((p - np.array(spot, np.float32)) / np.array(radius if isinstance(radius, list) else [radius] * 3, np.float32), axis=1)
    cover = np.clip(1.15 - away, 0, 1) ** 1.5 * (.6 + .6 * mid)
    colour = over(colour, np.array([.045, .042, .04], np.float32), np.clip(cover, 0, .9))
    rough = rough + (.92 - rough) * np.clip(cover, 0, 1)
    metal *= 1 - np.clip(cover, 0, 1) * .8
if not aircraft:
    rough += painted * (fine - .5) * .12
else:
    rough += skin * ((mid - .5) * .16 + (rain - .5) * .14)
occlusion = np.clip(.25 + .75 * sky, 0, 1) * (1 - groove * .35)

# --- To pictures ---
outside, nearest = ndimage.distance_transform_edt(~inside, return_distances=True, return_indices=True)


def whole(values, blank=0):
    got = np.full((size, size) + values.shape[1:], blank, np.float32)
    got[inside] = values
    return got[nearest[0], nearest[1]]


height = whole(relief)
# A slope may not reach over the gap between two pieces of skin, where the nearest texel is used instead.
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * metre / 2
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * metre / 2
strong = look.get("relief", 1.0)
bump = np.stack([-dx * strong, dy * strong, np.ones_like(dx)], 2)
bump /= np.linalg.norm(bump, axis=2)[..., None]
GAME.mkdir(parents=True, exist_ok=True)


def save(picture, what, quality, half=False):
    image = Image.fromarray((np.clip(picture, 0, 1) * 255 + .5).astype(np.uint8))
    if half:
        image = image.resize((size // 2, size // 2), Image.BOX)
    image.save(GAME / f"{name}_{what}.webp", quality=quality, method=4)
    how = GAME / f"{name}_{what}.webp.import"
    if not how.exists():  # Godot fills in the rest
        how.write_text(f'[remap]\n\nimporter="texture"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map={int(what == "normal")}\nmipmaps/generate=true\ndetect_3d/compress_to=0\n')


save(whole(np.clip(colour, 0, 1)), "color", 93)
save(whole(np.stack([occlusion, np.clip(rough, .05, 1), np.clip(metal, 0, 1)], 1).astype(np.float32)), "orm", 90, True)
save(bump * .5 + .5, "normal", 94)
if "--masks" in sys.argv:
    print({k: np.round(np.percentile(v[skin], (50, 90, 97, 99.5)), 3).tolist() for k, v in dict(convex=convex, near=near, bend=1 - bend, sky=sky, mid=mid, fine=fine).items()})
print(f"PAINTED {name}: {metre:.0f} texels a metre, {inside.mean():.0%} of the sheet used, bare {bare[skin].mean():.1%}, mean colour {np.round(colour[skin].mean(0), 3)}")
