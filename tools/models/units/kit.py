"""Shapes for the vehicles and aircraft, in the game's axes: x right, y up, z aft, in metres. Every part gets small bevels.
A part may have twins (the other wheels, the other side), which share its place on the painted sheet."""
import math
import random

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

FLIP = Matrix.Diagonal((-1, 1, 1, 1))
# What a part is made of: colour (0 to 1, as on a screen), metallic, roughness. "paint" and "glass" are set per vehicle.
KINDS = {
    "paint": ((.34, .37, .28), 0, .72), "dark": ((.10, .105, .10), .1, .62), "steel": ((.36, .35, .34), .85, .42), "rubber": ((.085, .083, .080), 0, .88),
    "track": ((.20, .175, .155), .55, .62), "belt": ((.15, .135, .125), .3, .75), "optic": ((.035, .05, .06), .3, .08), "canvas": ((.33, .32, .25), 0, .95),
    "lamp": ((.42, .43, .42), .5, .12), "red": ((.30, .04, .03), 0, .4), "bare": ((.55, .54, .52), .95, .34), "burnt": ((.25, .215, .195), .8, .5),
    "pale": ((.72, .73, .70), 0, .5), "soot": ((.03, .03, .03), 0, .95), "wood": ((.38, .29, .19), 0, .85), "paint2": ((.30, .33, .25), 0, .74),
    "radome": ((.43, .44, .40), 0, .6), "skin": ((.60, .46, .38), 0, .6), "cloth": ((.27, .30, .24), 0, .9), "glass": ((.10, .12, .12), 0, .05),
    "amber": ((.50, .24, .04), 0, .25), "cockpit": ((.22, .36, .38), 0, .6), "blade": ((.12, .125, .13), .2, .42), "tip": ((.74, .60, .16), 0, .5)}
NAMES = list(KINDS)


def vec(p):
    return p if isinstance(p, Vector) else Vector(p)


def along(a, b):
    """A frame at a whose z axis points to b."""
    a, z = vec(a), (vec(b) - vec(a)).normalized()
    side = Vector((0, 1, 0)) if abs(z.y) < .9 else Vector((1, 0, 0))
    x = side.cross(z).normalized()
    return Matrix.Translation(a) @ Matrix((x, z.cross(x), z)).transposed().to_4x4()


def tilt(at, up=0, yaw=0, roll=0):
    """Moved there and turned, in degrees: up raises the front, yaw turns it left."""
    return Matrix.Translation(vec(at)) @ Matrix.Rotation(math.radians(yaw), 4, "Y") @ Matrix.Rotation(math.radians(up), 4, "X") @ Matrix.Rotation(math.radians(roll), 4, "Z")


class Part:
    def __init__(self, mesh, kind, group, twins, lods, tag):
        self.mesh, self.kind, self.group, self.twins, self.lods, self.tag = mesh, kind, group, twins, lods, tag


