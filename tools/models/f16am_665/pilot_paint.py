"""The pilot's materials, and baking them into one sheet: colour, roughness and metal, relief."""
import math

import bmesh
import bpy
import numpy as np

from mesh import TEXTURES, painted

SIZE = 4096  # pixels along each side of the sheet
# Colour, metallic, roughness, then the relief: how fine (per metre), how deep (metres), and how much the colour and shine vary.
KINDS = {
    "helmet": ((.285, .30, .315), 0, .36, 900, .00003, .10), "cover": ((.245, .26, .272), 0, .33, 900, .00003, .12),
    "hard": ((.018, .018, .019), 0, .42, 1400, .00005, .25), "grain": ((.024, .024, .025), 0, .55, 700, .00035, .25),
    "rubber": ((.014, .014, .015), 0, .34, 500, .00005, .35), "seal": ((.165, .190, .210), 0, .46, 1200, .00004, .10),
    "valve": ((.215, .240, .265), 0, .40, 1500, .00003, .08), "hose": ((.215, .230, .235), 0, .52, 800, .00005, .18),
    "leather": ((.017, .017, .018), 0, .38, 260, .00070, .30), "fuzz": ((.012, .012, .012), 0, .85, 1100, .0022, .9),
    "steel": ((.56, .56, .55), 1, .27, 700, .00003, .20), "metal": ((.255, .265, .275), .85, .40, 500, .00005, .22),
    "bright": ((.46, .445, .41), 1, .34, 420, .00004, .22),
    "brass": ((.22, .165, .085), .9, .42, 900, .00004, .3), "snap": ((.06, .06, .065), .5, .40, 900, .00003, .2),
    "label": ((.42, .42, .40), .3, .45, 900, .00002, .15), "red": ((.45, .02, .015), 0, .4, 900, 0, 0), "blue": ((.03, .10, .30), 0, .4, 900, 0, 0),
    "yellow": ((.42, .27, .055), 0, .55, 700, .00005, .2), "skin": ((.40, .215, .145), 0, .50, 1300, .00012, .16),
    "shirt": ((.012, .012, .013), 0, .92, 900, .00030, .25), "suit": ((.070, .083, .056), 0, .90, 650, .00040, .30),
    "gsuit": ((.055, .067, .045), 0, .88, 650, .00040, .30), "vest": ((.040, .048, .036), 0, .86, 600, .00040, .30),
    "pouch": ((.026, .034, .029), 0, .72, 550, .00035, .25), "web": ((.017, .017, .017), 0, .80, 0, .00030, .25),
    "harness": ((.075, .082, .078), 0, .80, 0, .00035, .25), "belt": ((.150, .158, .160), 0, .78, 0, .00035, .22),
    "tape": ((.36, .39, .41), 0, .34, -1, .00030, .10), "glove": ((.016, .016, .017), 0, .46, 240, .00090, .30),
    "boot": ((.014, .013, .012), 0, .40, 300, .00050, .30), "map": ((.62, .62, .57), 0, .6, 0, 0, .15)}
# Dark tinted plastic with a thin reflective coat: partly metallic, so it mirrors the sky but keeps its own depth.
CLEAR = {"visor": ((.10, .07, .045), .70, .04), "visor_edge": ((.10, .095, .08), .15, .10), "visor_clear": ((.10, .095, .085), .1, .05)}


