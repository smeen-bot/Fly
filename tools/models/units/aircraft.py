"""The MiG-29 and Tu-95MS. Their sections were measured from line drawings on Wikimedia Commons, in the drawings' units; the rest was added by eye."""
import math

from mathutils import Matrix, Vector

from kit import FLIP, Model, eased, ring, row, tilt

SIDES = (Matrix(), FLIP)


def lens(z, half, edge, top, bottom, points=32):
    """A flat body with sharp sides."""
    got = []
    for i in range(points):
        t = math.tau * i / points
        c, s = math.cos(t), math.sin(t)
        x = math.copysign(abs(c) ** .8, c)
        high = (top if s > 0 else bottom) - edge
        got.append((half * x, edge + high * (1 - abs(x) ** 2.6) ** (1 / 1.25), z))
    return got


def mig29():
    m = Model("mig29", sheet=4096, paint="#7f8791", aircraft=True, ground=False, picture="mig29", wear=.55, grime=.75, relief=.8,
              lods=[(1, 0, 0), (.5, .25, .03), (.2, .8, .12), (.06, 2, .4)])
    size = .9525  # makes the span 11.36 m
    with m.at(Matrix.Scale(size, 4)):
        _mig(m)
    m.look["size"] = 1.2
    # Under the glass all is dark, and hot metal runs to the nozzles.
    m.look["black"] = [[[-.40 * size, .55 * size, -5.72 * size], [.40 * size, 1.3 * size, -3.34 * size]]]
    m.look["soot"] = [((s * .93 * size, -.38 * size, 6.3 * size), [.75, .75, 1.5]) for s in (1, -1)] + [((-1.02 * size, .18 * size, -4.0 * size), [.16, .16, .9])]
    return m


