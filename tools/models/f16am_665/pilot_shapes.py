"""Tools for the F-16AM #665's pilot: shapes that carry their own flat layout, and shapes melted into one skin."""
import math

import bmesh
import bpy
import numpy as np

from cockpit import Frame, Kit
from mesh import to_blender

unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)


def mirrored(p, side):
    return np.array(p, float) * (side, 1, 1)


def smooth_path(points, steps=5):
    p = [np.array(points[0], float)] + [np.array(q, float) for q in points] + [np.array(points[-1], float)]
    return [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
            for a, b, c, d in zip(p, p[1:], p[2:], p[3:]) for t in np.linspace(0, 1, steps, endpoint=False)] + [p[-1]]


def outline(w, h, r, n=4):
    """A rectangle of half sizes w and h with round corners."""
    r = min(r, w, h)
    return [(sx * (w - r) + r * math.cos(a), sy * (h - r) + r * math.sin(a))
            for k, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))) for a in np.linspace(k * math.pi / 2, (k + 1) * math.pi / 2, n)]


class Shape(Kit):
    """A Kit whose rings and plates know their layout in metres, so the packed sheet has no stretched parts."""

    def rings(self, rings, material, closed=True, caps=True):
        rows = [np.array(r) for r in rings]
        n = len(rows[0])
        steps = [np.linalg.norm(np.roll(r, -1, 0) - r, axis=1) for r in rows]
        u = np.concatenate(([0], np.cumsum(np.mean(steps, 0))))
        v = np.concatenate(([0], np.cumsum([np.mean(np.linalg.norm(b - a, axis=1)) for a, b in zip(rows, rows[1:])])))
        for i, (a, b) in enumerate(zip(rows, rows[1:])):
            for j in range(n if closed else n - 1):
                k = (j + 1) % n
                self.poly([a[j], a[k], b[k], b[j]], material, [(u[j], v[i]), (u[j + 1], v[i]), (u[j + 1], v[i + 1]), (u[j], v[i + 1])])
        if caps and closed:
            for row in (rows[0][::-1], rows[-1]):
                middle = row.mean(0)
                x = unit(row[0] - middle)
                y = unit(np.cross(np.cross(x, row[n // 4] - middle), x))
                self.poly(list(row), material, [((p - middle).dot(x), (p - middle).dot(y)) for p in row])

    def plate(self, place, line, d0, d1, material, bevel=.0012, fill=(.55,), top=None):
        """A plate with a rounded edge. place(x, y, d) puts it anywhere, also on a curved surface, which more fill rings follow better."""
        line = np.array(line)
        middle = line.mean(0)
        out = line - middle
        out = out / np.linalg.norm(out, axis=1)[:, None]
        rows = [(line, d0, out * abs(d1 - d0)), (line, d1 - bevel, out * bevel)]
        rows += [(line - out * bevel * k, d1 - bevel * q, 0 * out) for k, q in ((.3, .3), (1, 0))]
        rows += [(middle + (rows[-1][0] - middle) * k, d1, 0 * out) for k in fill]
        n = len(line)
        for i, ((a, da, ga), (b, db, gb)) in enumerate(zip(rows, rows[1:])):
            m = top if top and i >= 2 else material
            for j in range(n):
                k = (j + 1) % n
                self.poly([place(*a[j], da), place(*a[k], da), place(*b[k], db), place(*b[j], db)], m, [a[j] + ga[j], a[k] + ga[k], b[k] + gb[k], b[j] + gb[j]])
        self.poly([place(*p, d1) for p in rows[-1][0]], top or material, list(rows[-1][0]))

    def box(self, f, w, h, d0, d1, material, r=.002, bevel=.0012, x=0, y=0, top=None):
        self.plate(lambda a, b, d: f.at(a + x, b + y, d), outline(w, h, r, 3 if r > .0006 else 1), d0, d1, material, bevel, (), top)

    def turned(self, f, profile, material, sides=20, x=0, y=0, lobes=0, deep=0.0):
        """Turned on a lathe, from the foot to the top; with lobes, scalloped like a knob."""
        far = np.concatenate(([0], np.cumsum([math.dist(a, b) for a, b in zip(profile, profile[1:])])))
        far = far[-1] - far + profile[-1][0]
        angles = np.linspace(0, 2 * math.pi, sides, endpoint=False)
        wave = [1 - deep * (.5 - .5 * math.cos(lobes * a)) for a in angles]
        rows = [[f.at(x + r * w * math.cos(a), y + r * w * math.sin(a), d) for a, w in zip(angles, wave)] for r, d in profile]
        flat = [[(s * math.cos(a), s * math.sin(a)) for a in angles] for s in far]
        for i in range(len(rows) - 1):
            for j in range(sides):
                k = (j + 1) % sides
                self.poly([rows[i][j], rows[i][k], rows[i + 1][k], rows[i + 1][j]], material, [flat[i][j], flat[i][k], flat[i + 1][k], flat[i + 1][j]])
        self.poly(rows[-1], material, flat[-1])

    def bolt(self, f, x=0, y=0, d=0.0, r=.003, material="steel"):
        self.turned(f, [(r, d - .001), (r, d + .0008), (r * .75, d + .0014)], material, 10, x, y)
        for w, h in ((r * .55, r * .12), (r * .12, r * .55)):
            self.box(f, w, h, d + .0010, d + .0016, "hard", 0, .0001, x, y)

    def band(self, points, outs, half, thick, material, steps=5, round_=False, edge=None):
        """Webbing, or a stuffed pad if round_, through the points; outs says for each which way it faces. half and thick may differ along it."""
        line, faces = smooth_path(points, steps), smooth_path(outs, steps)
        at = np.linspace(0, len(points) - 1, len(line))
        halves, thicks = (np.interp(at, range(len(points)), np.broadcast_to(k, len(points))) for k in (half, thick))
        rows, sides = [], []
        for i, (p, n) in enumerate(zip(line, faces)):
            way = line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]
            side = unit(np.cross(way, n))
            n = unit(np.cross(side, way))
            w, t = halves[i], thicks[i]
            if round_:
                power = lambda v, k: math.copysign(abs(v) ** k, v)
                rows.append([p + side * w * power(math.cos(a), .55) + n * t * (.5 + .5 * power(math.sin(a), .8)) for a in np.linspace(0, 2 * math.pi, 14, endpoint=False)])
            else:
                rows.append([p + side * w * x + n * t * y for x, y in ((-1, 0), (-1, .7), (-.93, 1), (.93, 1), (1, .7), (1, 0))])
            sides.append((p + side * w + n * t * .5, p - side * w + n * t * .5))
        self.rings(rows, material)
        if edge:
            for k in (0, 1):
                self.cord([s[k] for s in sides], .0022, edge, 5)

    def cord(self, points, radius, material, sides=6, closed=False):
        """A thin line exactly through the points."""
        rows, side = [], None
        count = len(points)
        for i, p in enumerate(points):
            way = unit(points[(i + 1) % count if closed else min(i + 1, count - 1)] - points[i - 1 if closed else max(i - 1, 0)])
            if side is None:
                side = np.cross(way, (0, 1, 0) if abs(way[1]) < .9 else (0, 0, 1))
            side = unit(side - way * side.dot(way))
            up = np.cross(way, side)
            rows.append([p + radius * (math.cos(a) * side + math.sin(a) * up) for a in np.linspace(0, 2 * math.pi, sides, endpoint=False)])
        self.rings(rows + rows[:1] if closed else rows, material, caps=not closed)

    def hose(self, points, radius, material, pitch=.0085, sides=14):
        """A soft corrugated hose: full round ribs with narrow grooves between."""
        line = smooth_path(points, 24)
        far = np.concatenate(([0], np.cumsum([np.linalg.norm(b - a) for a, b in zip(line, line[1:])])))
        wave = ((0, .80), (.22, .96), (.78, .96))
        at = [(k + s) * pitch for k in range(int(far[-1] / pitch)) for s, _ in wave] + [int(far[-1] / pitch) * pitch]
        size = [r for _ in range(int(far[-1] / pitch)) for _, r in wave] + [.8]
        middle = [np.array([np.interp(s, far, [p[k] for p in line]) for k in range(3)]) for s in at]
        side, rows = np.array((1.0, 0, 0)), []
        for i, (p, r) in enumerate(zip(middle, size)):
            way = unit(middle[min(i + 1, len(middle) - 1)] - middle[max(i - 1, 0)])
            side = unit(side - way * side.dot(way))
            up = np.cross(way, side)
            rows.append([p + radius * r * (math.cos(a) * side + math.sin(a) * up) for a in np.linspace(0, 2 * math.pi, sides, endpoint=False)])
        self.rings(rows, material)
        return middle

    def blob(self, middle, radii, material="-"):
        turn = np.linspace(0, 2 * math.pi, 20, endpoint=False)
        self.rings([[np.array(middle) + np.array(radii) * (math.sin(p) * math.cos(a), math.cos(p), math.sin(p) * math.sin(a)) for a in turn] for p in np.linspace(.08, math.pi - .08, 12)], material)

    def made(self, name, weight=1.0, smooth=40):
        """An object from the polygons, in the pilot's collection; weight is how much of the sheet it gets for its size."""
        mesh = bpy.data.meshes.new(name)
        points, faces = [], []
        for corners, _, _ in self.polys:
            faces.append(tuple(range(len(points), len(points) + len(corners))))
            points += [to_blender(p) for p in corners]
        mesh.from_pydata(points, [], faces)
        names = sorted({m for _, m, _ in self.polys})
        for m in names:
            mesh.materials.append(bpy.data.materials["pilot_" + m])
        layer, metres = mesh.uv_layers.new(name="UVMap"), mesh.uv_layers.new(name="Metres")
        for face, (corners, material, uvs) in zip(mesh.polygons, self.polys):
            face.material_index = names.index(material)
            for loop, at in zip(face.loop_indices, uvs if uvs is not None else [(p[0], p[1]) for p in corners]):
                layer.uv[loop].vector = [k * weight for k in at]
                metres.uv[loop].vector = at
        work = bmesh.new()
        work.from_mesh(mesh)
        bmesh.ops.remove_doubles(work, verts=work.verts, dist=.00003)
        bmesh.ops.recalc_face_normals(work, faces=work.faces)
        for edge in work.edges:
            edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(0) < math.radians(smooth)
        for face in work.faces:
            face.smooth = True
        work.to_mesh(mesh)
        work.free()
        return linked(name, mesh)


def linked(name, mesh):
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    return thing


def modified(thing, *modifiers):
    """Applies modifiers, each (type, settings)."""
    for kind, values in modifiers:
        modifier = thing.modifiers.new(kind, kind)
        for key, value in values.items():
            setattr(modifier, key, value)
    done = bpy.data.meshes.new_from_object(thing.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    thing.modifiers.clear()
    thing.data = done
    return thing


def melted(name, shape, voxel, soften=5):
    """One closed skin round overlapping closed shapes."""
    mesh = bpy.data.meshes.new(name)
    points, faces = [], []
    for corners, _, _ in shape.polys:
        faces.append(tuple(range(len(points), len(points) + len(corners))))
        points += [to_blender(p) for p in corners]
    mesh.from_pydata(points, [], faces)
    return modified(linked(name, mesh), ("WELD", {"merge_threshold": .0001}), ("REMESH", {"mode": "VOXEL", "voxel_size": voxel}), ("SMOOTH", {"iterations": soften, "factor": .5}))
