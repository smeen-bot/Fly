"""Builds the original F-16AM #665 and saves f16am_665.blend beside this file.

Run from the project's folder, all five, since the paint needs the shape and the .blend needs the paint:
  blender --background --factory-startup --python-exit-code 1 --python tools/models/f16am_665/build.py
  blender --background tools/models/f16am_665/f16am_665.blend --python-exit-code 1 --python tools/models/f16am_665/bake.py
  uv run --with numpy --with pillow python tools/models/f16am_665/paint.py tools/models/f16am_665/skin.npz assets/models/f16am_665
  uv run --with numpy --with pillow python tools/models/f16am_665/paint_cockpit.py assets/models/f16am_665
  the first one again, if there were no textures yet
The pilot comes from pilot.blend, which pilot.py makes (see there).
Then check_moving.py shows whether moving parts touch, and export.py writes what the game loads; both run on f16am_665.blend.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import bpy

import cockpit
import exterior
import gear
import layout
import mesh
import stores

mesh.start()
exterior.build()
gear.build()
stores.build()
bpy.context.view_layer.update()

solid = [o for o in bpy.data.objects if o.type == "MESH"]
corners = [thing.matrix_world @ v.co for thing in solid for v in thing.data.vertices]
size = [max(c[i] for c in corners) - min(c[i] for c in corners) for i in range(3)]
triangles = sum(len(p.vertices) - 2 for thing in solid if not thing.get("optional") for p in thing.data.polygons)
tail = [max(abs(c.x) for c in (o.matrix_world @ v.co for v in o.data.vertices)) for o in solid if o.name == "StabiliserRight"][0]
print(f"BUILT span {size[0]:.2f} length {size[1]:.2f} height above ground {max(c.z for c in corners) + 1.8:.2f} tail span {2 * tail:.2f} triangles {triangles}")
# Published: length 15.03 to 15.09 without what overhangs, span 9.45 over the rails (9.61 with the launch shoes), height 5.09, tail 5.57.
assert abs(size[0] - 9.61) < .05 and abs(size[1] - 15.1) < .4 and abs(tail * 2 - 5.57) < .05
layout.lay_out(solid, HERE / "skin.npz")

outside = set(bpy.data.objects)
cockpit.build()
count = lambda things: sum(len(p.vertices) - 2 for thing in things for p in thing.data.polygons)
inside = [o for o in bpy.data.objects if o not in outside and o.name != "Interior"]
print("COCKPIT triangles", count(inside), "of them the tub", count([bpy.data.objects["CockpitTub"]]), "and the outside's own interior", count([bpy.data.objects["Interior"]]))
for o in inside:
    o["inside"] = o.name not in ("CockpitTub", "HeadUpDisplay", "HudGlass")  # these show from outside too
# What cockpit.gd moves or lights.
needed = {"HudGlass", "GearLights", "Airspeed", "Mach", "Altitude", "Hundreds", "Thousands", "TenThousands", "Horizon", "Bank", "MfdLeft", "MfdRight"}
assert needed <= {o.name for o in inside} and count(inside) < 120000
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "f16am_665.blend"), compress=True, relative_remap=True)
