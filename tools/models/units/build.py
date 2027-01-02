"""Builds the vehicles and aircraft that are not flown by the player. From the project's folder:
  python tools/models/units/make.py [name ...]      does all of it, for the named ones or for every one
This is its first step, run inside Blender for one of them: shape, unwrapping, what the painter has to know about every texel, and the
simpler versions for a distance. Blender's own file is saved beside it in out/ for looking at."""
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import addon_utils
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import kit
import aircraft
import vehicles

name = sys.argv[sys.argv.index("--") + 1]
OUT = HERE / "out"
OUT.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
model = {**vehicles.ALL, **aircraft.ALL}[name]()
# Share of the triangles kept and the smallest part, in metres, in each version, and the error in metres the game may take it for.
LODS = model.look.get("lods") or [(1, 0, 0), (.5, .2, .03), (.22, .5, .1), (.07, 1.2, .3)]


def mesh_arrays(mesh):
    mesh.calc_loop_triangles()
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", points)
    tris = np.empty(len(mesh.loop_triangles) * 3, np.int32)
    mesh.loop_triangles.foreach_get("vertices", tris)
    return points.reshape(-1, 3), tris.reshape(-1, 3)


def placed(points, tris, matrix):
    m = np.array(matrix, np.float32)
    moved = points @ m[:3, :3].T + m[:3, 3]
    return moved, tris if matrix.determinant() > 0 else tris[:, ::-1]


def size_of(part):
    points, _ = mesh_arrays(part.mesh)
    return float(np.linalg.norm(np.ptp(points, 0)))


for part in model.parts:
    long = size_of(part)
    if part.lods is None:
        part.lods = (0, max(i for i, (_, least, _) in enumerate(LODS) if long >= least))

# --- Drop what can never be seen, such as the end of a pipe inside the hull ---
rng = np.random.default_rng(1)
rays = rng.normal(size=(40, 3))
rays /= np.linalg.norm(rays, axis=1)[:, None]
for group in {p.group for p in model.parts}:
    soup, faces, count = [], [], 0
    for part in model.parts:
        if part.group != group or part.kind == "glass" or part.lods[0] > 0:
            continue
        points, tris = mesh_arrays(part.mesh)
        for twin in [Matrix()] + part.twins:
            moved, turned = placed(points, tris, twin)
            soup.append(moved)
            faces.append(turned + count)
            count += len(moved)
    tree = BVHTree.FromPolygons(np.concatenate(soup).tolist(), np.concatenate(faces).tolist(), all_triangles=True)
    for part in model.parts:
        if part.group != group or part.kind == "glass" or part.lods[0] > 0 or len(part.twins) > 15:
            continue
        gone = []
        for face in part.mesh.polygons:
            corners = [part.mesh.vertices[i].co for i in face.vertices]
            middle = sum(corners, Vector()) / len(corners)
            spots = [middle] + [c.lerp(middle, .06) for c in corners]
            if len(corners) == 4:
                spots += [(corners[i] + corners[i - 1]) / 2 * .94 + middle * .06 for i in range(4)]
            seen = False
            for twin in [Matrix()] + part.twins:
                normal = (twin.to_3x3() @ face.normal).normalized()
                for spot in spots:
                    at = twin @ spot + normal * .002
                    for ray in rays:
                        way = Vector(ray)
                        if way.dot(normal) < 0:
                            way.negate()
                        if tree.ray_cast(at, way)[0] is None:
                            seen = True
                            break
                    if seen:
                        break
                if seen:
                    break
            if not seen:
                gone.append(face.index)
        if gone:
            import bmesh
            bm = bmesh.new()
            bm.from_mesh(part.mesh)
            bm.faces.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[bm.faces[i] for i in gone], context="FACES")
            bm.to_mesh(part.mesh)
            bm.free()
model.parts = [p for p in model.parts if len(p.mesh.polygons)]


# --- One sheet for all of it ---
def linked(mesh, title):
    thing = bpy.data.objects.new(title, mesh)
    bpy.context.scene.collection.objects.link(thing)
    return thing


def joined(title, pieces):
    """One mesh of (part, matrix) pairs, which remembers each face's kind and part."""
    verts, polys, kinds, owner, uvs, base = [], [], [], [], [], 0
    for index, matrix in pieces:
        mesh = model.parts[index].mesh
        turn = matrix.determinant() < 0
        verts += [matrix @ v.co for v in mesh.vertices]
        layer = mesh.uv_layers.active
        for face in mesh.polygons:
            loops = list(face.loop_indices)
            loops = loops[::-1] if turn else loops
            polys.append([mesh.loops[i].vertex_index + base for i in loops])
            if layer:
                uvs += [layer.uv[i].vector[:] for i in loops]
            kinds.append(kit.NAMES.index(model.parts[index].kind))
            owner.append(index)
        base += len(mesh.vertices)
    mesh = bpy.data.meshes.new(title)
    mesh.from_pydata(verts, [], polys)
    mesh.attributes.new("kind", "INT", "FACE").data.foreach_set("value", kinds)
    mesh.attributes.new("owner", "INT", "FACE").data.foreach_set("value", owner)
    if uvs:
        mesh.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(uvs, np.float32).ravel())
    return linked(mesh, title)