class Model:
    """pivot is where the turret's own mesh turns."""

    def __init__(self, name, sheet=2048, pivot=(0, 0, 0), **look):
        self.name, self.sheet, self.pivot, self.look = name, sheet, vec(pivot), look
        self.parts, self.marks, self.decals = [], [], []
        self.group, self.frame, self.both, self.lods = "body", Matrix(), False, None
        self.tag = ""  # which part of an aircraft's drawn paint the next parts wear

    # --- where the next parts go ---
    def at(self, frame=None, both=None, group=None, lods=None):
        """with m.at(frame, both=True): parts go in this frame, and on the left as well."""
        return _Place(self, frame, both, group, lods)

    def _keep(self, bm, kind, bevel, twins, sharp=28, inside=False):
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel:
            bmesh.ops.dissolve_limit(bm, angle_limit=.01, verts=bm.verts, edges=bm.edges)
            edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(sharp)]
            bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, profile=.5, affect="EDGES", clamp_overlap=True)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.transform(self.frame)
        if (self.frame.determinant() < 0) != inside:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(kind)
        bm.to_mesh(mesh)
        bm.free()
        twins = [self.frame @ t @ self.frame.inverted() for t in twins or []]
        if self.both:
            twins = twins + [FLIP] + [FLIP @ t for t in twins]
        self.parts.append(Part(mesh, kind, self.group, twins, self.lods, self.tag))
        return self.parts[-1]

    # --- shapes ---
    def solid(self, points, kind="paint", bevel=.014, mirror=True, twins=None):
        """The smallest convex body round these points, and round their mirror images too unless mirror is off."""
        bm = bmesh.new()
        every = {tuple(round(c, 5) for c in p) for p in points}
        if mirror:
            every |= {(-x, y, z) for x, y, z in every}
        got = bmesh.ops.convex_hull(bm, input=[bm.verts.new(p) for p in sorted(every)])
        bmesh.ops.delete(bm, geom=[g for g in {*got["geom_interior"], *got["geom_unused"]} if isinstance(g, bmesh.types.BMVert)], context="VERTS")
        return self._keep(bm, kind, bevel, twins)

    def box(self, low, high, kind="paint", bevel=.01, twins=None):
        return self.solid([(x, y, z) for x in (low[0], high[0]) for y in (low[1], high[1]) for z in (low[2], high[2])], kind, bevel, False, twins)

    def loft(self, rings, kind="paint", bevel=0, caps=True, twins=None, sharp=28, inside=False):
        """Skin over rings with the same number of points each, seen from within if inside."""
        bm = bmesh.new()
        rows = [[bm.verts.new(p) for p in ring] for ring in rings]
        for a, b in zip(rows, rows[1:]):
            for i in range(len(a)):
                j = (i + 1) % len(a)
                bm.faces.new((a[i], a[j], b[j], b[i]))
        if caps:
            bm.faces.new(rows[0][::-1])
            bm.faces.new(rows[-1])
        return self._keep(bm, kind, bevel, twins, sharp, inside)

    def lathe(self, a, b, profile, kind="paint", points=20, twins=None, caps=True, bevel=0):
        """Turned round the line from a to b: (metres from a, radius)."""
        place = along(a, b)
        return self.loft([[place @ Vector((max(r, .0008) * math.cos(t), max(r, .0008) * math.sin(t), z))
                           for t in (math.tau * i / points for i in range(points))] for z, r in profile], kind, bevel, caps, twins)

    def rod(self, a, b, r, kind="paint", points=10, twins=None, r2=None, bevel=0):
        long = (vec(b) - vec(a)).length
        e = min(bevel, r * .5, long * .3)
        profile = [(0, r), (long, r if r2 is None else r2)]
        if e:
            profile = [(0, r - e), (e, r), (long - e, profile[1][1]), (long, profile[1][1] - e)]
        return self.lathe(a, b, profile, kind, points, twins)

    def pipe(self, path, r, kind="dark", points=6, twins=None):
        path = [vec(p) for p in path]
        rings = []
        for i, p in enumerate(path):
            way = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            frame = along(p, p + way)
            rings.append([frame @ Vector((r * math.cos(t), r * math.sin(t), 0)) for t in (math.tau * k / points for k in range(points))])
        return self.loft(rings, kind, 0, True, twins)

    def dome(self, at, size, kind="paint", points=16, rows=4):
        """The upper half of an egg; size is half its width, its height and half its length."""
        at, rings = vec(at), []
        for i in range(rows + 1):
            up = math.pi / 2 * min(i / rows, .97)
            rings.append([at + Vector((size[0] * math.cos(up) * math.cos(t), size[1] * math.sin(up), size[2] * math.cos(up) * math.sin(t)))
                          for t in (math.tau * k / points for k in range(points))])
        return self.loft(rings, kind)

    def blade(self, stations, thick, kind="paint", profile=((0, 0), (.02, .35), (.08, .7), (.25, 1), (.5, .92), (.78, .5), (1, .05)), rounds=True):
        """A wing or fin: stations of front point, rear point and thickness, which lies along thick."""
        thick, rings = vec(thick), []
        for front, rear, depth in stations:
            front, rear = vec(front), vec(rear)
            upper = [front.lerp(rear, t) + thick * depth * h / 2 for t, h in profile]
            rings.append(upper + [front.lerp(rear, t) - thick * depth * h / 2 for t, h in profile[:0:-1]])
        return self.loft(rings, kind, sharp=60)

    # --- running gear ---
    def wheel(self, x, y, z, r, width, tyre=.22, hub="paint", bolts=8, lods=None, twins=None, dish=.3, points=22):
        """A road wheel facing out at x, the middle of its width. tyre is the share of the radius that is rubber."""
        rim, w = r * (1 - tyre), width / 2
        with self.at(both=True, lods=lods):
            self.lathe((x - w, y, z), (x + w, y, z), [(0, rim * .9), (0, r - .02), (.02, r), (width - .02, r), (width, r - .02), (width, rim), (w * 1.2, rim * .95)], "rubber", points, twins)
            self.lathe((x - w * .6, y, z), (x + w, y, z), [(0, rim), (w * 1.56, rim), (w * 1.5, rim * .9), (w * (1.6 - dish), rim * .62), (w * (1.6 - dish * .7), rim * .42),
                                                     (w * 1.6, rim * .36), (w * 1.78, rim * .30), (w * 1.8, rim * .1)], hub, points, twins)
            if bolts:
                with self.at(lods=(0, 0)):
                    for i in range(bolts):
                        t = math.tau * i / bolts
                        p = (x + w * (1 - dish * .9), y + rim * .5 * math.sin(t), z + rim * .5 * math.cos(t))
                        self.rod(p, (p[0] + .03, p[1], p[2]), .017, "steel", 6, twins)

    def track(self, x, width, circles, pitch=.15, thick=.045, pads=True, sag=.02, horn=True):
        """Links round circles given as (z, y, radius), in order round the outside, and a plain belt for a distance."""
        loop = _belt(circles, thick / 2)
        total = sum((b - a).length for a, b in zip(loop, loop[1:] + loop[:1]))
        count = round(total / pitch)
        step, spots = total / count, []
        for i in range(count):
            p, way = _walk(loop, (i + .5) * step)
            out = Vector((way.y, -way.x))
            spots.append(Matrix(((1, 0, 0, x), (0, out.y, way.y, p.y), (0, out.x, way.x, p.x), (0, 0, 0, 1))))
        first = spots[0]
        for s in spots:
            if s.determinant() < 0:
                s.col[0] = -s.col[0]
                s.col[3][0] = x
        twins, h, w = [s @ first.inverted() for s in spots[1:]], thick / 2, width / 2
        with self.at(both=True, lods=(0, 0)):
            with self.at(first):
                self.solid([(sx * w, sy * h * .55, sz * step * .43) for sx in (1, -1) for sy in (1, -1) for sz in (1, -1)], "track", 0, False, [first.inverted() @ t @ first for t in twins])
                inner = [first.inverted() @ t @ first for t in twins]
                for side in ((-1, 1) if pads else (0,)):
                    c, half = side * w * .5, w * (.42 if pads else .94)
                    self.solid([(c + sx * half * (1 if sy < 0 else .9), h * .5 if sy < 0 else h * 1.7, sz * step * (.36 if sy < 0 else .24)) for sx in (1, -1) for sy in (1, -1) for sz in (1, -1)],
                               "rubber" if pads else "track", 0, False, inner)
                if horn:
                    self.solid([(.022 * sx, -h * .5, sz * step * .25) for sx in (1, -1) for sz in (1, -1)] + [(0, -h * .5 - .075, sz * step * .1) for sz in (1, -1)], "track", 0, False, inner)
        with self.at(both=True, lods=(1, 9)):
            outer, inside = _thin(_belt(circles, thick * 1.1)), None
            rings = []
            for i, p in enumerate(outer):
                way = (outer[(i + 1) % len(outer)] - outer[i - 1]).normalized()
                out = Vector((way.y, -way.x))
                q = p - out * thick * 1.3
                rings.append([(x - w, p.y, p.x), (x + w, p.y, p.x), (x + w, q.y, q.x), (x - w, q.y, q.x)])
            self.loft(rings + rings[:1], "belt", 0, False)

    def tyre(self, x, y, z, r, width, hub="paint", twins=None, points=28, bolts=10):
        """A big road tyre with lugs, standing at the middle x of its width."""
        w, rim = width / 2, r * .56
        with self.at(both=True):
            self.lathe((x - w, y, z), (x + w, y, z), [(.01, rim), (0, r * .74), (width * .1, r * .93), (width * .22, r * .975), (width * .78, r * .975), (width * .9, r * .93), (width, r * .74), (width - .01, rim), (w * 1.2, rim * .95)],
                       "rubber", points, twins)
            self.lathe((x - w * .5, y, z), (x + w, y, z), [(0, rim), (w * 1.44, rim * 1.02), (w * 1.46, rim * .93), (w * 1.1, rim * .84), (w * .95, rim * .5), (w * 1.25, rim * .42), (w * 1.38, rim * .34), (w * 1.4, .02)],
                       hub, points, twins)
            with self.at(lods=(0, 0)):
                for i in range(bolts):
                    t = math.tau * i / bolts
                    p = (x + w * .44, y + rim * .66 * math.sin(t), z + rim * .66 * math.cos(t))
                    self.rod(p, (p[0] + .05, p[1], p[2]), .018, "steel", 6, twins)
                step = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / points, 4, "X") @ Matrix.Translation((-x, -y, -z))
                for way, start in ((1, Matrix()), (-1, step)):
                    with self.at(start):
                        self.solid([(x + way * sx, y + r * up, z + dz + slant) for sx, slant in ((.02, .0), (w * .93, .07)) for up, dz in ((.95, -.032), (.95, .032), (1.0, -.022), (1.0, .022))],
                                   "rubber", 0, False, [start.inverted() @ t @ start for t in _spun(Vector((x, y, z)), points, twins)])

    # --- small things ---
    def bolts(self, points, r=.016, out=(0, 1, 0), high=.014, kind="paint"):
        points = [vec(p) for p in points]
        with self.at(lods=(0, 0)):
            self.rod(points[0], points[0] + vec(out) * high, r, kind, 6, [Matrix.Translation(p - points[0]) for p in points[1:]])

    def hatch(self, at, r, kind="paint", high=.05, handle=True, points=20, up=(0, 1, 0)):
        at, up = vec(at), vec(up)
        self.lathe(at, at + up, [(-.03, r * 1.1), (high * .4, r * 1.1), (high * .45, r), (high * .9, r), (high, r * .93), (high * 1.08, r * .1)], kind, points)
        if handle:
            with self.at(lods=(0, 0)):
                self.pipe([at + up * high + Vector((-.09, 0, r * .45)), at + up * (high + .05) + Vector((-.07, 0, r * .45)), at + up * (high + .05) + Vector((.07, 0, r * .45)), at + up * high + Vector((.09, 0, r * .45))], .009, "dark", 5)

    def periscope(self, at, yaw=0, size=(.15, .09, .11)):
        with self.at(tilt(at, 0, yaw)):
            w, h, d = size
            self.solid([(sx * w / 2, 0, sz * d / 2) for sx in (1, -1) for sz in (1, -1)] + [(sx * w / 2, h, z) for sx in (1, -1) for z in (-d * .3, d / 2)], "paint", .006, False)
            self.box((-w * .4, h * .28, -d * .52), (w * .4, h * .85, -d * .36), "optic", 0)

    def lamp(self, at, r=.09, guard=True, way=(0, 0, -1)):
        at, way = vec(at), vec(way)
        self.lathe(at - way * r * 1.1, at + way, [(0, r * .45), (r * .5, r * .95), (r * 1.1, r), (r * 1.12, r * .88)], "paint", 14)
        self.lathe(at, at + way, [(0, r * .88), (r * .12, r * .5), (r * .16, .004)], "lamp", 14)
        if guard:
            with self.at(lods=(0, 1)):
                for x in (-r * 1.25, r * 1.25):
                    self.pipe([at + Vector((x, -r * 1.2, r)), at + Vector((x, -r, -r * .7)), at + Vector((x, r, -r * .7)), at + Vector((x, r * 1.25, r))], .008, "paint", 5)

    def smoke_tubes(self, at, out, count, gap=.1, r=.045, long=.22, way=(0, 0, 1)):
        at, out, way = vec(at), vec(out).normalized(), vec(way)
        self.lathe(at, at + out, [(0, r * .9), (.02, r), (long, r), (long, r * .8), (long - .03, r * .78)], "paint", 10, [Matrix.Translation(way * gap * i) for i in range(1, count)])
        self.lathe(at + out * (long - .025), at + out, [(0, r * .78), (.01, r * .1)], "dark", 10, [Matrix.Translation(way * gap * i) for i in range(1, count)])

    def cable(self, points, r=.016):
        with self.at(lods=(0, 1)):
            self.pipe(points, r, "steel", 6)

    def aerial(self, at, high=1.6, lean=.06):
        at = vec(at)
        with self.at(lods=(0, 2)):
            self.rod(at, at + Vector((0, .14, 0)), .03, "dark", 8)
            self.rod(at + Vector((0, .14, 0)), at + Vector((lean * .4, high, lean * high)), .008, "dark", 5, r2=.004)

    # --- painted on ---
    def seam(self, points, width=.006, drop=None, rivets=0, facing=None, weld=False, box=None, deep=1.0, r=.005):
        """A joint along these points. drop: an axis, x y or z, along which it goes right through. box: low and high corner it stays in."""
        self.marks.append(dict(points=[list(self.frame @ vec(p)) for p in points], width=width, drop=drop, rivets=rivets, facing=facing, weld=weld, box=box, deep=deep, r=r))

    def decal(self, what, at, facing, size, **more):
        """Text, or the name of a mark in paint.py, seen from the side that facing points to. size is its height."""
        self.decals.append(dict(what=what, at=list(at), facing=list(facing), size=size, **more))


