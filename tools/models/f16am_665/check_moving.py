"""Moves every part of f16am_665.blend through its whole travel and reports what cuts into what.

Run: blender -b f16am_665.blend --python-exit-code 1 --python check_moving.py
"""
import math

import bpy
from mathutils import Matrix
from mathutils.bvhtree import BVHTree

SKIN = ["Body", "BodyEnd", "IntakeOutside", "IntakeDuct", "EngineFace", "PylonTankRight", "PylonTankLeft", "FuelTankRight", "FuelTankLeft", "PylonInnerRight", "PylonInnerLeft", "BellyAerial"]
# Part: (the angles at both ends of its travel, what it must stay clear of). Angles as moving_parts.gd uses them.
SURFACES = {
    "Flap": ((-12, 32), ["WingBox", "WingOuter", "Body", "PylonTank", "PylonInner"]), "LeadingEdge": ((-25, 0), ["WingBox", "WingOuter", "Body", "TipRail", "PylonTank", "PylonInner"]),
    "Stabiliser": ((-16, 16), ["Body", "AirBrakeUpper", "AirBrakeLower"]), "AirBrakeUpper": ((-60, 0), ["Body", "NozzleRing", "NozzlePetals", "Stabiliser", "ChuteFairing"]),
    "AirBrakeLower": ((0, 60), ["Body", "NozzleRing", "NozzlePetals", "Stabiliser", "VentralFin"]), "Rudder": ((-20, 20), ["Fin", "FinFoot", "FinTip", "ChuteFairing"])}
scene = bpy.context.scene
objects = bpy.data.objects


def tree(name):
    thing = objects[name]
    place = thing.matrix_world
    return BVHTree.FromPolygons([place @ v.co for v in thing.data.vertices], [tuple(p.vertices) for p in thing.data.polygons], epsilon=0)


def end(name, side):
    return name if name in objects else name + side


TOUCH = 12  # crossing faces that only mean a hinge or an axle in its bearing
JOINED = {("NoseFork", "NoseWheel"), ("MainHubRight", "MainWheelRight")}
# Gear: against the jet, and against each other, at every second step.
still = {n: tree(n) for n in SKIN}
bays = {n: tree(n) for n in ("NoseBay", "MainBayRight", "MainBayLeft")}
moving = [o.name for o in bpy.data.collections["Landing Gear"].objects if o.name[:7] not in ("NoseBay", "MainBay")]
nose = [n for n in moving if n.startswith("Nose")]
# Right and left are mirror images, so the right side stands for both, except that the two sides must miss each other.
right = [n for n in moving if "Right" in n]
family = lambda n: "door" if "Door" in n else "wheel" if "Wheel" in n else "leg"
seen = {}
for frame in range(0, scene.frame_end + 1, 2):
    scene.frame_set(frame)
    now = {n: tree(n) for n in moving}
    pairs = [(a, s) for a in nose + right for s in still] + [(a, b) for a in nose for b in ("NoseBay",)] + [(a, "MainBayRight") for a in right]
    pairs += [(a, b) for group in (nose, right) for i, a in enumerate(group) for b in group[i + 1:] if family(a) != family(b)] + [(a, b) for a in right for b in moving if "Left" in b]
    for a, b in pairs:
        hits = now[a].overlap(still.get(b) or bays.get(b) or now[b])
        if len(hits) > TOUCH and (a, b) not in JOINED:
            seen.setdefault((a, b), []).append((frame, len(hits)))
for (a, b), when in seen.items():
    print("GEAR", a, "/", b, " ".join(f"{f}:{n}" for f, n in when))
scene.frame_set(scene.frame_end)
low = {n: min((objects[n].matrix_world @ v.co).z for v in objects[n].data.vertices) for n in ("NoseWheel", "MainWheelRight", "MainWheelLeft")}
print("WHEELS down to", {k: round(v, 3) for k, v in low.items()})
scene.frame_set(0)
for n in ("NoseWheel", "MainWheelRight"):
    points = [objects[n].matrix_world @ v.co for v in objects[n].data.vertices]
    print("FOLDED", n, "lowest", round(min(p.z for p in points), 3), "widest", round(max(abs(p.x) for p in points), 3))
for name, (angles, near) in SURFACES.items():
    for side in ("Right",) if name != "Rudder" else ("",):
        thing = objects[name + side]
        rest = thing.matrix_basis.copy()
        for n in near:
            other = tree(end(n, "Right"))
            base = len(tree(thing.name).overlap(other))
            for angle in (angles[0], angles[0] / 2, angles[1] / 2, angles[1]):
                thing.matrix_basis = rest @ Matrix.Rotation(math.radians(angle), 4, "X")
                bpy.context.view_layer.update()
                hits = len(tree(thing.name).overlap(other))
                if hits > base + TOUCH:
                    print("SURFACE", thing.name, angle, "/", n, hits, "at rest", base)
            thing.matrix_basis = rest
            bpy.context.view_layer.update()
print("CHECKED")