def only(*things):
    bpy.ops.object.select_all(action="DESELECT")
    for thing in things:
        thing.select_set(True)
    bpy.context.view_layer.objects.active = things[0]


one = Matrix()
sheet = joined("Sheet", [(i, one) for i in range(len(model.parts))])
only(sheet)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(model.look.get("unwrap", 62)), island_margin=0, scale_to_bounds=False, area_weight=.6)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.average_islands_scale()
# What is black, hidden in the tracks or only seen from afar needs less of the sheet.
LESS = {"belt": .35, "track": .8, "rubber": .6, "soot": .25, "dark": .8, "canvas": .8}
bpy.ops.object.mode_set(mode="OBJECT")
wide = np.empty(len(sheet.data.loops) * 2, np.float32)
sheet.data.uv_layers.active.data.foreach_get("uv", wide)
shares = np.repeat([LESS.get(model.parts[a.value].kind, 1) for a in sheet.data.attributes["owner"].data], [len(f.vertices) for f in sheet.data.polygons])
sheet.data.uv_layers.active.data.foreach_set("uv", (wide.reshape(-1, 2) * shares[:, None]).astype(np.float32).ravel())
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=4 / model.sheet, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")
# Hand each part its own piece of the sheet, which its twins will share.
flat = np.empty(len(sheet.data.loops) * 2, np.float32)
sheet.data.uv_layers.active.data.foreach_get("uv", flat)
flat, start = flat.reshape(-1, 2), 0
for part in model.parts:
    count = len(part.mesh.loops)
    order = np.array([i for face in part.mesh.polygons for i in face.loop_indices])
    mine = np.empty((count, 2), np.float32)
    mine[order] = flat[start:start + count]
    part.mesh.uv_layers.new(name="UVMap").data.foreach_set("uv", mine.ravel())
    start += count

# --- What the painter needs: place, direction, kind, sky seen and sharp edges ---
addon_utils.enable("cycles")
scene = bpy.context.scene
scene.render.engine = "CYCLES"
cards = bpy.context.preferences.addons["cycles"].preferences
cards.compute_device_type = "OPTIX"
cards.get_devices()
for device in cards.devices:
    device.use = device.type == "OPTIX"
scene.cycles.device = "GPU"
far = [i for i, p in enumerate(model.parts) if p.lods[0] > 0]
near = [i for i in range(len(model.parts)) if i not in far]
bpy.data.objects.remove(sheet)
shown = [joined("Near", [(i, one) for i in near])] + ([joined("Far", [(i, one) for i in far])] if far else [])
others = joined("Others", [(i, t) for i in near if model.parts[i].kind != "glass" for t in model.parts[i].twins])
ground = bpy.data.meshes.new("Ground")
if model.look.get("ground", True):
    ground.from_pydata([(-20, -.02, -20), (20, -.02, -20), (20, -.02, 20), (-20, -.02, 20)], [], [(0, 1, 2, 3)])
linked(ground, "Ground")

material = bpy.data.materials.new("Look")
material.use_nodes = True
nodes, links = material.node_tree.nodes, material.node_tree.links
nodes.clear()
target, light, out = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
links.new(light.outputs[0], out.inputs["Surface"])
nodes.active = target
geometry, kinds, owners = nodes.new("ShaderNodeNewGeometry"), nodes.new("ShaderNodeAttribute"), nodes.new("ShaderNodeAttribute")
kinds.attribute_name, owners.attribute_name = "kind", "owner"
both = nodes.new("ShaderNodeCombineXYZ")
links.new(kinds.outputs["Fac"], both.inputs[0])
links.new(owners.outputs["Fac"], both.inputs[1])
both.inputs[2].default_value = 1
masks = nodes.new("ShaderNodeCombineXYZ")
scale = model.look.get("size", 1)
for channel, distance in ((0, 1.2 * scale), (2, .10 * scale)):
    sky = nodes.new("ShaderNodeAmbientOcclusion")
    sky.inputs["Distance"].default_value, sky.samples = distance, 8
    links.new(sky.outputs["AO"], masks.inputs[channel])
bend, dot = nodes.new("ShaderNodeBevel"), nodes.new("ShaderNodeVectorMath")
bend.inputs["Radius"].default_value, bend.samples, dot.operation = .028 * scale ** .5, 8, "DOT_PRODUCT"
links.new(bend.outputs[0], dot.inputs[0])
links.new(geometry.outputs["Normal"], dot.inputs[1])
links.new(dot.outputs["Value"], masks.inputs[1])
for thing in shown + [others]:
    thing.data.materials.append(material)