def materials():
    for name, (colour, metal, rough) in CLEAR.items():
        shader = empty("pilot_" + name)
        shader.inputs["Base Color"].default_value = (*colour, 1)
        shader.inputs["Metallic"].default_value, shader.inputs["Roughness"].default_value = metal, rough
        if name == "visor_clear":
            shader.inputs["Alpha"].default_value = .28
            bpy.data.materials["pilot_" + name].surface_render_method = "BLENDED"
    for name, (colour, metal, rough, fine, deep, vary) in KINDS.items():
        shader = empty("pilot_" + name)
        tree = shader.id_data
        new, link = tree.nodes.new, tree.links.new

        def maths(kind, a, b=None, c=None):
            node = new("ShaderNodeMath")
            node.operation = kind
            for slot, value in enumerate((a, b, c)):
                if value is None:
                    continue
                if isinstance(value, (int, float)):
                    node.inputs[slot].default_value = value
                else:
                    link(value, node.inputs[slot])
            return node.outputs[0]

        def noise(scale, detail=4.0):
            node = new("ShaderNodeTexNoise")
            node.inputs["Scale"].default_value, node.inputs["Detail"].default_value = scale, detail
            link(place, node.inputs["Vector"])
            return node.outputs[0]
        place = new("ShaderNodeTexCoord").outputs["Object"]
        wide, small = noise(14), noise(110)
        mottle = maths("ADD", maths("MULTIPLY", maths("SUBTRACT", wide, .5), 1.6), maths("MULTIPLY", maths("SUBTRACT", small, .5), 1.0))
        gain = maths("ADD", 1, maths("MULTIPLY", mottle, vary * 1.6))
        height = None
        if fine > 0:
            height = noise(fine, 3)
        elif fine < 0 or deep:
            # Woven ribs, or the tape's honeycomb, laid along the strap by its own flat layout in metres.
            split = new("ShaderNodeSeparateXYZ")
            uv = new("ShaderNodeUVMap")
            uv.uv_map = "Metres"
            link(uv.outputs[0], split.inputs[0])
            x, y = split.outputs[0], split.outputs[1]
            if fine < 0:
                size = .0062
                far = []
                for shift in (0, .5):
                    u = maths("SUBTRACT", maths("FRACT", maths("ADD", maths("DIVIDE", x, size), shift)), .5)
                    v = maths("MULTIPLY", maths("SUBTRACT", maths("FRACT", maths("ADD", maths("DIVIDE", y, size * 3 ** .5), shift)), .5), 3 ** .5)
                    u, v = maths("ABSOLUTE", u), maths("ABSOLUTE", v)
                    far.append(maths("MAXIMUM", u, maths("ADD", maths("MULTIPLY", u, .5), maths("MULTIPLY", v, 3 ** .5 / 2))))
                cell = maths("MINIMUM", *far)
                height = maths("SMOOTH_MIN", maths("MULTIPLY", maths("SUBTRACT", .5, cell), 9), 1, .3)
                gain = maths("MULTIPLY", gain, maths("ADD", .52, maths("MULTIPLY", height, .5)))
            else:
                height = maths("ADD", maths("MULTIPLY", maths("SINE", maths("MULTIPLY", x, 2 * math.pi / .0040)), .5), maths("MULTIPLY", maths("SINE", maths("MULTIPLY", y, 2 * math.pi / .0030)), .5))
                gain = maths("MULTIPLY", gain, maths("ADD", 1, maths("MULTIPLY", height, .035)))
        tint = new("ShaderNodeVectorMath")
        tint.operation = "SCALE"
        tint.inputs[0].default_value = colour
        link(gain, tint.inputs["Scale"])
        shine = maths("MINIMUM", maths("MAXIMUM", maths("ADD", rough, maths("MULTIPLY", mottle, .22 if vary else 0)), .08), 1)
        link(tint.outputs[0], shader.inputs["Base Color"])
        link(shine, shader.inputs["Roughness"])
        shader.inputs["Metallic"].default_value = metal
        if height is not None and deep:
            bump = new("ShaderNodeBump")
            bump.inputs["Distance"].default_value = deep
            link(height, bump.inputs["Height"])
            link(bump.outputs[0], shader.inputs["Normal"])