class _Place:
    def __init__(self, model, frame, both, group, lods):
        self.m, self.new = model, (frame, both, group, lods)

    def __enter__(self):
        m, (frame, both, group, lods) = self.m, self.new
        self.old = m.frame, m.both, m.group, m.lods
        m.frame = m.frame @ frame if frame is not None else m.frame
        m.both = m.both if both is None else both
        m.group, m.lods = group or m.group, lods or m.lods

    def __exit__(self, *_):
        self.m.frame, self.m.both, self.m.group, self.m.lods = self.old


def _spun(middle, count, twins):
    there, back = Matrix.Translation(middle), Matrix.Translation(-middle)
    around = [there @ Matrix.Rotation(math.tau * i / count, 4, "X") @ back for i in range(count)]
    return [t @ a for t in [Matrix()] + list(twins or []) for a in around][1:]


def row(places):
    """Twins for a row of wheels: how far behind the first each stands."""
    return [Matrix.Translation((0, 0, z - places[0])) for z in places[1:]]


def _belt(circles, out):
    """The line round these circles, out metres outside them, as points (z, y)."""
    dots = []
    for z, y, r in circles:
        dots += [(z + (r + out) * math.cos(t), y + (r + out) * math.sin(t)) for t in (math.tau * i / 48 for i in range(48))]
    dots = sorted({(round(a, 5), round(b, 5)) for a, b in dots})

    def half(points):
        got = []
        for p in points:
            while len(got) > 1 and (got[-1][0] - got[-2][0]) * (p[1] - got[-2][1]) - (got[-1][1] - got[-2][1]) * (p[0] - got[-2][0]) <= 0:
                got.pop()
            got.append(p)
        return got
    return [Vector(p) for p in half(dots)[:-1] + half(dots[::-1])[:-1]]


