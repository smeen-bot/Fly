"""Writes the two models the game loads from f16am_665.blend, which it leaves as it is:
  blender --background tools/models/f16am_665/f16am_665.blend --python-exit-code 1 --python tools/models/f16am_665/export.py
The jet seen from outside goes to assets/models/f16am_665/f16am_665.gltf and the cockpit to f16am_665_cockpit.gltf. Both use the textures
that are there already. Godot makes the lighter versions for a distance itself when it imports them.
"""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import bpy

import exterior
import mesh

SURFACES = ("Flap", "LeadingEdge", "Stabiliser", "AirBrake", "Rudder")
# What cockpit.gd moves or lights, so it stays apart from the rest.
LIVE = ("HudGlass", "GearLights", "Airspeed", "Mach", "Altitude", "Hundreds", "Thousands", "TenThousands", "Horizon", "Bank", "MfdLeft", "MfdRight")
SEEN_FROM_OUTSIDE = ("CockpitTub", "HeadUpDisplay", "HudGlass")
things = bpy.data.objects


def join(name, parts):
    """Makes one object of these, which keeps the place, parent and movement of the first."""
    first = parts[0]
    if len(parts) > 1:
        with bpy.context.temp_override(active_object=first, object=first, selected_objects=parts, selected_editable_objects=parts):
            bpy.ops.object.join()
    first.name = first.data.name = name


def copied(thing):
    twin = thing.copy()
    twin.data = thing.data.copy()
    bpy.context.scene.collection.objects.link(twin)
    return twin


def shade(thing, light):
    """Colours each corner by light(x, y, z) in the game's axes, 1 for full: no light reaches far into a duct or bay, but the game does not know."""
    layer = thing.data.color_attributes.new("Shade", "FLOAT_COLOR", "CORNER")
    for loop in thing.data.loops:
        p = thing.matrix_world @ thing.data.vertices[loop.vertex_index].co
        value = min(max(light(p.x, p.z, -p.y), .03), 1)
        layer.data[loop.index].color = (value, value, value, 1)


def triangles(names):
    return {name: sum(len(p.vertices) - 2 for p in things[name].data.polygons) for name in names}


def save(name, objects):
    for thing in bpy.context.scene.objects:
        thing.select_set(thing in objects)
    bpy.ops.export_scene.gltf(filepath=str(mesh.TEXTURES / name), export_format="GLTF_SEPARATE", export_keep_originals=True, use_selection=True,
                              export_animation_mode="NLA_TRACKS", export_yup=True, export_tangents=False, export_vertex_color="ACTIVE")
    print("SAVED", name, sum(triangles(o.name for o in objects if o.type == "MESH").values()), "triangles",
          dict(sorted(triangles(o.name for o in objects if o.type == "MESH").items(), key=lambda item: -item[1])[:6]))


bpy.context.scene.frame_set(0)
solid = [o for o in things if o.type == "MESH"]
gear = set(bpy.data.collections["Landing Gear"].objects)
cockpit = [o for o in solid if o.get("inside") or o.name in SEEN_FROM_OUTSIDE]
interior = [things["Interior"]] + [copied(things[name]) for name in SEEN_FROM_OUTSIDE]
tanks = [o for o in solid if o.get("optional")]
surfaces = [o for o in solid if o.name.startswith(SURFACES)]
glass = [things["CanopyGlass"], things["CanopyRearGlass"]]  # apart, so that the game can stop it from casting a shadow
airframe = [o for o in solid if o not in gear and o not in cockpit + tanks + surfaces + glass and o.name != "Interior"]
airframe.sort(key=lambda o: o.name != "Body")

# Into the intake, and up into the bays
for thing in airframe + glass:
    shade(thing, (lambda x, y, z: math.exp(-(z + 3.62) / .42)) if thing.name == "IntakeDuct" else lambda x, y, z: 1)
for thing in gear:
    if "Bay" in thing.name:
        top = .25 if thing.name.startswith("Nose") else .45
        shade(thing, lambda x, y, z: 1 - .8 * ((y - exterior.surface(abs(x), min(z, 1.4), False)) / top if top > .3 else (y + 1.03) / top) ** .5
              if y > (exterior.surface(abs(x), min(z, 1.4), False) if top > .3 else -1.03) else 1)
join("Rudder", [things["Rudder"], things["RudderWicks"]])
for name in [o.name for o in gear if o.type == "MESH" and o.name.endswith("Inside")]:
    door = name.removesuffix("Inside")
    join(door, [things[door], things[name]])
for side in ("Right", "Left"):
    join("FuelTank" + side, [things["FuelTank" + side], things["FuelTankSeams" + side]])
join("Interior", interior)
join("Airframe", airframe)
join("CanopyGlass", glass)
join("Cockpit", [o for o in cockpit if o.name not in LIVE])
save("f16am_665_cockpit.gltf", [things["Cockpit"]] + [things[name] for name in LIVE])
save("f16am_665.gltf", [o for o in things if o.name != "Cockpit" and o.name not in LIVE])
