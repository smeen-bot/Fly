"""Where every painted face lies on the two texture sheets. Run inside Blender by build.py.

Faces are laid flat from the side, above or below at one scale, so paint.py can work in metres on the jet itself."""
import math

import numpy as np

SHEETS = {"body": (4096, 260.0), "tail": (2048, 340.0)}  # pixels, pixels per metre
BODY = {"Body", "IntakeOutside", "IntakeDiverter", "BodyEnd", "AirBrake", "NoseDoor", "MainDoor", "LegDoor"}
WING = {"WingBox", "WingOuter", "LeadingEdge", "Flap"}
METAL = {"NozzleRing": 0, "NozzlePetals": 1, "NozzleSeals": 2, "NozzleInside": 3, "NozzleLip": 2, "Pitot": 2, "AoaProbe": 2}
Z0 = -7.52
# Name: sheet, left and top in pixels, which axis runs right and which runs down, the smallest value of each, and signs.
REGIONS = {
    "side_left": ("body", 8, 8, "z", "-y", Z0, -1.0), "side_right": ("body", 8, 548, "z", "-y", Z0, -1.0),
    "top": ("body", 8, 1088, "z", "x", Z0, -1.45), "bottom": ("body", 8, 1856, "z", "x", Z0, -1.45),
    "wing_top_right": ("body", 8, 2624, "x", "z", 1.0, -.95), "wing_top_left": ("body", 988, 2624, "-x", "z", 1.0, -.95),
    "wing_bottom_right": ("body", 1968, 2624, "x", "z", 1.0, -.95), "wing_bottom_left": ("body", 2948, 2624, "-x", "z", 1.0, -.95),
    "stab_top_right": ("body", 8, 3644, "z", "x", 4.2, 1.08), "stab_top_left": ("body", 768, 3644, "z", "-x", 4.2, 1.08),
    "stab_bottom_right": ("body", 1528, 3644, "z", "x", 4.2, 1.08), "stab_bottom_left": ("body", 2288, 3644, "z", "-x", 4.2, 1.08),
    "ventral_out": ("body", 3018, 3664, "z", "-y", 2.7, .62), "ventral_in": ("body", 3018, 3876, "z", "-y", 2.7, .62),
    "rail_out": ("body", 3400, 3664, "z", "-y", .5, -.07), "rail_in": ("body", 3400, 3712, "z", "-y", .5, -.07),
    "rail_top": ("body", 3400, 3760, "z", "x", .5, 4.55), "rail_bottom": ("body", 3400, 3840, "z", "x", .5, 4.55),
    "fin_left": ("tail", 8, 8, "z", "-y", 3.74, -3.40), "fin_right": ("tail", 8, 808, "z", "-y", 3.74, -3.40),
    "fairing_left": ("tail", 8, 1608, "z", "-y", 1.98, -1.25), "fairing_right": ("tail", 8, 1828, "z", "-y", 1.98, -1.25)}
SMALL_TILE = .7                                   # metres that one repeat of the small parts' paint covers
LOOKS = (*SHEETS, "small")
ROOT = 1.01                                       # metres from the middle; what is nearer on a wing's piece is inside the body
SHARED = ("rail", "ventral")                      # one place for both sides of the jet
ENGINE = {0: (5.88, 6.32), 1: (6.25, 7.10), 3: (5.2, 7.1)}  # where each strip of bare metal starts and ends along the engine
PETALS, ENGINE_Y = 15, .02
METAL_AT = (1300, 40, 640, 340)                   # tail sheet: left, top, width, height of each of four strips


def value(p, axis):
    sign = -1 if axis[0] == "-" else 1
    return sign * p[..., "xyz".index(axis[-1])]


def region_of(name, normal, corners):
    centre = corners.mean(0)
    side = "right" if centre[0] > 0 else "left"
    base = name.removesuffix("Right").removesuffix("Left")
    if base == "IntakeDiverter":
        return None
    if base in BODY or base.startswith("AirBrake"):
        if abs(normal[2]) > .92 or (base == "IntakeOutside" and normal[1] > .3):
            return None
        if abs(normal[1]) > .72:
            return "top" if normal[1] > 0 else "bottom"
        return "side_" + side
    if base in WING:
        return f"wing_{'top' if normal[1] > 0 else 'bottom'}_{side}"
    if base == "Stabiliser":
        return f"stab_{'top' if normal[1] > 0 else 'bottom'}_{side}"
    if base == "VentralFin":
        return "ventral_out" if normal[0] * centre[0] > 0 else "ventral_in"
    if base.startswith("TipRail"):
        if abs(normal[1]) > .7:
            return "rail_top" if normal[1] > 0 else "rail_bottom"
        return "rail_out" if normal[0] * centre[0] > 0 else "rail_in"
    if base in ("Fin", "FinFoot", "FinTip", "Rudder"):
        return "fin_" + ("right" if normal[0] > 0 else "left")
    if base == "ChuteFairing":
        return "fairing_" + side
    return None