def _thin(loop, angle=.3):
    got = [loop[0]]
    for i in range(1, len(loop)):
        before, after = loop[i] - got[-1], loop[(i + 1) % len(loop)] - loop[i]
        if before.length > .25 or after.length > .25 or before.angle(after) > angle or before.length > .12:
            got.append(loop[i])
    return got


def _walk(loop, far):
    for a, b in zip(loop, loop[1:] + loop[:1]):
        long = (b - a).length
        if far <= long:
            return a.lerp(b, far / long), (b - a).normalized()
        far -= long
    return loop[0], (loop[1] - loop[0]).normalized()


def ring(z, x, half, top, bottom, square=2, points=24, slant=0):
    """A closed outline round z: an ellipse at square 2, nearer a rectangle the higher. slant: metres aft for each metre down."""
    got = []
    for i in range(points):
        t = math.tau * i / points
        c, s = math.cos(t), math.sin(t)
        up = math.copysign(abs(s) ** (2 / square), s)
        y = bottom + (top - bottom) * (up * .5 + .5)
        got.append((x + half * math.copysign(abs(c) ** (2 / square), c), y, z + slant * (top - y)))
    return got


def eased(table, step):
    """Rows between the rows of a table of sections, first column first, along curves that never overshoot."""
    t = np.array(table, float)
    x, got = t[:, 0], []
    spots = np.unique(np.round(np.concatenate([x] + [np.linspace(a, b, max(1, math.ceil(abs(b - a) / step)) + 1) for a, b in zip(x, x[1:])]), 6))
    for column in t[:, 1:].T:
        h, slope = np.diff(x), np.diff(column) / np.diff(x)
        m = np.concatenate([[slope[0]], [0 if a * b <= 0 else 3 * (p + q) / ((2 * q + p) / a + (q + 2 * p) / b) for a, b, p, q in zip(slope, slope[1:], h, h[1:])], [slope[-1]]])
        i = np.clip(np.searchsorted(x, spots, "right") - 1, 0, len(x) - 2)
        u = (spots - x[i]) / h[i]
        got.append((2 * u ** 3 - 3 * u ** 2 + 1) * column[i] + (u ** 3 - 2 * u ** 2 + u) * h[i] * m[i] + (3 * u ** 2 - 2 * u ** 3) * column[i + 1] + (u ** 3 - u ** 2) * h[i] * m[i + 1])
    return [list(r) for r in np.column_stack([spots] + got)]