def _mig(m):
    nose = [[-8.85, .05, -.26, -.36, 2.0], [-8.6, .15, -.16, -.42, 2.0], [-8.3, .26, -.02, -.48, 2.0], [-8.0, .335, .1, -.53, 2.0], [-7.5, .415, .25, -.565, 2.0], [-7.05, .45, .35, -.565, 2.0],
            [-6.5, .465, .47, -.55, 2.0], [-5.8, .49, .62, -.51, 2.1], [-5.2, .5, .68, -.49, 2.3], [-4.5, .5, .74, -.46, 2.4], [-3.8, .49, .82, -.44, 2.4], [-3.36, .47, .87, -.43, 2.4],
            [-3.24, .46, 1.13, -.43, 2.2], [-2.5, .43, 1.03, -.43, 2.1], [-1.5, .39, .84, -.4, 2.0], [-.5, .36, .68, -.38, 2.0], [0, .34, .61, -.36, 2.0], [1, .31, .5, -.35, 2.0],
            [2, .29, .42, -.34, 2.0], [3.5, .27, .35, -.33, 2.0], [5, .24, .22, -.3, 2.0]]
    m.loft([ring(z, 0, w, t, b, q, 36) for z, w, t, b, q in eased(nose, .45)])
    body = [[-5.7, .47, 0, .12, -.12], [-5, .64, .02, .22, -.16], [-4, .95, .04, .31, -.24], [-3, 1.25, .05, .38, -.3], [-2, 1.5, .05, .42, -.34], [-1.3, 1.64, .04, .42, -.36], [-.7, 1.73, .02, .42, -.38],
            [.2, 1.74, 0, .4, -.4], [1.5, 1.74, -.02, .36, -.4], [3, 1.72, -.05, .3, -.38], [4.3, 1.66, -.06, .23, -.34], [5.2, 1.52, -.06, .13, -.28]]
    m.loft([lens(*r) for r in eased(body, .6)], sharp=70)
    beaver = [[3, .4, .2, -.5], [5.2, .38, .14, -.5], [6, .35, .02, -.38], [6.15, .3, -.05, -.3]]
    m.loft([ring(z, 0, w, t, b, 5, 24) for z, w, t, b in eased(beaver, .5)])
    m.solid([(.13, -.02, 6.0), (.13, -.26, 6.0), (.10, -.06, 6.34), (.10, -.22, 6.34)], "dark", .02)  # brake parachute's lid
    # Glass over the cockpit, its frames, and who sits in it.
    glass = [[-5.86, .08, .61], [-5.72, .27, .71], [-5.4, .38, .88], [-4.92, .425, 1.14], [-4.5, .43, 1.245], [-4.1, .425, 1.265], [-3.7, .41, 1.225], [-3.24, .385, 1.14]]
    m.loft([ring(z, 0, w, t, .1, 2.3, 32) for z, w, t in eased(glass, .2)], "glass")
    for z0, z1, w, t0, t1 in ((-4.96, -4.86, .44, 1.135, 1.18), (-3.36, -3.22, .405, 1.18, 1.155), (-5.84, -5.76, .25, .645, .70)):
        m.loft([ring(z0, 0, w, t0, .1, 2.3, 32), ring(z1, 0, w, t1, .1, 2.3, 32)], "paint2")
    with m.at(both=True):
        m.pipe([(.44, .70, -5.55), (.455, .735, -4.9), (.45, .80, -4.0), (.43, .87, -3.3)], .03, "paint2", 6)
    m.solid([(.27, .68, -5.5), (.22, .84, -5.3), (.3, .70, -5.0), (.25, .87, -5.02)], "dark", .03)  # over the instruments
    m.solid([(.07, .86, -5.28), (.07, .86, -5.1), (.07, 1.0, -5.16), (.07, 1.0, -5.10)], "optic", .008)
    m.solid([(.2, .6, -3.95), (.2, 1.02, -3.72), (.13, 1.13, -3.68), (.2, .6, -3.6), (.13, 1.1, -3.55)], "dark", .03)
    m.solid([(.09, .98, -3.84), (.09, 1.11, -3.78), (.09, .98, -3.72), (.09, 1.11, -3.70)], "red", .02)
    m.solid([(.21, .58, -4.28), (.20, .84, -4.22), (.12, .90, -4.12), (.21, .58, -3.92), (.17, .86, -3.9)], "cloth", .05)  # the pilot
    m.lathe((0, 1.01, -4.24), (0, 1.01, -3.8), [(0, .05), (.03, .10), (.09, .135), (.17, .145), (.26, .12), (.32, .06)], "pale", 18)
    m.solid([(.115, .95, -4.16), (.115, 1.06, -4.13), (.05, .94, -4.25), (.05, 1.07, -4.23)], "optic", .02), m.pipe([(0, .92, -4.22), (.05, .84, -4.33), (.10, .74, -4.25)], .025, "dark")
    with m.at(both=True):
        m.pipe([(.19, .80, -4.12), (.26, .66, -4.2), (.16, .62, -4.5)], .05, "cloth", 8)
    # Nose probe, infrared ball, aerials, vanes.
    m.lathe((0, -.31, -8.75), (0, -.445, -9.98), [(0, .055), (.55, .022), (.56, .03), (.62, .03), (.63, .018), (1.2, .009), (1.235, .003)], "pale", 12)
    for a, b in (((.11, -.37, -9.38), (-.11, -.37, -9.38)), ((0, -.26, -9.46), (0, -.48, -9.46))):
        m.box([min(p, q) - .006 for p, q in zip(a, b)], [max(p, q) + .006 for p, q in zip(a, b)], "pale", 0)
    m.lathe((.17, .56, -5.8), (.17, .56, -6.4), [(-.22, .03), (.05, .125), (.12, .14)], "paint2", 20)
    m.lathe((.17, .57, -5.9), (.17, .57, -6.4), [(0, .125), (.08, .118), (.15, .085), (.185, .03)], "optic", 20)
    m.blade([[(0, .9, -2.4), (0, .9, -2.1), .03], [(0, 1.36, -2.03), (0, 1.36, -1.93), .012]], (1, 0, 0), "dark")
    m.blade([[(0, -.53, -6.7), (0, -.53, -6.48), .025], [(0, -.72, -6.6), (0, -.72, -6.52), .01]], (1, 0, 0), "dark")
    for s in SIDES:
        with m.at(s):
            _mig_side(m)
    m.box((-1.13, .11, -4.28), (-.98, .20, -3.45), "burnt", .02)  # the gun's trough, on the left only
    m.rod((-1.05, .16, -4.4), (-1.05, .16, -3.9), .035, "dark", 10)
    m.lathe((0, .70, -1.1), (0, .76, -1.1), [(0, .08), (.03, .06), (.05, .01)], "red", 10)


