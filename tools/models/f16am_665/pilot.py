"""Shapes the F-16AM #665's pilot after the photo design/examples/f16am_pilot_example.jpg, and bakes one set of textures for all of it:
  blender --background --factory-startup --python-exit-code 1 --python tools/models/f16am_665/pilot.py
Writes pilot.blend beside this file, which build.py takes the pilot from, and f16am_665_pilot_*.png beside the other textures.
Add  -- shapes  to skip the baking while working on the shapes.
"""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import bpy
import numpy as np
from mathutils import Vector, noise

import pilot_paint
from cockpit import Frame
from mesh import to_blender
from pilot_body import ANKLE, ELBOW, HEAD, HIP, KNEE, SHOULDER, WRIST, chest, chest_ring, on_chest
from pilot_shapes import Shape, linked, melted, mirrored, modified, outline, smooth_path, unit

LOW = []   # what the game gets
HIGH = {}  # the fine version of some of those, whose folds and curves go into the relief


def keep(shape, name, weight=1.0, smooth=40):
    LOW.append(shape.made(name, weight, smooth))


def keep_soft(name, fine, triangles, material, weight=1.0):
    """Keeps a light version of a melted shape, and the fine one for its relief."""
    fine.data.materials.clear()
    fine.data.materials.append(bpy.data.materials["pilot_" + material])
    for face in fine.data.polygons:
        face.material_index, face.use_smooth = 0, True
    count = sum(len(p.vertices) - 2 for p in fine.data.polygons)
    light = linked(name, fine.data.copy())
    modified(light, ("DECIMATE", {"ratio": min(1, triangles / count)}))
    light["soft"], light["weight"] = True, weight
    HIGH[name] = fine
    LOW.append(light)


# --- The helmet's two surfaces, as distances from the middle of the head ---

DOWN = np.arange(0, 181, 2.0)


def eased(degrees, distances):
    line = np.interp(np.arange(-30, 211, 2.0), degrees, distances)
    bell = np.exp(-(np.arange(-15, 16) * 2 / 9.0) ** 2)
    return np.convolve(line, bell / bell.sum(), "valid")


# Read off the side view in f16am_pilot_example_3.png, with the helmet's 0.32 m as the scale.
FRONT = eased((0, 20, 40, 60, 80, 100, 120, 160), (.133, .133, .135, .137, .135, .130, .122, .110))
SIDE = eased((0, 20, 40, 60, 80, 100, 120, 140, 160), (.133, .131, .1265, .1220, .1210, .1220, .1235, .119, .110))
BACK = eased((0, 30, 52, 70, 87, 102, 115, 130, 160), (.133, .131, .1285, .1275, .127, .1275, .126, .121, .112))
BUBBLE = eased((0, 30, 46, 57, 64, 74, 82, 90, 100, 114, 125, 160), (.134, .143, .160, .175, .183, .183, .177, .168, .156, .139, .129, .115))
HUMP = eased((0, 12, 20, 32, 46, 57, 64, 80), (.140, .142, .1455, .155, .169, .184, .192, .200))
step = lambda v: (lambda t: t * t * (3 - 2 * t))(min(max(v, 0), 1))


def shell(p, a):
    """The shell: round at the back, with room for the ear cups."""
    q = math.degrees(p)
    front, side, back = (np.interp(q, DOWN[:len(k)], k) for k in (FRONT, SIDE, BACK))
    c = math.cos(a)
    turn = abs(math.degrees(math.remainder(a, 2 * math.pi)))
    return (front if c > 0 else back) * c * c + side * (1 - c * c) + .009 * math.exp(-((turn - 100) / 24) ** 2 - ((q - 113) / 20) ** 2)


def bulged(table, off):
    """A surface that lies off the shell at the sides and follows the table along the middle."""
    def surface(p, a):
        w = max(math.cos(a), 0) ** 1.15 if p > .25 else (max(math.cos(a), 0) ** 1.15) * p / .25 + .5 * (1 - p / .25)
        return (shell(p, a) + off) * (1 - w) + np.interp(math.degrees(p), DOWN[:len(table)], table) * w
    return surface


visor = bulged(BUBBLE, .0060)  # a bubble that leans forward over the eyes and comes back in to the nose
cover = bulged(HUMP, .0115)    # the hump: the cover that the visor slides up under


def cheek(p, a):
    return .131


def to(p, a, r):
    return HEAD + r * np.array((math.sin(p) * math.sin(a), math.cos(p), -math.sin(p) * math.cos(a)))


def at(surface, p, a, off=0.0):
    p, a = math.radians(p), math.radians(a)
    return to(p, a, surface(p, a) + off)


def facing(surface, p, a, turn=0.0):
    """A frame on the surface, p degrees down from the crown and a degrees round from the front; turned, its y leans."""
    n = np.cross(at(surface, p, a + 1) - at(surface, p, a - 1), at(surface, p + 1, a) - at(surface, p - 1, a))
    o = at(surface, p, a)
    f = Frame(o, n if n.dot(o - HEAD) > 0 else -n)
    t = math.radians(turn)
    return Frame(o, f.n, f.y * math.cos(t) + f.x * math.sin(t))


def wrapped(surface, f):
    """Places things measured on the flat frame f on the curved surface itself."""
    def place(x, y, d):
        q = f.at(x, y) - HEAD
        r = np.linalg.norm(q)
        p, a = math.acos(q[1] / r), math.atan2(q[0], -q[2])
        return to(p, a, surface(p, a) + d)
    return place


def seen(surface, forward, up):
    """Where on a surface a point of the side view lies, as degrees down and round."""
    r = .13
    for _ in range(12):
        across = math.sqrt(max(r * r - forward ** 2 - up ** 2, 0))
        p, a = math.acos(max(min(up / r, 1), -1)), math.atan2(across, forward)
        r = surface(p, a)
    return math.degrees(p), math.degrees(a)