got = {}
for title, socket, samples in (("place", geometry.outputs["Position"], 1), ("normal", geometry.outputs["Normal"], 1), ("kind", both.outputs[0], 1), ("mask", masks.outputs[0], 24)):
    picture = bpy.data.images.new(title, model.sheet, model.sheet, float_buffer=True, is_data=True, alpha=True)
    target.image = picture
    links.new(socket, light.inputs[0])
    scene.cycles.samples = samples
    for thing in shown:
        others.hide_render = title != "mask"
        for other in shown:
            other.hide_render = other is not thing
        only(thing)
        bpy.ops.object.bake(type="EMIT", margin=0, use_clear=thing is shown[0])
    pixels = np.empty(model.sheet ** 2 * 4, np.float32)
    picture.pixels.foreach_get(pixels)
    got[title] = pixels.reshape(model.sheet, model.sheet, 4)[::-1, :, :3].astype(np.float32 if title == "place" else np.float16)
np.savez(OUT / f"{name}.npz", **got)


# --- The meshes the game gets ---
def soft_normals(points, tris, limit=math.cos(math.radians(model.look.get("smooth", 50)))):
    """A normal for every corner, which leans to the bigger faces, so that bevels look round and big plates flat."""
    a, b, c = (points[tris[:, i]] for i in range(3))
    area = np.cross(b - a, c - a)
    size = np.linalg.norm(area, axis=1)
    flat = area / np.maximum(size, 1e-12)[:, None]
    corner = tris.ravel()
    order = np.argsort(corner, kind="stable")
    face = order // 3
    starts = np.searchsorted(corner[order], np.arange(len(points) + 1))
    valence = np.diff(starts)
    many = valence[corner]
    left = np.repeat(np.arange(len(corner)), many)
    offset = np.arange(len(left)) - np.repeat(np.cumsum(many) - many, many)
    other = face[starts[corner[left]] + offset]
    alike = np.einsum("ij,ij->i", flat[left // 3], flat[other]) > limit
    total = np.zeros((len(corner), 3))
    for axis in range(3):
        total[:, axis] = np.bincount(left[alike], (area[other] )[alike, axis], len(corner))
    long = np.linalg.norm(total, axis=1)[:, None]
    return np.where(long > 1e-12, total / np.maximum(long, 1e-12), np.repeat(flat, 3, 0)).astype(np.float32)


blob, index = [], {"groups": {}, "lods": [l[2] for l in LODS], "sheet": model.sheet}
offset = 0
for group in sorted({p.group for p in model.parts}):
    surfaces = {}
    for level, (share, _, _) in enumerate(LODS):
        for surface in ("paint", "glass"):
            pieces = [(i, t) for i, p in enumerate(model.parts) if p.group == group and (p.kind == "glass") == (surface == "glass")
                      and p.lods[0] <= level <= p.lods[1] for t in [one] + p.twins]
            if not pieces:
                continue
            thing = joined("Level", pieces)
            if share < 1:
                # Counted from the finest, since small parts are gone already.
                wanted = share * surfaces[surface]["levels"][0]["triangles"]
                have = len(mesh_arrays(thing.data)[1])
                if have > wanted:
                    thing.modifiers.new("Fewer", "DECIMATE").ratio = wanted / have
            done = thing.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
            points, tris = mesh_arrays(done)
            loops = np.empty(len(done.loop_triangles) * 3, np.int32)
            done.loop_triangles.foreach_get("loops", loops)
            uv = np.empty(len(done.loops) * 2, np.float32)
            done.uv_layers.active.data.foreach_get("uv", uv)
            uv = uv.reshape(-1, 2)[loops]
            uv[:, 1] = 1 - uv[:, 1]
            normals = soft_normals(points, tris)
            rows = np.concatenate([points[tris.ravel()] - (np.array(model.pivot) if group != "body" else 0), normals, uv], 1).astype(np.float32)
            _, first, back = np.unique(np.round(rows, 4), axis=0, return_index=True, return_inverse=True)
            entry = surfaces.setdefault(surface, {"levels": [], "vertices": 0})
            entry["levels"].append({"level": level, "at": offset, "vertices": len(first), "triangles": len(tris)})
            # Godot's faces turn the other way round.
            data = rows[first].tobytes() + back.reshape(-1, 3)[:, ::-1].astype(np.int32).tobytes()
            blob.append(data)
            offset += len(data)
            bpy.data.objects.remove(thing)
    index["groups"][group] = surfaces
(OUT / f"{name}.bin").write_bytes(b"".join(blob))
box = np.concatenate([placed(mesh_arrays(p.mesh)[0], np.zeros((1, 3), int), t)[0] for p in model.parts for t in [one] + p.twins])
index |= {"marks": model.marks, "tags": [p.tag for p in model.parts],
          "mirrored": [any(t.determinant() < 0 for t in p.twins) for p in model.parts], "decals": model.decals, "look": {k: v for k, v in model.look.items()}, "kinds": kit.KINDS, "low": box.min(0).tolist(), "high": box.max(0).tolist()}
(OUT / f"{name}.json").write_text(json.dumps(index))
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / f"{name}.blend"), compress=True)
print("BUILT", name, "size", np.round(box.max(0) - box.min(0), 2), {g: {s: [l["triangles"] for l in e["levels"]] for s, e in x.items()} for g, x in index["groups"].items()})
