"""The landing gear of the F-16AM #665: bays and doors cut out of the finished body, legs, wheels, and how they all fold.

Metres in the game's axes, x right, y up, z aft. Everything is built standing on the ground; the folding is worked out here from
where each wheel has to lie, and saved as the animation "gear": frame 0 up, frame FRAMES down. Looks follow photo _3.jpg.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

import exterior
from cockpit import Frame, Kit
from mesh import Part, add, to_blender

FRAMES = 40
DOORS = .30  # the share of the time in which the doors open, before the legs swing out
TWIST = .42  # the share of the swing in which the wheels turn flat: before they go in
V = lambda *p: np.array(p, float)
unit = lambda v: v / np.linalg.norm(v)
# Openings: from the middle outwards, and along the body.
NOSE_BAY = dict(x0=-.25, x1=.25, z0=-2.98, z1=-1.62)
MAIN_BAY = dict(x0=.03, x1=.71, z0=.0, z1=1.02)
LEG_BAY = dict(x0=.36, x1=.71, z0=1.02, z1=1.44)
# The nose wheel stands 4.0 m ahead of the main wheels and as low: on photo _1.jpg the parked jet is level.
NOSE_R, NOSE_W, MAIN_R, MAIN_W = .229, .145, .324, .20
NOSE_PIVOT, NOSE_AXLE = V(0, -.892, -2.70), V(0, -1.80 + NOSE_R, -2.84)
MAIN_AXLE = V(1.185, -1.80 + MAIN_R, 1.16)
HUB = .150                                   # from the leg's foot out to the middle of the wheel
MAIN_FOOT = MAIN_AXLE - (HUB, 0, 0)
WHEEL_UP, FACE_UP = V(.362, -.650, .37), unit(V(-.66, .75, 0))   # where the main wheel lies, and where its outer face then points
FOOT_UP = WHEEL_UP - HUB * FACE_UP


def main_pivot():
    """The place along the body from which the foot is as far when down as when up."""
    x, y = .53, -.715
    a, b = MAIN_FOOT - (x, y, 0), FOOT_UP - (x, y, 0)
    z = (a @ a - b @ b) / (2 * (a[2] - b[2]))
    return V(x, y, z)


MAIN_PIVOT = main_pivot()


# --- Cutting the skin ---

def cut(name, x0, x1, z0, z1, side=1, high=-.4):
    """Cuts a piece out of an object's underside and returns it."""
    mesh = bpy.data.objects[name].data
    work = bmesh.new()
    work.from_mesh(mesh)
    a, b = sorted((side * x0, side * x1))

    def near(more):
        out = []
        for f in work.faces:
            c = f.calc_center_median()
            if c.z < high and f.normal.z < -.05 and any(a - more <= v.co.x <= b + more and z0 - more <= -v.co.y <= z1 + more for v in f.verts):
                out.append(f)
        return out
    for co, no in (((a, 0, 0), (1, 0, 0)), ((b, 0, 0), (1, 0, 0)), ((0, -z0, 0), (0, 1, 0)), ((0, -z1, 0), (0, 1, 0))):
        faces = near(.12)
        geom = faces + list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts})
        bmesh.ops.bisect_plane(work, geom=geom, dist=.00002, plane_co=co, plane_no=no)
    piece, gone = Part(), []
    for f in work.faces:
        c = f.calc_center_median()
        if c.z < high and f.normal.z < -.05 and a < c.x < b and z0 < -c.y < z1:
            piece.faces.append(tuple(range(len(piece.points), len(piece.points) + len(f.verts))))
            piece.points += [(v.co.x, v.co.z, -v.co.y) for v in f.verts]
            gone.append(f)
    assert gone, name
    bmesh.ops.delete(work, geom=gone, context="FACES")
    work.to_mesh(mesh)
    work.free()
    return piece


def place_at(p):
    return Matrix.Translation(to_blender(p))