def bake(low, high):
    """Joins the parts, packs their flat layouts into one sheet and bakes everything they look like into it. high holds the fine folds."""
    soft = {}
    for i, thing in enumerate(low, 1):
        mesh = thing.data
        if thing.get("soft"):
            soft[i] = high[thing.name]
            unwrap(thing)
        mark = mesh.attributes.new("part", "INT", "FACE")
        mark.data.foreach_set("value", [i] * len(mesh.polygons))
    pilot = low[0]
    with bpy.context.temp_override(active_object=pilot, object=pilot, selected_objects=low, selected_editable_objects=low):
        bpy.ops.object.join()
    pilot.name = pilot.data.name = "Pilot"
    pilot.data.uv_layers.active = pilot.data.uv_layers["UVMap"]
    editing(pilot, lambda: bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=.0012, shape_method="AABB"))
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cards = bpy.context.preferences.addons["cycles"].preferences
    cards.compute_device_type = "OPTIX"
    cards.get_devices()
    scene.cycles.device = "GPU"
    for thing in high.values():
        thing.hide_render = True

    def pass_(name, kind, size=SIZE, samples=1):
        image = bpy.data.images.new(name, size, size, float_buffer=True, is_data=True)
        for material in bpy.data.materials:
            if material.name.startswith("pilot_"):
                nodes = material.node_tree.nodes
                node = nodes.get("Target") or nodes.new("ShaderNodeTexImage")
                node.name, node.image = "Target", image
                nodes.active = node
        scene.cycles.samples = samples
        baked(pilot, kind, True)
        return image
    normal = pass_("normal", "NORMAL", samples=4)
    whole = pilot.data
    for i, fine in soft.items():  # the folds, one part at a time so that they cannot land on a neighbour
        part = bpy.data.objects.new("part", whole.copy())
        scene.collection.objects.link(part)
        keep_only(part.data, i)
        fine.hide_render = False
        baked(part, "NORMAL", False, fine)
        fine.hide_render = True
        bpy.data.objects.remove(part)
    shade = pass_("ao", "AO", SIZE // 2, 48)
    outputs("colour")
    colour = pass_("colour", "EMIT")
    outputs("orm")
    orm = pass_("orm", "EMIT")
    ao = pixels(shade)[..., :1].repeat(2, 0).repeat(2, 1)
    light = np.clip(pixels(colour)[..., :3] * (.35 + .65 * ao), 0, 1)
    save("color", np.where(light <= .0031308, light * 12.92, 1.055 * np.maximum(light, 1e-6) ** (1 / 2.4) - .055))
    values = pixels(orm)[..., :3].copy()
    values[..., :1] = ao
    save("orm", values[::2, ::2])  # half the size: nothing in it needs more
    save("normal", pixels(normal)[..., :3])
    for thing in high.values():
        bpy.data.objects.remove(thing)
    # One material for everything but the visor.
    painted("pilot", "pilot")
    mesh = pilot.data
    kinds = [m.name for m in mesh.materials]
    order = ["pilot"] + ["pilot_" + name for name in CLEAR]
    index = [order.index(kinds[p.material_index]) if kinds[p.material_index] in order else 0 for p in mesh.polygons]
    mesh.materials.clear()
    for name in order:
        mesh.materials.append(bpy.data.materials[name])
    mesh.polygons.foreach_set("material_index", index)
    mesh.uv_layers.remove(mesh.uv_layers["Metres"])
    mesh.attributes.remove(mesh.attributes["part"])
    for material in list(bpy.data.materials):
        if material.name not in order:
            bpy.data.materials.remove(material)
    for name in order[1:]:
        nodes, links = bpy.data.materials[name].node_tree.nodes, bpy.data.materials[name].node_tree.links
        links.new(next(n for n in nodes if n.type == "BSDF_PRINCIPLED").outputs[0], next(n for n in nodes if n.type == "OUTPUT_MATERIAL").inputs[0])
        for node in [n for n in nodes if n.type not in ("BSDF_PRINCIPLED", "OUTPUT_MATERIAL")]:
            nodes.remove(node)
    tint(mesh)
    for image in (normal, shade, colour, orm):
        bpy.data.images.remove(image)


def tint(mesh):
    """The visor's own small picture: smoke at the brow, bronze across the eyes, darker towards the mask."""
    high = np.linspace(0, 1, 256)
    colour = np.stack([np.interp(high, (0, .25, .5, .72, 1), k) for k in ((.050, .100, .125, .075, .060), (.034, .068, .088, .066, .062), (.022, .040, .055, .062, .068))], 1)
    image = bpy.data.images.new("visor", 8, 256)
    values = np.ones((256, 8, 4), np.float32)
    values[..., :3] = np.where(colour <= .0031308, colour * 12.92, 1.055 * colour ** (1 / 2.4) - .055)[:, None]
    image.pixels.foreach_set(values.ravel())
    image.file_format, image.filepath_raw = "PNG", str(TEXTURES / "f16am_665_pilot_visor.png")
    image.save()
    bpy.data.images.remove(image)
    painted("pilot_visor", "pilot_visor", ("",))
    layer = mesh.uv_layers["UVMap"].uv
    for face in mesh.polygons:
        if mesh.materials[face.material_index].name == "pilot_visor":
            for loop, corner in zip(face.loop_indices, face.vertices):
                layer[loop].vector = (.5, (mesh.vertices[corner].co.z - .80) / .23)


def editing(thing, work):
    for other in bpy.context.view_layer.objects:
        other.select_set(other == thing)
    bpy.context.view_layer.objects.active = thing
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    work()
    bpy.ops.object.mode_set(mode="OBJECT")


def unwrap(thing):
    """Lays out a melted shape, at its true size times its weight."""
    mesh = thing.data
    if "UVMap" not in mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    editing(thing, lambda: bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=.002))
    layer = mesh.uv_layers["UVMap"]
    uv = np.empty(len(mesh.loops) * 2)
    layer.uv.foreach_get("vector", uv)
    uv = uv.reshape(-1, 2)
    flat = 0
    for face in mesh.polygons:
        q = uv[list(face.loop_indices)]
        flat += abs(sum(a[0] * b[1] - a[1] * b[0] for a, b in zip(q, np.roll(q, -1, 0)))) / 2
    uv *= math.sqrt(sum(f.area for f in mesh.polygons) / flat) * thing["weight"]
    layer.uv.foreach_set("vector", uv.ravel())