def _mig_side(m):
    """Right-hand engine, wing, tail, pylons."""
    table = [[-2.97, .83, .38, -.27, -1.03, 9, 1.74], [-2, .84, .4, -.27, -1.2, 7, .95], [-.9, .85, .44, -.2, -1.21, 5.5, .2], [.2, .86, .47, -.05, -1.17, 4.2, 0], [1.4, .88, .51, .1, -1.12, 3.2, 0], [2.7, .9, .54, .24, -1.07, 2.6, 0],
             [3.8, .92, .55, .27, -1.03, 2.2, 0], [4.7, .93, .55, .2, -.98, 2, 0], [5.3, .93, .53, .14, -.91, 2, 0]]
    rings = [ring(z, x, w, t, b, q, 36, max(s, 0)) for z, x, w, t, b, q, s in eased(table, .6)]
    m.loft(rings, caps=False)
    lip = ring(-2.97, .83, .35, -.3, -1.0, 9, 36, 1.74)
    m.loft([rings[0], [tuple(Vector(p) + Vector((0, 0, -.03))) for p in ring(-2.97, .83, .368, -.282, -1.018, 9, 36, 1.74)], lip], "bare", caps=False)
    m.loft([lip, ring(-1.9, .84, .34, -.31, -1.02, 7, 36, .8), ring(-1.2, .85, .33, -.33, -.98, 5, 36), ring(.0, .87, .32, -.3, -.95, 2, 36)], "pale", caps=False, inside=True)
    m.lathe((.87, -.625, .0), (.87, -.625, -1), [(0, .325), (.01, .32), (.02, .1), (.22, .03), (.24, .002)], "dark", 24)  # the compressor's face
    m.solid([(x, y, z) for x in (.53, 1.13) for y, z in ((-.31, -2.5), (-.34, -2.5), (-.55, -1.3), (-.31, -1.3))], "steel", .01, False)  # ramp
    m.seam([(.83 - .36, -1.1, -1.35), (.83 + .36, -1.1, -1.35)], .01, "y")
    # Nozzle: heat-stained ring, overlapping petals, flame holder deep inside.
    at, back = Vector((.93, -.385, 5.2)), Vector((.93, -.385, 9))
    m.lathe(at, back, [(-.1, .52), (0, .525), (.3, .535), (.31, .525), (.56, .52)], "burnt", 40, caps=False)
    petals = 15
    for lift, kind, turn in ((0, "burnt", 0), (-.012, "dark", .5)):
        half = math.pi / petals * (.84 if kind == "burnt" else 1.05)
        first = []
        for z, r in ((.53, .525), (.85, .522), (1.15, .50), (1.36, .468)):
            arc = [turn * math.tau / petals + half * k for k in (-1, -.33, .33, 1)]
            first.append([at + Vector(((r + lift + d) * math.sin(t), (r + lift + d) * math.cos(t), z)) for d, a in ((.0, arc), (-.02, arc[::-1])) for t in a])
        m.loft(first, kind, 0, True, [Matrix.Translation(at) @ Matrix.Rotation(math.tau * i / petals, 4, "Z") @ Matrix.Translation(-at) for i in range(1, petals)], 60)
    m.loft([[at + Vector((r * math.cos(t), r * math.sin(t), z)) for t in (math.tau * i / 32 for i in range(32))] for z, r in ((1.35, .448), (.95, .42), (.5, .37), (-.3, .36), (-.9, .36))], "burnt", caps=False, inside=True)
    m.lathe(at + Vector((0, 0, -.9)), back, [(0, .36), (.01, .35), (.02, .15), (.3, .1), (.5, .005)], "soot", 24)
    with m.at(lods=(0, 1)):
        m.pipe([at + Vector((.22 * math.cos(t), .22 * math.sin(t), -.35)) for t in (math.tau * i / 20 for i in range(21))], .018, "burnt", 5)
    # Wing.
    wing = []
    for x, z0, z1, d in eased([[1.5, -.93, 3.65, .22], [3.3, .72, 3.99, .17], [5.13, 2.4, 4.31, .1], [5.45, 2.72, 4.37, .09], [5.7, 3.04, 4.41, .07], [5.85, 3.36, 4.43, .05], [5.94, 3.8, 4.38, .01]], 1.3):
        y = -.05 - (x - 1.73) * .042
        wing.append([(x, y, z0), (x, y, z1), d])
    m.blade(wing, (0, 1, 0))
    high = lambda x: -.05 - (x - 1.73) * .042
    for x, z in ((2.3, 3.55), (3.35, 3.72), (4.45, 3.95)):  # the flaps' and aileron's arms
        m.loft([ring(z + dz, x, w, high(x) + t, high(x) + b, 2.4, 10) for dz, w, t, b in ((-.5, .004, -.05, -.06), (-.3, .035, -.01, -.13), (.0, .04, .0, -.12), (.32, .012, -.02, -.05))], "paint2")
    m.lathe((5.9, high(5.9), 3.55), (5.9, high(5.9), 4.2), [(0, .005), (.06, .03), (.2, .035), (.34, .01)], "amber", 10)
    with m.at(lods=(0, 1)):
        for x in (4.3, 4.75, 5.2, 5.55):
            m.rod((x, high(x), 4.1 + x * .04), (x + .02, high(x) - .01, 4.42 + x * .04), .006, "dark", 5)
    # Pylons; the scene hangs missiles on them.
    for x, dz, dy, lead in ((4.83, 0, 0, 1.2), (3.72, -1.0, .045, 1.65), (2.62, -2.0, .09, 1.65)):
        m.loft([ring(z + dz, x, w, t + dy, b + dy, 6, 16) for z, w, t, b in ((lead, .012, -.2, -.25), (lead + .18, .045, -.18, -.31), (lead + .4, .055, -.17, -.325), (3.3, .06, -.17, -.335), (3.55, .05, -.18, -.325), (3.75, .02, -.2, -.28))])
        for z in (lead + .6, 2.95):
            m.seam([(x, -.1 + dy, z + dz), (x, -.35 + dy, z + dz)], .008, "x", box=((x - .1, -.4, -5), (x + .1, 0, 5)))
    # Fin with its rudder, tailplane, boom, and the flare boxes on the extension in front.
    fin = [[(1.7 + a * .105, a, z0), (1.7 + b * .105, b, z1), d] for a, z0, b, z1, d in ((-.08, 1.9, -.08, 6.45, .15), (.32, 2.55, .32, 6.47, .13), (.66, 3.75, .55, 6.6, .12), (1.7, 4.89, 1.7, 6.69, .09), (2.5, 5.77, 2.4, 6.65, .06), (2.79, 6.09, 2.56, 6.65, .03))]
    m.blade(fin, (1, 0, 0))
    plane = [[(x, -.12 - (x - 1.6) * .06, z0), (x, -.12 - (x - 1.6) * .06, z1), d] for x, z0, z1, d in ((1.6, 4.36, 7.0, .13), (3.75, 6.87, 7.98, .06), (3.9, 7.08, 7.97, .045), (3.98, 7.38, 7.8, .01))]
    m.blade(plane, (0, 1, 0))
    m.loft([ring(z, x, w, t, b, 2.6, 18) for z, x, w, t, b in eased([[2.4, 1.7, .04, 0, -.1], [3.4, 1.7, .14, .08, -.22], [4.8, 1.69, .2, .1, -.28], [5.9, 1.7, .17, .06, -.26], [6.5, 1.71, .1, 0, -.2], [6.78, 1.71, .02, -.07, -.13]], .6)])
    m.loft([ring(z, 1.62, w, t, -.08, 4, 16) for z, w, t in ((.3, .02, .02), (.7, .07, .26), (1.1, .085, .29), (2.4, .08, .3), (3.4, .05, .25))])
    with m.at(lods=(0, 1)):
        m.rod((1.62, .285, .95), (1.62, .31, .95), .024, "dark", 8, [Matrix.Translation((dx, 0, dz)) for dz in [i * .075 for i in range(18)] for dx in (-.03, .03)])
    m.lathe((1.92, 2.09, 5.95), (1.92, 2.09, 7), [(0, .005), (.2, .05), (.65, .05), (.66, .04), (.95, .012)], "pale", 12)
    m.lathe((1.985, 2.72, 6.45), (1.985, 2.72, 7), [(0, .01), (.05, .03), (.2, .03), (.27, .008)], "lamp", 10)
    with m.at(lods=(0, 1)):
        for y in (2.0, 2.25, 2.5):
            m.rod((1.7 + y * .105, y, 6.62), (1.7 + y * .105, y, 6.85), .006, "dark", 5)
        for x in (2.6, 3.1, 3.5):
            m.rod((x, -.12 - (x - 1.6) * .06, 7.2 + (x - 1.6) * .3), (x, -.13 - (x - 1.6) * .06, 7.55 + (x - 1.6) * .3), .006, "dark", 5)
    # Air scoops on the body, and the aerials under it.
    m.loft([ring(z, .45, w, t, .2, 3, 12) for z, w, t in ((1.4, .06, .44), (1.55, .065, .46), (2.2, .03, .36))]), m.box((.40, .36, 1.385), (.50, .435, 1.41), "soot", 0)
    m.blade([[(.86, -1.19, .9), (.86, -1.19, 1.12), .02], [(.86, -1.33, 1.0), (.86, -1.33, 1.09), .008]], (1, 0, 0), "dark")