def helmet():
    k = Shape()
    edge = lambda a: float(np.interp(abs(math.remainder(a, 360)), (0, 40, 58, 68, 76, 88, 104, 132, 148, 162, 180), (54, 56, 64, 88, 112, 131, 138, 137, 132, 121, 113)))
    around = np.linspace(-180, 180, 60, endpoint=False)
    limits = np.array([edge(a) for a in around])
    for _ in range(2):
        limits = (np.roll(limits, 1) + limits * 2 + np.roll(limits, -1)) / 4
    rows = [[at(shell, 3 + (e - 3) * t, a) for a, e in zip(around, limits)] for t in np.linspace(0, 1, 19)]
    k.rings(rows, "helmet", caps=False)
    k.poly(rows[0], "helmet", [(p[0], p[2]) for p in rows[0]])
    inner = [at(shell, e - 1, a, -.010) for a, e in zip(around, limits)]
    k.rings([rows[-1], inner, [HEAD + (p - HEAD) * .80 for p in inner]], "leather", caps=False)
    k.cord(rows[-1], .0038, "rubber", 6, True)
    keep(k, "Shell", 1.7, 50)
    hump()
    for side in (-1, 1):
        fittings(side)


def hump():
    """The visor's cover: from the brow up over the crown, and down in a rounded lobe under the knob on each side."""
    # Its rear and its lower edge from the middle outwards, as forward, up and across.
    rear = [(.022, .134, 0), (.021, .127, .040), (.014, .110, .076), (.007, .085, .103), (.006, .063, .115), (.014, .044, .121), (.030, .0345, .123)]
    front = [(.160, .094, 0), (.147, .090, .050), (.112, .080, .084), (.074, .071, .104), (.069, .057, .113), (.058, .042, .119), (.036, .0340, .123)]
    whole = lambda half: [(f, u, -x) for f, u, x in half[:0:-1]] + half
    back, fore = smooth_path(whole(rear), 5), smooth_path(whole(front), 5)

    def on(q, off=0.0):
        d = unit((q[2], q[1], -q[0]))
        p, a = math.acos(d[1]), math.atan2(d[0], -d[2])
        return to(p, a, cover(p, a) + off)
    rows = [[on(b * (1 - t) + f * t) for b, f in zip(back, fore)] for t in np.linspace(0, 1, 15)]
    k = Shape()
    k.rings(rows, "cover", closed=False, caps=False)
    border = rows[0] + rows[-1][::-1]
    middle = np.mean(border, 0)
    into = [HEAD + (p - HEAD) * (1 - .0105 / np.linalg.norm(p - HEAD)) for p in border]
    soft = [p + unit(p - middle) * .0012 + (q - p) * .16 for p, q in zip(border, into)]
    k.rings([border + border[:1], soft + soft[:1], into + into[:1]], "cover", closed=False, caps=False)
    # The slotted track along its middle, and the black tab it ends in.
    line = [at(cover, p, 0, -.0005) for p in np.linspace(17, 56, 10)]
    outs = [unit(p - HEAD) for p in line]
    k.band(line, outs, .0095, .0026, "hard", 2)
    for p in (24, 31, 38, 45, 51):
        f = facing(cover, p, 0)
        k.box(f, .0032, .0042, .0010, .0036, "rubber", .0014, .0004)
    tail = [at(cover, 28, 0, .0015), at(cover, 20, 0, .0028), at(cover, 13, 0, .0050), at(cover, 7, 0, .0078)]
    k.band(tail, [unit(p - HEAD) for p in tail], [.0085, .0115, .0140, .0125], [.003, .0040, .0045, .0035], "hard", 5)
    keep(k, "Visor cover", 1.7, 45)
    # The catch on the brow: a fork over a long body with two holes.
    k = Shape()
    place = wrapped(cover, facing(cover, 61, 0))
    k.plate(place, outline(.0300, .0080, .0035), -.012, .0050, "hard", .002)
    k.plate(place, outline(.0165, .0060, .0025), .0045, .0090, "hard", .002)
    for x in (-.0085, .0085):
        k.plate(lambda a, b, d: place(a + x, b + .009, d + .25 * max(b + .004, 0)), outline(.0032, .0085, .0015), .002, .0085, "hard", .0014)
    f = facing(cover, 61, 0)
    for x in (-.0235, .0235):
        k.turned(Frame(place(x, 0, .0048), f.n + f.x * x * 7, f.y), [(.0034, 0), (.0034, .0008), (.0020, .0008), (.0018, .0001)], "steel", 12)
    keep(k, "Brow catch", 1.7)


