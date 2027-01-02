"""Shapes the inside of the F-16AM #665: everything the pilot sees. pilot.py makes the pilot.

Metres in the game's axes, x right, y up, z aft. The eye is where the photos show the pilot's head.
"""
import math
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import exterior
import panels
from mesh import to_blender

EYE = np.array([0, .88, -3.90])
EDGES = {"black": "edge_black", "grey": "edge_grey", "rail": "edge_grey", "seat": "edge_grey"}  # what bevels of these wear: paint rubbed down to the metal
TILE = .35  # metres that one repeat of the plain textures covers
MOVE = np.zeros(3)  # from where things are built to where they belong, for a jet whose cockpit sits elsewhere


class Frame:
    """A place to build on: x to the right and y up as seen from the side it faces, d out towards the viewer."""

    def __init__(self, middle, faces, up=(0, 1, 0)):
        self.o = np.array(middle, float)
        self.n = np.array(faces, float) / np.linalg.norm(faces)
        self.x = np.cross(up, self.n)
        self.x /= np.linalg.norm(self.x)
        self.y = np.cross(self.n, self.x)

    def at(self, x, y, d=0.0):
        return self.o + x * self.x + y * self.y + d * self.n

    def on(self, x, y, d=0.0, tilt=0.0):
        """A frame of its own further along this one, leaning up by tilt degrees."""
        a = math.radians(tilt)
        return Frame(self.at(x, y, d), self.n * math.cos(a) + self.y * math.sin(a), self.y)


