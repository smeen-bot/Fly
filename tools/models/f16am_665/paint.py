"""Paints the F-16AM #665: colour, roughness and metal, and relief, for both sheets that layout.py lays out.

Run by build.py's instructions: uv run --with numpy --with pillow python paint.py SKIN.npz OUT_FOLDER
Everything here is drawn from scratch. Markings were placed by measuring photos of the real jet; the lettering is our own.
Panel lines, rivets and wear are our own invention in the style of the type, not a copy of a drawing.
"""
import math
import sys

import numpy as np
from PIL import Image, ImageDraw

from layout import METAL_AT, PLAIN, REGIONS, SHEETS

GREY = np.array([143, 147, 150], np.float32)
RADOME = np.array([124, 127, 128], np.float32)
RED, WHITE, BLACK, ORANGE = (196, 38, 34), (226, 228, 226), (44, 48, 52), (214, 116, 78)
RING, FLAG_BLUE = (62, 82, 112), (44, 56, 92)
rng = np.random.default_rng(665)

# --- Lettering: every glyph as strokes on a grid 4 wide and 6 high, corners cut like a stencil machine's ---
C = .62
O = [(C, 0), (4 - C, 0), (4, C), (4, 6 - C), (4 - C, 6), (C, 6), (0, 6 - C), (0, C), (C, 0), (4 - C, 0)]
GLYPHS = {
    "0": [O], "O": [O], "Ø": [O, [(-.4, -.6), (4.4, 6.6)]],
    "1": [[(1, 4.7), (2.3, 6), (2.3, 0)]],
    "2": [[(0, 5), (C, 6), (3, 6), (4, 5), (4, 4), (0, 1.2), (0, 0), (4, 0)]],
    "4": [[(3, 0), (3, 6), (0, 2), (0, 1.6), (4, 1.6)]],
    "5": [[(4, 6), (0, 6), (0, 3.6), (4 - C, 3.6), (4, 3.6 - C), (4, C), (4 - C, 0), (C, 0), (0, C), (0, C + .3)]],
    "6": [[(4, 5), (4, 6 - C), (4 - C, 6), (C, 6), (0, 6 - C), (0, C), (C, 0), (4 - C, 0), (4, C), (4, 3.4 - C), (4 - C, 3.4), (0, 3.4)]],
    "A": [[(0, 0), (0, 4.5), (1.5, 6), (2.5, 6), (4, 4.5), (4, 0)], [(0, 2.4), (4, 2.4)]],
    "B": [[(0, 0), (0, 6), (3, 6), (4, 5.2), (4, 3.9), (3.2, 3.2), (0, 3.2)], [(3.2, 3.2), (4, 2.4), (4, .9), (3, 0), (0, 0)]],
    "C": [[(4, 5), (3, 6), (C, 6), (0, 5), (0, C), (C, 0), (3, 0), (4, C)]],
    "D": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, C), (3, 0), (0, 0), (0, 1)]],
    "E": [[(4, 6), (0, 6), (0, 0), (4, 0)], [(0, 3.1), (3.2, 3.1)]], "F": [[(4, 6), (0, 6), (0, 0)], [(0, 3.1), (3.2, 3.1)]],
    "G": [[(4, 5), (3, 6), (C, 6), (0, 5), (0, C), (C, 0), (3, 0), (4, C), (4, 2.8), (2.2, 2.8)]],
    "H": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 3.1), (4, 3.1)]], "I": [[(2, 0), (2, 6)]],
    "J": [[(4, 6), (4, C), (3, 0), (C, 0), (0, C)]], "L": [[(0, 6), (0, 0), (4, 0)]],
    "M": [[(0, 0), (0, 6), (2, 3), (4, 6), (4, 0)]], "N": [[(0, 0), (0, 6), (4, 0), (4, 6)]],
    "P": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 3.8), (3, 2.8), (0, 2.8)]],
    "R": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 3.8), (3, 2.8), (0, 2.8)], [(2, 2.8), (4, 0)]],
    "S": [[(4, 5), (3, 6), (C, 6), (0, 5), (0, 4.1), (C, 3.1), (3, 3.1), (4, 2.1), (4, C), (3, 0), (C, 0), (0, C)]],
    "T": [[(0, 6), (4, 6)], [(2, 6), (2, 0)]], "U": [[(0, 6), (0, C), (C, 0), (3, 0), (4, C), (4, 6)]],
    "Y": [[(0, 6), (2, 3.2), (4, 6)], [(2, 3.2), (2, 0)]], "o": [[(.6, 0), (3, 0), (3.4, .4), (3.4, 3), (3, 3.4), (.6, 3.4), (.2, 3), (.2, .4), (.6, 0), (3, 0)]],
    ".": [[(1.4, .1), (2.2, .1)]], " ": [],
    # For the cockpit only.
    "3": [[(0, 5), (C, 6), (3, 6), (4, 5), (4, 4), (3, 3.1), (1.5, 3.1)], [(3, 3.1), (4, 2.2), (4, C), (3, 0), (C, 0), (0, 1)]],
    "7": [[(0, 6), (4, 6), (1.4, 0)]],
    "8": [[(C, 3.2), (0, 3.9), (0, 5.3), (C, 6), (3.4, 6), (4, 5.3), (4, 3.9), (3.4, 3.2), (C, 3.2), (0, 2.5), (0, C), (C, 0), (3.4, 0), (4, C), (4, 2.5), (3.4, 3.2)]],
    "9": [[(0, 1), (0, C), (C, 0), (4 - C, 0), (4, C), (4, 6 - C), (4 - C, 6), (C, 6), (0, 6 - C), (0, 2.6 + C), (C, 2.6), (4, 2.6)]],
    "K": [[(0, 0), (0, 6)], [(4, 6), (0, 2.4)], [(1.4, 3.6), (4, 0)]], "Q": [O, [(2.4, 1.6), (4.2, -.4)]],
    "V": [[(0, 6), (2, 0), (4, 6)]], "W": [[(0, 6), (.8, 0), (2, 3.6), (3.2, 0), (4, 6)]], "X": [[(0, 0), (4, 6)], [(0, 6), (4, 0)]],
    "Z": [[(0, 6), (4, 6), (0, 0), (4, 0)]], "-": [[(.6, 3), (3.4, 3)]], "/": [[(.2, -.4), (3.8, 6.4)]], ":": [[(1.7, 1.4), (2.3, 1.4)], [(1.7, 4.2), (2.3, 4.2)]],
    "%": [[(.2, 0), (3.8, 6)], [(.3, 5.2), (1.2, 5.2)], [(2.8, .8), (3.7, .8)]]}