def fittings(side):
    """What is on each side of the helmet, placed as in the side view."""
    k = Shape()
    spot = lambda surface, p, a, turn=0.0: facing(surface, p, side * a, turn)
    where = lambda surface, forward, up, turn=0.0: spot(surface, *seen(surface, forward, up), side * turn)
    # The clip that holds the cover's lower edge to the visor, and the pointed one above it.
    f = where(cover, .094, .0755, -10)
    k.plate(wrapped(cover, f), outline(.0052, .0095, .002), -.004, .0032, "hard", .0010)
    k.bolt(f, 0, -.0045, .0034, .0034, "hard")
    f = where(cover, .057, .104, 40)
    k.plate(wrapped(cover, f), [(-.0035, -.0130), (.0035, -.0060), (.0045, .0110), (-.0045, .0110)], -.001, .0040, "hard", .0010)
    k.box(f, .0060, .0042, .001, .0068, "hard", .001, .001, 0, .004)
    # The hook-and-loop patch, with a ragged edge.
    f = where(visor, .078, .036, 28)
    rng = np.random.default_rng(5)
    ragged = [(x * (1 + rng.uniform(-.03, .03)), y * (1 + rng.uniform(-.03, .03))) for x, y in outline(.0140, .0215, .002, 6)]
    k.plate(wrapped(visor, f), ragged, .0002, .0036, "fuzz", .0014, (.7, .35))
    # The star knob on its black base, and the two screws behind it.
    f = where(cover, .0445, .0555)
    k.turned(f, [(.0195, -.004), (.0195, .0018), (.0186, .0028), (.0160, .0030), (.0156, .0050)], "hard", 28)
    k.turned(f, [(.0160, .0045), (.0182, .0056), (.0188, .0074), (.0188, .0118), (.0178, .0138), (.0158, .0146), (.0070, .0150)], "steel", 48, lobes=6, deep=.13)
    k.bolt(f, 0, 0, .0152, .0034, "steel")
    for q in ((.0135, .0600), (.0190, .0480)):
        k.bolt(where(cover, *q), 0, 0, .0006, .0036, "steel")
    # The strap that comes out under the cover, held by a snap.
    way = [seen(shell, *q) for q in ((.021, .046), (.012, .032), (.003, .018), (-.003, .008))]
    k.band([at(shell, p, side * a, d) for (p, a), d in zip(way, (.0035, .0036, .0028, .0024))], [spot(shell, p, a).n for p, a in way], [.0115, .0112, .0108, .0100], .0024, "web", 5)
    f = where(shell, .003, .0185)
    k.turned(f, [(.0074, .004), (.0074, .0062), (.0064, .0074), (.0048, .0072)], "brass", 20)
    # The visor's side bearing: a round-backed black plate, two screws and a padded block.
    f = where(shell, .012, -.010)
    k.plate(wrapped(shell, f), outline(.0195, .0175, .0165, 6), -.001, .0034, "hard", .0014)
    for y in (-.0128, .0128):
        k.bolt(f, side * .008, y, .0032, .0034, "hard")
    k.box(f, .0145, .0075, .002, .0120, "grain", .004, .0035, side * .0010)
    k.box(f, .0100, .0056, .002, .0080, "hard", .002, .0020, side * .0190)
    keep(k, "Visor fittings", 1.8)
    # The grey arm from there to the visor's lower corner.
    k = Shape()
    ends = [seen(visor, *q) for q in ((.032, -.009), (.046, -.008), (.060, -.001), (.068, .006))]
    k.band([at(visor, p, side * a, d) for (p, a), d in zip(ends, (.001, .0012, .0014, .0012))], [spot(visor, p, a).n for p, a in ends], [.0052, .0065, .0110, .0085], .0028, "metal", 6)
    # The mask's receiver: black pad, screwed plate with a pressed ridge.
    f = where(shell, .004, -.054, -32)
    place = wrapped(shell, f)
    k.plate(place, outline(.0165, .0235, .008, 5), -.002, .0045, "hard", .002)
    k.plate(place, outline(.0150, .0215, .007, 5), .004, .0080, "bright", .0012)
    k.plate(place, outline(.0085, .0200, .004, 4), .0075, .0125, "bright", .0025)
    for x, y in ((-.0118, .0145), (.0118, .0145), (-.0118, -.0120), (.0118, -.0120)):
        k.turned(Frame(place(x, y, .0076), f.n, f.y), [(.0026, 0), (.0026, .0010), (.0016, .0010), (.0014, .0004)], "brass", 12)
    k.turned(Frame(place(0, .0245, .0030), f.n, f.y), [(.0070, 0), (.0070, .0075), (.0060, .0086), (.0022, .0086), (.0020, .0076)], "bright", 20)
    # The blade from the receiver down to the cup beside the cheek.
    g = facing(cheek, 131, side * 68, side * 10)
    cup = wrapped(cheek, g)
    a0, a1 = place(0, -.012, .0100), cup(side * -.012, -.0110, .0075)
    n = unit(unit(a0 - HEAD) + unit(a1 - HEAD))
    k.band([a0, a0 * .5 + a1 * .5 + n * .003, a1], [n, n, n], .0082, .0050, "bright", 5)
    k.turned(Frame(a0 * .35 + a1 * .65 + n * .0075, n), [(.0024, 0), (.0024, .0016), (.0015, .0018)], "brass", 12)
    way = unit(a1 - a0)
    k.box(Frame(a1 + n * .0040, n, way), .0094, .0052, 0, .0058, "bright", .0015, .001)
    k.box(Frame(a1 + n * .0040, n, way), .0068, .0100, .001, .0040, "bright", .0015, .0008)
    k.plate(cup, outline(.0285, .0215, .010, 5), .0, .0045, "metal", .0014, (.7, .35))
    k.cord([cup(x, y, .0042) for x, y in outline(.0276, .0206, .010, 5)], .0013, "metal", 5, True)
    keep(k, "Mask fittings", 1.8)
    # The leather roll in front of the ear, on round to the nape.
    k = Shape()
    path = [(66, 60, -.010), (84, 65, -.004), (100, 70, -.002), (116, 75, -.003), (131, 85, -.010), (138, 104, -.016), (135, 138, -.015), (117, 180, -.014)]
    k.tube([at(shell, p, side * a, d) for p, a, d in path], [.008, .0125, .0160, .0170, .0160, .0150, .0150, .0150], "leather", 14)
    keep(k, "Ear roll", 1.4, 80)
    if side < 0:  # the lead: an angled plug behind the ear, and its thick cable down to the collar
        k = Shape()
        f = where(shell, -.092, -.026, 35)
        k.plate(wrapped(shell, f), outline(.0125, .0185, .010, 5), -.002, .0110, "rubber", .005)
        k.bolt(where(shell, -.112, -.006), 0, 0, .001, .0052, "hard")
        lead = [f.at(0, -.004, .009), f.at(0, -.020, .012)]
        lead += [at(shell, p, -a, .010) for p, a in (seen(shell, -.060, -.055), seen(shell, -.028, -.080))] + [(-.112, .782, -3.835), (-.110, .752, -3.852)]
        k.tube(lead, [.0090, .0082, .0058, .0056, .0056, .0056], "rubber", 10)
        keep(k, "Lead", 1.4, 70)


