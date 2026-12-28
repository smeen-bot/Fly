"""Lets the pilot's suit or g-suit fall into folds on the body: cloth a little too big for what is in it. Takes half a minute each, so the result is kept:
  blender --background --factory-startup --python-exit-code 1 --python tools/models/f16am_665/pilot_cloth.py -- suit
  the same with legs
Writes pilot_suit.npz and pilot_legs.npz, which pilot.py reads. Only needed again if BODY or the limbs below change.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import bpy
import numpy as np

import pilot_body as body
from pilot_shapes import melted

which = sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
shape, pinned, extra = {"suit": (body.suit(), body.suit_held, .14), "legs": (body.legs(), body.legs_held, .11)}[which]
cloth, inside = melted("Cloth", shape, .0075), melted("Inside", shape, .012)
for v in inside.data.vertices:
    v.co -= v.normal * .011
inside.modifiers.new("Hit", "COLLISION")
inside.collision.thickness_outer, inside.collision.cloth_friction = .002, 20
held = cloth.vertex_groups.new(name="held")
held.add([v.index for v in cloth.data.vertices if pinned(v.co.x, v.co.z, -v.co.y)], 1, "REPLACE")
modifier = cloth.modifiers.new("Cloth", "CLOTH")
s = modifier.settings
s.quality, s.mass, s.vertex_group_mass, s.shrink_min, s.shrink_max = 5, .25, "held", -extra, -extra
s.tension_stiffness = s.compression_stiffness = 25
s.shear_stiffness, s.bending_stiffness, s.air_damping = 8, .4, 3
modifier.collision_settings.distance_min, modifier.collision_settings.collision_quality = .002, 2
FRAMES = 36
modifier.point_cache.frame_end = FRAMES
for frame in range(1, FRAMES + 1):
    bpy.context.scene.frame_set(frame)
done = bpy.data.meshes.new_from_object(cloth.evaluated_get(bpy.context.evaluated_depsgraph_get()))
points = np.empty(len(done.vertices) * 3, np.float32)
done.vertices.foreach_get("co", points)
assert np.isfinite(points).all() and all(len(p.vertices) == 4 for p in done.polygons)
np.savez_compressed(HERE / f"pilot_{which}.npz", points=points.reshape(-1, 3), faces=np.array([tuple(p.vertices) for p in done.polygons], np.int32))
print("CLOTH", which, len(done.vertices))