BEAR = .0526  # the drawing's pixels to metres; makes the span 50 m


def tu95():
    m = Model("tu95", sheet=4096, paint="#7f8791", aircraft=True, ground=False, picture="tu95", wear=.5, grime=.8, relief=.9, size=2.5,
              lods=[(1, 0, 0), (.5, .5, .06), (.2, 1.6, .25), (.06, 4, .8)])
    with m.at(Matrix.Scale(BEAR, 4)):
        _bear(m)
    m.look["soot"] = [((s * x * BEAR, (y - 4) * BEAR, (z + 190) * BEAR), [1.3, .9, 4.5]) for s in (1, -1) for x, y, z in ((120, -9, -250), (232, -6, -187))]
    return m


def _bear(m):
    hull = [[-410, 1, -9, -13], [-408, 7, -4, -17], [-404, 12, 4, -19.5], [-396, 16.5, 9.5, -22], [-381, 20.5, 13.5, -24], [-363, 23.5, 17, -25.5], [-347, 25.3, 18.5, -26], [-336, 26, 25, -26], [-326, 26, 27, -26], [-200, 26, 27, -26],
            [90, 26, 27, -26], [146, 23, 27, -23], [210, 18, 27, -18], [325, 13, 24.5, -9], [400, 10.5, 23, -4.5], [428, 9.5, 22.5, -3], [442, 7.5, 19, -1], [446, 6, 16, 2]]
    m.loft([ring(z, 0, w, t, b, 2.1, 48) for z, w, t, b in eased(hull, 45)])
    _bear_cockpit(m)
    # Tail gunner's glass, radar blisters.
    m.loft([ring(436, 0, 8.9, 19.5, 5, 2.3, 24), ring(447, 0, 6.6, 17, 5, 2.3, 24), ring(452, 0, 3, 13, 7, 2, 24)], "optic")
    for z, w, t in ((437, 9.1, 19.8), (446.2, 7, 17.3)):
        m.loft([ring(z, 0, w, t, 4, 2.3, 24), ring(z + 1.2, 0, w - .2, t - .3, 4.2, 2.3, 24)], "paint2")
    for x in (-4.5, 0, 4.5):
        m.pipe([(x, 19.6 - abs(x) * .12, 436.5), (x * .75, 17.2 - abs(x) * .1, 447), (x * .4, 12.9, 451.8)], .45, "paint2", 5)
    m.lathe((0, 5, 438), (0, 5, 460), [(0, .1), (2, 4.5), (10, 4.5), (14, .1)], "dark", 18)
    m.loft([ring(z, 0, w, t, b, 2.3, 18) for z, w, t, b in ((424, 1, -3, -5), (428, 5, -2, -8), (438, 5, -1, -8), (441, 3, -2, -6))], "radome")
    m.tag = "wing"
    m.blade([[(0, y, a), (0, y, b), d] for y, a, b, d in ((22, 236, 440, 7), (27, 239, 441, 7), (38, 274, 442, 8), (44, 296, 443, 9), (49, 311, 444.5, 9), (105, 366, 460, 7), (158, 417, 474.5, 5), (165, 425, 474, 4), (168.5, 433, 470, 2))], (1, 0, 0))
    m.tag = ""
    m.lathe((0, 167.5, 452), (0, 167.5, 500), [(0, .1), (3, 3.2), (9, 5), (22, 5), (28, 3.2), (31, .1)], "radome", 20)
    m.blade([[(0, 160, 423), (0, 160, 425), 1.2], [(0, 178, 424), (0, 178, 425), .6]], (1, 0, 0), "dark")
    m.lathe((0, 14, -448), (0, 14, 0), [(0, .1), (1, .7), (7, .8), (7.1, 1.5), (9, 1.5), (44, 1.8), (44.1, 2.5), (49, 2.5), (49.1, 2), (80, 2.2), (96, .5)], "paint2", 14)
    for x, a, b in ((-10, -215, -142), (10, 35, 100)):
        m.loft([ring(z, x, w, t, 20, q, 14) for z, w, t, q in ((a, 1, 26, 3), (a + 3, 2, 30.5, 4), (b - 3, 2, 30.5, 4), (b, 1, 26, 3))])
    for z, r in ((-248, 5), (147, 6.5), (122.5, 5), (110.5, 5)):
        m.dome((0, 26.3, z), (r, 5, r), "optic", 20), m.dome((0, 25.6, z), (r + 1.2, 2, r + 1.2), "paint2", 20)
        m.pipe([(0, 26.6, z - r), (0, 30.2, z - r * .6), (0, 31.5, z), (0, 30.2, z + r * .6), (0, 26.6, z + r)], .35, "paint2", 5)
    for z, low, high in ((-312, 26, 35), (-290, 26, 31), (-60, 26, 33), (20, 26, 31), (215, 25, 31)):
        m.blade([[(0, low, z), (0, low, z + 5), 1.2], [(0, high, z + 3), (0, high, z + 5.5), .6]], (1, 0, 0), "pale")
    belly = [[-279, .5, -25.5, -24], [-270, 9, -28.8, -22], [-257, 13, -31.5, -22], [-242, 10, -29.5, -22], [-233, .5, -25.5, -24]]
    m.loft([ring(z, 0, w, t, b, 2, 24) for z, w, b, t in eased(belly, 6)], "radome")
    m.loft([ring(z, 0, w, -23, b, 2, 14) for z, w, b in ((-365, .4, -25.5), (-363, 2.5, -28.5), (-359.5, 3, -29.5), (-357, .4, -25.5))], "radome")
    for z, a, b in ((-348, -24, -33), (-180, -25, -31), (120, -23, -30), (347, -6, -16)):
        m.blade([[(0, a, z), (0, a, z + 6), 1.6], [(0, b, z + 2), (0, b, z + 5), .8]], (1, 0, 0), "paint2")
    m.loft([ring(z, 25.3 + d, w, t, b, 2, 12) for z, d, w, t, b in ((-354, 0, .4, -8, -9), (-349, .5, 1.9, -6.5, -10.5), (-250, .5, 1.9, -7, -11), (-245, 0, .4, -8.5, -9.5))], "paint2")
    for x, z in ((0, -363), (0, -330)):
        m.seam([(-30, -20, z), (30, -20, z)], .2, "y")
    with m.at(both=True):
        _bear_side(m)