def shield():
    """The visor: one piece of tinted optical plastic with a real edge."""
    span = np.linspace(-86, 86, 57)
    top = lambda a: float(np.interp(abs(a), eased_at, eased_top))
    low = lambda a: float(np.interp(abs(a), eased_at, eased_low))
    eased_at = np.arange(0, 91, 2.0)
    soft = lambda x, y, k=5: np.convolve(np.interp(np.arange(-20, 111, 2.0), np.concatenate((-np.array(x[:0:-1]), x)), np.concatenate((y[:0:-1], y))),
                                         (lambda b: b / b.sum())(np.exp(-(np.arange(-10, 11) * 2 / k) ** 2)), "valid")
    eased_top = soft([0, 12, 32, 52, 70, 90], [51, 50, 47, 47, 52, 58], 6)
    eased_low = soft([0, 9, 20, 36, 48, 56, 62, 68, 78, 90], [109, 113.5, 117, 116.5, 112, 104, 94, 86, 77, 71], 4)
    rim = lambda t: 57 + 5.5 * math.sin(math.pi * min(t * 1.1, 1))  # where the tint stops and clear plastic is left
    point = lambda a, t, off=0.0, inset=0.0: at(visor, top(a) + inset + (low(a) - top(a) - 2 * inset) * t, a, off)
    heights = np.linspace(0, 1, 25)
    k = Shape()
    k.rings([[point(rim(t) * s, t) for s in np.linspace(-1, 1, 45)] for t in heights], "visor", closed=False, caps=False)
    for side in (-1, 1):
        k.rings([[point(side * (rim(t) + (86 - rim(t)) * s), t) for s in np.linspace(0, 1, 9)] for t in heights], "visor_clear", closed=False, caps=False)
    keep(k, "Visor", .02, 80)
    grid = lambda off, inset=0.0: [[point(a * (1 - inset / 90), t, off, inset) for a in span] for t in heights]
    border = lambda rows: rows[0] + [r[-1] for r in rows[1:-1]] + rows[-1][::-1] + [r[0] for r in rows[-2:0:-1]]
    outer, inner = border(grid(0)), border(grid(-.0026, .3))
    k = Shape()
    k.rings([outer + outer[:1], inner + inner[:1]], "visor_edge", closed=False, caps=False)
    keep(k, "Visor edge", .02, 80)
    # The rubber lip along the lower edge, from one arm to the other.
    k = Shape()
    lip = [at(visor, low(a) + .3, a, -.0008) for a in np.linspace(-67, 67, 60)]
    k.cord(lip, .0036, "rubber", 8)
    keep(k, "Visor lip", 1.4, 80)


# --- Mask and hose ---

MASK = np.array((0, .796, -3.934))


BIG = .86  # the mask is drawn a little large and brought to the size it has in the photos


def grown(shape):
    shape.polys = [([MASK + (p - MASK) * BIG for p in points], material, uvs) for points, material, uvs in shape.polys]
    return shape


def mask():
    m = lambda x, y, d: MASK + (x, y, -d)
    seal, black = Shape(), Shape()
    for c, r in (((0, -.006, -.012), (.061, .046, .034)), ((0, .022, -.006), (.036, .034, .026)), ((0, -.036, -.004), (.047, .027, .036)),
                 ((.029, -.012, -.007), (.032, .038, .026)), ((-.029, -.012, -.007), (.032, .038, .026))):
        seal.blob(m(*c), (r[0], r[1], r[2]))
    keep_soft("Seal", melted("Seal fine", grown(seal), .0022, 10), 1500, "seal", 1.6)
    for c, r in (((0, .006, .024), (.024, .028, .030)), ((0, -.012, .018), (.050, .030, .034)), ((.013, .018, .012), (.017, .028, .022)), ((-.013, .018, .012), (.017, .028, .022)), ((-.024, -.012, .030), (.029, .029, .029)),
                 ((.024, -.014, .028), (.026, .026, .028)), ((0, -.032, .014), (.034, .018, .030))):
        black.blob(m(*c), r)
    black.tube([m(0, .050, -.010), m(0, .034, .008), m(0, .014, .026), m(0, -.006, .036)], [.0120, .0165, .0200, .0210], "-", 14)
    keep_soft("Mask", melted("Mask fine", grown(black), .0018, 6), 2400, "rubber", 1.8)
    # The two grey cheeks of the nose piece.
    for side in (-1, 1):
        k = Shape()
        f = Frame(m(side * .0265, .0170, .0235), (side * .90, .30, -.62), (0, 1, .45))
        k.plate(lambda x, y, d: f.at(x, y, d - 4 * (x * x + y * y)), [(x * (1 + 9 * y), y) for x, y in outline(.0150, .0180, .0125, 6)], -.012, .0032, "seal", .0022, (.8, .5, .2))
        keep(grown(k), "Nose cheek", 1.7, 60)
    # The breathing valve, a little left of the middle as in the photo: a broad grey ring round a dark dome.
    k = Shape()
    f = Frame(m(-.025, -.015, .046), (-.50, -.10, -1))
    k.turned(f, [(.0275, -.014), (.0270, -.001), (.0258, .0010)], "rubber", 40)
    k.turned(f, [(.0236, -.004), (.0247, .0005), (.0250, .0055), (.0245, .0078), (.0230, .0093), (.0207, .0098), (.0158, .0091), (.0151, .0084), (.0147, .0060)], "valve", 48)
    k.turned(f, [(.0149, .0062), (.0146, .0075), (.0132, .0084), (.0097, .0092), (.0048, .0097)], "hard", 32)
    # The microphone's box on the front, its screws and red mark.
    f = Frame(m(.0060, -.004, .054), (.16, .10, -1), (.12, 1, 0))
    k.box(f, .0098, .0135, -.010, .0062, "hard", .002, .0016)
    k.box(f, .0074, .0050, .005, .0070, "steel", .0008, .0005, 0, .0068, "label")
    for x in (-.0062, .0062):
        k.bolt(f, x, .0068, .0070, .0016)
    k.turned(f, [(.0022, .005), (.0022, .0074), (.0012, .0078)], "red", 10, 0, -.0060)
    k.box(f, .0050, .0065, -.010, .0050, "hard", .0015, .0012, 0, -.0170)
    keep(grown(k), "Valve", 1.8)
    m = lambda x, y, d: MASK + np.array((x, y, -d)) * BIG
    straps(m)
    return m