def door(name, piece, hinge):
    """The cut piece as a door: painted outside, and a white pan with ribs inside."""
    thing = add(name, piece, "Landing Gear", "paint", smooth=40)
    if sum(f.normal.z * f.area for f in thing.data.polygons) > 0:
        thing.data.flip_normals()
    work = bmesh.new()
    work.from_mesh(thing.data)
    work.normal_update()
    kit = Kit()
    back = lambda p: V(p.x, p.z, -p.y)
    middle = sum((v.co for v in work.verts), Vector()) / len(work.verts)
    draw = lambda v: Vector([math.copysign(.014, m - c) if abs(m - c) > .014 else 0 for m, c in zip(middle, v.co)]) if v.is_boundary else Vector()
    deep = {v: back(v.co - v.normal * .018 + draw(v)) for v in work.verts}
    for f in work.faces:
        kit.poly([deep[v] for v in f.verts][::-1], "gear_white")
    for e in work.edges:
        if e.is_boundary:
            a, b = e.verts
            kit.poly([back(a.co), back(b.co), deep[b], deep[a]], "gear_white")
    work.free()
    # Everything turns about the hinge.
    move = place_at(hinge)
    thing.data.transform(move.inverted())
    thing.matrix_world = move
    inner = kit.build(name + "Inside", 40, "Landing Gear", move)
    if sum(f.normal.z * f.area for f in inner.data.polygons) < 0:
        inner.data.flip_normals()
    own(inner, thing)
    return thing


def own(child, parent):
    place = child.matrix_world.copy()
    child.parent = parent
    child.matrix_parent_inverse = Matrix()
    child.matrix_basis = parent.matrix_world.inverted() @ place


def liner(name, sections, zs, clutter):
    """A bay's white walls and roof, seen from inside: a section at the front, one at the back, and the ribs between them."""
    kit = Kit()
    ring = [[V(x, y, z) for x, y in sections] for z in zs]
    kit.rings(ring, "gear_white", closed=False, caps=False)
    for end in (ring[0], ring[-1]):  # down to the skin, which curves between the section's two feet
        a, b = end[-1], end[0]
        foot = [V(x, exterior.surface(abs(x), a[2], False) if name != "NoseBay" else a[1], a[2]) for x in np.linspace(a[0], b[0], 14)[1:-1]]
        kit.poly(end + foot, "gear_white")
    thing = kit.build(name, 35, "Landing Gear")
    middle = to_blender(V(np.mean([p[0] for p in sections]), np.mean([p[1] for p in sections]) - .10, np.mean(zs)))
    for f in thing.data.polygons:
        if f.normal.dot(middle - f.center) < 0:
            f.flip()
    more = Kit()
    clutter(more)
    own(more.build(name + "Pipes", 40, "Landing Gear"), thing)
    return thing


def bays():
    duct = lambda a, r=.425: (r * math.sin(a), -.25 - r * math.cos(a))
    y = lambda x: exterior.surface(x, .7, False)
    nose = [(-.25, -1.024), (-.262, -.775), (.262, -.775), (.25, -1.024)]

    def nose_pipes(kit):
        for x in (-.245, .245):
            kit.tube([(x, -.795, -2.95), (x, -.793, -2.4), (x, -.795, -1.65)], .007, "gear_metal", 6)
        for z in (-2.80, -2.50, -2.10, -1.80):
            for s in (-1, 1):
                kit.slab(Frame((s * .258, -.90, z), (-s, 0, 0)), -.012, .012, -.085, .085, 0, .006, "gear_white")
    liner("NoseBay", nose, [NOSE_BAY["z0"], NOSE_BAY["z1"]], nose_pipes)
    # Between the engine's duct and the skin. The wheel's bay runs into the leg's.
    outline = [(MAIN_BAY["x0"], y(.03) + .001), (MAIN_BAY["x0"], -.700)] + [duct(a) for a in np.linspace(.10, 1.25, 9)] + [(.64, -.28), (.735, -.40), (MAIN_BAY["x1"], y(.71))]
    for side, end in ((1, "Right"), (-1, "Left")):
        def pipes(kit):
            for a in (.45, .62, 1.0):
                q = duct(a, .417)
                kit.tube([(side * q[0], q[1], .03), (side * q[0], q[1] - .004, .7), (side * q[0], q[1], 1.40)], .008, "gear_metal", 6)
            for z in (.02, .74, 1.08, 1.41):
                rib = [[V(side * p[0], p[1], z + w) for p in (duct(a), duct(a, .413))] for a in np.linspace(.12, 1.2, 9) for w in (0,)]
                for a, b in zip(rib, rib[1:]):
                    kit.poly([a[0], b[0], b[1], a[1]], "gear_white")
        liner("MainBay" + end, [(side * a, b) for a, b in outline], [MAIN_BAY["z0"], LEG_BAY["z1"]], pipes)


# --- Wheels and legs ---

