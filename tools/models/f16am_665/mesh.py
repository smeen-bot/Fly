"""Turns lists of points in the game's axes (x right, y up, z aft) into Blender objects."""
import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

COLLECTIONS = ("Fuselage", "Wings", "Tail", "Control Surfaces", "Cockpit", "Landing Gear", "Engine", "External Stores", "Materials",
               "Collision and Export Helpers")
SHADE = .70  # darkens the paint, which looked almost white in the game's sun over snow
NAME = "f16am_665"  # the jet's, in its materials and textures. Another jet sets its own, and its own TEXTURES
SHARED = TEXTURES = Path(__file__).resolve().parents[3] / "assets/models/f16am_665"
# Colour, metallic, roughness, how much light passes: what the painted sheets do not cover.
MATERIALS = {
    "paint": ((.33, .35, .37), .0, .5, 0), "seal": ((.03, .03, .035), 0, .6, 0), "dark": ((.02, .02, .022), 0, .9, 0),
    "duct": ((.30, .31, .32), 0, .6, 0), "glass": ((.10, .085, .05), .0, .05, .76), "glass_rear": ((.10, .08, .05), 0, .08, .55),
    "metal": ((.45, .43, .40), 1, .35, 0), "metal_dark": ((.09, .085, .08), .8, .5, 0), "petals": ((.20, .19, .18), .9, .42, 0),
    "nozzle_inside": ((.05, .045, .04), .3, .8, 0), "light_red": ((.6, .02, .01), 0, .2, 0), "light_green": ((.01, .4, .08), 0, .2, 0),
    "light_white": ((.8, .8, .75), 0, .2, 0),
    "gear_white": ((.62, .60, .54), 0, .45, 0), "gear_metal": ((.40, .39, .37), 1, .38, 0), "gear_chrome": ((.70, .70, .70), 1, .12, 0),
    "tyre": ((.020, .020, .021), 0, .85, 0), "cable": ((.03, .03, .03), 0, .6, 0),
    "cockpit_grey": ((.115, .125, .135), 0, .6, 0), "cockpit_rail": ((.17, .175, .185), .1, .48, 0), "cockpit_knob": ((.30, .32, .34), 0, .5, 0), "cockpit_black": ((.021, .023, .026), 0, .6, 0), "cockpit_steel": ((.42, .42, .41), 1, .38, 0),
    "cockpit_red": ((.42, .02, .015), 0, .45, 0), "cockpit_white": ((.68, .69, .65), 0, .5, 0), "cockpit_orange": ((.75, .26, .02), 0, .5, 0),
    "cockpit_green": ((.02, .30, .08), 0, .4, 0), "cockpit_yellow": ((.70, .44, .02), 0, .5, 0), "cockpit_screen": ((.006, .008, .008), 0, .12, 0),
    "cockpit_glass": ((.02, .06, .035), 0, .03, .95), "cockpit_lens": ((.01, .03, .02), .2, .06, 0), "cockpit_clear": ((.55, .55, .52), 0, .2, .35),
    "cockpit_pad": ((.018, .019, .020), 0, .9, 0), "cockpit_grip": ((.022, .022, .023), 0, .5, 0), "cockpit_hose": ((.05, .065, .05), 0, .75, 0),
    "cockpit_seat": ((.15, .16, .17), 0, .5, 0), "cockpit_cushion": ((.045, .055, .068), 0, .8, 0), "cockpit_strap": ((.24, .26, .29), 0, .85, 0)}
CLOTH = ("cushion", "strap", "pad")  # woven; the cockpit's painted parts have a grain instead
GRAINED = ("grey", "rail", "black", "seat", "grip")


# These wear the looks that repeat, tiles() in paint.py: paint with chips, and bare metal or rubber.
WORN_PAINT = ("gear_white", "duct")
WORN_METAL = ("gear_metal", "tyre", "metal_dark")


class Part:
    def __init__(self, points=None, faces=None):
        self.points, self.faces = list(points or []), list(faces or [])

    def joined(self, other):
        return Part(self.points + other.points, self.faces + [tuple(i + len(self.points) for i in f) for f in other.faces])

    def flipped(self):
        return Part([(-x, y, z) for x, y, z in self.points], [f[::-1] for f in self.faces])

    def mirrored(self):
        return self.joined(self.flipped())