def _bear_cockpit(m):
    shape = [[-363, 11, 17.3, 8], [-358, 17, 21, 8], [-351, 21, 25.2, 8], [-344, 23.4, 27.2, 8], [-333, 25, 27.8, 8], [-326, 25.3, 27.4, 8]]
    m.loft([ring(z, 0, w, t, b, 2.3, 40) for z, w, t, b in shape], "optic")
    for z0, z1, w0, t0, w1, t1 in ((-362.6, -360.6, 11.8, 17.9, 14.9, 19.7), (-344.6, -343, 23.6, 27.4, 23.9, 27.7), (-334.4, -326, 25.3, 28.1, 25.7, 27.8)):
        m.loft([ring(z0, 0, w0, t0, 7.6, 2.3, 40), ring(z1, 0, w1, t1, 7.6, 2.3, 40)], "paint2")
    for part in (.09, .2, .34, .5, .66, .8, .91):
        t, bars = math.pi * part, []
        for z, w, top, low in shape:
            x = math.copysign(abs(math.cos(t)) ** (2 / 2.3), math.cos(t)) * w
            y = low + (top - low) * (math.sin(t) ** (2 / 2.3) * .5 + .5)
            bars.append(ring(z, x, .55, y + .5, y - .5, 3, 6))
        m.loft(bars, "paint2")
    m.loft([ring(-347, 0, 9, 27, 20, 3, 24), ring(-343, 0, 12, 28.2, 20, 3, 24), ring(-326, 0, 13, 28.3, 20, 3, 24)], "paint2")