def wheel(name, at, r, width, hub, holes, out):
    """A tyre with grooves and a white wheel with rings of holes. It rolls about its own x axis."""
    kit = Kit()
    f = Frame(at, (out, 0, 0))
    h = width / 2
    tyre = [(hub, -h * .72), (hub + .020, -h * .86), (r * .80, -h), (r * .92, -h * .86), (r * .985, -h * .56)]
    for g in (-.40, 0, .40):  # grooves
        tyre += [(r - .001, h * (g - .07)), (r - .007, h * (g - .04)), (r - .007, h * (g + .04)), (r - .001, h * (g + .07))]
    tyre += [(a, -b) for a, b in tyre[4::-1]]
    kit.round(f, 0, 0, tyre, "tyre", 40, cap=False)
    for s in (1, -1):
        g = Frame(at, (out * s, 0, 0))
        dish = h * .30 if s > 0 else h * .05
        kit.round(g, 0, 0, [(hub, h * .72), (hub * .94, h * .74), (hub * .88, h * .58), (hub * .78, dish + .012), (hub * .45, dish + .020), (hub * .36, dish + .034), (hub * .30, dish + .040)], "gear_white", 40)
        kit.round(g, 0, 0, [(hub * .22, dish + .040), (hub * .20, dish + .050), (hub * .10, dish + .053)], "gear_metal", 20)
        for ring, (count, size) in enumerate(holes if s > 0 else holes[:1]):
            away = hub * (.80 - .22 * ring) - .010
            level = dish + .0125 + .006 * ring
            for i in range(count):
                a = 2 * math.pi * (i + .5 * ring) / count
                kit.round(g, away * math.cos(a), away * math.sin(a), [(size, level - .004), (size, level + .0035)], "dark", 8)
    thing = kit.build(name, 35, "Landing Gear", place_at(at))
    return thing


def clamp(kit, a, b, share, r, material="gear_metal", long=.022):
    p, way = a + (b - a) * share, unit(b - a)
    kit.round(Frame(p, way, (0, 0, 1) if abs(way[2]) < .9 else (0, 1, 0)), 0, 0, [(r, -long / 2), (r * 1.12, -long / 2 + .003), (r * 1.12, long / 2 - .003), (r, long / 2)], material, 16)


def scissors(kit, top, bottom, back, half=.035):
    """Two flat links that keep the piston from turning."""
    knee = (top + bottom) / 2 + unit(back) * np.linalg.norm(top - bottom) * .55
    for a, b in ((top, knee), (knee, bottom)):
        for s in (-1, 1):
            kit.tube([a + V(s * half, 0, 0), b + V(s * half * .35, 0, 0)], .0085, "gear_white", 8)
        kit.tube([a - V(half, 0, 0), a + V(half, 0, 0)], .009, "gear_metal", 8)


def hose(kit, points, r=.006):
    kit.tube(points, r, "cable", 7)


def nose_leg():
    P, A = NOSE_PIVOT, NOSE_AXLE
    turn = P + (A - P) * .62   # below this the leg turns with the wheel
    kit = Kit()
    kit.tube([P - (.125, 0, 0), P + (.125, 0, 0)], .028, "gear_white", 14)
    kit.tube([P, P + (A - P) * .44], [.048, .041], "gear_white", 18)
    for s in (-1, 1):
        kit.tube([P + (s * .105, 0, 0), P + (A - P) * .36], [.020, .016], "gear_white", 10)
    for share in (.12, .30, .42):
        clamp(kit, P, A, share, .046)
    hose(kit, [P + (.03, .01, .04), P + (A - P) * .2 + (.05, 0, .03), P + (A - P) * .4 + (.048, 0, .02)])
    hose(kit, [P + (-.03, .01, .04), P + (A - P) * .22 + (-.052, 0, .02), P + (A - P) * .43 + (-.044, 0, .03)])
    # Landing and taxi light on its front.
    for s, share in ((-1, .24), (1, .24)):
        f = Frame(P + (A - P) * share + (s * .062, 0, -.035), (0, -.05, -1))
        kit.round(f, 0, 0, [(.030, -.03), (.052, .008), (.055, .016), (.050, .019)], "gear_metal", 24, cap=False)
        kit.round(f, 0, 0, [(.050, .015), (.030, .020), (.010, .021)], "light_white", 24)
    leg = kit.build("NoseLeg", 40, "Landing Gear", place_at(P))
    kit = Kit()
    way = unit(A - P)
    kit.tube([P + (A - P) * .42, turn + way * .05], .030, "gear_chrome", 16)
    clamp(kit, P, A, .66, .040, "gear_white", .05)
    crown = P + (A - P) * .69
    for s in (-1, 1):
        side = V(s * (NOSE_W / 2 + .018), 0, 0)
        kit.tube([crown, crown + side * .75 + way * .010, crown + side + way * .060, A + side], [.024, .022, .016, .015], "gear_white", 12)
        kit.round(Frame(A + side, (s, 0, 0)), 0, 0, [(.022, -.008), (.022, .006), (.014, .010)], "gear_metal", 16)
    kit.tube([A - (NOSE_W / 2 + .02, 0, 0), A + (NOSE_W / 2 + .02, 0, 0)], .014, "gear_metal", 12)
    scissors(kit, P + (A - P) * .46 + V(0, 0, .045), P + (A - P) * .70 + V(0, 0, .03), V(0, 0, 1), .026)
    fork = kit.build("NoseFork", 40, "Landing Gear", place_at(turn))
    tyre = wheel("NoseWheel", A, NOSE_R, NOSE_W, .110, [(12, .008)], -1)
    own(tyre, fork)
    own(fork, leg)
    return leg, fork, turn


