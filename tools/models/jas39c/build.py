"""Builds the original JAS 39C 39268 and saves jas39c.blend beside this file. The tools for meshes and materials are the F-16AM's.

Run from the project's folder, all five, since the paint needs the shape and the .blend needs the paint:
  blender --background --factory-startup --python-exit-code 1 --python tools/models/jas39c/build.py
  blender --background tools/models/jas39c/jas39c.blend --python-exit-code 1 --python tools/models/f16am_665/bake.py
  uv run --with numpy --with pillow python tools/models/jas39c/gripen_paint.py tools/models/jas39c/skin.npz assets/models/jas39c
  uv run --with numpy --with pillow python tools/models/jas39c/gripen_cockpit_paint.py assets/models/jas39c
  the first one again, if there were no textures yet
The pilot is the F-16AM's, from its pilot.blend.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "f16am_665")]
sys.dont_write_bytecode = True

import bpy

import mesh

mesh.NAME, mesh.TEXTURES = "jas39c", HERE.parents[2] / "assets/models/jas39c"

import gripen
import gripen_cockpit
import gripen_layout

mesh.start()
gripen.build()
bpy.context.view_layer.update()

solid = [o for o in bpy.data.objects if o.type == "MESH"]
corners = [thing.matrix_world @ v.co for thing in solid for v in thing.data.vertices]
size = [max(c[i] for c in corners) - min(c[i] for c in corners) for i in range(3)]
triangles = sum(len(p.vertices) - 2 for thing in solid for p in thing.data.polygons)
print(f"BUILT span {size[0]:.2f} length with the probe {size[1]:.2f} height without the wheels {size[2]:.2f} triangles {triangles}")
# Published: span 8.4, length 14.1 and 14.9 with the probe.
assert abs(size[0] - 8.4) < .05 and abs(size[1] - 14.9) < .06
gripen_layout.lay_out(solid, HERE / "skin.npz")

outside = set(bpy.data.objects)
gripen_cockpit.build()
inside = [o for o in bpy.data.objects if o not in outside and o.name != "Interior"]
count = lambda things: sum(len(p.vertices) - 2 for thing in things for p in thing.data.polygons)
print("COCKPIT triangles", count(inside), "and the outside's own interior", count([bpy.data.objects["Interior"]]))
for o in inside:
    o["inside"] = o.name not in ("CockpitTub", "CanopyArch", "HeadUpDisplay", "HudFrame", "HudGlass")  # these show from outside too
# What the game lights.
assert {"HudGlass", "MfdLeft", "MfdCentre", "MfdRight"} <= {o.name for o in inside} and count(inside) < 120000
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "jas39c.blend"), compress=True, relative_remap=True)