def to_blender(p):
    return Vector((p[0], -p[2], p[1]))


def start():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in COLLECTIONS:
        bpy.context.scene.collection.children.link(bpy.data.collections.new(name))
    for name, (colour, metal, rough, clear) in MATERIALS.items():
        material = bpy.data.materials.new(name)
        material.use_nodes = True
        shader = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = (*colour, 1)
        shader.inputs["Metallic"].default_value = metal
        shader.inputs["Roughness"].default_value = rough
        shader.inputs["Alpha"].default_value = 1 - clear
        material.diffuse_color = (*colour, 1 - clear)
        if clear:
            material.surface_render_method = "BLENDED"
            material.use_backface_culling = name.startswith("glass")  # the pilot looks out through a canopy that is not there twice
        if name.startswith("light"):
            shader.inputs["Emission Color"].default_value = (*colour, 1)
            shader.inputs["Emission Strength"].default_value = 3
        material.use_fake_user = True
    for sheet in ("body", "tail"):
        painted(sheet, f"{NAME}_{sheet}")
    painted("cockpit", "cockpit_faces")
    painted("cockpit_digits", "cockpit_digits", ("",))
    worn(NAME + "_small", tuple(c * SHADE for c in MATERIALS["paint"][0]), 1, .62, "worn")
    for name in WORN_PAINT + WORN_METAL:
        colour, metal, rough, _ = MATERIALS[name]
        worn(name, colour, 1 if name in WORN_PAINT else metal, min(rough * 1.3, 1), "worn" if name in WORN_PAINT else "bare")
    for name in GRAINED:
        colour, metal, rough, _ = MATERIALS["cockpit_" + name]
        worn("cockpit_" + name, colour, metal, rough * 1.1, "bare", relief=None)
    for name in ("black", "grey"):
        worn("cockpit_edge_" + name, (1, 1, 1), 1, 1, f"edge_{name}", "edge_orm")
    for names, relief in ((CLOTH, "cockpit_cloth"), (GRAINED, "cockpit_grain")):
        for name in names:
            painted(relief, "cockpit_" + name, ("normal",))


def picture_file(look):
    """A jet's own picture, or the F-16AM's if it has none: the looks that repeat are the same for all."""
    own = TEXTURES / f"{NAME}_{look}.png"
    return own if own.exists() else SHARED / f"f16am_665_{look}.png"


def painted(sheet, name, kinds=("color", "orm", "normal")):
    """A material, new or not, that wears the pictures painted for a sheet. The kind "" is a colour in a file without a kind in its name."""
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def picture(kind):
        path = picture_file("_".join(filter(None, (sheet, kind))))
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(path), check_existing=True) if path.exists() else bpy.data.images.new(path.stem, 8, 8)
        if kind not in ("color", ""):
            node.image.colorspace_settings.name = "Non-Color"
        return node.outputs[0]
    if "normal" not in kinds or len(kinds) > 1:
        colour = picture(kinds[0])
        if name.startswith(NAME):
            shade = nodes.new("ShaderNodeMix")
            shade.data_type, shade.blend_type = "RGBA", "MULTIPLY"
            shade.inputs[0].default_value, shade.inputs[7].default_value = 1, (SHADE, SHADE, SHADE, 1)
            links.new(colour, shade.inputs[6])
            colour = shade.outputs[2]
        links.new(colour, shader.inputs["Base Color"])
    if "orm" in kinds:
        split = nodes.new("ShaderNodeSeparateColor")
        links.new(picture("orm"), split.inputs[0])
        links.new(split.outputs[1], shader.inputs["Roughness"])
        links.new(split.outputs[2], shader.inputs["Metallic"])
        if name.startswith(NAME):
            sky(material, split)
    if "normal" in kinds:
        bend = nodes.new("ShaderNodeNormalMap")
        links.new(picture("normal"), bend.inputs["Color"])
        links.new(bend.outputs[0], shader.inputs["Normal"])