def link(name, a, b, r, side, apart):
    """One half of a folding brace, two rods side by side, built where it stands with the gear down."""
    kit = Kit()
    way, long = unit(b - a), np.linalg.norm(b - a)
    side = unit(side - way * (way @ side))
    for s in (-1, 1):
        kit.tube([a + s * side * apart, b + s * side * apart], r * .55, "gear_white", 8)
    for share in (.25, .5, .75):
        p = a + (b - a) * share
        kit.tube([p - side * apart, p + side * apart], r * .35, "gear_white", 6)
    for p in (a, b):
        kit.tube([p - side * apart * 1.2, p + side * apart * 1.2], r * .7, "gear_metal", 12)
    return kit.build(name, 40, "Landing Gear", place_at(a))


def knee(a, b, long_a, long_b, hint):
    """Where two links from a and b meet, on the side the hint points to."""
    d = np.linalg.norm(b - a)
    assert abs(long_a - long_b) < d < long_a + long_b, (d, long_a, long_b)
    way = (b - a) / d
    along = (long_a ** 2 - long_b ** 2 + d * d) / (2 * d)
    return a + way * along + unit(hint - way * (hint @ way)) * math.sqrt(max(long_a ** 2 - along ** 2, 0))


def halves(a, b, pivot, turn, longer_a):
    """Lengths of a brace's halves, from a and from b, that are nearly straight when down and lie along each other when up."""
    down = np.linalg.norm(b - a)
    up = np.linalg.norm(game(turn @ to_blender(b - pivot)) + pivot - a)
    long, short = (down + up) / 2 + .002, (down - up) / 2 + .004
    return (long, short) if longer_a else (short, long)


def main_swing():
    """The turn that takes the right leg from down to up: axis, degrees."""
    return between(unit(MAIN_FOOT - MAIN_PIVOT), unit(FOOT_UP - MAIN_PIVOT))


def main_leg():
    """The right side. The left is its mirror image, made at the end."""
    P, F, A = MAIN_PIVOT, MAIN_FOOT, MAIN_AXLE
    # On the leg, the direction that runs along the skin once it is up: there is room there for whatever sticks out.
    free = unit(game(spun(*main_swing()).inverted() @ to_blender((-FACE_UP[1], FACE_UP[0], 0))))
    kit = Kit()
    kit.tube([P - (0, 0, .085), P + (0, 0, .085)], .034, "gear_white", 14)
    kit.tube([P, P + (F - P) * .30, P + (F - P) * .66], [.044, .046, .042], "gear_white", 18)
    for s in (-1, 1):
        kit.tube([P + (0, 0, s * .075), P + (F - P) * .30], [.022, .016], "gear_white", 10)
    kit.tube([P + (F - P) * .64, P + (F - P) * .90], .030, "gear_chrome", 16)
    for share in (.20, .45, .64):
        clamp(kit, P, F, share, .046)
    hose(kit, [P + free * .05, P + (F - P) * .3 + free * .055, P + (F - P) * .64 + free * .05])
    hose(kit, [P - free * .045, P + (F - P) * .35 - free * .055, P + (F - P) * .64 - free * .05])
    leg = kit.build("MainLegRight", 40, "Landing Gear", place_at(P))
    kit = Kit()  # apart from the leg, so that the game can slide it up with the wheel
    scissors(kit, P + (F - P) * .66 + free * .045, P + (F - P) * .92 + free * .04, free, .024)
    own(kit.build("MainLinksRight", 40, "Landing Gear", place_at(F)), leg)
    kit = Kit()
    kit.tube([P + (F - P) * .88, F], [.036, .044], "gear_white", 16)
    kit.tube([F - (.022, 0, 0), A + (.02, 0, 0)], .030, "gear_white", 14)
    # The brake: a ring of discs inside the wheel, and its housing.
    f = Frame(F, (1, 0, 0))
    kit.round(f, 0, 0, [(.06, .012), (.105, .018), (.105, .060), (.06, .070)], "gear_metal", 28)
    for i in range(6):
        a = i * math.pi / 3
        kit.round(f, .080 * math.cos(a), .080 * math.sin(a), [(.014, .002), (.014, .014)], "gear_metal", 10)
    hub = kit.build("MainHubRight", 40, "Landing Gear", place_at(F))
    tyre = wheel("MainWheelRight", A, MAIN_R, MAIN_W, .180, [(14, .012), (14, .009)], 1)
    own(tyre, hub)
    own(hub, leg)
    return leg, hub