def _bear_side(m):
    m.tag = "wing"
    m.blade([[(x, y, a), (x, y, b), d] for x, y, a, b, d in ((0, 6, -218, -29, 25), (26, 5.5, -200, -41, 23), (60, 4.3, -177, -26, 20.5), (120, 2, -136, 1, 17), (210, -1.2, -70, 40, 12.5), (298, -4, -5, 80, 9), (400, -7, 63, 125, 6), (462, -8.8, 103, 152.5, 4.2), (471, -9, 112, 156, 3), (475, -9.1, 124, 154, .8))], (0, 1, 0),
            profile=((0, 0), (.006, .2), (.03, .45), (.1, .78), (.25, 1), (.45, .97), (.7, .6), (1, .04)))
    m.blade([[(x, y, a), (x, y, b), d] for x, y, a, b, d in ((0, 30, 303, 406, 9), (9, 30, 310, 410, 9), (70, 31, 367, 440, 6.5), (133, 32, 426, 475, 4), (139, 32, 434, 477, 2.5), (141, 32, 443, 474, .8))], (0, 1, 0))
    m.tag = ""
    for x, y, a, b in ((171, .2, -88, 18), (273, -3.2, -18, 66), (404, -7.1, 67, 124)):  # fences
        high = 10.5 - 4.5 * (x - 171) / 233
        m.blade([[(x, y, a + 3), (x, y, b), .8], [(x, y + high, a + 8), (x, y + high * .7, b - 2), .5]], (1, 0, 0), "paint2")
    for x, z, y in ((151, -21, 1), (207, 8, -1.2), (254, 30, -2.6), (305, 60, -4.2)):  # flap tracks
        m.loft([ring(z + d, x, w, y + t, y + b, 2, 12) for d, w, t, b in ((0, .4, -1.5, -3), (8, 1.8, .5, -5), (18, 1.6, 1, -3.5), (27, .3, .5, -.5))], "paint2")
    with m.at(lods=(0, 1)):
        for x, z in ((420, 134), (435, 142), (450, 148), (465, 154)):
            m.rod((x, -8.3, z), (x, -8.6, z + 9), .15, "dark", 5)
    m.lathe((474, -9.1, 128), (474, -9.1, 160), [(0, .1), (2, 1.0), (7, 1.0), (10, .2)], "amber", 10)
    m.tag = "engine"
    pod = [[-110, 9, -4, -16], [-90, 13, 0, -23], [-60, 15, 2, -28], [0, 15, 3, -28.5], [35, 13, 2, -25], [60, 9, -1.5, -19], [74, 4.5, -5, -13.5], [80, .8, -8.5, -10]]
    m.loft([ring(z, 120, w, t, b, 2.3, 28) for z, w, t, b in eased(pod, 22)])
    m.tag = ""
    _bear_engine(m, 120, -9, -250, 2), _bear_engine(m, 232, -6, -187, -2)
    for z, x, y, long, kind in ((-227, 25, 11, 7, "pale"), (146, 22.5, -2, 10, "optic")):
        m.loft([ring(z + d * long, x, w, y + h, y - h, 2, 16) for d, w, h in ((-1, .4, .5), (-.6, 3.5, 3), (-.1, 4.4, 3.6), (.4, 4.5, 3.5), (1, .4, .5))], kind)