def lay_out(objects, out):
    """Gives each painted or bare metal object its UVs and material, and writes all triangles for paint.py."""
    import bpy

    from mesh import NAME
    found = {sheet: [] for sheet in SHEETS}
    off = {}  # parts that run off their sheet
    for thing in objects:
        mesh = thing.data
        metal = METAL.get(thing.name.removesuffix("Right").removesuffix("Left"))
        if mesh.materials[0].name != "paint" and metal is None:
            continue
        uvs = mesh.uv_layers.new(name="UVMap")
        turn = thing.matrix_world.to_3x3()
        sheets = set()  # "small" too: painted parts without a place on a sheet
        world = [thing.matrix_world @ v.co for v in mesh.vertices]
        points = np.array([(p.x, p.z, -p.y) for p in world])
        normals = [turn @ c.vector for c in mesh.corner_normals]
        for face in mesh.polygons:
            corners = points[list(face.vertices)]
            n = turn @ face.normal
            region = None
            if metal is not None:
                sheet, at = "tail", metal_uv(thing.name, metal, corners)
            else:
                region = region_of(thing.name, (n.x, n.z, -n.y), corners)
                if region is None:
                    sheet = "small"
                    flat = [k for k in range(3) if k != int(np.argmax(np.abs((n.x, n.z, n.y))))]
                    at = corners[:, flat[::-1]] / SMALL_TILE
                else:
                    sheet, left, top, right, down, a, b = REGIONS[region]
                    scale = SHEETS[sheet][1]
                    c = corners * [np.sign(corners[0, 0]), 1, 1] if region.startswith(SHARED) else corners
                    if region.startswith("fairing"):  # below this it is inside the body
                        c = np.maximum(c, [-9, .64, -9])
                    if region.startswith("wing"):     # nearer than this too
                        c = np.where(np.abs(c) < [ROOT, 0, 0], np.sign(c) * ROOT, c)
                    at = np.stack([left + (value(c, right) - a) * scale, top + (value(c, down) - b) * scale], 1)
            size = SHEETS[sheet][0] if sheet in SHEETS else 1
            if sheet in SHEETS and (at.min() <= 0 or at.max() >= size):
                off.setdefault((thing.name, region), []).append(at)
            sheets.add(sheet)
            for loop, p in zip(face.loop_indices, at):
                uvs.uv[loop].vector = (p[0] / size, 1 - p[1] / size)
            face.material_index = LOOKS.index(sheet)
            if metal is None and region is not None:
                loops = list(face.loop_indices)
                for k in range(1, len(loops) - 1):
                    pick = (0, k, k + 1)
                    found[sheet].append([(*at[i], *corners[i], normals[loops[i]].x, normals[loops[i]].z, -normals[loops[i]].y) for i in pick])
        used = [look for look in LOOKS if look in sheets]
        places = [used.index(LOOKS[face.material_index]) for face in mesh.polygons]
        mesh.materials.clear()
        for look in used:
            mesh.materials.append(bpy.data.materials[f"{NAME}_{look}"])
        mesh.polygons.foreach_set("material_index", places)
    assert not off, [(k, np.concatenate(v).min(0), np.concatenate(v).max(0)) for k, v in off.items()]
    np.savez(out, **{sheet: np.array(found[sheet], np.float32) for sheet in found})


def metal_uv(name, strip, corners):
    """Bare metal: along the part runs right, round it runs down, once for every petal."""
    left, top, width, height = METAL_AT
    angle = np.arctan2(corners[:, 0], corners[:, 1] - ENGINE_Y)
    a, b = ENGINE.get(strip) or (corners[:, 2].min() - 1, corners[:, 2].max() + 1)
    along = np.clip((corners[:, 2] - a) / (b - a), 0, 1)
    if strip == 1:
        step = 2 * math.pi / PETALS
        middle = round(math.atan2(np.sin(angle).mean(), np.cos(angle).mean()) / step) * step
        round_it = ((angle - middle + math.pi) % (2 * math.pi) - math.pi) / step + .5
    else:
        round_it = np.abs(angle) / math.pi
    return np.stack([left + 10 + along * (width - 20), top + strip * height + 10 + np.clip(round_it, 0, 1) * (height - 20)], 1)