def build():
    # Nose: one door on the right. Main: a big door for the wheel and a small one for the leg, both hinged outside.
    piece = cut("IntakeOutside", **NOSE_BAY)
    nose_hinge = V(.25, max(p[1] for p in piece.points if p[0] > .24), -2.31)
    doors = {"NoseDoor": (door("NoseDoor", piece, nose_hinge), 100)}
    for side, end in ((1, "Right"), (-1, "Left")):
        piece = cut("Body", side=side, **MAIN_BAY)
        hinge = V(side * MAIN_BAY["x1"], max(p[1] for p in piece.points), .51)
        doors["MainDoor" + end] = (door("MainDoor" + end, piece, hinge), side * 130)
        piece = cut("Body", side=side, **LEG_BAY)
        doors["LegDoor" + end] = (door("LegDoor" + end, piece, hinge + V(0, 0, .72)), side * 130)
    bays()
    nose = nose_leg()
    right = main_leg()
    animate(doors, nose, right)
    own(bpy.data.objects["RudderWicks"], bpy.data.objects["Rudder"])


# --- Folding ---

def spun(axis, degrees):
    """A turn about an axis in the game's axes, for Blender."""
    return Matrix.Rotation(math.radians(degrees), 4, to_blender(axis))


def between(a, b):
    """The shortest turn from one direction to another: axis and degrees."""
    axis = np.cross(a, b)
    return unit(axis), math.degrees(math.atan2(np.linalg.norm(axis), a @ b))


def smooth(t):
    t = min(max(t, 0), 1)
    return t * t * (3 - 2 * t)


def swing(t):
    """How far the legs are up when the gear is down by t: the doors go first, and stay open."""
    return 1 - smooth((t - DOORS * .85) / (1 - DOORS * .85))


def aimed(way, across):
    """An orientation with one axis along way and another as near to across as it gets."""
    x = to_blender(unit(way))
    z = to_blender(unit(np.cross(way, across)))
    return Matrix((x, z.cross(x), z)).transposed()


def key(thing, frame):
    thing.rotation_mode = "QUATERNION"
    thing.keyframe_insert("location", frame=frame)
    thing.keyframe_insert("rotation_quaternion", frame=frame)


def game(v):
    return V(v.x, v.z, -v.y)