def _bear_engine(m, x, y, tip, wing):
    """Spinner, ring intake, cowl with cooler and two exhausts. The propellers are apart, in the scene."""
    at, back = Vector((x, y, tip)), Vector((x, y, tip + 100))
    m.lathe(at, back, [(0, .1), (1.5, 2.8), (5, 5.4), (11, 7.7), (20, 8.8), (22, 8.8), (22.1, 8), (26, 8), (26.1, 8.8), (38, 8.8), (44, 9.4)], "pale", 28)
    m.lathe(at, back, [(43, 11.6), (41.6, 12.0), (41.2, 12.6), (41.6, 13.2), (43, 13.6)], "bare", 36, caps=False)
    m.loft([[at + Vector((r * math.cos(t), r * math.sin(t), z)) for t in (math.tau * i / 32 for i in range(32))] for z, r in ((43, 11.6), (62, 12), (62.1, 8))], "soot", caps=False, inside=True)
    with m.at(lods=(0, 1)):  # struts across the intake
        m.box((x - .35, y + 8, tip + 46), (x + .35, y + 12.5, tip + 54), "dark", 0, [Matrix.Translation(at) @ Matrix.Rotation(math.tau * i / 8, 4, "Z") @ Matrix.Translation(-at) for i in range(1, 8)])
    rise = wing - y
    m.tag = "engine"
    cowl = [[43, 13.6, 13.6, -13.6], [52, 15.2, 15, -15.4], [66, 16.3, 16.2, -17.2], [100, 17.2, 17, -18], [125, 17.5, 18, -18], [150, 17, rise + 12.5, -17], [178, 14.5, rise + 12, -14], [205, 9, rise + 9, -9], [226, 1, rise + 3, -3]]
    m.loft([ring(tip + z, x, w, y + t, y + b, 2.2, 36) for z, w, t, b in eased(cowl, 16)], caps=False)
    m.tag = ""
    m.loft([ring(tip + z, x, w, y - 13 - u, y - b, q, 18) for z, w, u, b, q in ((68, 6, 0, 21.5, 3), (72, 7.5, 0, 22.5, 3), (90, 7, 0, 22, 2.6), (104, 3, 1, 18, 2))], "paint2")
    m.loft([ring(tip + z, x, 4.8, y - 17.5, y - 20.8, 3, 18) for z in (67.8, 69)], "soot")
    for side in (-1, 1):
        m.loft([ring(tip + z, x + side * d, w, y + t, y + b, 2, 18) for z, d, w, t, b in ((128, 15.5, .6, -5, -7), (136, 16, 3.6, -2, -10.5), (152, 16.5, 4.2, -2.5, -11.5))], "burnt", caps=False)
        m.loft([ring(tip + z, x + side * 16.5, 3.7, y - 3, y - 11, 2, 18) for z in (149, 150)], "soot")