def straps(m):
    for side in (-1, 1):
        k = Shape()
        plate = wrapped(cheek, facing(cheek, 131, side * 68, side * 10))
        for a, b, lift in ((m(side * .036, .015, .024), plate(side * .0175, .0115, .0050), .008), (m(side * .044, -.026, .020), plate(side * .0175, -.0100, .0050), .006)):
            out = [unit((side * .55, .05, -1)), unit((side * .85, 0, -.6)), unit((side * 1, 0, -.25))]
            middle = a * .5 + b * .5 + out[1] * lift
            k.band([a, middle, b], out, .0088, .0024, "web", 7)
            way = unit(b - a)
            # Webbing doubled back through a ladder buckle.
            for s in (-.0085, -.0030, .0025):
                g = Frame(middle + way * s + out[1] * .0024, out[1], way)
                k.cord([g.at(-.0094, 0, 0), g.at(-.005, 0, .0010), g.at(.005, 0, .0010), g.at(.0094, 0, 0)], .0022, "web", 7)
            g = Frame(middle + way * .0085 + out[1] * .0024, out[1], way)
            k.box(g, .0108, .0034, -.001, .0032, "hard", .001, .001)
            g = Frame(b, out[2], way)
            k.box(g, .0104, .0042, -.002, .0036, "metal", .0015, .001)
        keep(k, "Mask straps", 1.5)


def hoses(m):
    # From the mask's right side, round an elbow, into the connector on the chest, and on to the jet.
    k = Shape()
    start, unitf = m(.022, -.018, .036), Frame((.062, .655, -4.020), (.10, .10, -1), (.10, 1, -.06))
    top = unitf.at(0, .062, 0)
    k.tube([start, start + (.004, -.004, -.013), start + (.007, -.013, -.020)], [.0150, .0165, .0168], "rubber", 18)
    k.hose([start + (.004, -.006, -.014), start + (.012, -.018, -.026), top * .62 + start * .38 + (.004, .004, -.016), top + (0, .006, -.001)], .0160, "rubber", .0072, 16)
    keep(k, "Elbow", 1.4, 60)
    k = Shape()
    f = Frame(top, -unitf.y, unitf.n)
    k.turned(f, [(.0165, -.006), (.0215, -.005), (.0225, -.003), (.0225, .004), (.0212, .005), (.0212, .008), (.0228, .009), (.0228, .017), (.0215, .0185), (.0205, .024)], "seal", 28)
    # The connector: black body, the metal cartridge, and the black block under it.
    k.turned(Frame(unitf.at(0, .042, 0), -unitf.y, unitf.n), [(.0190, -.004), (.0208, -.002), (.0208, .050), (.0195, .0535), (.0170, .0560)], "hard", 28)
    k.box(unitf, .0170, .0230, -.002, .0215, "hard", .003, .002, 0, .012)
    k.box(unitf, .0115, .0170, .020, .0290, "steel", .0025, .0020, .004, .015, "label")
    for y in (.030, .0):
        k.bolt(unitf, -.0125, y, .0212, .0026)
    k.box(unitf, .0180, .0125, -.004, .0310, "hard", .004, .0025, .002, -.0155)
    k.box(unitf, .0182, .0008, .010, .0312, "blue", .0004, .0003, .002, -.0070)
    keep(k, "Connector", 1.4)
    k = Shape()
    end = unitf.at(0, -.012, 0)
    path = [end, unitf.at(0, -.045, .002), (.078, .560, -4.052), (.098, .470, -4.082), (.142, .392, -4.078), (.200, .330, -4.000), (.250, .275, -3.890), (.288, .228, -3.760)]
    line = k.hose(path, .0182, "hose", .0105, 14)
    keep(k, "Hose", 1.0, 75)
    # A cable winding loosely round the hose, and the wires at the mask.
    k = Shape()
    wind = []
    for i, p in enumerate(line[3:110:4]):
        way = unit(line[min(i * 4 + 7, len(line) - 1)] - p)
        x = unit(np.cross(way, (0, 0, 1)))
        a = i * .48 + 1.2
        wind.append(p + .0214 * (x * math.cos(a) + np.cross(way, x) * math.sin(a)))
    k.tube([unitf.at(-.018, .020, .012), unitf.at(-.026, -.004, .014)] + wind, .0026, "rubber", 5)
    box = Frame(m(.0060, -.004, .054), (.16, .10, -1), (.12, 1, 0))
    k.tube([box.at(0, -.022, -.002), box.at(-.003, -.036, .004), box.at(-.016, -.052, .002), unitf.at(-.016, .052, .018), unitf.at(-.018, .020, .012)], .0024, "rubber", 6)
    k.tube([box.at(.003, -.020, -.002), m(-.004, -.049, .056), m(-.034, -.053, .050), m(-.060, -.043, .026), (-.084, .762, -3.912), (-.090, .770, -3.893)], .0023, "rubber", 6)
    k.tube([(-.086, .764, -3.906), (-.096, .773, -3.880), (-.102, .774, -3.850)], .0036, "yellow", 8)
    k.tube([(-.101, .774, -3.854), (-.105, .768, -3.838), (-.106, .742, -3.826)], .0024, "rubber", 6)
    keep(k, "Wires", 1.0, 70)