class Kit:
    """Polygons with a material each, and a place on the panels' sheet or none."""

    def __init__(self):
        self.polys = []

    def poly(self, points, material, uvs=None):
        self.polys.append(([np.asarray(p, float) for p in points], material, uvs))

    def rings(self, rings, material, closed=True, caps=True):
        n = len(rings[0])
        for a, b in zip(rings, rings[1:]):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                self.poly([a[i], a[j], b[j], b[i]], material)
        if caps and closed:
            self.poly(rings[0][::-1], material)
            self.poly(rings[-1], material)

    def slab(self, f, x0, x1, y0, y1, d0, d1, material, panel=None, chamfer=.0012, at=(0, 0)):
        """A plate with bevelled front edges. With a panel its front shows that panel's face; at is where on it x = y = 0 lies."""
        c = min(chamfer, (x1 - x0) / 3, (y1 - y0) / 3, abs(d1 - d0) / 2)
        ring = lambda e, d: [(x0 + e, y0 + e, d), (x1 - e, y0 + e, d), (x1 - e, y1 - e, d), (x0 + e, y1 - e, d)]
        rows = [ring(0, d0), ring(0, d1 - c), ring(c, d1)]
        for a, b, look in zip(rows, rows[1:], (material, EDGES.get(material, material) if c < .002 else material)):
            for i in range(4):
                j = (i + 1) % 4
                self.poly([f.at(*p) for p in (a[i], a[j], b[j], b[i])], look)
        front = rows[-1]
        self.poly([f.at(*p) for p in front], "faces" if panel else material, panel and [panels.uv(panel, x + at[0], y + at[1]) for x, y, _ in front])
        self.poly([f.at(*p) for p in rows[0][::-1]], material)

    def round(self, f, x, y, profile, material, sides=20, panel=None, at=(0, 0), cap=True):
        """Turned on a lathe: profile is (radius, d) from the foot to the top."""
        angles = np.linspace(0, 2 * math.pi, sides, endpoint=False)
        rows = [[(x + r * math.cos(a), y + r * math.sin(a), d) for a in angles] for r, d in profile]
        for a, b in zip(rows, rows[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                self.poly([f.at(*p) for p in (a[i], a[j], b[j], b[i])], material)
        if cap:
            top = rows[-1]
            self.poly([f.at(*p) for p in top], "faces" if panel else material, panel and [panels.uv(panel, p[0] + at[0], p[1] + at[1]) for p in top])

    def tube(self, path, radius, material, sides=10, flat=1.0):
        """A pipe, or with flat below 1 a strap, along a smoothed path. radius may be one number or one for each point."""
        path = [np.array(p, float) for p in path]
        radii = np.broadcast_to(radius, len(path)).astype(float)
        points, thick = [], []
        for i in range(len(path) - 1):  # Catmull-Rom through the points
            p0, p1, p2, p3 = path[max(i - 1, 0)], path[i], path[i + 1], path[min(i + 2, len(path) - 1)]
            for t in np.linspace(0, 1, 6, endpoint=False):
                points.append(.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
                thick.append(radii[i] + (radii[i + 1] - radii[i]) * t)
        points.append(path[-1]); thick.append(radii[-1])
        side = None
        rings = []
        for i, p in enumerate(points):
            way = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
            way /= np.linalg.norm(way)
            if side is None:
                side = np.cross(way, (0, 1, 0) if abs(way[1]) < .9 else (0, 0, 1))
            side = side - way * side.dot(way)
            side /= np.linalg.norm(side)
            up = np.cross(way, side)
            rings.append([p + thick[i] * (math.cos(a) * side + flat * math.sin(a) * up) for a in np.linspace(0, 2 * math.pi, sides, endpoint=False)])
        self.rings(rings, material)

    def build(self, name, smooth=32, collection="Cockpit", place=None):
        """One object from the polygons. place is its own axes in the game's, as a 4x4 matrix in Blender's."""
        place = place or Matrix()
        away = place.inverted()
        mesh = bpy.data.meshes.new(name)
        points, faces = [], []
        for corners, _, _ in self.polys:
            faces.append(tuple(range(len(points), len(points) + len(corners))))
            points += [away @ to_blender(p + MOVE) for p in corners]
        mesh.from_pydata(points, [], faces)
        names = sorted({m for _, m, _ in self.polys})
        for m in names:
            mesh.materials.append(bpy.data.materials.get("cockpit_" + m) or bpy.data.materials[m])
        layer = mesh.uv_layers.new(name="UVMap")
        for face, (corners, material, uvs) in zip(mesh.polygons, self.polys):
            face.material_index = names.index(material)
            if uvs is None:
                a, b, c = corners[0], corners[1], corners[2]
                normal = np.abs(np.cross(b - a, c - a))
                keep = [k for k in range(3) if k != int(np.argmax(normal))]
                uvs = [(p[keep[0]] / TILE, p[keep[1]] / TILE) for p in corners]
            for loop, at in zip(face.loop_indices, uvs):
                layer.uv[loop].vector = at
        work = bmesh.new()
        work.from_mesh(mesh)
        bmesh.ops.remove_doubles(work, verts=work.verts, dist=.00005)
        bmesh.ops.recalc_face_normals(work, faces=work.faces)
        if name.startswith("Mfd"):  # one flat face, which must look at the pilot
            for face in work.faces:
                if face.normal.y > 0:
                    face.normal_flip()
        for edge in work.edges:
            edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(0) < math.radians(smooth)
        for face in work.faces:
            face.smooth = True
        work.to_mesh(mesh)
        work.free()
        thing = bpy.data.objects.new(name, mesh)
        thing.matrix_world = place
        bpy.data.collections[collection].objects.link(thing)
        return thing


# --- Controls on the panels ---

def controls(kit, f, name, thick=0.0):
    """Builds what stands out of a panel: switches, knobs, keys and the rims of dials."""
    for item in panels.PANELS[name][2]:
        kind, x, y, label = item[:4]
        g = f.on(x, y, thick)
        if kind == "toggle":
            kit.round(g, 0, 0, [(.0052, 0), (.0052, .0022), (.0040, .0030)], "grey", 6)
            lever = g.on(0, 0, .002, 20 if hash_of(name, x, y) % 3 else 6)
            kit.round(lever, 0, 0, [(.0016, 0), (.0021, .008), (.0032, .0135), (.0029, .0165), (.0014, .0178)], "steel", 10)
        elif kind == "guard":
            kit.slab(g, -.008, .008, -.014, .013, 0, .004, "red")
            kit.slab(g.on(0, -.002, .004, 6), -.0065, .0065, -.011, .012, 0, .011, "red", chamfer=.003)
        elif kind == "knob":
            r = item[4]
            kit.round(g, 0, 0, [(r * 1.12, 0), (r * 1.12, .002), (r * .95, .0030)], "black", 20)
            steps = 24
            wave = [r * (.90 + .06 * (i % 2)) for i in range(steps)]
            rows = [[g.at(w * k * math.cos(2 * math.pi * i / steps), w * k * math.sin(2 * math.pi * i / steps), d) for i, w in enumerate(wave)]
                    for k, d in ((1, .002), (.94, r * 1.15), (.80, r * 1.32))]
            kit.rings(rows, "knob")
            turn = math.radians(hash_of(name, x, y) % 240 - 120)
            h = Frame(g.at(0, 0, r * 1.32), g.n, g.y * math.cos(turn) + g.x * math.sin(turn))
            kit.slab(h, -r * .10, r * .10, r * .10, r * .78, 0, .0007, "white", chamfer=.0002)
        elif kind == "key":
            kit.slab(g, -.0105, .0105, -.0095, .0095, 0, .0052, "black", name, .0014, (x, y))
        elif kind == "side_key":
            kit.slab(g, -.0068, .0068, -.0058, .0058, 0, .0042, "black", name, .0010, (x, y))
        elif kind == "push":
            kit.slab(g, -.0068, .0068, -.0068, .0068, 0, .0042, "black", name, .0010, (x, y))
        elif kind == "rocker":
            kit.slab(g, -.0048, .0048, -.0085, .0085, 0, .0050, "grey", None, .0018)
        elif kind == "round_key":
            kit.round(g, 0, 0, [(.0094, 0), (.0094, .0038), (.0084, .0050)], "black", 20, name, (x, y))
        elif kind == "cross":
            for w, h in ((.0032, .0095), (.0095, .0032)):
                kit.slab(g, -w, w, -h, h, 0, .0055, "grey", None, .0012)
        elif kind == "wheel":
            axle = Frame(g.at(0, 0, -.004), g.x, g.y)
            steps = 28
            rows = [[axle.at((.0125 + .0007 * (i % 2) - e) * math.cos(2 * math.pi * i / steps), (.0125 + .0007 * (i % 2) - e) * math.sin(2 * math.pi * i / steps), d) for i in range(steps)]
                    for d, e in ((-.0045, .001), (-.0038, 0), (.0038, 0), (.0045, .001))]
            kit.rings(rows, "grey")
        elif kind in ("gauge", "speed", "altitude", "heading", "ball", "scope", "standby_horizon", "clock", "compass"):
            r = item[4]
            kit.round(g, 0, 0, [(r + .0042, 0), (r + .0042, .0034), (r + .0030, .0044), (r + .0008, .0044), (r, .0030), (r, .0002)], "black", 36, cap=False)
            for s, t in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
                screw(kit, g, s * (r * .74 + .0052), t * (r * .74 + .0052))
        elif kind == "tape":
            w, h = item[4], item[5]
            for a, b, c, e in ((-w / 2 - .003, w / 2 + .003, h / 2, h / 2 + .003), (-w / 2 - .003, w / 2 + .003, -h / 2 - .003, -h / 2), (-w / 2 - .003, -w / 2, -h / 2, h / 2), (w / 2, w / 2 + .003, -h / 2, h / 2)):
                kit.slab(g, a, b, c, e, 0, .0036, "black")
        elif kind == "gear_handle":
            kit.slab(g, -.007, .007, -.030, .030, 0, .0025, "black")
            arm = g.on(0, .012, .0, 0)
            kit.tube([arm.at(0, 0, 0), arm.at(0, .002, .030), arm.at(0, .001, .052)], .0045, "steel")
            wheel = Frame(arm.at(0, 0, .060), f.x, f.y)
            kit.round(wheel, 0, 0, [(.010, -.009), (.0165, -.007), (.0175, 0), (.0165, .007), (.010, .009)], "clear", 28)
            kit.round(wheel, 0, 0, [(.010, .009), (.010, -.009)], "clear", 28)
        elif kind == "jettison":
            kit.round(g, 0, 0, [(.0135, 0), (.0135, .003), (.0125, .004)], "black", 28, name, (x, y))
            kit.round(g, 0, 0, [(.0072, .004), (.0072, .008), (.0060, .0092)], "black", 20)
        elif kind == "box":
            w, h = item[4], item[5]
            for s, t in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
                screw(kit, g, s * (w / 2 - .0050), t * (h / 2 - .0050), .0026)


def hash_of(name, x, y):
    return sum(map(ord, name)) + round(x * 7000) * 13 + round(y * 7000) * 29


def screw(kit, f, x, y, r=.0022):
    kit.round(f, x, y, [(r, 0), (r, .0005), (r * .7, .0009)], "steel", 8)


def mounted(kit, name, f, thick=.010):
    """A panel as a plate standing on f, with everything on it. It has to fit between the walls and the rails."""
    w, h, _ = panels.PANELS[name]
    for x in (-w / 2, w / 2):
        for y in np.linspace(-h / 2, h / 2, 9):
            p = f.at(x, y, thick)
            sill = exterior.body_ring(p[2])[8]
            room = sill[0] - .004 if p[1] > sill[1] else inside(p[2], p[1], .014)  # half of what lies between wall and skin
            if p[2] > RAIL_FRONT and sill[1] - .084 < p[1] < sill[1] + .004:
                room = sill[0] - .034
            assert abs(p[0]) < room, f"{name} sticks {abs(p[0]) - room:.3f} m into the wall or the rail at {p.round(3)}"
    kit.slab(f, -w / 2, w / 2, -h / 2, h / 2, -.012, thick, "black", name, .0016)
    controls(kit, f, name, thick)


def inside(z, y, off=.028):
    """How far out the wall is at a height, a little inside the skin."""
    line = exterior.half_section(z, True)
    return float(np.interp(-y, -line[:, 1], line[:, 0])) - off


def turning(f, x, y, d):
    """The axes the game turns a dial's part in: its x out of the face, y to the right, z up. In Blender: x, -z, y."""
    m = Matrix([to_blender(f.n), to_blender(-f.y), to_blender(f.x)]).transposed().to_4x4()
    m.translation = to_blender(f.at(x, y, d))
    return m


# --- The cockpit's parts ---

FLOOR = -.14
PANEL_Z = -4.475
RAIL_FRONT = -4.43  # the rails end at the instrument panel


def walls():
    kit = Kit()
    places = list(np.linspace(-5.08, exterior.HOOP - .02, 26))
    upper, lower, floor = [], [], []
    for z in places:
        sill = exterior.body_ring(z)[8]
        heights = np.linspace(sill[1] - .004, .19, 9)
        line = [(max(min(inside(z, y), 9), .05) if i else sill[0] - .006, y, z) for i, y in enumerate(heights)]
        upper.append(line)
        x = line[-1][0]
        lower.append([(x, .19, z), (x * .97, FLOOR + .04, z), (x * .90, FLOOR, z)])
        floor.append([(x * .90, FLOOR, z), (0, FLOOR, z)])
    for side in (1, -1):
        flip = lambda rows: [[np.array(p) * (side, 1, 1) for p in row] for row in rows]
        kit.rings(flip(upper), "grey", closed=False, caps=False)
        kit.rings(flip(lower), "grey", closed=False, caps=False)
        kit.rings(flip(floor), "grey", closed=False, caps=False)
        # The rail along the canopy's edge, with its bolts.
        rows = []
        for z in [RAIL_FRONT] + [z for z in places if z > RAIL_FRONT + .02]:
            s = exterior.body_ring(z)[8]
            rows.append([np.array((side * x, y, z)) for x, y in ((s[0] - .004, s[1] + .004), (s[0] - .030, s[1] + .002), (s[0] - .034, s[1] - .004), (s[0] - .034, s[1] - .078), (s[0] - .028, s[1] - .084), (s[0] - .004, s[1] - .084))])
        kit.rings(rows, "rail")
        for z in np.arange(RAIL_FRONT + .014, -3.12, .024):  # rivets
            s = exterior.body_ring(z)[8]
            kit.round(Frame((side * (s[0] - .034), s[1] - .064, z), (-side, 0, 0)), 0, 0, [(.0032, 0), (.0026, .0010), (.0012, .0015)], "steel", 7)
        for z in np.arange(RAIL_FRONT + .018, -3.12, .062):
            s = exterior.body_ring(z)[8]
            f = Frame((side * (s[0] - .034), s[1] - .024, z), (-side, .05, 0))
            kit.round(f, 0, 0, [(.0075, 0), (.0075, .0015), (.0058, .0018)], "steel", 14)
            kit.round(f, 0, 0, [(.0050, .0018), (.0050, .0050), (.0040, .0058)], "steel", 6)
        # The canopy's frame as the pilot sees it. It covers the outside's own, which the game draws in another light.
        rows = []
        for z in np.linspace(exterior.CANOPY_FRONT + .02, exterior.HOOP, 34):
            s = exterior.body_ring(z)[8]
            line = exterior.canopy_line(z)
            line = line[np.argsort(line[:, 1])]
            up = [s + [-.016, -.030], s + [-.006, 0]] + [[float(np.interp(s[1] + y, line[:, 1], line[:, 0])) - .005, s[1] + y] for y in (.016, .030, .042)]
            up.append([up[-1][0] + .008, up[-1][1] + .002])
            rows.append([np.array((side * x, y, z)) for x, y in up])
        kit.rings(rows, "black", closed=False, caps=False)
        # A grab handle on the rail, and the ribs that hold the wall.
        top = lambda z, inward, up: (side * (exterior.body_ring(z)[8][0] - inward), exterior.body_ring(z)[8][1] + up, z)
        kit.tube([top(-4.38, .036, -.030), top(-4.375, .066, -.022), top(-4.35, .074, -.018), top(-4.13, .076, -.018), top(-4.105, .068, -.022), top(-4.10, .036, -.030)], .0062, "steel", 12)
        for z in (-4.38, -4.10):
            f = Frame(top(z, .034, -.030), (-side, 0, 0))
            kit.slab(f, -.014, .014, -.016, .016, 0, .005, "grey")
        for z in (-4.02, -3.72, -3.42):
            rows = [[np.array((side * (inside(z, y) - e), y, z + w)) for e, w in ((0, -.014), (.016, -.012), (.016, .012), (0, .014))] for y in np.linspace(.22, exterior.body_ring(z)[8][1] - .06, 6)]
            kit.rings(rows, "grey")
    # The dark front of the leg wells, and the bulkhead behind the seat.
    for k, z in ((0, -5.06), (-1, places[-1])):
        edge = upper[k] + lower[k][1:]  # right along the wall, so that no gap shows
        kit.poly([(x, y, z) for x, y, _ in edge] + [(-x, y, z) for x, y, _ in edge[::-1]], "black")
    deck_end(kit)
    kit.build("CockpitTub")


def deck_end(kit):
    """Closes the hull behind the seat, up to the deck. It is hollow, and the engine's fire would show. A little higher than the deck, so that no slit is left."""
    z = exterior.HOOP - .004
    half = [(x, y + .006) for x, y in exterior.body_ring(z)[:9]]  # from the middle out to the sill
    half.append((half[-1][0], .45))
    kit.poly([(x, y, z) for x, y in half] + [(-x, y, z) for x, y in half[:0:-1]], "black")


BROW_FRONT, BROW_POWER = -5.10, 3.2  # where the glare shield begins, and how square its outline is


def brow(z):
    """The glare shield at z: how high it is in the middle and at its edge, and half its width."""
    s = exterior.body_ring(z)[8]
    return float(np.interp(z, [-5.10, -4.8, -4.6, -4.455], [.505, .605, .655, .682])), s[1] + .004, s[0] - .012


def glareshield(kit):
    places = list(np.linspace(BROW_FRONT, -4.455, 12))
    rows = []
    for z in places:
        top, edge, w = brow(z)
        rows.append([np.array((x * w, top - (top - edge) * abs(x) ** BROW_POWER, z)) for x in np.linspace(-1, 1, 33)])
    for d, z in ((.006, .008), (.020, .010), (.026, .004), (.026, -.06)):  # its padded lip
        rows.append([p + (0, -d, z) for p in rows[len(places) - 1]])
    kit.rings(rows, "pad", closed=False, caps=False)
    return rows[len(places) - 1]


def board(kit):
    """The board everything is mounted on, as wide as the walls allow."""
    z = PANEL_Z - .012
    top, edge, w = brow(z)
    rows = []
    for y in np.linspace(.665, .285, 24):
        # Under the glare shield, a little lower than it.
        half = w * max(0, (top - .010 - y) / (top - edge)) ** (1 / BROW_POWER) if y > edge - .010 else inside(z, y, .02)
        rows.append([np.array((x * half, y, z)) for x in (-1, -.33, .33, 1)])
    kit.rings(rows, "black", closed=False, caps=False)


def display_rim(kit, g, half, high):
    """The raised edge round a screen, which reaches half to the sides and high up and down."""
    for a, b, c, d in ((-half - .005, half + .005, high, high + .005), (-half - .005, half + .005, -high - .005, -high), (-half - .005, -half, -high, high), (half, half + .005, -high, high)):
        kit.slab(g, a, b, c, d, .010, .0135, "black")


def instrument_panel():
    kit = Kit()
    glareshield(kit)
    board(kit)
    f = lambda x, y, z, n=(0, .22, 1), up=(0, 1, 0): Frame((x, y, z), n, up)
    mounted(kit, "threat", f(-.155, .585, PANEL_Z))
    mounted(kit, "data_display", f(.155, .612, PANEL_Z))
    mounted(kit, "standby", f(.170, .547, PANEL_Z))
    mounted(kit, "arming", f(-.302, .424, PANEL_Z, (.10, .16, 1)))
    mounted(kit, "engine", f(.302, .410, PANEL_Z, (-.10, .16, 1)))
    mounted(kit, "gear", f(-.331, .305, -4.335, (.32, .55, 1)))
    mounted(kit, "right_aux", f(.331, .305, -4.335, (-.32, .55, 1)))
    # Warning lamps under the brow.
    for name, side in (("warnings_left", -1), ("warnings_right", 1)):
        mounted(kit, name, f(side * .256, .595, PANEL_Z + .040, (0, .25, 1), (side * .72, 1, 0)), .004)
    # The two screens' frames; the screens themselves are lit by the game.
    for name, side in (("MfdLeft", -1), ("MfdRight", 1)):
        g = f(side * .190, .420, PANEL_Z)
        mounted(kit, "display", g, .010)
        h = .0508
        display_rim(kit, g, h, h)
        screen = Kit()
        screen.poly([g.at(x, y, .0106) for x, y in ((-h, -h), (h, -h), (h, h), (-h, h))], "screen", [(0, 0), (1, 0), (1, 1), (0, 1)])
        screen.build(name)
    # The up-front keypad on the head-up display's body.
    k = f(0, .588, -4.425, (0, .30, 1))
    kit.slab(k, -.082, .082, -.066, .066, -.060, -.012, "black")
    mounted(kit, "keypad", k)
    kit.build("InstrumentPanel")
    pedestal()


def pedestal():
    kit = Kit()
    f = Frame((0, .272, -4.440), (0, .22, 1))
    w, h, _ = panels.PANELS["pedestal"]
    face = lambda points: kit.poly([f.at(x, y, 0) for x, y in points], "faces", [panels.uv("pedestal", x, y) for x, y in points])
    # Its face has a real hole for the horizon's ball.
    _, bx, by, _, r = next(i for i in panels.PANELS["pedestal"][2] if i[0] == "ball")
    a, b, low, high = -w / 2, w / 2, by - .052, by + .052
    face([(a, high), (b, high), (b, h / 2), (a, h / 2)])
    face([(a, -h / 2), (b, -h / 2), (b, low), (a, low)])
    steps = 48
    circle = [(bx + r * math.cos(t), by + r * math.sin(t)) for t in np.linspace(0, 2 * math.pi, steps, endpoint=False)]

    def rim(t):
        x, y = math.cos(t), math.sin(t)
        k = min(((b if x > 0 else a) - bx) / x if abs(x) > 1e-9 else 9, ((high if y > 0 else low) - by) / y if abs(y) > 1e-9 else 9)
        return (bx + x * k, by + y * k)
    corners = [math.atan2(y - by, x - bx) % (2 * math.pi) for x in (a, b) for y in (low, high)]
    for i in range(steps):
        t0, t1 = 2 * math.pi * i / steps, 2 * math.pi * (i + 1) / steps
        outer = [rim(t0)] + [rim(c) for c in sorted(corners) if t0 < c < t1] + [rim(t1)]
        face([circle[i]] + outer + [circle[(i + 1) % steps]])
    kit.round(f, bx, by, [(r, 0), (r, -.05)], "black", 48, cap=False)
    ring = [[f.at(x, y, d) for x, y in ((a, -h / 2), (b, -h / 2), (b, h / 2), (a, h / 2))] for d in (0, -.20)]
    kit.rings(ring, "black", caps=False)
    controls(kit, f, "pedestal")
    # The little aeroplane in front of the ball.
    for x0, x1, y0, y1 in ((-.026, -.010, -.0008, .0008), (.010, .026, -.0008, .0008), (-.0016, .0016, -.0016, .0016), (-.0108, -.0092, -.006, 0), (.0092, .0108, -.006, 0)):
        kit.slab(f, bx + x0, bx + x1, by + y0, by + y1, .0052, .0062, "orange", chamfer=.0002)
    kit.build("Pedestal")
    # Everything the game turns.
    ball = Kit()
    R = r - .002
    rows = 24
    for i in range(rows):
        for j in range(48):
            quad, uvs = [], []
            for di, dj in ((0, 0), (0, 1), (1, 1), (1, 0)):
                up, turn = math.pi * (i + di) / rows - math.pi / 2, 2 * math.pi * (j + dj) / 48 - math.pi
                quad.append(f.at(bx + R * math.cos(up) * math.sin(turn), by + R * math.sin(up), -R + .004 + R * math.cos(up) * math.cos(turn)))
                uvs.append(panels.uv("sphere", (turn / (2 * math.pi)) * .249, (up / math.pi) * .124))
            ball.poly(quad, "faces", uvs)
    ball.build("Horizon", 60, place=turning(f, bx, by, -R + .004))
    pointer = Kit()
    pointer.poly([f.at(bx + x, by + y, .0050) for x, y in ((0, R - .0035), (-.0032, R - .0105), (.0032, R - .0105))], "white")
    pointer.build("Bank", place=turning(f, bx, by, 0))
    needles = {i[0]: i for i in panels.PANELS["pedestal"][2] if i[0] in ("speed", "altitude")}

    def needle(name, x, y, length, d):
        n = Kit()
        g = Frame(f.at(x, y, d), f.n, f.y)
        n.poly([g.at(*p, 0) for p in ((-.0016, -.008), (.0016, -.008), (.0013, length * .8), (0, length), (-.0013, length * .8))], "white")
        n.round(g, 0, 0, [(.0035, -.0005), (.0035, .0008)], "black", 16)
        n.build(name, place=turning(f, x, y, d))
    _, x, y, _, _ = needles["speed"]
    disc = Kit()
    disc.round(f, x, y, [(.0258, .0004), (.0258, .0008)], "black", 40, "speed_disc", (-x, -y))
    disc.build("Mach", place=turning(f, x, y, 0))
    needle("Airspeed", x, y, .037, .0024)
    _, x, y, _, _ = needles["altitude"]
    needle("Altitude", x, y, .037, .0024)
    for name, dx in (("TenThousands", -.0222), ("Thousands", -.0144), ("Hundreds", -.0066)):
        drum = Kit()
        # The drum's strip holds 0 to 9 from the top down; at rest its window shows the 1.
        drum.poly([f.at(x + dx + sx * .0036, y + sy * .0062, .0008) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))], "digits", [(0, .8), (1, .8), (1, .9), (0, .9)])
        drum.build(name)
    g = next(i for i in panels.PANELS["gear"][2] if i[0] == "lights3")
    f = Frame((-.331, .305, -4.335), (.32, .55, 1))
    dark = Kit()
    for dx, dy in ((0, .011), (-.012, -.009), (.012, -.009)):
        dark.round(f, g[1] + dx, g[2] + dy, [(.0050, .0101), (.0050, .0108)], "screen", 16)
    dark.build("GearLights")


def head_up_display(half=.086, high=.078, middle=.848, indexer=True):
    """The glass reaches half to the sides and high up and down from its middle. The indexer shows the angle of attack."""
    kit = Kit()
    f = Frame((0, middle, -4.395), (0, .24, 1))
    low = -high
    glass = Kit()
    edge = lambda x: high - .010 * abs(x / half) ** 5
    xs = np.linspace(-half, half, 21)
    for a, b in zip(xs, xs[1:]):
        for t0, t1 in ((0, .5), (.5, 1)):
            glass.poly([f.at(x, low + (edge(x) - low) * t, 0) for x, t in ((a, t0), (b, t0), (b, t1), (a, t1))], "glass")
    glass.build("HudGlass")
    # Two slim posts, the housing below with its lens, and the angle of attack lights beside it.
    for side in (-1, 1):
        rows = [[f.at(side * (half + e), y, d + lean) for e, d in ((.0008, -.010), (.0085, -.010), (.0085, .010), (.0008, .010))]
                for y, lean in ((low - .062, .004), (low + .02, .004), (high - .040, 0), (high - .022, -.002))]
        kit.rings(rows, "black")
        for y in (low + .012, high - .05):
            screw(kit, Frame(f.at(side * (half + .0085), y, 0), f.x * side, f.y), 0, 0, .0030)
    base = Frame((0, middle - .132, -4.455), (0, 1, .10), (0, 0, -1))
    kit.slab(base, -half - .0085, half + .0085, -.030, .085, -.060, .006, "black", chamfer=.006)
    kit.round(base, 0, .020, [(.050, .006), (.050, .012), (.045, .013), (.044, .009)], "black", 40, cap=False)
    kit.round(base, 0, .020, [(.044, .009), (.030, .0125), (.012, .0145)], "lens", 40)
    for x in (-.062, .062):
        for y in (-.020, .070):
            screw(kit, base.on(x, y, .006), 0, 0, .0032)
    if indexer:
        angle_lights(kit)
    kit.build("HeadUpDisplay")


def angle_lights(kit):
    indexer = Frame((-.128, .745, -4.40), (.10, .12, 1))
    kit.slab(indexer, -.010, .010, -.030, .030, -.030, .004, "black", chamfer=.002)
    for y, colour in ((.017, "red"), (0, "green"), (-.017, "orange")):
        kit.slab(indexer, -.0055, .0055, y - .0055, y + .0055, .004, .0046, colour, chamfer=.0002)
    kit.tube([indexer.at(0, -.03, -.015), (-.130, .69, -4.43), (-.126, .655, -4.46)], .004, "black")


def console_boxes(kit):
    for name, side in (("left_console", -1), ("right_console", 1)):
        f = Frame((side * .347, .205, -3.945), (-side * .07, 1, 0), (0, 0, -1))
        mounted(kit, name, f, .006)
        # The box under it, down to the floor, and the lit gap by the seat.
        w = panels.PANELS[name][0] / 2
        kit.rings([[f.at(x, y, d) for x, y in ((-w, -.55), (w, -.55), (w, .385), (-w, .385))] for d in (-.002, -.33)], "black")
        kit.slab(f, -w, w, -.55, -.385, -.01, .006, "grey")


def consoles():
    kit = Kit()
    console_boxes(kit)
    # The stick's box, and the stick, which hardly moves on the real jet either.
    f = Frame((.350, .216, -4.235), (-.05, 1, .10), (0, 0, -1))
    kit.round(f, 0, 0, [(.044, 0), (.044, .012), (.036, .020), (.032, .052), (.038, .058), (.038, .064), (.024, .070)], "grey", 32)
    grip(kit, f.on(0, 0, .064))
    throttle(kit)
    # The oxygen hose from the right console to the seat.
    kit.tube([(.30, .215, -3.72), (.285, .29, -3.74), (.25, .34, -3.70), (.215, .40, -3.62), (.18, .46, -3.60)], .0125, "hose", 14)
    kit.build("Consoles")


def grip(kit, f):
    """The side-stick's handle: rings of its own width and depth, leaning forward and inwards."""
    rows = []
    for up, back, half, deep in ((0, 0, .015, .017), (.012, .000, .0165, .020), (.030, -.003, .0155, .019), (.055, -.006, .0165, .020), (.080, -.006, .0175, .0225), (.100, -.003, .0195, .026),
                                 (.116, .002, .0215, .030), (.128, .006, .0205, .029), (.135, .008, .015, .022)):
        rows.append([f.at(half * math.copysign(abs(math.cos(a)) ** .8, math.cos(a)) - up * .10, -back + deep * math.copysign(abs(math.sin(a)) ** .8, math.sin(a)), up) for a in np.linspace(0, 2 * math.pi, 24, endpoint=False)])
    kit.rings(rows, "grip")
    top = f.on(-.0135, -.008, .1355, 0)
    kit.round(top, .008, .010, [(.0062, -.002), (.0062, .004), (.0045, .006)], "red", 16)                      # weapon release
    kit.round(top, -.007, .010, [(.0066, -.002), (.0066, .003), (.0040, .004), (.0055, .009), (.0045, .010)], "black", 14)  # trim
    back = Frame(f.at(-.012, -.034, .112), -f.y + .3 * f.n, f.n)
    kit.round(back, .007, .002, [(.0058, -.004), (.0058, .003), (.0036, .004), (.0052, .009), (.0042, .010)], "black", 14)
    kit.round(back, -.007, -.010, [(.0058, -.004), (.0058, .003), (.0036, .004), (.0052, .009), (.0042, .010)], "black", 14)
    side = Frame(f.at(-.031, -.004, .098), -f.x, f.n)
    kit.round(side, 0, 0, [(.0058, -.006), (.0058, .003), (.0036, .004), (.0052, .008), (.0042, .009)], "black", 14)
    trigger = Frame(f.at(-.009, .026, .088), f.y, f.n)
    kit.slab(trigger, -.005, .005, -.014, .012, -.006, .009, "black", chamfer=.003)
    # A guard for the hand's edge, and the paddle in front.
    kit.round(f, -.001, 0, [(.017, .010), (.030, .013), (.031, .016), (.018, .020)], "black", 28)
    paddle = Frame(f.at(-.003, .024, .034), f.y, f.n)
    kit.slab(paddle, -.006, .006, -.022, .016, -.004, .006, "black", chamfer=.002)


def throttle(kit):
    f = Frame((-.350, .213, -4.235), (.05, 1, 0), (0, 0, -1))
    kit.slab(f, .030, .042, -.075, .068, 0, .010, "black", chamfer=.002)
    kit.slab(f, -.046, .024, -.070, .064, 0, .016, "grey", chamfer=.004)
    arm = [f.at(.036, -.010, .004), f.at(.037, -.004, .05), f.at(.034, .008, .085)]
    kit.tube(arm, [.011, .009, .010], "grey", 12)
    # The grip lies across under the palm, with switches at the thumb and on its front.
    g = Frame(f.at(.0, .010, .092), f.n + .25 * f.x, f.y)
    rows = []
    for x, high, deep in ((-.050, .012, .016), (-.046, .018, .022), (-.030, .0215, .027), (-.008, .0225, .029), (.014, .022, .028), (.034, .020, .025), (.045, .016, .020), (.049, .010, .013)):
        rows.append([g.at(x, deep * math.cos(a) - .004 * (x / .05) ** 2, high * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 20, endpoint=False)])
    kit.rings(rows, "grip")
    thumb = Frame(g.at(.047, .004, .002), g.x, g.y)
    for x, y, r in ((0, .010, .0050), (0, -.008, .0062)):
        kit.round(thumb, x, y, [(r, -.004), (r, .003), (r * .65, .004), (r * .9, .008), (r * .7, .009)], "black", 14)
    front = Frame(g.at(0, .026, .004), g.y, g.n)
    for x in (-.026, -.008, .012):
        kit.round(front, x, 0, [(.0060, -.006), (.0060, .004), (.0048, .006)], "grey" if x < 0 else "black", 14)


def cushion(kit, f, x0, x1, y0, y1, thick, material, puff=.012, step=9):
    """A stuffed pad: full in the middle and rounded off at the edges, with a flat back."""
    rows = []
    for i in range(step + 1):
        t = i / step * 2 - 1
        rows.append([])
        for j in range(step + 1):
            s = j / step * 2 - 1
            edge = (1 - abs(s) ** 6) * (1 - abs(t) ** 6)
            rows[-1].append(f.at((x0 + x1) / 2 + s * (x1 - x0) / 2, (y0 + y1) / 2 + t * (y1 - y0) / 2, thick * edge ** .5 + puff * (1 - s * s) * (1 - t * t)))
    kit.rings(rows, material, closed=False, caps=False)
    back = [f.at(x, y, -.004) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
    kit.poly(back, material)


def seat(name="Seat", light=False):
    kit = Kit()
    pan = Frame((0, .118, -4.145), (0, 1, .16), (0, 0, -1))
    back = Frame((0, .470, -3.795), (0, .42, -1), (0, 1, 0))  # leans back by 23 degrees; its x runs to the pilot's left
    cushion(kit, pan, -.180, .180, -.235, .195, .034, "cushion")
    cushion(kit, back, -.170, .170, -.300, .270, .030, "cushion")
    kit.slab(back, -.200, .200, -.330, .400, -.085, -.004, "seat", chamfer=.010)
    kit.slab(pan, -.205, .205, -.290, .205, -.120, -.004, "seat", chamfer=.008)
    head = Frame((0, .900, -3.640), (0, .22, -1), (0, 1, 0))
    cushion(kit, head, -.105, .105, -.085, .085, .030, "pad", .008)
    kit.slab(head, -.125, .125, -.12, .105, -.10, -.004, "seat", chamfer=.012)
    for side in (-1, 1):
        # Side frames beside the legs, and the pitot arms and guards by the head.
        g = Frame((side * .213, .155, -4.13), (side, 0, 0), (0, 1, 0))
        flip = -side
        kit.slab(g, -.20, .20, -.115, .050, -.010, .006, "seat", chamfer=.004)
        for x in (-.16, -.06, .05, .15):
            screw(kit, g, x * flip, .034, .004)
        arm = Frame((side * .150, .930, -3.625), (0, .1, -1), (0, 1, 0))
        kit.slab(arm, -.016, .016, -.06, .055, -.03, .02, "seat", chamfer=.004)
        if light:  # the pilot wears the straps
            continue
        # Straps over the shoulders and across the lap.
        kit.tube([(side * .070, .790, -3.690), (side * .088, .755, -3.750), (side * .095, .640, -3.800), (side * .110, .480, -3.880), (side * .150, .300, -3.955), (side * .188, .215, -3.985)], .023, "strap", 10, .10)
        kit.tube([(side * .196, .205, -4.00), (side * .165, .200, -4.06), (side * .095, .180, -4.12), (side * .035, .172, -4.15)], .020, "strap", 10, .11)
        buckle = Frame((side * .098, .600, -3.835), (0, .42, -1), (0, 1, 0))
        kit.slab(buckle, -.025, .025, -.018, .018, 0, .007, "steel", chamfer=.002)
        hip = Frame((side * .190, .206, -3.995), (-side * .5, 1, .2), (0, 0, -1))
        kit.slab(hip, -.026, .026, -.024, .024, -.012, .009, "steel", chamfer=.004)
    if not light:
        centre = Frame((0, .176, -4.155), (0, 1, .16), (0, 0, -1))
        kit.slab(centre, -.026, .026, -.018, .018, 0, .009, "steel", chamfer=.003)
    # The firing handle between the knees.
    h = Frame((0, .182, -4.352), (0, 1, .55), (0, 0, -1))
    kit.slab(h, -.042, .042, -.018, .014, -.05, -.012, "seat", chamfer=.004)
    kit.tube([h.at(-.030, 0, -.014), h.at(-.034, .002, .016), h.at(-.028, .004, .036), h.at(0, .005, .041), h.at(.028, .004, .036), h.at(.034, .002, .016), h.at(.030, 0, -.014)], .0068, "yellow", 12)
    if not light:
        kit.slab(h, -.034, .034, -.0165, .0025, -.0125, -.0105, "faces", "handle", .0004, (0, .007))
    # The rails it rides up.
    for side in (-1, 1):
        kit.slab(Frame((side * .175, .52, -3.665), (0, .42, -1), (0, 1, 0)), -.018, .018, -.42, .45, -.05, -.01, "steel", chamfer=.004)
    return kit if light else kit.build(name, 40)


def pedals():
    kit = Kit()
    for side in (-1, 1):
        f = Frame((side * .185, .06, -4.72), (0, .45, 1))
        # An open frame: three uprights, four bars, and a ridged step for the heel.
        for x in (-.056, -.006, .044):
            kit.slab(f, x, x + .012, -.090, .090, -.012, 0, "rail", chamfer=.003)
        for y in (-.090, -.034, .022, .078):
            kit.slab(f, -.056, .056, y, y + .012, -.010, .002, "rail", chamfer=.003)
        for y in (-.128, -.118, -.108, -.098):
            kit.slab(f, -.060, .060, y, y + .007, -.012, .010, "steel", chamfer=.002)
        kit.tube([f.at(0, -.09, -.01), f.at(0, -.15, -.05), (side * .185, FLOOR, -4.80)], .012, "grey")
    kit.build("RudderPedals")


def pilot():
    """The finished pilot from pilot.blend."""
    with bpy.data.libraries.load(str(Path(__file__).with_name("pilot.blend"))) as (_, into):
        into.objects = ["Pilot"]
    bpy.data.collections["Cockpit"].objects.link(into.objects[0])
    return into.objects[0]


def joined(first, other):
    with bpy.context.temp_override(active_object=first, object=first, selected_objects=[first, other], selected_editable_objects=[first, other]):
        bpy.ops.object.join()


def interior():
    """The view from outside: the pilot from pilot.blend in a lighter seat, a plain board and brow in front, plain consoles."""
    kit = seat(light=True)
    glareshield(kit)
    deck_end(kit)
    z = PANEL_Z
    kit.poly([(-.32, .56, z), (.32, .56, z), (.34, .30, z), (.10, .30, z), (.10, .15, z), (-.10, .15, z), (-.10, .30, z), (-.34, .30, z)], "black")
    for side in (-1, 1):
        kit.slab(Frame((side * .19, .42, z), (0, .2, 1)), -.075, .075, -.075, .075, 0, .01, "black")
        kit.slab(Frame((side * .347, .205, -3.95), (0, 1, 0), (0, 0, -1)), -.09, .09, -.38, .38, -.2, 0, "black")
    joined(kit.build("Interior", 45), pilot())


def build():
    walls()
    instrument_panel()
    head_up_display()
    consoles()
    seat()
    pedals()
    interior()
