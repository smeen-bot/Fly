"""What hangs under the F-16AM #665: pylons with missile rails, two optional fuel tanks, and named points where things attach."""
import math

import bpy
import numpy as np

import exterior
import gear
from mesh import Part, pair, to_blender

# Name: right-hand place. The first five and the pod are where the game hangs its weapons today.
POINTS = {
    "MountTip": (4.89, 0, 1.9), "MountOuter": (3.9, -.405, 1.5), "MountInner": (2.9, -.312, 1.0), "MountTank": (1.8, -.33, 1.05), "MountPod": (.62, -1.02, -1.2),
    "MountCentre": (0, -1.0, .45), "Muzzle": (-.60, .17, -3.42), "Exhaust": (0, .02, 7.09), "DragChute": (0, .98, 7.17), "PilotEye": (0, .88, -3.90),
    "LightIntake": (exterior.DUCT_WIDE(-3.2) + .012, -.62, -3.2), "LightTail": (0, 1.0, 7.19), "LightFin": (0, 3.39, 6.45), "WheelNose": (0, -1.8, -2.84),
    "WheelMain": (1.185, -1.8, 1.16)}


def loft(slices, x, sides=20):
    """A smooth upright shape from slices (height, front, back, half width), pointed at the front and rear."""
    rings = []
    for y, a, b, half in slices:
        ring = []
        for t in np.linspace(0, 2 * math.pi, sides, endpoint=False):
            along = -math.cos(t)
            ring.append((x + half * math.copysign(abs(math.sin(t)) ** .7, math.sin(t)), y, (a + b) / 2 + (b - a) / 2 * along))
        rings.append(ring)
    part = Part([p for ring in rings for p in ring])
    for i in range(len(rings) - 1):
        part.faces += [(i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j) for j in range(sides)]
    part.faces += [tuple(range(sides)), tuple(range((len(rings) - 1) * sides, len(rings) * sides))]
    return part


def under_wing(x):
    """Just inside the wing's lower skin, where it is thickest."""
    chord = exterior.wing_chord(x)
    return chord * exterior.foil(.35, .04, .006)[1] + .025


def rail(x, front, back, low=-.314):
    """The launcher that a missile hangs from: a long box with a pointed nose and a groove along its foot."""
    rows, zs = [], [front, front + .10, front + .28, back - .12, back]
    for w, h in ((.006, .008), (.030, .026), (.043, .038), (.043, .038), (.030, .026)):
        rows.append(np.array([[x + a * w, low + .040 + b * h] for a, b in ((-1, .7), (-.7, 1), (.7, 1), (1, .7), (1, -.8), (.45, -1), (.42, -.55), (-.42, -.55), (-.45, -1), (-1, -.8))]))
    part = exterior.rings_to_part(rows, zs, closed=True)
    part.faces += [tuple(range(10)), tuple(range(40, 50))]
    return part


def tank(x, y=-.77, r=.33):
    """The big tank under the wing; its length and height were measured on photo _1.jpg."""
    shape = [(-3.22, .006), (-3.17, .035), (-3.0, .098), (-2.7, .180), (-2.35, .247), (-1.95, .295), (-1.5, .323), (-1.0, r), (.15, r), (.6, .318), (1.05, .275), (1.45, .205), (1.8, .115), (2.0, .045), (2.05, .008)]
    ring = lambda q: np.array([[x + q * math.sin(a), y + q * math.cos(a)] for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)])
    part = exterior.rings_to_part([ring(q) for _, q in shape], [z for z, _ in shape], closed=True)
    neck = loft([(y + r * .93, -.45, 1.45, .085), (y + r + .03, -.40, 1.55, .060), (-.334, -.30, 1.65, .055)], x)
    seams = Part()
    for z in (-1.0, .15):
        seams = seams.joined(exterior.rings_to_part([ring(r + .0012)] * 2, [z - .005, z + .005], closed=True))
    cap = exterior.rings_to_part([ring(q + .001) for _, q in shape[:2]], [z - .002 for z, _ in shape[:2]], closed=True)
    return part.joined(neck), seams.joined(cap)


def build():
    for name, x, slices, launcher in (
            ("PylonOuter", 3.9, [(-.245, 1.15, 2.60, .034), (-.20, 1.34, 2.62, .040), (-.11, 1.70, 2.58, .040), (None, 1.75, 2.30, .040)], (.25, 2.85)),
            ("PylonInner", 2.9, [(-.245, .32, 2.05, .046), (-.21, .52, 2.12, .055), (-.12, 1.0, 2.15, .055), (None, 1.05, 2.15, .055)], (-.25, 2.35))):
        slices = [(under_wing(x) if y is None else y, *rest) for y, *rest in slices]
        pair(name, loft(slices, x).joined(rail(x, *launcher)), "External Stores", "paint", smooth=35)
    x = 1.8
    pair("PylonTank", loft([(-.334, -.55, 1.90, .055), (-.245, -.40, 1.98, .062), (-.12, .22, 2.0, .062), (under_wing(x), .28, 2.0, .062)], x), "External Stores", "paint", smooth=35)
    body, seams = tank(x)
    pair("FuelTank", body, "External Stores", "paint", smooth=35)
    pair("FuelTankSeams", seams, "External Stores", "seal", smooth=60)
    for thing in bpy.data.collections["External Stores"].objects:
        if thing.name.startswith("FuelTank"):
            thing["optional"] = True  # shown only when asked for; the game's loadouts do not have them
    for name, at in POINTS.items():
        for side, end in ((1, "Right"), (-1, "Left")) if at[0] > .1 else ((1, ""),):
            point = bpy.data.objects.new(name + end, None)
            point.empty_display_size = .1
            point.location = to_blender((at[0] * side, at[1], at[2]))
            bpy.data.collections["Collision and Export Helpers"].objects.link(point)