def face():
    s = Shape()
    s.blob((0, .885, -3.850), (.076, .098, .092))
    s.blob((0, .806, -3.888), (.058, .050, .062))
    for side in (-1, 1):
        s.blob((side * .040, .838, -3.905), (.026, .030, .028))
        s.tube([(side * .058, .815, -3.812), (side * .034, .765, -3.848), (side * .012, .715, -3.885)], [.016, .015, .012], "-", 10)
    s.tube([(0, .700, -3.856), (0, .745, -3.838), (0, .80, -3.814), (0, .85, -3.806)], [.050, .058, .064, .066], "-", 18)
    s.blob((0, .890, -3.812), (.080, .098, .092))
    keep_soft("Skin", melted("Skin fine", s, .0045, 8), 1300, "skin", 1.1)
    # The black band under the chin.
    k = Shape()
    path = [(-.076, .772, -3.806), (-.074, .760, -3.862), (-.052, .748, -3.918), (0, .740, -3.940), (.052, .748, -3.918), (.074, .760, -3.862), (.076, .772, -3.806)]
    k.tube(path, [.008, .0095, .0105, .0115, .0105, .0095, .008], "leather", 10, .7)
    keep(k, "Chin band", 1.1, 80)


# --- Clothes ---

OPEN = .632  # how far down the suit is unzipped
throat = lambda y: max((y - OPEN) / .118, 0) ** .75 * .050


def crease(q):
    """Soft pinched folds, 0 to 1, that run on for a while and die out."""
    q = Vector(q)
    bend = q + noise.noise_vector(q * .6) * .9
    return max(1 - abs(noise.noise(bend)) * 3.2, 0) ** 1.6 * min(max(.5 + 1.3 * noise.noise(q * .45 + Vector((9, 4, 2))), 0), 1)


def fallen(which):
    """The cloth that pilot_cloth.py let fall, one step finer."""
    data = np.load(HERE / f"pilot_{which}.npz")
    points = data["points"].astype(float)
    if which == "suit":  # nothing pushes out through the vest or the open collar
        for p in points:
            x, y, z = p[0], p[2], -p[1]
            if .33 < y < .735 and abs(x) < .150:
                middle, w, d = chest(y, .0045)
                far = (abs(x / w) ** 2.5 + abs((z - middle) / d) ** 2.5) ** .4
                if far > 1:
                    p[0], p[1] = x / far, -(middle + (z - middle) / far)
        for side in (-1, 1):  # nor bunches up over the glove
            a, b = np.array(to_blender(mirrored(ELBOW, side))), np.array(to_blender(mirrored(WRIST, side)))
            way = b - a
            for p in points[points[:, 0] * side > .24]:
                t = (p - a).dot(way) / way.dot(way)
                if t > .62:
                    axis = a + way * min(t, 1.0)
                    far, most = np.linalg.norm(p - axis), np.interp(t, (.62, .85, 1), (.064, .0465, .0405))
                    if far > most:
                        points[np.where((points == p).all(1))[0][0]] = axis + (p - axis) * most / far
    mesh = bpy.data.meshes.new(which)
    mesh.from_pydata(points.tolist(), [], data["faces"].tolist())
    fine = modified(linked(which + " fine", mesh), ("SUBSURF", {"levels": 1, "render_levels": 1}))
    # Sharper folds across the limbs, where the simulated cloth lies too smoothly.
    limbs = [(to_blender(mirrored(a, s)), to_blender(mirrored(b, s))) for s in (-1, 1) for a, b in (((SHOULDER, ELBOW), (ELBOW, WRIST)) if which == "suit" else ((HIP, KNEE), (KNEE, ANKLE)))]
    moves = []
    for v in fine.data.vertices:
        a, b = min(limbs, key=lambda l: (v.co - l[0].lerp(l[1], min(max((v.co - l[0]).dot(l[1] - l[0]) / (l[1] - l[0]).length_squared, 0), 1))).length)
        way = (b - a).normalized()
        along = (v.co - a).dot(way)
        moves.append(v.normal * (.0046 * crease(v.co * 9 + way * along * 17) - .0015))
    for v, move in zip(fine.data.vertices, moves):
        v.co += move
    return fine


