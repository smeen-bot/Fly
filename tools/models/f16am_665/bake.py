"""Bakes how much sky each place on the jet sees (red) and how sharp an edge it lies on (green), for paint.py to put dirt and wear in.
  blender --background tools/models/f16am_665/f16am_665.blend --python-exit-code 1 --python tools/models/f16am_665/bake.py
Any jet laid out by layout.py will do. Writes baked_body.png and baked_tail.png beside the .blend, which stays as it is."""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import addon_utils
import bpy

from layout import SHEETS

addon_utils.enable("cycles")
scene = bpy.context.scene
scene.render.engine = "CYCLES"
cards = bpy.context.preferences.addons["cycles"].preferences
cards.compute_device_type = "OPTIX"
cards.get_devices()
for device in cards.devices:
    device.use = device.type == "OPTIX"
scene.cycles.device = "GPU"
scene.cycles.samples = 12
scene.frame_set(0)
pictures = {}
for material in bpy.data.materials:
    sheet = material.name.rsplit("_", 1)[-1]
    if not material.use_nodes:
        continue
    nodes, links = material.node_tree.nodes, material.node_tree.links
    size = SHEETS[sheet][0] if sheet in SHEETS else 8
    picture = bpy.data.images.new("bake_" + sheet, size, size, float_buffer=False, is_data=True)
    target = nodes.new("ShaderNodeTexImage")
    target.image = picture
    nodes.active = target
    if sheet not in SHEETS:
        continue
    picture.generated_color = (1, 0, 0, 1)
    pictures[sheet] = picture
    sky, round_, dot, place = (nodes.new("ShaderNode" + n) for n in ("AmbientOcclusion", "Bevel", "VectorMath", "NewGeometry"))
    sky.inputs["Distance"].default_value = 1.5
    sky.samples = round_.samples = 8
    round_.inputs["Radius"].default_value = .012
    dot.operation = "DOT_PRODUCT"
    links.new(round_.outputs[0], dot.inputs[0])
    links.new(place.outputs["Normal"], dot.inputs[1])
    sharp = nodes.new("ShaderNodeMapRange")
    links.new(dot.outputs["Value"], sharp.inputs["Value"])
    for name, value in (("From Min", .995), ("From Max", .88), ("To Min", 0), ("To Max", 1)):
        sharp.inputs[name].default_value = value
    both, light = nodes.new("ShaderNodeCombineColor"), nodes.new("ShaderNodeEmission")
    links.new(sky.outputs["AO"], both.inputs[0])
    links.new(sharp.outputs[0], both.inputs[1])
    links.new(both.outputs[0], light.inputs[0])
    links.new(light.outputs[0], next(n for n in nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
painted = []
for thing in scene.objects:
    if thing.type != "MESH":
        continue
    thing.hide_render = bool(thing.get("optional") or thing.get("inside")) or "Canopy" in thing.name or "Windscreen" in thing.name
    mine = not thing.hide_render and any(m and m.name.rsplit("_", 1)[-1] in SHEETS for m in thing.data.materials)
    thing.select_set(mine)
    if mine:
        painted.append(thing)
bpy.context.view_layer.objects.active = painted[0]
bpy.ops.object.bake(type="EMIT", margin=6, use_clear=False)
for sheet, picture in pictures.items():
    picture.filepath_raw, picture.file_format = str(Path(bpy.data.filepath).parent / f"baked_{sheet}.png"), "PNG"
    picture.save()
print("BAKED", len(painted), "objects")
