"""Builds the original JAS 39C 39268 and saves jas39c.blend beside this file. The tools for meshes and materials are the F-16AM's.

Run from the project's folder: blender --background --factory-startup --python-exit-code 1 --python tools/models/jas39c/build.py
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "f16am_665")]
sys.dont_write_bytecode = True

import bpy

import mesh

mesh.TEXTURES = HERE.parents[2] / "assets/models/jas39c"

import gripen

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
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "jas39c.blend"), compress=True, relative_remap=True)