def clothes():
    keep_soft("Suit", fallen("suit"), 7000, "suit", .9)
    keep_soft("G-suit", fallen("legs"), 3600, "gsuit", .75)
    # Skin and the dark shirt in the open collar.
    k = Shape()
    for low, high, m in ((OPEN - .008, .685, "shirt"), (.685, .752, "skin")):
        k.rings([[on_chest(x * (throat(y) + .014), y, .0062).o for x in np.linspace(-1, 1, 11)] for y in np.linspace(low, high, 7)], m, closed=False, caps=False)
    keep(k, "Throat", 1.0, 80)
    # The collar: two soft flaps folded open, their zip's teeth along the edge.
    k, teeth = Shape(), Shape()
    for side in (-1, 1):
        heights = np.linspace(OPEN, .738, 8)
        points = [on_chest(side * (throat(y) + .017), y, .008 + .004 * math.sin(9 * i + side)).o for i, y in enumerate(heights)]
        outs = [on_chest(side * (throat(y) + .017), y).n + np.array((side * -.25, .1, 0)) for y in heights]
        points += [mirrored(p, side) for p in ((.079, .758, -3.880), (.080, .768, -3.835), (.055, .776, -3.776), (0, .780, -3.757))]
        outs += [mirrored(p, side) for p in ((.9, .55, -.4), (1, .6, .05), (.6, .6, .8), (0, .6, 1))]
        k.band(points, outs, [.008, .014, .017, .019, .020, .021, .021, .021, .021, .020, .020, .020], [.007, .008, .009, .009, .009, .009, .009, .009, .009, .009, .009, .009], "suit", 4, True)
        line = smooth_path([on_chest(side * (throat(y) + .0005), y, .0125).o for y in np.linspace(OPEN - .012, .728, 9)], 6)
        far = np.concatenate(([0], np.cumsum([np.linalg.norm(b - a) for a, b in zip(line, line[1:])])))
        teeth.band(line[::6], [on_chest(0, .68).n] * len(line[::6]), .0045, .0012, "web", 5)
        for s in np.arange(.002, far[-1], .0046):
            p = np.array([np.interp(s, far, [q[i] for q in line]) for i in range(3)])
            way = unit(np.array([np.interp(s + .002, far, [q[i] for q in line]) for i in range(3)]) - p + 1e-9)
            teeth.box(Frame(p + on_chest(0, .68).n * .001, on_chest(0, .68).n, way), .0026, .0011, 0, .0022, "brass", .0004, .0004)
    keep(k, "Collar", 1.0, 70)
    keep(teeth, "Zip", 1.0)
    # The vest.
    k = Shape()
    heights = np.linspace(.335, .632, 20)
    rows = [chest_ring(y, float(np.interp(y, (.335, .345, .39, .44, .50, .60, .622, .632), (.001, .0115, .0125, .0115, .012, .010, .008, -.002))), 56) for y in heights]
    for row in rows[1:-1]:  # drawn in at the waist and under the straps
        for i, p in enumerate(row):
            out = unit(p - (0, p[1], -3.90))
            row[i] = p + out * (.0055 * crease(p * (1.0, 2.4, 1.0) * 9) - .001)
    k.rings(rows, "vest", caps=False)
    for x, y, w, h, deep in ((-.092, .400, .042, .038, .022), (.080, .400, .034, .036, .024), (-.044, .486, .030, .030, .015)):
        f = on_chest(x, y, .009)
        k.plate(lambda a, b, d: f.at(a, b, d + .004 * (1 - (a / w) ** 2) * (d > .005)), outline(w, h, .008), -.014, deep, "vest", .006, (.8, .4))
        k.box(f, w + .002, h * .34, deep - .008, deep + .0050, "vest", .004, .002, 0, h * .70)
        k.turned(f, [(.0052, deep + .004), (.0052, deep + .0065), (.0038, deep + .0075)], "snap", 12, 0, h * .52)
    # The zip down its middle.
    ys = np.linspace(.345, .622, 7)
    k.band([on_chest(0, y, .0125).o for y in ys], [on_chest(0, y).n for y in ys], .010, .0030, "web", 4)
    k.band([on_chest(0, y, .0145).o for y in ys], [on_chest(0, y).n for y in ys], .0028, .0025, "brass", 4)
    keep(k, "Vest", .9)
    # The life preserver's flat pads, over the shoulders and down the chest, with bright tape.
    k = Shape()
    for side in (-1, 1):
        points = [mirrored(p, side) for p in ((.018, .772, -3.752), (.070, .762, -3.778), (.106, .742, -3.835), (.114, .712, -3.905))]
        outs = [mirrored(p, side) for p in ((0, .5, 1), (.5, .8, .6), (.35, 1, -.1), (.25, .8, -.8))]
        ys = (.655, .595, .535, .480)
        points += [on_chest(side * .100, y, .012).o for y in ys]
        outs += [on_chest(side * .090, y).n for y in ys]
        k.band(points, outs, [.020, .029, .033, .035, .037, .038, .038, .034], [.016, .020, .021, .021, .021, .022, .022, .018], "pouch", 5, True, "web")
        line, faces, some = smooth_path(points, 5), smooth_path(outs, 5), slice(22, 33)
        k.band([p + unit(n) * .0214 for p, n in zip(line[some], faces[some])], faces[some], .0185, .0014, "tape", 1)
    keep(k, "Life preserver", 1.1, 50)


def harness():
    for side in (-1, 1):
        k = Shape()
        x = side * .142
        f = on_chest(x, .628, .021)
        f = Frame(f.o, f.n * .6 + np.array((0, .1, -1)) * .4, (side * .12, 1, 0))
        # The seat's strap, over the shoulder into the fitting.
        k.band([mirrored(p, side) for p in ((.085, .800, -3.692), (.118, .757, -3.765), (.136, .733, -3.842), (.143, .703, -3.918))] + [f.at(0, .030, .006), f.at(0, .012, .006)],
               [(0, .6, -.8), (0, 1, -.1), (side * .2, 1, -.1), (side * .3, .7, -.7), f.n, f.n], .0205, .0026, "belt", 5)
        # The fitting: a frame with ears, a roller, bolts, and the release lever's cover.
        k.box(f, .0225, .0060, .0, .0110, "metal", .003, .0025, 0, .020)
        for s in (-1, 1):
            k.plate(lambda a, b, d: f.at(a + s * .0215, b, d), outline(.0058, .0245, .005, 4), -.002, .0125, "metal", .0025)
            for y in (-.014, .012):
                k.turned(f, [(.0050, .011), (.0050, .0150), (.0042, .0160), (.0026, .0160), (.0024, .0130)], "steel", 6 if y > 0 else 14, s * .0215, y)
        roller = Frame(f.at(-.017, -.004, .0055), f.x, f.y)
        k.turned(roller, [(.0085, 0), (.0085, .034), (.0070, .035)], "metal", 18)
        k.box(f, .0170, .0190, -.002, .0060, "hard", .003, .0015, 0, -.030)
        k.box(f, .0125, .0125, .0055, .0070, "steel", .0015, .0005, 0, -.031, "label")
        # From there down past the life preserver to the lap.
        ys = (.560, .500, .430, .350)
        k.band([f.at(0, -.040, 0)] + [on_chest(side * v, y, d).o for v, y, d in zip((.143, .140, .136, .126), ys, (.020, .018, .016, .013))], [f.n] + [on_chest(side * .130, y).n for y in ys], .0205, .0026, "harness", 5)
        # Across the lap.
        lap = [mirrored(p, side) for p in ((.206, .225, -3.950), (.180, .322, -4.030), (.104, .356, -4.098), (.022, .330, -4.112))]
        k.band(lap, [(side, .3, -.2), (side * .7, .8, -.4), (0, 1, -.5), (0, .8, -.7)], .0215, .0028, "belt", 6)
        g = Frame(mirrored((.150, .348, -4.066), side), (side * .4, 1, -.45), (0, 0, -1))
        k.box(g, .0250, .0230, -.006, .0060, "metal", .004, .0025)
        k.box(g, .0160, .0140, .005, .0110, "metal", .003, .0025, 0, .002)
        k.bolt(g, .0190, -.0160, .0062, .0035)
        k.bolt(g, -.0190, -.0160, .0062, .0035)
        keep(k, "Harness", 1.1)
    k = Shape()
    f = Frame((0, .330, -4.114), (0, .8, -.7), (0, 1, 0))
    k.box(f, .0270, .0205, 0, .0095, "metal", .005, .0025)
    k.box(f, .0140, .0115, .009, .0135, "hard", .003, .002)
    xs = np.linspace(-.108, .108, 9)
    k.band([on_chest(x, .532, .0335 if abs(x) > .05 else .017).o for x in xs], [on_chest(x, .532).n for x in xs], .0140, .0024, "harness", 4)
    f = on_chest(0, .532, .0190)
    k.box(f, .0250, .0185, 0, .0050, "metal", .004, .002)
    k.box(f, .0165, .0110, .0045, .0085, "metal", .003, .002)
    k.box(f, .0040, .0165, .0045, .0105, "steel", .0015, .001, -.0195)
    keep(k, "Buckles", 1.1)