def keep_only(mesh, part):
    work = bmesh.new()
    work.from_mesh(mesh)
    mark = work.faces.layers.int["part"]
    bmesh.ops.delete(work, geom=[f for f in work.faces if f[mark] != part], context="FACES")
    work.to_mesh(mesh)
    work.free()


def baked(thing, kind, clear, source=None):
    for other in bpy.context.view_layer.objects:
        other.select_set(other in (thing, source))
    bpy.context.view_layer.objects.active = thing
    bpy.ops.object.bake(type=kind, use_clear=clear, margin=6, margin_type="EXTEND", use_selected_to_active=bool(source), cage_extrusion=.006, max_ray_distance=.014, normal_space="TANGENT")


def outputs(what):
    """Makes every material glow with its colour, or with its shade, roughness and metal as red, green and blue."""
    for material in bpy.data.materials:
        if not material.name.startswith("pilot_"):
            continue
        nodes, links = material.node_tree.nodes, material.node_tree.links
        shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
        glow = nodes.get("Glow") or nodes.new("ShaderNodeEmission")
        glow.name = "Glow"

        def carry(socket, target):
            if socket.links:
                links.new(socket.links[0].from_socket, target)
            else:
                target.default_value = socket.default_value
        if what == "colour":
            carry(shader.inputs["Base Color"], glow.inputs[0])
        else:
            pack = nodes.new("ShaderNodeCombineColor")
            carry(shader.inputs["Roughness"], pack.inputs[1])
            carry(shader.inputs["Metallic"], pack.inputs[2])
            links.new(pack.outputs[0], glow.inputs[0])
        links.new(glow.outputs[0], next(n for n in nodes if n.type == "OUTPUT_MATERIAL").inputs[0])


def pixels(image):
    flat = np.empty(image.size[0] * image.size[1] * 4, np.float32)
    image.pixels.foreach_get(flat)
    return flat.reshape(image.size[1], image.size[0], 4)


def save(kind, values):
    image = bpy.data.images.new(kind + " file", len(values), len(values), is_data=True)
    image.pixels.foreach_set(np.concatenate((values, np.ones_like(values[..., :1])), 2).astype(np.float32).ravel())
    image.file_format, image.filepath_raw = "PNG", str(TEXTURES / f"f16am_665_pilot_{kind}.png")
    image.save()
    bpy.data.images.remove(image)


def empty(name):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_fake_user = True
    return next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
