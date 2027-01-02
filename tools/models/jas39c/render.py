"""Renders previews of jas39c.blend. Run: blender -b jas39c.blend --python render.py -- OUT_FOLDER [view ...]

The views "grid_..." are flat and without perspective, 130 pixels to the metre, to lay over the straightened photos."""
import math
import sys

import addon_utils
import bpy
from mathutils import Matrix, Vector

out, *wanted = sys.argv[sys.argv.index("--") + 1:]
# Where the camera stands from the point it looks at, and that point.
VIEWS = {"front_quarter": ((-13, 17, 5), (0, 1.2, .3)), "rear_quarter": ((12, -17, 6), (0, 1.2, .5)), "low_quarter": ((-11, 16, -6), (0, 1.5, 0)),
         "nose_close": ((-5, 6.5, 1.6), (0, 4.6, .2)), "tail_close": ((-6, -7, 2.5), (0, -4, .8)), "front": ((0, 42, 2.2), (0, 0, .5)), "canopy_close": ((-2.4, 3.2, 1.7), (0, 4.4, .6)),
         "intake_close": ((3.4, 4.4, .6), (.6, 3.6, .1))}
# The camera's place, what is up in the picture, metres from side to side and up, and the middle of the picture.
GRIDS = {"grid_bottom": ((0, 0, -30), (-1, 0, 0), 15.6, 9.2, (0, 8.2 - 6.8, 0)), "grid_side": ((-30, 0, 0), (0, 0, 1), 15.6, 4.2, (0, 8.2 - 6.8, .5)),
         "grid_top": ((0, 0, 30), (1, 0, 0), 15.6, 9.2, (0, 8.2 - 6.8, 0))}
scene = bpy.context.scene
addon_utils.enable("cycles")
scene.render.engine = "CYCLES"
scene.cycles.samples, scene.cycles.use_denoising = 48, True
cards = bpy.context.preferences.addons["cycles"].preferences
cards.compute_device_type = "OPTIX"
cards.get_devices()
for device in cards.devices:
    device.use = device.type == "OPTIX"
scene.cycles.device = "GPU"
scene.view_settings.view_transform = "AgX"
world = bpy.data.worlds.new("Sky")
world.use_nodes = True
shade = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
shade.inputs[0].default_value, shade.inputs[1].default_value = (.30, .40, .55, 1), .8
scene.world = world
for turn, power in (((.75, .25, .5), 3.5), ((2.5, .2, -.6), .7)):
    light = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    light.data.energy, light.data.angle, light.rotation_euler = power, .02, turn
    scene.collection.objects.link(light)
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(camera)
scene.camera = camera
for name in wanted or VIEWS:
    if name in VIEWS:
        place, at = (Vector(v) for v in VIEWS[name])
        camera.data.type, camera.data.lens = "PERSP", 140 if name == "front" else 58
        camera.rotation_euler = (-place).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x, scene.render.resolution_y = 1400, 850
    else:
        place, up, wide, tall, at = GRIDS[name]
        place, at = Vector(place), Vector(at)
        z = place.normalized()
        x = Vector(up).cross(z)
        camera.rotation_euler = Matrix((x, Vector(up), z)).transposed().to_euler()
        camera.data.type, camera.data.ortho_scale = "ORTHO", max(wide, tall)
        scene.render.resolution_x, scene.render.resolution_y = round(wide * 130), round(tall * 130)
    camera.location = at + place
    scene.render.filepath = f"{out}/{name}.png"
    bpy.ops.render.render(write_still=True)