# --- Hands, legs, boots ---

def hand(side):
    """A gloved fist round the stick or throttle."""
    wrist, palm = mirrored(WRIST, side), mirrored((.354, .334, -4.200), side)
    way = unit(palm - wrist)
    s = Shape()
    s.tube([wrist - way * .030, wrist, wrist + way * .030], [.0335, .0320, .0305], "-", 14)
    s.blob(palm - way * .012 + (side * .004, .002, 0), (.026, .040, .047))
    for i in range(4):
        y = palm[1] + .027 - i * .0205
        long = (1, 1.06, 1, .86)[i]
        knuckle = np.array((palm[0] + side * .020, y + .004, palm[2] - .022))
        s.tube([knuckle + (0, 0, .020), knuckle + (side * .004, 0, -.014 * long), knuckle + (-side * .010, -.003, -.039 * long), knuckle + (-side * .036, -.005, -.041 * long), knuckle + (-side * .047, -.006, -.020)],
               [.0118, .0112, .0106, .0100, .0088], "-", 10)
    s.tube([palm + (-side * .004, .024, .014), palm + (-side * .022, .040, -.010), palm + (-side * .024, .046, -.040)], [.0165, .0132, .0108], "-", 10)
    keep_soft(f"Glove {side}", melted("Glove fine", s, .0026, 3), 1100, "glove", .9)
    k = Shape()
    k.tube([wrist - way * .014, wrist - way * .010, wrist - way * .001, wrist + way * .003], [.0385, .0425, .0425, .0375], "suit", 12)  # the sleeve's hem
    k.band([wrist + way * .013 + .0335 * np.array((math.cos(a), math.sin(a), 0)) for a in np.linspace(0, 2 * math.pi, 11)], [(math.cos(a), math.sin(a), 0) for a in np.linspace(0, 2 * math.pi, 11)], .0085, .0022, "web", 2)
    k.tube([(side * .350, .210, -4.235), (side * .349, .28, -4.236), (side * .345, .368, -4.240)], [.024, .016, .017], "hard", 10)
    keep(k, "Cuff", .7)


def leg(side):
    hip, knee, ankle = (mirrored(p, side) for p in (HIP, KNEE, ANKLE))
    along = unit(knee - hip)
    up = np.array((0, 1, 0)) - along * along[1]
    f = Frame(hip * .42 + knee * .58 + up * .079, up, along)
    k = Shape()
    if side > 0:  # maps under a clear cover
        k.box(f, .040, .060, -.010, .0070, "hard", .006, .002)
        for y in (.030, -.027):
            k.box(f, .034, .025, .006, .0078, "map", .002, .0004, 0, y)
        for y in (-.045, .045):
            k.band([f.at(x, y, d) for x, d in ((-.072, -.034), (-.050, -.004), (0, .0085), (.050, -.004), (.072, -.034))], [f.n - f.x * .8, f.n - f.x * .5, f.n, f.n + f.x * .5, f.n + f.x * .8], .009, .002, "web", 4)
    else:
        k.box(f, .036, .054, -.014, .0110, "gsuit", .008, .005)
        k.box(f, .038, .018, .004, .0145, "gsuit", .004, .002, 0, .042)
        k.band([f.at(-.022, y, .0112) for y in (-.045, 0, .022)], [f.n] * 3, .003, .002, "brass", 3)
    keep(k, "Thigh", .8)
    s = Shape()
    toe, heel = np.array((side * .184, .050, -4.700)), np.array((side * .175, -.078, -4.612))
    s.tube([ankle + (0, .065, .034), ankle + (0, .010, .006), heel * .75 + ankle * .25], [.050, .047, .044], "-", 14)
    s.tube([heel + (0, .004, .010), heel * .6 + toe * .4 + (0, .016, .016), heel * .2 + toe * .8 + (0, .008, .010), toe], [.038, .044, .042, .030], "-", 14, .85)
    keep_soft(f"Boot {side}", melted("Boot fine", s, .0055, 3), 420, "boot", .5)


def shapes():
    helmet()
    shield()
    hoses(mask())
    face()
    clothes()
    harness()
    for side in (-1, 1):
        hand(side)
        leg(side)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pilot_paint.materials()
    shapes()
    count = lambda things: sum(len(p.vertices) - 2 for t in things for p in t.data.polygons)
    parts = {}
    for t in LOW:
        parts[t.name.split(".")[0]] = parts.get(t.name.split(".")[0], 0) + count([t])
    print("PILOT", count(LOW), "triangles", dict(sorted(parts.items(), key=lambda i: -i[1])))
    if sys.argv[-1] == "shapes":
        for thing in HIGH.values():
            bpy.data.objects.remove(thing)
    else:
        pilot_paint.bake(LOW, HIGH)
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "pilot.blend"), compress=True, relative_remap=True)
