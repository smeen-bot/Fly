"""Renders previews of f16am_665.blend. Run: blender -b f16am_665.blend --python render.py -- OUT_FOLDER [view ...]"""
import math
import sys

import addon_utils
import bpy
from mathutils import Matrix, Vector

out, *wanted = sys.argv[sys.argv.index("--") + 1:]
# Where the camera stands from the middle, metres seen across (None: a real lens), and the point it looks at.
VIEWS = {
    "left": ((-30, 0, 0), 16.4, (0, -.05, .6)), "right": ((30, 0, 0), 16.4, (0, -.05, .6)), "top": ((0, -.001, 30), 16.4, (0, -.05, 0)),
    "bottom": ((0, -.001, -30), 16.4, (0, -.05, 0)), "front": ((0, 30, 0), 10.6, (0, 0, .7)), "rear": ((0, -30, 0), 10.6, (0, 0, .7)),
    "front_quarter": ((-13, 17, 5), None, (0, .3, .4)), "rear_quarter": ((12, -17, 6), None, (0, -.6, .5)),
    "low_quarter": ((-11, 16, -6), None, (0, 1, 0)), "nose_close": ((-5, 6.5, 1.6), None, (0, 4.1, .2)),
    "tail_close": ((-6, -8, 2.5), None, (0, -5, .7)), "canopy_close": ((-2.4, 3.2, 1.7), None, (0, 3.9, .6)),
    "gear_side": ((-30, 0, 0), 16.4, (0, -.05, .6)), "gear_front": ((0, 30, 0), 10.6, (0, 0, .7)), "gear_quarter": ((-11, 14, .6), None, (0, .2, .1)),
    "gear_main": ((-2.6, 2.3, -.5), None, (-.75, -.95, -1.05)), "gear_nose": ((-2.2, 1.9, -.25), None, (0, 2.5, -1.25)), "gear_under": ((-2.4, 4.4, -4.6), None, (0, .6, -.9)),
    "gear_half": ((-2.4, 4.4, -4.6), None, (0, .6, -.9)), "tanks": ((-11, 14, -.6), None, (0, .2, .1)),
    "figure": ((-1.1, 1.5, .45), None, (0, 3.95, .72)), "figure_right": ((1.35, .75, .75), None, (0, 3.98, .66)),  # without the canopy
    "surfaces": ((9, -13, 5), None, (0, -2.2, .4))}
# For "surfaces": landing flaps, full air brakes, stick back and right, some right rudder, front flaps drooped.
MOVED = {"FlapRight": 8, "FlapLeft": 32, "LeadingEdgeRight": -20, "LeadingEdgeLeft": -20, "StabiliserRight": -16, "StabiliserLeft": -8, "Rudder": 20,
         "AirBrakeUpperRight": -60, "AirBrakeUpperLeft": -60, "AirBrakeLowerRight": 60, "AirBrakeLowerLeft": 60}
# From the pilot's eye: the point looked at in Blender's axes, and degrees seen from side to side.
EYE = Vector((0, 3.90, .88))
INSIDE = {"pilot": ((0, 4.9, .62), 88), "pilot_panel": ((0, 4.475, .42), 62), "pilot_left": ((-.36, 4.12, .25), 72), "pilot_right": ((.36, 4.12, .25), 72),
          "seat": ((0, 3.85, .45), 60)}
scene = bpy.context.scene
addon_utils.enable("cycles")
scene.render.engine = "CYCLES"
scene.cycles.samples = 48
scene.cycles.use_denoising = True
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
shade.inputs[0].default_value = (.30, .40, .55, 1)
shade.inputs[1].default_value = .8
scene.world = world
for turn, power in (((.75, .25, .5), 3.5), ((2.5, .2, -.6), .7)):
    light = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    light.data.energy, light.data.angle, light.rotation_euler = power, .02, turn
    scene.collection.objects.link(light)
camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(camera)
scene.camera = camera
for name, at in INSIDE.items():
    if wanted and name not in wanted:
        continue
    for thing in bpy.data.objects:
        thing.hide_render = thing.name == "Interior" or (name == "seat" and "Canopy" in thing.name)
    camera.location = (.75, 4.75, 1.45) if name == "seat" else EYE
    camera.rotation_euler = (Vector(at[0]) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.type, camera.data.angle, camera.data.clip_start = "PERSP", math.radians(at[1]), .02
    scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
    scene.view_settings.exposure = 1.3  # as eyes would adjust in there
    scene.render.filepath = f"{out}/{name}.png"
    bpy.ops.render.render(write_still=True)
scene.view_settings.exposure = 0
for thing in bpy.data.objects:
    thing.hide_render = bool(thing.get("inside"))
for name, (place, across, at) in VIEWS.items():
    if wanted and name not in wanted:
        continue
    scene.frame_set({"gear_half": scene.frame_end // 2}.get(name, scene.frame_end if name.startswith("gear") else 0))
    for thing in bpy.data.objects:
        if thing.get("optional"):
            thing.hide_render = name != "tanks"
    for thing in bpy.data.objects:
        if "Canopy" in thing.name:
            thing.hide_render = name.startswith("figure")
    if name == "surfaces":
        for part, angle in MOVED.items():
            bpy.data.objects[part].matrix_basis @= Matrix.Rotation(math.radians(angle), 4, "X")
    at = Vector(at)
    camera.location = at + Vector(place)
    camera.rotation_euler = (at - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "PERSP" if across is None else "ORTHO"
    camera.data.lens = 58
    camera.data.ortho_scale = across or 1
    tall = name in ("top", "bottom")
    scene.render.resolution_x, scene.render.resolution_y = (1100, 1600) if tall else (1600, 700) if name in ("left", "right", "gear_side") else (1400, 850)
    scene.render.filepath = f"{out}/{name}.png"
    bpy.ops.render.render(write_still=True)