def tu95_propeller():
    """Four blades turning about z. The scene mirrors every other one."""
    m = Model("tu95_propeller", sheet=512, paint="#4a5563", aircraft=True, ground=False, wear=.9, grime=.4, size=1, lods=[(1, 0, 0), (.45, 0, .1), (.15, 0, .5)])
    around = [Matrix.Rotation(math.tau * i / 4, 4, "Z") for i in range(1, 4)]
    with m.at(Matrix.Scale(BEAR, 4)):
        stations = [[7, 3, 2.4, 68], [12, 4.2, 1.9, 62], [20, 7, 1.4, 55], [32, 7.6, 1, 46], [43, 6.8, .7, 40], [48, 6, .6, 38], [51, 4.2, .4, 37], [52, 1.6, .2, 37]]
        for some, kind in ((stations[:6], "blade"), (stations[5:], "tip")):
            rings = []
            for r, wide, thick, turn in some:
                t = math.radians(turn)
                edge, flat = Vector((0, math.cos(t), -math.sin(t))) * wide / 2, Vector((0, math.sin(t), math.cos(t))) * thick / 2
                rings.append([Vector((r, 0, 0)) + edge * c + flat * s * (1 - .25 * c) for c, s in ((1, 0), (.8, .7), (.3, 1), (-.4, .8), (-1, .08), (-.4, -.5), (.3, -.6), (.8, -.45))])
            m.loft(rings, kind, 0, True, around, 60)
        m.rod((4.5, 0, 0), (11.5, 0, 0), 2.0, "steel", 14, around, r2=1.5)
        m.lathe((0, 0, -2.2), (0, 0, 2.2), [(0, 4.5), (.8, 5.6), (3.6, 5.6), (4.4, 4.5)], "dark", 24)
    return m


def tu95_tail_guns():
    """The twin barrels, pointing along -z from their hinge."""
    m = Model("tu95_tail_guns", sheet=512, paint="#4a5563", aircraft=True, ground=False, wear=.9, lods=[(1, 0, 0), (.3, 0, .1)])
    with m.at(Matrix.Scale(BEAR, 4)):
        m.lathe((0, 0, -5), (0, 0, 5), [(0, .1), (1, 2.6), (5, 4), (8, 2.6), (9, .1)], "paint", 20)
        for x in (-1.6, 1.6):
            m.lathe((x, 0, -18), (x, 0, 0), [(0, .45), (0.05, .8), (3, .8), (3.05, .6), (9, .6), (9.05, .75), (14, .8)], "dark", 12)
    return m


ALL = {"mig29": mig29, "tu95": tu95, "tu95_propeller": tu95_propeller, "tu95_tail_guns": tu95_tail_guns}