def animate(doors, nose, main):
    nose_leg_, fork, turn = nose
    leg, hub = main
    # Nose: aft into the bay, and the wheel a quarter turn about the leg.
    down, up = unit(NOSE_AXLE - NOSE_PIVOT), unit(V(0, -.002, 1))
    nose_axis, nose_angle = between(down, up)
    A_nose, B_nose = V(0, -.850, -2.34), NOSE_PIVOT + (NOSE_AXLE - NOSE_PIVOT) * .34 + V(0, 0, .015)
    reach = halves(A_nose, B_nose, NOSE_PIVOT, spun(nose_axis, nose_angle), True)
    knee_down = knee(A_nose, B_nose, *reach, V(0, .3, -1))
    nose_top, nose_low = link("NoseBraceTop", A_nose, knee_down, .020, V(1, 0, 0), .066), link("NoseBrace", B_nose, knee_down, .020, V(1, 0, 0), .066)
    # Main: forward and up; then the hub turns the wheel until it lies along the skin.
    main_axis, main_angle = main_swing()
    swung = spun(main_axis, main_angle)
    face = unit(game(swung.inverted() @ to_blender(FACE_UP)))  # where the wheel must face on the leg once it is up
    hub_axis, hub_angle = between(V(1, 0, 0), face)
    A_main, B_main = V(.50, -.53, .96), MAIN_PIVOT + (MAIN_FOOT - MAIN_PIVOT) * .58 + V(0, 0, -.045)
    long = halves(A_main, B_main, MAIN_PIVOT, swung, False)
    hint = V(.15, .2, 1)
    knee_main = knee(A_main, B_main, *long, hint)
    main_top, main_low = link("MainBraceTopRight", A_main, knee_main, .026, V(1, 0, 0), .030), link("MainBraceRight", B_main, knee_main, .026, V(1, 0, 0), .030)
    # The left gear: everything once more, mirrored.
    mirror = Matrix.Scale(-1, 4, (1, 0, 0))
    rights = [leg, hub, bpy.data.objects["MainWheelRight"], bpy.data.objects["MainLinksRight"], main_top, main_low]
    lefts = {}
    for thing in rights:
        twin = thing.copy()
        twin.data = thing.data.copy()
        twin.parent = None
        twin.name = twin.data.name = thing.name.replace("Right", "Left")
        twin.data.transform(mirror)
        twin.data.flip_normals()
        at = thing.matrix_world.translation
        twin.matrix_world = Matrix.Translation((-at.x, at.y, at.z))
        bpy.data.collections["Landing Gear"].objects.link(twin)
        lefts[thing.name] = twin
    bpy.context.view_layer.update()
    left_leg, left_hub = lefts["MainLegRight"], lefts["MainHubRight"]
    own(lefts["MainWheelRight"], left_hub)
    own(left_hub, left_leg)
    own(lefts["MainLinksRight"], left_leg)

    links = [(nose_top, nose_low, A_nose, B_nose, reach, V(0, .3, -1), knee_down, V(1, 0, 0)), (main_top, main_low, A_main, B_main, long, hint, knee_main, V(1, 0, 0))]
    first = {}
    for top, low, A, B, _, _, K, across in links:
        first[top], first[low] = aimed(K - A, across), aimed(K - B, across)
    for frame in range(FRAMES + 1):
        t = frame / FRAMES
        for thing, angle in doors.values():
            thing.matrix_basis = Matrix.Translation(thing.matrix_basis.translation) @ spun((0, 0, 1), angle * smooth(t / DOORS))
            key(thing, frame)
        s = swing(t)
        legs = [(nose_leg_, spun(nose_axis, nose_angle * s), NOSE_PIVOT, B_nose), (leg, spun(main_axis, main_angle * s), MAIN_PIVOT, B_main)]
        for (thing, rotation, pivot, held), (top, low, A, _, reach_, hint_, _, across) in zip(legs, links):
            thing.matrix_basis = place_at(pivot) @ rotation
            key(thing, frame)
            B = game(rotation @ to_blender(held - pivot)) + pivot
            K = knee(A, B, *reach_, hint_)
            across = game(rotation @ to_blender(across)) if thing is leg else across
            for part, start in ((top, A), (low, B)):
                part.matrix_basis = place_at(start) @ (aimed(K - start, across if part is low else V(1, 0, 0)) @ first[part].inverted()).to_4x4()
                key(part, frame)
        for part, axis, angle in ((fork, down, 90), (hub, hub_axis, hub_angle)):
            part.matrix_basis = Matrix.Translation(part.matrix_basis.translation) @ spun(axis, angle * smooth(s / TWIST))  # flat before it goes in
            key(part, frame)
        for thing in rights:
            if thing.name in ("MainWheelRight", "MainLinksRight"):
                continue
            twin, m = lefts[thing.name], thing.matrix_basis
            q = m.to_quaternion()
            twin.matrix_basis = Matrix.Translation((-m.translation.x, m.translation.y, m.translation.z)) @ Quaternion((q.w, q.x, -q.y, -q.z)).to_matrix().to_4x4()
            key(twin, frame)
    # One name for all of it, so that it leaves Blender as one animation.
    for thing in bpy.data.collections["Landing Gear"].objects:
        if thing.animation_data and thing.animation_data.action:
            action = thing.animation_data.action
            action.name = "gear_" + thing.name
            track = thing.animation_data.nla_tracks.new()
            track.name = "gear"
            track.strips.new("gear", 0, action)
            thing.animation_data.action = None
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 0, FRAMES
    scene.frame_set(0)
    print("GEAR main pivot", MAIN_PIVOT.round(3), "swings", round(main_angle), "wheel turns", round(hub_angle), "nose swings", round(nose_angle))
