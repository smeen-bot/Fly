"""Where every painted face of the Gripen lies on its two texture sheets, and the lines of its wing that both the shape and the paint need.

It sets up layout.py of the F-16AM, so import this first. No Blender is needed for that: gripen_paint.py uses it too."""
import sys
from pathlib import Path

import numpy as np

sys.path.append(str(Path(__file__).resolve().parent.parent / "f16am_665"))
import layout

MIDDLE_S = 8.2  # the aircraft's middle, 0.85 m ahead of the main wheels

# --- The wing seen from above ---

ROOT, STRAKE, KINK, TOOTH, TIP = .86, 1.13, 1.18, 2.93, 4.02
SPLIT = 2.54  # between the two elevons


def leading_edge(x, outer=False):
    if x < STRAKE:
        return 6.12 + (x - ROOT) * (6.66 - 6.12) / (STRAKE - ROOT)
    return 8.73 + (x - 2.95) * 1.40 if outer else 6.66 + (x - STRAKE) * 1.296


def trailing_edge(x):
    return 11.50 - (x - KINK) * .059 if x > KINK else 11.50 + (KINK - x) * .76


def hinge_line(x):
    return 10.66 + .083 * x


def droop_line(x, outer=False):
    """Where the leading-edge flap ends."""
    return leading_edge(x, outer) + float(np.interp(x, *(([TOOTH, TIP], [.62, .36]) if outer else ([1.3, TOOTH], [.30, .36]))))


# --- The sheets ---

layout.SHEETS = {"body": (4096, 270.0), "tail": (2048, 340.0)}
layout.METAL = {"NozzleRing": 0, "NozzlePetals": 1, "NozzleSeals": 2, "NozzleInside": 3, "NozzleLip": 2, "Pitot": 2, "AoaVane": 2, "ChinProbe": 2, "FinProbe": 2}
layout.ENGINE = {0: (13.40 - MIDDLE_S, 13.48 - MIDDLE_S), 1: (13.44 - MIDDLE_S, 14.10 - MIDDLE_S), 3: (12.5 - MIDDLE_S, 14.08 - MIDDLE_S)}
layout.PETALS, layout.ENGINE_Y = 12, 0
layout.ROOT = .845
layout.SHARED = ("rail", "actuator")
layout.METAL_AT = (1310, 40, 640, 340)
Z0, WING_Z, CANARD_Z, RAIL_Z, FIN_Z, POD_Z, COWL_Z = (s - MIDDLE_S for s in (-.05, 6.10, 4.40, 8.68, 9.50, 11.34, 4.03))
layout.REGIONS = {
    "side_left": ("body", 8, 8, "z", "-y", Z0, -1.2), "side_right": ("body", 8, 529, "z", "-y", Z0, -1.2),
    "top": ("body", 8, 1050, "z", "x", Z0, -1.0), "bottom": ("body", 8, 1598, "z", "x", Z0, -1.0),
    "wing_top_right": ("body", 8, 2146, "x", "z", .84, WING_Z), "wing_top_left": ("body", 908, 2146, "-x", "z", .84, WING_Z),
    "wing_bottom_right": ("body", 1808, 2146, "x", "z", .84, WING_Z), "wing_bottom_left": ("body", 2708, 2146, "-x", "z", .84, WING_Z),
    "canard_top_right": ("body", 3700, 8, "x", "z", .97, CANARD_Z), "canard_top_left": ("body", 3700, 712, "-x", "z", .97, CANARD_Z),
    "canard_bottom_right": ("body", 3700, 1416, "x", "z", .97, CANARD_Z), "canard_bottom_left": ("body", 3700, 2146, "-x", "z", .97, CANARD_Z),
    "rail_out": ("body", 8, 3650, "z", "-y", RAIL_Z, -.05), "rail_in": ("body", 960, 3650, "z", "-y", RAIL_Z, -.05),
    "rail_top": ("body", 1912, 3650, "z", "x", RAIL_Z, 4.07), "rail_bottom": ("body", 2864, 3650, "z", "x", RAIL_Z, 4.07),
    "actuator_top": ("body", 8, 3710, "z", "x", 9.2 - MIDDLE_S, 1.0), "actuator_bottom": ("body", 660, 3710, "z", "x", 8.3 - MIDDLE_S, 1.0),
    # The cowls run into the body, so they have a place of their own.
    "cowl_side_left": ("body", 8, 3790, "z", "-y", COWL_Z, -.66), "cowl_side_right": ("body", 560, 3790, "z", "-y", COWL_Z, -.66),
    "cowl_top_right": ("body", 1112, 3790, "z", "x", COWL_Z, .50), "cowl_top_left": ("body", 1664, 3790, "z", "-x", COWL_Z, .50),
    "cowl_bottom_right": ("body", 1112, 3930, "z", "x", COWL_Z, .50), "cowl_bottom_left": ("body", 1664, 3930, "z", "-x", COWL_Z, .50),
    "fin_left": ("tail", 8, 8, "z", "-y", FIN_Z, -2.67), "fin_right": ("tail", 8, 790, "z", "-y", FIN_Z, -2.67),
    "pod_left": ("tail", 8, 1572, "z", "-y", POD_Z, -2.29), "pod_right": ("tail", 8, 1672, "z", "-y", POD_Z, -2.29)}