def worn(name, colour, metal, rough, look, orm=None, relief="worn_normal"):
    """A material, new or not, that wears one of the looks that repeat in its own colour."""
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_fake_user = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def picture(kind):
        node = nodes.new("ShaderNodeTexImage")
        path = picture_file(kind)
        node.image = bpy.data.images.load(str(path), check_existing=True) if path.exists() else bpy.data.images.new(path.stem, 8, 8)
        if not kind.endswith("color"):
            node.image.colorspace_settings.name = "Non-Color"
        return node.outputs[0]
    tint = nodes.new("ShaderNodeMix")
    tint.data_type, tint.blend_type = "RGBA", "MULTIPLY"
    tint.inputs[0].default_value, tint.inputs[7].default_value = 1, (*colour, 1)
    links.new(picture(look + "_color"), tint.inputs[6])
    links.new(tint.outputs[2], shader.inputs["Base Color"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(picture(orm or look + "_orm"), split.inputs[0])
    for channel, value, slot in ((1, rough, "Roughness"), (2, metal, "Metallic")):
        times = nodes.new("ShaderNodeMath")
        times.operation = "MULTIPLY"
        times.inputs[1].default_value = value
        links.new(split.outputs[channel], times.inputs[0])
        links.new(times.outputs[0], shader.inputs[slot])
    if relief:
        bend = nodes.new("ShaderNodeNormalMap")
        links.new(picture(relief), bend.inputs["Color"])
        links.new(bend.outputs[0], shader.inputs["Normal"])


def sky(material, split):
    """Hands the sheet's red channel, how much sky a place sees, to the glTF exporter, which looks for a group of this name."""
    title = "glTF Material Output"
    group = bpy.data.node_groups.get(title)
    if group is None:
        group = bpy.data.node_groups.new(title, "ShaderNodeTree")
        group.interface.new_socket("Occlusion", socket_type="NodeSocketFloat")
    node = material.node_tree.nodes.new("ShaderNodeGroup")
    node.node_tree = group
    material.node_tree.links.new(split.outputs[0], node.inputs[0])


BEVELLED = ("Fuselage", "Wings", "Tail", "External Stores", "Landing Gear")


def bevel(work, width=.003):
    """Takes the knife edge off plates and boxes, so that their edges catch the light. Thin edges stay as they are."""
    def deep(face, edge):
        a, b = (v.co for v in edge.verts)
        way = (b - a).normalized()
        return max(((v.co - a) - way * (v.co - a).dot(way)).length for v in face.verts)
    edges = [e for e in work.edges if len(e.link_faces) == 2 and e.is_convex and e.calc_face_angle(0) > math.radians(50)
             and e.calc_length() > width * 3 and all(deep(f, e) > width * 3 for f in e.link_faces)]
    if edges:
        bmesh.ops.bevel(work, geom=edges, offset=width, offset_type="OFFSET", segments=1, profile=.5, affect="EDGES", clamp_overlap=True)
        bmesh.ops.dissolve_degenerate(work, edges=work.edges, dist=.0002)


def add(name, part, collection, material, smooth=30, hinge=None):
    """One object. With a hinge, two points on its axis, it sits at the first and its own x axis runs along the hinge."""
    place = Matrix()
    if hinge:
        a, b = (to_blender(p) for p in hinge)
        x = (b - a).normalized()
        if x.x < 0 or (abs(x.x) < .3 and x.z < 0):
            x = -x
        back = Vector((0, -1, 0))
        up = x.cross(-back).normalized()
        y = up.cross(x).normalized()
        place = Matrix((x, y, up)).transposed().to_4x4()
        place.translation = a
    away = place.inverted()
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([away @ to_blender(p) for p in part.points], [], part.faces)
    work = bmesh.new()
    work.from_mesh(mesh)
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=.0004)
    bmesh.ops.dissolve_degenerate(work, edges=work.edges, dist=.0002)
    bmesh.ops.recalc_face_normals(work, faces=work.faces)
    if collection in BEVELLED and material in ("paint", "gear_white", "gear_metal"):
        bevel(work)
    for edge in work.edges:
        edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(0) < math.radians(smooth)
    for face in work.faces:
        face.smooth = True
    work.to_mesh(mesh)
    work.free()
    mesh.materials.append(bpy.data.materials[material])
    thing = bpy.data.objects.new(name, mesh)
    thing.matrix_world = place
    bpy.data.collections[collection].objects.link(thing)
    return thing


def pair(name, part, collection, material, smooth=30, hinge=None):
    """The right side as given, and its mirror image on the left."""
    add(name + "Right", part, collection, material, smooth, hinge)
    add(name + "Left", part.flipped(), collection, material, smooth, hinge and [(-x, y, z) for x, y, z in hinge])