class Decal:
    """A marking drawn in metres: s to the right as the viewer sees it, y up."""
    FINE = 2400  # pixels per metre while drawing, brought down for soft edges

    def __init__(self, s0, s1, y0, y1):
        self.box = (s0, s1, y0, y1)
        size = (round((s1 - s0) * self.FINE), round((y1 - y0) * self.FINE))
        self.colour, self.cover = Image.new("RGB", size), Image.new("L", size)

    def _at(self, points):
        return [((s - self.box[0]) * self.FINE, (self.box[3] - y) * self.FINE) for s, y in points]

    def fill(self, points, colour):
        self._both(lambda draw, c: draw.polygon(self._at(points), fill=c), colour)
        return self

    def disc(self, s, y, r, colour):
        (a, b), (c, d) = self._at([(s - r, y + r), (s + r, y - r)])
        self._both(lambda draw, k: draw.ellipse((a, b, c, d), fill=k), colour)
        return self

    def stroke(self, points, width, colour):
        w = max(1, round(width * self.FINE))
        self._both(lambda draw, c: draw.line(self._at(points), fill=c, width=w, joint="curve"), colour)
        return self

    def _both(self, act, colour):
        draw = ImageDraw.Draw(self.colour)
        act(draw, colour)
        act(ImageDraw.Draw(self.cover), 255)

    def text(self, words, s, y, height, colour, wide=.62, stroke=.17, slant=0.0, gap=.30):
        """From its lower left corner. wide, stroke and gap are shares of the height; slant is how far the top leans right."""
        w = stroke * height
        inner_w, inner_h = wide * height - w, height - w
        for letter in words:
            thin = letter in "I. "
            for line in GLYPHS[letter]:
                points = []
                for gx, gy in line:
                    up = w / 2 + gy / 6 * inner_h
                    points.append((s + w / 2 + (gx - (.9 if thin else 0)) / 4 * inner_w + slant * up, y + up))
                self.stroke(points, w, colour)
            s += (wide + gap * .55) * height * (.55 if thin else 1)
        return self

    def sample(self, s, y, texel):
        """Colour and cover at points, softened to the sheet's own pixels."""
        if not hasattr(self, "_small"):
            step = max(1, int(self.FINE * texel * .8))
            size = (max(2, self.colour.width // step), max(2, self.colour.height // step))
            cover = np.asarray(self.cover, np.float32)[..., None] / 255
            solid = Image.fromarray((np.asarray(self.colour, np.float32) * cover).astype(np.uint8))
            c, a = solid.resize(size, Image.BOX), self.cover.resize(size, Image.BOX)
            self._small = np.concatenate([np.asarray(c, np.float32), np.asarray(a, np.float32)[..., None]], 2)
        im = self._small
        u = np.clip((s - self.box[0]) / (self.box[1] - self.box[0]) * im.shape[1] - .5, 0, im.shape[1] - 1.001)
        v = np.clip((self.box[3] - y) / (self.box[3] - self.box[2]) * im.shape[0] - .5, 0, im.shape[0] - 1.001)
        i, j = u.astype(int), v.astype(int)
        fu, fv = (u - i)[:, None], (v - j)[:, None]
        got = (im[j, i] * (1 - fu) + im[j, i + 1] * fu) * (1 - fv) + (im[j + 1, i] * (1 - fu) + im[j + 1, i + 1] * fu) * fv
        cover = got[:, 3:] / 255
        return got[:, :3] / np.maximum(cover, 1e-3), cover


# --- The markings. Each: sheet, which side it faces, the decal, and how to find s and y on the jet ---

def roundel(r=.2, aft=1):
    """Norway's: a blue ring round white, with a red wedge split by blue that points aft: to the right, or with aft -1 to the left."""
    d = Decal(-r, r, -r, r).disc(0, 0, r, RING).disc(0, 0, r * .80, WHITE)
    for up in (1, -1):
        d.fill([(-aft * r * .42, up * r * .62), (-aft * r * .42, up * r * .17), (aft * r * .36, up * r * .17)], RED)
    return d.fill([(-aft * r * .42, r * .075), (aft * r * .62, r * .075), (aft * r * .62, -r * .075), (-aft * r * .42, -r * .075)], FLAG_BLUE)


def markings():
    out = []
    for facing in (-1, 1):
        flip = -facing                           # on the right side the jet's nose points right
        S = lambda z: flip * z                   # the viewer's s of a place along the jet
        lean = .45 * flip                        # the digits lean with the rudder
        tail = []

        def quad(d, points, colour):
            d.fill([(S(z), y) for z, y in points], colour)
        # 5000 down the rudder: red strokes with a black shadow behind.
        d = Decal(*sorted((S(5.7), S(7.45))), 1.2, 3.2)
        for digit, y, high, left, right in (("5", 2.79, .30, 6.70, 7.09), ("0", 2.43, .32, 6.47, 6.93), ("0", 2.05, .345, 6.24, 6.75), ("0", 1.61, .39, 5.98, 6.52)):
            w = high * .19
            for colour, dz, dy in ((BLACK, -.016, -.018), (RED, 0, 0)):
                for line in GLYPHS[digit]:
                    pts = []
                    for gx, gy in line:
                        up = w / 2 + gy / 6 * (high - w)
                        along = w / 2 + gx / 4 * (right - left - w)
                        a, b = (left + along, 1) if facing < 0 else (right - along, 1)
                        pts.append((S(a + .45 * up) + dz, y + up + dy))
                    d.stroke(pts, w, colour)
        start = lambda z, width: S(z) if facing < 0 else S(z) - width
        d.text("FLIGHT", start(5.95, .50), 1.465, .105, (168, 34, 32), slant=lean, stroke=.19)
        d.text("HOURS", start(5.90, .49), 1.33, .105, (168, 34, 32), slant=lean, stroke=.19)
        tail.append(d)
        d = Decal(*sorted((S(4.6), S(5.62))), 1.30, 1.78)
        width = 3 * .32 * .62 + 2 * .32 * .165
        d.text("665", S(5.13) - width / 2, 1.385, .32, BLACK, stroke=.165)
        tail.append(d)
        d = Decal(*sorted((S(5.1), S(6.15))), 1.8, 2.42)
        quad(d, [(5.19, 1.865), (6.07, 2.255), (5.945, 2.075)], RED)
        quad(d, [(5.19, 1.865), (5.945, 2.075), (5.835, 1.845)], WHITE)
        d.text("2", S(5.45) - .02, 2.30, .07, WHITE, stroke=.2)
        tail.append(d)
        d = Decal(*sorted((S(5.8), S(6.55))), 2.5, 2.95)
        left = start(5.92, .52)
        d.text("No.", left, 2.565, .105, WHITE, stroke=.2, slant=.25)
        d.fill([(left + .235, 2.565), (left + .315, 2.565), (left + .385, 2.86), (left + .325, 2.86), (left + .255, 2.81), (left + .245, 2.77), (left + .285, 2.78)], WHITE)
        d.text("EPAF", left + .195, 2.665, .08, (176, 34, 32), stroke=.2, slant=.25)
        tail.append(d)
        d = Decal(*sorted((S(5.0), S(6.0))), .87, 1.16)
        d.text("BODØ MAS", start(5.20, .80), 1.035, .078, WHITE, stroke=.2, slant=.28)
        d.text("JULY 2004", start(5.17, .84), .905, .078, WHITE, stroke=.2, slant=.28)
        tail.append(d)
        out += [("tail", facing, d, flip) for d in tail]

        body = [roundel(.195, flip)]
        body[0].box = (S(-2.42) - .195, S(-2.42) + .195, .515 - .195, .515 + .195)
        # Rescue arrow and the little plate it points at, the ejection seat triangle, and the scorched colour round the gun.
        d = Decal(*sorted((S(-5.35), S(-4.4))), .02, .32)
        quad(d, [(-5.24, .205), (-4.86, .205), (-4.86, .235), (-4.72, .175), (-4.86, .115), (-4.86, .145), (-5.24, .145)], WHITE)
        quad(d, [(-4.68, .215), (-4.60, .215), (-4.60, .125), (-4.68, .125)], WHITE)
        d.text("RESCUE", start(-5.18, .27), .156, .038, (90, 94, 98), stroke=.2)
        body.append(d)
        d = Decal(*sorted((S(-3.2), S(-2.7))), .30, .56)
        quad(d, [(-3.06, .51), (-2.86, .51), (-2.96, .345)], ORANGE)
        quad(d, [(-3.015, .485), (-2.905, .485), (-2.96, .395)], (222, 146, 112))
        body.append(d)
        if facing < 0:
            d = Decal(-3.5, -2.3, .05, .29)
            d.fill([(-3.42, .14), (-3.30, .10), (-2.65, .10), (-2.42, .12), (-2.65, .145), (-2.72, .235), (-3.30, .235)], ORANGE)
            for z in (-2.71, -2.655):
                d.fill([(z, .235), (z + .028, .235), (z + .028, .11), (z, .11)], (30, 30, 32))
            body.append(d)
        out += [("body", facing, d, flip) for d in body]
    return out


# --- Working on the sheets ---

def spread(triangles, size):
    """Which texel shows which point of the jet: for every covered texel its place, position and normal."""
    where = np.full((size, size), -1, np.int32)
    keep = []
    for t, tri in enumerate(triangles):
        uv = tri[:, :2]
        a, b, c = uv
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < .02:
            continue
        x0, y0 = np.maximum(np.floor(uv.min(0) - 1).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(uv.max(0) + 1).astype(int), size - 1)
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        w1 = ((gx - a[0]) * (c[1] - a[1]) - (gy - a[1]) * (c[0] - a[0])) / area
        w2 = ((b[0] - a[0]) * (gy - a[1]) - (b[1] - a[1]) * (gx - a[0])) / area
        slack = min(.75 * max(np.ptp(uv[:, 0]), np.ptp(uv[:, 1])) / abs(area) * 1.2, .5)
        exact = (w1 >= 0) & (w2 >= 0) & (w1 + w2 <= 1)
        near = (w1 >= -slack) & (w2 >= -slack) & (w1 + w2 <= 1 + slack)
        patch = where[y0:y1 + 1, x0:x1 + 1]
        pick = exact | (near & (patch < 0))
        if not pick.any():
            continue
        patch[pick] = t
    ys, xs = np.nonzero(where >= 0)
    tri = triangles[where[ys, xs]]
    a, b, c = tri[:, 0, :2], tri[:, 1, :2], tri[:, 2, :2]
    area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    px, py = xs + .5, ys + .5
    w1 = ((px - a[:, 0]) * (c[:, 1] - a[:, 1]) - (py - a[:, 1]) * (c[:, 0] - a[:, 0])) / area
    w2 = ((b[:, 0] - a[:, 0]) * (py - a[:, 1]) - (b[:, 1] - a[:, 1]) * (px - a[:, 0])) / area
    got = tri[:, 0, 2:] * (1 - w1 - w2)[:, None] + tri[:, 1, 2:] * w1[:, None] + tri[:, 2, 2:] * w2[:, None]
    return ys, xs, got[:, :3].astype(np.float32), got[:, 3:].astype(np.float32)


GRID = rng.random((64, 64, 64), np.float32)


def noise(p, scale):
    """Smooth noise from 0 to 1 at points, about one bump every scale metres. scale may differ by axis."""
    q = p / np.array(scale, np.float32) + 1000
    i = np.floor(q).astype(np.int32)
    f = q - i
    f = f * f * (3 - 2 * f)
    i &= 63
    j = (i + 1) & 63
    x0, y0, z0, x1, y1, z1 = i[:, 0], i[:, 1], i[:, 2], j[:, 0], j[:, 1], j[:, 2]
    a = GRID[x0, y0, z0] * (1 - f[:, 0]) + GRID[x1, y0, z0] * f[:, 0]
    b = GRID[x0, y1, z0] * (1 - f[:, 0]) + GRID[x1, y1, z0] * f[:, 0]
    c = GRID[x0, y0, z1] * (1 - f[:, 0]) + GRID[x1, y0, z1] * f[:, 0]
    d = GRID[x0, y1, z1] * (1 - f[:, 0]) + GRID[x1, y1, z1] * f[:, 0]
    return (a * (1 - f[:, 1]) + b * f[:, 1]) * (1 - f[:, 2]) + (c * (1 - f[:, 1]) + d * f[:, 1]) * f[:, 2]


class Skin:
    """The texels of one sheet with what the panel work does to them."""

    def __init__(self, sheet, triangles):
        self.size, self.scale = SHEETS[sheet]
        self.ys, self.xs, self.p, self.n = spread(triangles, self.size)
        self.x, self.y, self.z = self.p.T
        count = len(self.ys)
        self.groove, self.rivet = np.zeros(count, np.float32), np.zeros(count, np.float32)
        self.dirt, self.tone = np.zeros(count, np.float32), np.zeros(count, np.float32)
        self.seal = np.zeros(count, np.float32)
        self.region = {}
        for name, (s, left, top, right, down, a, b) in REGIONS.items():
            if s == sheet:
                self.region[name] = (left, top)

    def within(self, name, width, height):
        left, top = self.region[name]
        return np.nonzero((self.xs >= left - 6) & (self.xs < left + width) & (self.ys >= top - 6) & (self.ys < top + height))[0]

    def line(self, at, away, along, width=.0045, rivets=.045, seal=0.0):
        """A joint where away is 0, with a row of fasteners on both sides. at: indices; away, along: metres."""
        near = np.abs(away) < .05
        deep = rng.uniform(.45, 1.0)
        at, away, along = at[near], np.abs(away[near]), along[near]
        texel = 1 / self.scale
        cut = np.clip((width / 2 + texel * .6 - away) / texel, 0, 1) * deep
        self.groove[at] = np.maximum(self.groove[at], cut)
        if seal:
            self.seal[at] = np.maximum(self.seal[at], np.clip((.007 + texel * .5 - away) / texel, 0, 1) * seal)
        self.dirt[at] = np.maximum(self.dirt[at], np.exp(-(away / .016) ** 2) * .5 * deep)
        if rivets:
            d = np.hypot(away - .018, (along / rivets - np.round(along / rivets)) * rivets)
            self.rivet[at] = np.maximum(self.rivet[at], np.clip((.0035 + texel * .5 - d) / texel, 0, 1))

    def hatch(self, at, a, b, a0, a1, b0, b1, r=.025, rivets=.05, tone=0.0):
        """An access panel: a rounded rectangle on the two directions a and b."""
        da, db = np.abs(a - (a0 + a1) / 2) - (a1 - a0) / 2 + r, np.abs(b - (b0 + b1) / 2) - (b1 - b0) / 2 + r
        away = np.hypot(np.maximum(da, 0), np.maximum(db, 0)) + np.minimum(np.maximum(da, db), 0) - r
        self.line(at, away, a + b, rivets=0)
        if rivets:
            texel = 1 / self.scale
            inner = np.abs(away + .016)
            along = np.where(da > db, b, a)
            d = np.hypot(inner, (along / rivets - np.round(along / rivets)) * rivets)
            self.rivet[at] = np.maximum(self.rivet[at], np.clip((.0035 + texel * .5 - d) / texel, 0, 1))
        self.tone[at[away < 0]] += tone


def body_panels(skin):
    x, y, z = skin.x, skin.y, skin.z
    sides = np.concatenate([skin.within("side_left", 3800, 535), skin.within("side_right", 3800, 535)])
    top, bottom = skin.within("top", 3800, 762), skin.within("bottom", 3800, 762)
    everywhere = np.concatenate([sides, top, bottom])
    # Joints right round the body; some only on the upper or the lower half.
    for at, low, high in ((-4.62, -9, .5), (-3.62, -9, 9), (-2.98, -9, 9), (-1.98, -9, 9), (-1.42, -.2, 9), (-.62, -9, 9), (.32, -9, 9), (1.18, -.2, 9),
                          (2.12, -9, 9), (2.98, -9, 9), (3.92, -9, 9), (4.86, -9, 9), (5.62, -9, 9)):
        i = everywhere[(np.abs(z[everywhere] - at) < .06) & (y[everywhere] > low) & (y[everywhere] < high)]
        skin.line(i, z[i] - at, np.abs(x[i]) + y[i])
    # Joints along it.
    for level, a, b in ((.31, -5.2, -1.98), (.47, -1.98, 3.9), (.30, 2.98, 5.9), (.13, -1.42, 5.6), (-.2, -5.5, -3.6), (-.56, -3.6, 4.86), (-.80, -3.62, 2.98)):
        i = sides[(z[sides] > a) & (z[sides] < b) & (np.abs(y[sides] - level) < .06)]
        skin.line(i, y[i] - level, z[i])
    for out, a, b, group in ((.33, -1.42, 3.9, top), (.62, -.62, 5.62, top), (.24, -5.5, -3.8, bottom), (.42, -3.5, 5.62, bottom), (1.0, .32, 5.62, top), (1.0, .32, 5.62, bottom)):
        i = group[(z[group] > a) & (z[group] < b) & (np.abs(np.abs(x[group]) - out) < .06)]
        skin.line(i, np.abs(x[i]) - out, z[i])
    # Doors of the landing gear, and hatches.
    i = np.nonzero((y < -.5) & (y > -1.1) & (np.abs(x) < .8))[0]  # as cut in gear.py
    skin.hatch(i, z[i], x[i], -2.98, -1.62, -.25, .25, r=.001, rivets=0)
    for side in (1, -1):
        skin.hatch(i, z[i], x[i] * side, .0, 1.02, .03, .71, r=.001, rivets=0)
        skin.hatch(i, z[i], x[i] * side, 1.02, 1.44, .36, .71, r=.001, rivets=0)
    for z0, z1, y0, y1, tone in ((-5.32, -4.85, -.12, -.02, 0), (-4.40, -3.75, -.33, -.22, 0), (-4.52, -4.22, .0, .09, 1.5), (-1.9, -1.55, .16, .29, -1.5),
                                 (-1.25, -.05, .34, .46, 1.0), (.55, .78, .17, .29, 0), (1.35, 1.75, .32, .45, -1.5), (2.3, 2.62, .15, .28, 0), (3.15, 3.45, .34, .45, 1.5),
                                 (4.2, 4.72, .16, .28, 0), (-2.95, -2.6, -.95, -.86, 0), (-2.1, -1.75, -.74, -.61, 1.5), (-.35, .2, -.72, -.60, 0), (.6, 1.6, -.50, -.26, 0),
                                 (2.35, 2.62, -.74, -.60, -1.5), (3.2, 3.5, -.50, -.30, 0), (4.15, 4.6, -.45, -.27, 1.5)):
        i = sides[(z[sides] > z0 - .1) & (z[sides] < z1 + .1)]
        skin.hatch(i, z[i], y[i], z0, z1, y0, y1, tone=tone)
    for z0, z1, x0, x1 in ((-1.25, -.75, -.22, .22), (-.45, .15, -.24, .24), (.5, 1.0, -.2, .2), (1.35, 1.95, -.24, .24)):
        skin.hatch(top, z[top], x[top], z0, z1, x0, x1, tone=1.0)
    for z0, z1, x0, x1 in ((-.9, -.4, -.3, .3), (2.2, 2.85, -.33, .33), (3.1, 3.8, -.3, .3), (4.0, 4.75, -.28, .28), (-5.0, -4.5, -.16, .16)):
        skin.hatch(bottom, z[bottom], x[bottom], z0, z1, x0, x1, tone=-1.0)
    # The dark sealant along the wing's root.
    for group in (top, bottom):
        i = group[(z[group] > .02) & (z[group] < 2.95)]
        skin.line(i, np.abs(x[i]) - 1.02, z[i], rivets=.05, seal=.5)


def wing_panels(skin):
    sweep = math.tan(math.radians(40))
    for name in ("wing_top_right", "wing_top_left", "wing_bottom_right", "wing_bottom_left"):
        i = skin.within(name, 975, 1035)
        x, z = np.abs(skin.x[i]), skin.z[i]
        upper = "top" in name
        back = np.interp(x, [1.07, 3.54, 3.55, 4.7], [.80, .41, 0, 0])  # FLAP and DROOP in exterior.py
        chord = 4.97 - sweep * x
        front = 2.95 - chord
        droop = np.interp(x, [1.35, 4.56], [.76, .39])
        box = (z > front + droop) & (z < 2.95 - back)
        lead = z < front + droop
        flap = z > 2.95 - back
        # Dark sealant beside the flaps' gaps, spars across the span, ribs along the chord.
        out = x > 1.35
        skin.line(i[out], (z - (front + droop + .035))[out], x[out], rivets=.05, seal=.55 if upper else .2)
        skin.line(i, z - (2.95 - back - .035), x, rivets=.05, seal=.45 if upper else .15)
        for share in (.30, .62):
            j = i[box]
            middle = (front + droop + (2.95 - back - front - droop) * share)[box]
            skin.line(j, (z[box] - middle) * .85, x[box])
        for rib in (1.95, 2.75, 3.56, 4.15):
            skin.line(i[box], x[box] - rib, z[box])
        for rib in (2.2, 3.0, 3.8):
            skin.line(i[lead], x[lead] - rib, z[lead], rivets=0)
        for rib in (1.75, 2.5, 3.1):
            skin.line(i[flap], x[flap] - rib, z[flap])
        # Round covers over the tanks and bolts.
        for cx, cz in ((1.5, 1.05), (1.5, 1.65), (2.32, 1.25), (2.32, 1.85), (3.15, 1.75), (3.15, 2.12)):
            away = np.hypot(x - cx, z - cz) - .055
            skin.line(i, away, x, rivets=0)
        skin.tone[i[lead]] -= 1.5
        skin.tone[i[flap]] += 1.5
    for name in ("stab_top_right", "stab_top_left", "stab_bottom_right", "stab_bottom_left"):
        i = skin.within(name, 750, 430)
        x, z = np.abs(skin.x[i]), skin.z[i]
        front = 6.98 - 2.75 + sweep * (x - 1.06)
        skin.line(i, (z - front - .14) * .77, x, rivets=.045)
        skin.line(i, z - 6.72, x)
        for rib in (1.45, 1.95, 2.4):
            keep = z > front + .14
            skin.line(i[keep], x[keep] - rib, z[keep])


def tail_panels(skin):
    for name in ("fin_left", "fin_right"):
        i = skin.within(name, 1270, 790)
        y, z = skin.y[i], skin.z[i]
        t = (y - 1.2) / 2.19
        front, hinge = 3.86 + 2.16 * t, 5.80 + 1.0 * t
        fixed = z < hinge
        skin.line(i, (z - front - .16) * .72, y, rivets=.045)
        skin.line(i[fixed], ((z - hinge + .22) * .9)[fixed], y[fixed])
        skin.line(i[fixed], ((z - front - (hinge - front) * .52) * .82)[fixed], y[fixed])
        for level in (1.78, 2.42, 2.9):
            keep = (z > front + .16) & (np.abs(y - level) < .06)
            skin.line(i[keep], y[keep] - level, z[keep])
        rear = ~fixed
        for level in (1.95, 2.6):
            skin.line(i[rear], y[rear] - level, z[rear])
    i = np.concatenate([skin.within("fairing_left", 1780, 215), skin.within("fairing_right", 1780, 215)])
    y, z = skin.y[i], skin.z[i]
    for at in (3.86, 5.05, 5.95, 6.82):
        skin.line(i, z - at, y)
    skin.line(i[z > 5.95], y[z > 5.95] - .86, z[z > 5.95])
    skin.hatch(i, z, y, 4.15, 4.8, .82, 1.06, tone=1.5)


def finish(skin, sheet):
    """From panel work to colour, roughness and height for each texel."""
    p = skin.p
    n = len(p)
    broad, middle, fine = noise(p, (1.1, 1.1, 1.6)), noise(p, (.22, .22, .35)), noise(p, (.02, .02, .03))
    streaks = noise(p, (.035, .035, .9))                       # dragged back by the air
    colour = np.tile(GREY, (n, 1))
    radome = (p[:, 2] < -5.515) if sheet == "body" else np.zeros(n, bool)
    colour[radome] = RADOME
    # Each panel is a little lighter or darker than its neighbours: whole cells between the joints.
    cells = (np.digitize(p[:, 2], [-5.5, -4.62, -3.62, -2.98, -1.98, -1.42, -.62, .32, 1.18, 2.12, 2.98, 3.92, 4.86, 5.62]) * 7
             + np.digitize(p[:, 1], [-.8, -.56, -.2, .13, .31, .47, 1.78, 2.42, 2.9]) * 131 + np.digitize(np.abs(p[:, 0]), [.33, .62, 1.02, 1.95, 2.75, 3.56]) * 31 + (p[:, 0] > 0) * 977)
    tones = rng.normal(0, 1.6, 4096)
    shade = tones[cells % 4096] + skin.tone + (broad - .5) * 9 + (middle - .5) * 5 + (fine - .5) * 3 + (streaks - .5) * 7
    shade[radome] *= .5
    # Soot and heat towards the engine, grime on the belly, footmarks at the wing roots.
    if sheet == "body":
        rear = np.clip((p[:, 2] - 4.2) / 2.2, 0, 1)
        belly = np.clip((-p[:, 1] - .45) / .5, 0, 1) * (p[:, 2] > -3.6)
        shade -= rear * (5 + 10 * streaks) + belly * (3 + 13 * streaks * middle * 1.6)
        gun = np.clip(1 - np.abs(p[:, 1] - .17) / .16, 0, 1) * np.clip(1 - (p[:, 2] + 3.3) / 2.2, 0, 1) * (p[:, 2] < -3.2) * (p[:, 0] < 0)
        walk = (np.abs(p[:, 0]) < 1.7) * (p[:, 1] > -.02) * np.clip(1 - np.abs(p[:, 2] - .6) / 1.8, 0, 1)
        shade -= walk * middle * 7 + gun * 6
    grime = skin.dirt * (.35 + .9 * middle) * (.6 + .8 * streaks)
    colour += shade[:, None] * np.array([1, 1, .97], np.float32)
    colour *= (1 - .11 * grime)[:, None]
    rough = .50 + (broad - .5) * .10 + (middle - .5) * .10 + grime * .12
    rough[radome] += .05
    metal = np.zeros(n, np.float32)
    height = -skin.groove * 1.0 - skin.rivet * .45 + (fine - .5) * .05
    # Markings go over the paint and under the dirt in the joints. They are worn like the rest.
    for where, facing, decal, flip in MARKS:
        if where != sheet:
            continue
        s0, s1, y0, y1 = decal.box
        s = p[:, 2] * flip
        i = np.nonzero((s > s0) & (s < s1) & (p[:, 1] > y0) & (p[:, 1] < y1) & (skin.n[:, 0] * facing > .1))[0]
        stamp(colour, rough, i, decal, s[i], p[i, 1], skin.scale, middle, streaks)
    if sheet == "body":  # the roundel on the left wing, pointing aft
        i = np.nonzero((np.hypot(p[:, 0] + 3.2, p[:, 2] - 1.80) < .21) & (skin.n[:, 1] > .5))[0]
        wing = roundel(.205)
        stamp(colour, rough, i, wing, p[i, 2] - 1.80, p[i, 0] + 3.2, skin.scale, middle, streaks)
    colour *= (1 - .27 * skin.groove - .10 * skin.rivet)[:, None]
    colour = colour * (1 - .72 * skin.seal[:, None]) + np.array([40, 43, 47]) * .72 * skin.seal[:, None]
    # Chips down to primer and bare metal on front edges and round the fasteners people open.
    if sheet == "body":
        x = np.abs(p[:, 0])
        edge = (x > 1.35) & (np.abs(p[:, 2] - (2.95 - 4.97 + .8391 * x)) < .035)
        chip = edge & (noise(p, .012) * .6 + noise(p, .05) * .4 > .70)
        colour[chip] = (164, 166, 166)
        rough[chip], metal[chip] = .4, .8
    return np.clip(colour, 0, 255), np.clip(rough, .3, .8), metal, height


def stamp(colour, rough, i, decal, s, y, scale, middle, streaks):
    if len(i) == 0:
        return
    paint, cover = decal.sample(s, y, 1 / scale)
    worn = (.97 - .10 * middle[i] * streaks[i])[:, None]
    fade = (1 + (middle[i] - .5) * .07)[:, None]
    colour[i] = colour[i] * (1 - cover * worn) + paint * fade * cover * worn
    rough[i] += .04 * cover[:, 0]


def bleed(image, filled, steps=10):
    """Runs the edges of each patch outwards, so that smaller versions of the sheet do not pick up the background."""
    for _ in range(steps):
        total, weight = np.zeros_like(image), np.zeros(filled.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            moved = np.roll(filled, (dy, dx), (0, 1)).astype(np.float32)
            total += np.roll(image, (dy, dx), (0, 1)) * moved[..., None]
            weight += moved
        new = ~filled & (weight > 0)
        image[new] = total[new] / weight[new][:, None]
        filled = filled | new
    return image


def metals(sheet_image):
    """The engine's bare metal, in four strips: ring, one petal, plain dark metal, and the inside."""
    left, top, width, height = METAL_AT
    v, u = np.mgrid[0:height, 0:width].astype(np.float32)
    u, v = u / width, v / height
    flat = lambda a, b, seed: noise(np.stack([u.ravel() * a + seed, v.ravel() * b, np.zeros(u.size)], 1).astype(np.float32), 1.0).reshape(u.shape)
    ring = np.stack([150 - 18 * u, 146 - 26 * u, 138 - 38 * u], 2) + (flat(3, 60, 1)[..., None] - .5) * 26
    ring *= 1 - .35 * (np.abs(u - .5) < .008)[..., None]
    cross = np.abs(v - .5) * 2
    petal = np.stack([96 - 44 * u, 90 - 44 * u, 86 - 42 * u], 2) + (flat(5, 14, 2)[..., None] - .5) * 30 + (flat(30, 5, 3)[..., None] - .5) * 12
    petal *= (1 - .35 * np.clip((cross - .72) / .2, 0, 1) - .3 * (np.abs(u - .36) < .006) - .3 * (np.abs(u - .70) < .006))[..., None]
    plain = np.full((height, width, 3), 62, np.float32) + (flat(6, 6, 4)[..., None] - .5) * 16
    inside = np.stack([40 + 62 * u, 36 + 54 * u, 33 + 47 * u], 2) * (.8 + .4 * flat(4, 40, 5))[..., None]
    for k, (part, rough, metal) in enumerate(((ring, .34, 1.0), (petal, .44, .9), (plain, .45, .85), (inside, .75, .3))):
        y = top + k * height
        sheet_image[y:y + height, left:left + width, :3] = part
        sheet_image[y:y + height, left:left + width, 3] = 255 * (rough + (flat(8, 8, 6 + k) - .5) * .12)
        sheet_image[y:y + height, left:left + width, 4] = 255 * metal


def main():
    source, out = sys.argv[1:3]
    skins = np.load(source)
    for sheet, (size, scale) in SHEETS.items():
        skin = Skin(sheet, skins[sheet])
        if sheet == "body":
            body_panels(skin)
            wing_panels(skin)
        else:
            tail_panels(skin)
        colour, rough, metal, height = finish(skin, sheet)
        image = np.zeros((size, size, 6), np.float32)
        filled = np.zeros((size, size), bool)
        filled[skin.ys, skin.xs] = True
        image[skin.ys, skin.xs] = np.column_stack([colour, rough * 255, metal * 255, height])
        if sheet == "body":
            x, y = PLAIN[1:]
            image[y - 60:y + 60, x - 60:x + 60] = (*GREY, 128, 0, 0)
            filled[y - 60:y + 60, x - 60:x + 60] = True
        else:
            metals(image)
            left, top, width, high = METAL_AT
            filled[top:top + 4 * high, left:left + width] = True
        image = bleed(image, filled)
        image[image[..., :3].sum(2) == 0] = (*GREY, 128, 0, 0)
        name = f"{out}/f16am_665_{sheet}"
        Image.fromarray(np.clip(image[..., :3], 0, 255).astype(np.uint8)).save(name + "_color.png")
        orm = np.stack([np.full((size, size), 255, np.float32), image[..., 3], image[..., 4]], 2)
        Image.fromarray(np.clip(orm, 0, 255).astype(np.uint8)).save(name + "_orm.png")
        # Relief to the slopes a normal map holds, y up.
        h = image[..., 5] * 1.1
        dx, dy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
        normal = np.stack([-dx, dy, np.ones_like(h)], 2)
        normal /= np.linalg.norm(normal, axis=2, keepdims=True)
        Image.fromarray(((normal * .5 + .5) * 255 + .5).astype(np.uint8)).save(name + "_normal.png")
        print(sheet, "texels", len(skin.ys))


MARKS = markings()
if __name__ == "__main__":
    main()