BODY = ("Body", "IntakeCowl", "TailShelf", "GunFairing", "AirBrake", "AirBrakeFairing", "CanardPivot")
WING = ("WingRoot", "WingBox", "WingOuter", "LeadingEdgeInner", "LeadingEdgeOuter", "ElevonInner", "ElevonOuter", "TipWeb")
FIN = ("Fin", "FinFoot", "FinHead", "FinTip", "Rudder")
covers = {}  # region: everything painted there, to find what lies under something else


def place(name, normal, centre):
    """The region for a face, looked at on its own."""
    side, out = ("right", 1) if centre[0] > 0 else ("left", -1)
    base = name.removesuffix("Right").removesuffix("Left")
    if base in BODY:
        facing = normal[0] * out
        if abs(normal[2]) > .92 or (base in ("AirBrake", "IntakeCowl") and facing < -.3):
            return None
        level = ("top" if normal[1] > 0 else "bottom") if abs(normal[1]) > .72 else "side"
        if base == "IntakeCowl":
            return f"cowl_{level}_{side}"
        return level if level != "side" else "side_" + side
    level = "top" if normal[1] > 0 else "bottom"
    if base in WING:
        return f"wing_{level}_{side}"
    if base == "Canard":
        return f"canard_{level}_{side}"
    if base == "TipLauncher":
        if abs(normal[1]) > .7:
            return "rail_" + level
        return "rail_out" if normal[0] * out > 0 else "rail_in"
    if base in ("ActuatorUpper", "ActuatorLower"):
        return "actuator_top" if base.endswith("Upper") else "actuator_bottom"
    if base in FIN:
        return "fin_" + ("right" if normal[0] > 0 else "left")
    if base == "FinPod":
        return "pod_" + side
    return None


def towards(region):
    """The way from which a region is seen, in the game's axes; none for those where nothing lies under anything."""
    if region.startswith("side_"):
        return (1 if region.endswith("right") else -1, 0, 0)
    if region in ("top", "bottom") or region.startswith("wing"):
        return (0, 1 if "top" in region else -1, 0)
    return None


def find_covers(objects):
    from mathutils.bvhtree import BVHTree
    found = {}
    for thing in objects:
        mesh = thing.data
        if mesh.materials[0].name != "paint":
            continue
        turn = thing.matrix_world.to_3x3()
        points = np.array([(p.x, p.z, -p.y) for p in (thing.matrix_world @ v.co for v in mesh.vertices)])
        for face in mesh.polygons:
            n = turn @ face.normal
            corners = points[list(face.vertices)]
            region = place(thing.name, (n.x, n.z, -n.y), corners.mean(0))
            if region and towards(region):
                found.setdefault(region, []).append(corners.tolist())
    for region, faces in found.items():
        points = [p for f in faces for p in f]
        ends = np.cumsum([0] + [len(f) for f in faces])
        covers[region] = BVHTree.FromPolygons(points, [tuple(range(a, b)) for a, b in zip(ends, ends[1:])])


def region_of(name, normal, corners):
    """As place(), but a face wholly under another one that is painted on the same spot goes where it is seen from above or below, or nowhere."""
    middle = corners.mean(0)
    starts = [middle, *(corners * .9 + middle * .1)]

    def hidden(region):
        way = towards(region)
        return way and all(covers[region].ray_cast(tuple(p + np.array(way) * .004), way)[0] is not None for p in starts)
    region = place(name, normal, middle)
    if region and hidden(region):
        region = None if not region.startswith("side") or abs(normal[1]) < .1 else "top" if normal[1] > 0 else "bottom"
        if region and hidden(region):
            return None
    return region


def lay_out(objects, out):
    find_covers(objects)
    layout.lay_out(objects, out)


layout.region_of = region_of
