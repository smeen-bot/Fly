"""Shapes the outside of the JAS 39C 39268. Run by build.py inside Blender.

All numbers are metres: x right, y up, and s aft from the tip of the radome, on the line from there to the middle of the nozzle. add() moves
them to the game's axes, where z = s - MIDDLE_S. They were measured on photos of the real jet laid on a metre grid (see SOURCES.md), scaled
by its published 14.1 m. The cross-sections between the silhouettes are estimates.
"""
import math

import numpy as np

import mesh
from exterior import blade, box, bump, curve, oval, panel, resample, rings_to_part, rod, stations
from mesh import Part

MIDDLE_S = 8.2  # the aircraft's middle, 0.85 m ahead of the main wheels
GAP = .012  # between a moving surface and what it hangs on


def moved(part):
    return Part([(x, y, s - MIDDLE_S) for x, y, s in part.points], part.faces)


def add(name, part, collection, material, smooth=30, hinge=None):
    return mesh.add(name, moved(part), collection, material, smooth, hinge and [(x, y, s - MIDDLE_S) for x, y, s in hinge])


def pair(name, part, collection, material, smooth=30, hinge=None):
    add(name + "Right", part, collection, material, smooth, hinge)
    add(name + "Left", part.flipped(), collection, material, smooth, hinge and [(-x, y, s) for x, y, s in hinge])


# --- The body ---

GLASS_FRONT, HOOP, GLASS_END, FAIRING_END, BODY_END = 2.2, 3.50, 4.85, 6.45, 13.42
TOP = curve((0, .004), (.25, .075), (.5, .155), (1, .315), (1.5, .455), (2, .565), (2.2, .605), (2.4, .685), (2.6, .775), (2.8, .875), (3, .975),
            (3.2, 1.07), (3.4, 1.135), (3.8, 1.162), (4.2, 1.147), (4.6, 1.108), (4.85, 1.07), (5.4, 1.0), (6, .93), (FAIRING_END, .875),
            (6.5, .86), (8, .825), (10, .80), (11, .70), (12, .625), (13.1, .51), (BODY_END, .455))
UNDER = curve((0, -.004), (.25, -.07), (.5, -.14), (1, -.235), (1.5, -.28), (2, -.31), (2.8, -.345), (3.8, -.395), (4.7, -.44), (5.3, -.485), (6, -.53),
              (7, -.565), (8.5, -.60), (11.5, -.60), (12.3, -.555), (13.1, -.485), (BODY_END, -.435))
WIDE = curve((0, .004), (.25, .09), (.5, .178), (1, .315), (1.5, .394), (2, .430), (2.5, .449), (3, .458), (4.8, .464))
LEVEL = curve((0, 0), (1, .02), (2, .07), (3, .12), (4.8, .14))  # the height where the front of the body is widest
SILL = curve((GLASS_FRONT, .03), (2.35, .135), (2.6, .24), (3, .34), (3.5, .392), (4, .405), (GLASS_END, .40), (5.5, .35), (6, .285), (FAIRING_END, .205),
             (6.6, .165), (8, .15), (BODY_END, .13))
SILL_Y = curve((GLASS_FRONT, .598), (2.6, .605), (3.2, .615), (3.6, .645), (4, .675), (GLASS_END, .715), (5.5, .735), (6, .755), (FAIRING_END, .79), (6.6, .815),
               (8, .79), (10, .765), (11, .675), (12, .60), (13.1, .492), (BODY_END, .436))
# Behind the intakes: points round the section from the sill to just short of the middle of the belly.
AFT = {
    5.10: ((.65, .675), (.880, .59), (.925, .30), (.905, -.12), (.72, -.33), (.35, -.445)),
    6.00: ((.60, .660), (.895, .51), (.96, .20), (.945, -.15), (.73, -.385), (.35, -.50)),
    7.00: ((.50, .685), (.82, .430), (.97, .18), (.92, -.17), (.71, -.42), (.35, -.54)),
    8.50: ((.45, .670), (.71, .420), (.93, .14), (.84, -.18), (.62, -.46), (.32, -.572)),
    10.0: ((.42, .630), (.64, .370), (.86, .05), (.68, -.25), (.48, -.475), (.26, -.575)),
    11.5: ((.39, .535), (.585, .310), (.79, -.03), (.62, -.29), (.44, -.475), (.24, -.57)),
    12.2: ((.37, .480), (.55, .270), (.72, -.10), (.58, -.30), (.42, -.45), (.23, -.53)),
    13.1: ((.335, .376), (.46, .195), (.505, -.02), (.455, -.215), (.325, -.38), (.17, -.46)),
    BODY_END: ((.298, .33), (.405, .18), (.445, .01), (.402, -.175), (.288, -.33), (.15, -.41)),
}
ROUND = [[curve(*((s, AFT[s][i][k]) for s in AFT)) for k in (0, 1)] for i in range(6)]


def spline(points, each=40):
    """A smooth line through points, level where it crosses the middle at either end."""
    p = np.array(points, float)
    p = np.concatenate([[p[1] * [-1, 1]], p, [p[-2] * [-1, 1]]])
    out = []
    for i in range(1, len(p) - 2):
        t = np.linspace(0, 1, each, endpoint=i == len(p) - 3)[:, None]
        gaps = [max(np.linalg.norm(p[j + 1] - p[j]), 1e-6) for j in (i - 1, i, i + 1)]
        # Speeds weighted by the gaps, so that close points make a tight corner without overshooting.
        m0 = ((p[i] - p[i - 1]) / gaps[0] * gaps[1] + (p[i + 1] - p[i]) / gaps[1] * gaps[0]) / (gaps[0] + gaps[1]) * gaps[1]
        m1 = ((p[i + 1] - p[i]) / gaps[1] * gaps[2] + (p[i + 2] - p[i + 1]) / gaps[2] * gaps[1]) / (gaps[1] + gaps[2]) * gaps[1]
        out.append((1 + 2 * t) * (1 - t) ** 2 * p[i] + t * (1 - t) ** 2 * m0 + t * t * (3 - 2 * t) * p[i + 1] + t * t * (t - 1) * m1)
    return np.concatenate(out)


def sill(s):
    return np.array([min(SILL(s), WIDE(s) * .9) if s < GLASS_FRONT else SILL(s), SILL_Y(s)])


def front_side(s):
    """The front of the body from the sill, or near the top ahead of the glass, round to the middle of the belly."""
    half, level = WIDE(s), LEVEL(s)
    top = TOP(s) if s < GLASS_FRONT else None
    if top is None:
        edge = sill(s)
        # An oval that is widest at LEVEL and goes through the sill.
        power = 2.3
        high = (edge[1] - level) / max(1 - (edge[0] / half) ** power, 1e-3) ** (1 / power)
    else:
        high, power = top - level, float(np.interp(s, [0, GLASS_FRONT], [2, 2.3]))
    upper = oval(half, high, power) + [0, level]
    upper = upper[upper[:, 0] >= (edge[0] if top is None else min(.03, half * .3))]
    lower = oval(half, level - UNDER(s), float(np.interp(s, [0, 2, 4], [2, 2.3, 2.7])))
    return np.concatenate([upper, np.stack([lower[:, 0], level - lower[:, 1]], 1)[::-1]])


def aft_side(s):
    points = [(0, TOP(s)), sill(s)] + [(x(s), y(s)) for x, y in ROUND] + [(0, UNDER(s))]
    line = spline(points)
    return line[40:]  # from the sill


def body_ring(s, inner=9, outer=67):
    """Half a ring from the top round to the bottom. Point inner - 1 lies on the canopy's sill."""
    a = resample(front_side(min(s, 5.1)), outer, .1)
    b = resample(aft_side(max(s, 5.1)), outer, .1)
    share = float(np.clip((s - 4.62) / .48, 0, 1))
    share = share * share * (3 - 2 * share)
    side = a * (1 - share) + b * share
    if s < GLASS_FRONT:
        head = np.stack([np.linspace(0, side[0][0], inner), np.linspace(TOP(s), side[0][1], inner)], 1)
    elif s < GLASS_END:
        side[0] = sill(s)
        head = np.stack([np.linspace(0, side[0][0], inner), np.full(inner, side[0][1])], 1)
    else:
        side[0] = sill(s)
        head = resample(hood(s)[::-1] if hood(s)[0][0] > hood(s)[-1][0] else hood(s), inner)
    return np.concatenate([head, side[1:]])


def hood(s):
    """The canopy's outline, or that of the fairing and spine behind it, from the middle out to the sill."""
    x, y = sill(s)
    line = oval(x, max(TOP(s) - y, .001), float(np.interp(s, [2.2, 3.2, 4.85, 6.4, 6.7], [1.9, 2.15, 2.15, 2.2, 3.2])))
    return line + [0, y]


def body():
    places = stations((0, .25, 6), (.25, 1.8, 16), (1.8, GLASS_FRONT, 4), (GLASS_FRONT, HOOP, 26), (HOOP, GLASS_END - .004, 14), (GLASS_END - .004, GLASS_END, 1),
                      (GLASS_END, 5.3, 10), (5.3, FAIRING_END, 12), (FAIRING_END, 6.6, 3), (6.6, 10, 26), (10, 13.1, 26), (13.1, BODY_END, 4))
    inner = 9
    rings = [body_ring(s, inner) for s in places]
    part = rings_to_part(rings, places)
    n = len(rings[0])
    # Leave the cockpit open under the glass.
    part.faces = [f for f in part.faces if not (f[0] % n < inner - 1 and GLASS_FRONT <= places[f[0] // n] < GLASS_END - .01)]
    add("Body", part.mirrored(), "Fuselage", "paint", smooth=50)
    for name, s in (("RadomeJoint", 1.72),):
        add(name, rings_to_part([body_ring(w) * 1.0012 for w in (s, s + .008)], [s, s + .008]).mirrored(), "Fuselage", "seal")
    # The fairing behind the glass is open at its back.
    vent = [hood(s) * [1, 1] + [0, .004] for s in (FAIRING_END - .012, FAIRING_END + .03)]
    add("FairingVent", rings_to_part(vent, [FAIRING_END - .012, FAIRING_END + .03]).mirrored(), "Fuselage", "dark")

    # The glass: its frames lean forward, so a point high on the glass lies ahead of the sill beside it.
    def lean(s, share):
        return s - .36 * share * float(np.interp(s, [GLASS_FRONT, 2.9, HOOP, 4.0, GLASS_END], [0, .6, 1, .7, .06]))

    def strip(places, out=0.0, rows=17):
        part = Part()
        for s in places:
            for share in np.linspace(0, 1, rows):  # from the sill to the crown
                at = max(lean(s, math.sin(share * math.pi / 2)), GLASS_FRONT)
                line = resample(hood(at)[::-1], 41)
                x, y = (np.interp(share, np.linspace(0, 1, 41), line[:, k]) for k in (0, 1))
                if share == 0:
                    x, y, at = *sill(s), s
                part.points.append((x * (1 + out * 2), y + out, at))
        part.faces = [(i * rows + j, i * rows + j + 1, (i + 1) * rows + j + 1, (i + 1) * rows + j) for i in range(len(places) - 1) for j in range(rows - 1)]
        return part.mirrored()
    add("CanopyGlass", strip(stations((HOOP, GLASS_END, 20))), "Cockpit", "glass", smooth=60)
    add("WindscreenGlass", strip(stations((GLASS_FRONT, HOOP, 22))), "Cockpit", "glass", smooth=60)
    add("CanopyHoop", strip([HOOP - .035, HOOP, HOOP + .045], .004), "Cockpit", "seal", smooth=60)
    add("CanopyRearFrame", strip([GLASS_END - .05, GLASS_END], .003), "Cockpit", "seal", smooth=60)
    low, high = [], []
    for s in stations((GLASS_FRONT + .02, GLASS_END, 50)):
        x, y = sill(s)
        up = resample(hood(s)[::-1], 30)[3]
        low.append((x + .005, y - .010, s))
        high.append((up[0] + .004, up[1] + .002, s))
    frame = Part(low + high, [(i, i + 1, len(low) + i + 1, len(low) + i) for i in range(len(low) - 1)])
    add("CanopyFrame", frame.mirrored(), "Cockpit", "seal", smooth=60)


# --- Intakes ---

LIP, COWL_END = 4.05, 6.0


def cowl_ring(s, inset=0.0):
    """Round the right intake's outside, from the top of its inner wall."""
    low, high, near, far = -.235, .625, .535, .925 + .02 * float(np.interp(s, [LIP, 4.9], [0, 1]))
    shrink = float(np.interp(s, [5.25, COWL_END], [0, .05]))
    a = np.linspace(0, 2 * math.pi, 64, endpoint=False) + math.pi / 2
    c, d = np.cos(a), np.sin(a)
    power = 2 / 6.5
    x, y = np.sign(c) * np.abs(c) ** power, np.sign(d) * np.abs(d) ** power
    half, tall = (far - near) / 2 - inset - shrink, (high - low) / 2 - inset - shrink
    px = (near + far) / 2 + half * x
    # The outer wall leans in a little towards the belly.
    px -= np.clip(x, 0, 1) * np.clip(-y, 0, 1) * .045
    return np.stack([px, (low + high) / 2 + tall * y], 1)


def intakes():
    def raked(line, s):
        """The lip runs back towards the outside and the bottom."""
        back = .17 * np.clip((line[:, 0] - .53) / .4, 0, 1) + .10 * np.clip((.62 - line[:, 1]) / .85, 0, 1)
        return s + back * np.clip(1 - (s - LIP) / .7, 0, 1)

    # The lips are thick: the duct's mouth is a hand's width smaller than the box around it, but not at the inner wall.
    edge = cowl_ring(LIP, .004)
    x, y = edge.T
    mouth = np.stack([.555 + (x - x.min()) * (.83 - .555) / np.ptp(x), -.150 + (y - y.min()) * (.515 + .150) / np.ptp(y)], 1)
    nose = [(edge * (1 - share) + mouth * share, s) for share, s in ((1, 4.16), (.97, 4.10), (.82, 4.066), (.5, LIP + .002), (.2, LIP), (.06, LIP + .006), (0, LIP + .018))]
    outside = nose + [(cowl_ring(s), s) for s in (4.09, 4.2, 4.4, 4.7, 4.95, 5.25, 5.6, COWL_END)]
    pair("IntakeCowl", rings_to_part([r for r, _ in outside], [raked(r, s) for r, s in outside], closed=True), "Fuselage", "paint", smooth=40)
    inside = [mouth, mouth, mouth]
    rows = [raked(mouth, s) for s in (4.16, 4.4, 4.8)]
    a = np.linspace(0, 2 * math.pi, 64, endpoint=False) + math.pi / 2
    last = inside[-1]
    for s, share in ((5.3, .25), (5.9, .65), (6.6, 1.0), (7.2, 1.0)):  # inwards to the engine
        round_end = np.stack([.27 + .25 * np.cos(a), .05 + .33 * np.sin(a)], 1)
        inside.append(last * (1 - share) + round_end * share)
        rows.append(np.full(64, s))
    duct = rings_to_part(inside, rows, closed=True)
    pair("IntakeDuct", duct, "Fuselage", "duct", smooth=50)
    pair("EngineFace", Part(duct.points[-64:], [tuple(range(64))]), "Engine", "dark")
    # The plate that holds the slow air by the body away from the intake, and the wedge behind it.
    edge = [(-.285, 4.30), (-.27, 4.06), (-.04, 3.89), (.26, 3.84), (.60, 4.0), (.655, 4.15), (.655, 4.95), (-.285, 4.95)]
    plate = Part([(x, y, s) for x in (.513, .531) for y, s in edge])
    plate.faces = [tuple(range(8)), tuple(range(8, 16))] + [(i, (i + 1) % 8, 8 + (i + 1) % 8, 8 + i) for i in range(8)]
    pair("SplitterPlate", plate, "Fuselage", "paint")
    wedge = Part([(.40, y, s) for y in (-.24, .58) for s in (4.5, 5.2)] + [(.52, y, s) for y in (-.24, .58) for s in (4.78, 5.2)],
                 [(0, 4, 6, 2), (4, 5, 7, 6)])
    pair("IntakeDiverter", wedge, "Fuselage", "dark")
    pair("SplitterStrut", box((.44, .135, 4.12), (.52, .15, 4.6)), "Fuselage", "paint")


# --- Wings, canards and fin ---

ROOT, STRAKE, KINK, TOOTH, TIP = .86, 1.13, 1.18, 2.93, 4.02


def leading_edge(x, outer=False):
    if x < STRAKE:
        return 6.12 + (x - ROOT) * (6.66 - 6.12) / (STRAKE - ROOT)
    return 8.73 + (x - 2.95) * 1.40 if outer else 6.66 + (x - STRAKE) * 1.296


def trailing_edge(x):
    return 11.50 - (x - KINK) * .059 if x > KINK else 11.50 + (KINK - x) * .76


def hinge_line(x):
    return 10.66 + .083 * x


def droop_line(x, outer=False):
    """Where the leading-edge flap ends."""
    return leading_edge(x, outer) + float(np.interp(x, *(([TOOTH, TIP], [.62, .36]) if outer else ([1.3, TOOTH], [.30, .36]))))


def wing_y(s):
    """The wing's chord plane: flat across the span, its front a little higher than its back."""
    return .14 - .045 * (s - 6.5)


def wing_part(xs, start, end, nose=False, outer=False):
    """A slice of the wing between two lines along the span."""
    sections, front, back = [], [], []
    for x in xs:
        a, b = leading_edge(x, outer), trailing_edge(x)
        sections.append(((x, 0, a), b - a, float(np.interp(x, [ROOT, 1.3, TIP], [.050, .046, .040])), (0, 1, 0)))
        front.append((start(x) - a) / (b - a) if start else 0)
        back.append((end(x) - a) / (b - a) if end else 1)
    part = panel(sections, front, back, nose=nose)
    return Part([(x, y + wing_y(s), s) for x, y, s in part.points], part.faces)


def on_wing(*points):
    return [(x, wing_y(s), s) for x, s in points]


SPLIT = 2.54  # between the two elevons


def wings():
    inner = [ROOT, .95, 1.05, STRAKE, 1.3]
    main = [1.3, 1.7, 2.1, SPLIT, TOOTH]
    outer = [TOOTH, 3.3, 3.65, TIP]
    fixed = lambda x: hinge_line(x) - GAP
    pair("WingRoot", wing_part(inner, None, fixed), "Wings", "paint")
    pair("WingBox", wing_part(main, lambda x: droop_line(x) + GAP, fixed), "Wings", "paint")
    pair("WingOuter", wing_part(outer, lambda x: droop_line(x, True) + GAP, fixed, outer=True), "Wings", "paint")
    span = list(np.linspace(1.3 + .006, TOOTH - .006, 7))
    pair("LeadingEdgeInner", wing_part(span, None, droop_line), "Control Surfaces", "paint", hinge=on_wing(*((x, droop_line(x)) for x in (span[0], span[-1]))))
    span = list(np.linspace(TOOTH + .002, TIP - .01, 6))
    pair("LeadingEdgeOuter", wing_part(span, None, lambda x: droop_line(x, True), outer=True), "Control Surfaces", "paint",
         hinge=on_wing(*((x, droop_line(x, True)) for x in (span[0], span[-1]))))
    behind = lambda x: hinge_line(x) + .014
    for name, xs in (("ElevonInner", [.885, 1.0, KINK, 1.5, 2.0, SPLIT - .006]), ("ElevonOuter", [SPLIT + .006, 3.0, 3.5, TIP + .02])):
        pair(name, wing_part(xs, behind, None, nose=True, outer=name.endswith("Outer")), "Control Surfaces", "paint",
             hinge=on_wing(*((x, hinge_line(x) + .035) for x in (xs[0], xs[-1]))))
    # The launcher on the tip, whose web widens into the wing.
    a = np.linspace(0, 2 * math.pi, 20, endpoint=False)
    shape = [(8.70, .012, .015), (8.78, .038, .04), (8.95, .055, .062), (9.3, .06, .07), (11.5, .06, .07), (11.95, .058, .066), (12.05, .05, .055), (12.11, .03, .03)]
    ring = [np.stack([4.14 + w * np.sign(np.cos(a)) * np.abs(np.cos(a)) ** .55, -.03 + h * np.sign(np.sin(a)) * np.abs(np.sin(a)) ** .55], 1) for _, w, h in shape]
    rail = rings_to_part(ring, [s for s, _, _ in shape], closed=True)
    rail.faces += [tuple(range(20)), tuple(range(140, 160))]
    pair("TipLauncher", rail, "Wings", "paint", smooth=35)
    web = Part()
    for x, front, back, t in ((TIP - .03, 10.12, 10.98, .030), (4.10, 9.72, 11.35, .026)):
        web.points += [(x, wing_y(s) * share - .03 * (1 - share) + side * t * k, s) for share in ((1,) if x < 4.05 else (0,))
                       for s, side, k in ((front, 1, .05), (front + .3, 1, 1), (back, 1, .8), (back, -1, .8), (front + .3, -1, 1), (front, -1, .05))]
    web.faces = [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [tuple(range(6)), tuple(range(6, 12))]
    pair("TipWeb", web, "Wings", "paint")
    # The shelf beside the engine, behind the wing.
    edge = curve((10.4, .865), (11.93, .868), (12.05, .835), (13.05, .545), (13.1, .52))
    rows, places = [], stations((10.4, 11.9, 8), (11.9, 12.1, 5), (12.1, 13.08, 12))
    level = curve((10.4, wing_y(10.4)), (11.2, -.075), (12, -.13), (13.1, -.105))
    for s in places:
        t = float(np.interp(s, [10.4, 11.5, 12.9, 13.08], [.105, .075, .035, .012]))
        x, y = edge(s), level(s)
        near = max(x - .34, .36)
        rows.append([(near, y + t), (x - .1, y + t * .62), (x - .012, y + .014), (x, y), (x - .012, y - .014), (x - .1, y - t * .62), (near, y - t)])
    shelf = rings_to_part([np.array(r) for r in rows], places, closed=True)
    n = len(rows) * 7
    shelf.faces += [tuple(range(7)), tuple(range(n - 7, n))]
    pair("TailShelf", shelf, "Fuselage", "paint", smooth=25)
    # Fairings over the elevons' actuators, above and below the wing's root.
    for name, side, x, a, b, high in (("ActuatorUpper", 1, 1.12, 9.25, 11.55, .085), ("ActuatorLower", -1, 1.10, 8.35, 10.65, .075)):
        pair(name, teardrop(x, a, b, lambda s, side=side: wing_y(s) + side * float(np.interp(s, [6.5, 8.5, 10.6, 11.5], [.05, .115, .05, .008])), .075, side * high),
             "Wings", "paint", smooth=45)
    for x, a, b in ((1.9, 10.1, 11.38), (2.85, 10.35, 11.33)):
        pair(f"HingeFairing{'Inner' if x < 2 else 'Outer'}", teardrop(x, a, b, lambda s: wing_y(s) - float(np.interp(s, [10, 11.35], [.05, .005])), .032, -.05), "Wings", "paint", smooth=45)


def teardrop(x, start, end, foot, half, high, steps=18):
    """A long drop-shaped bulge that stands on a surface whose height along it is foot(s)."""
    rows, places = [], np.linspace(start, end, steps)
    for s in places:
        t = (s - start) / (end - start)
        size = max((math.sin(math.pi * min(t / .55, 1) / 2) ** .8) * (1 - max(t - .55, 0) / .45) ** .9, .01)
        a = np.linspace(0, math.pi, 11)
        rows.append(np.stack([x + half * size * np.cos(a), foot(s) - math.copysign(.03, high) + (high * size + math.copysign(.03, high)) * np.sin(a)], 1))
    return rings_to_part(rows, places)


CANARD_ROOT, CANARD_TIP = .985, 2.25


def canards():
    rise = .20 / (CANARD_TIP - CANARD_ROOT)
    up = np.array((-rise, 1, 0)) / math.hypot(rise, 1)
    sections = []
    for x in (CANARD_ROOT, 1.12, 1.25, 1.5, 1.75, 2.0, CANARD_TIP):
        front = 4.42 + (x - .97) * 1.617
        back = 6.34 + max(x - 1.25, 0) * .585
        thick = float(np.interp(x, [CANARD_ROOT, CANARD_TIP], [.052, .035]))
        sections.append(((x, .40 + (x - CANARD_ROOT) * rise, front), back - front, thick, tuple(up)))
    pair("Canard", panel(sections, [0] * 7, [1] * 7), "Control Surfaces", "paint", hinge=[(CANARD_ROOT, .40, 5.75), (CANARD_TIP, .60, 5.75)])
    # The pivot's round cover on the body, and the hot air outlet behind it.
    pair("CanardPivot", rod((.90, .395, 5.75), (.983, .40, 5.75), .17, .15, 24), "Fuselage", "paint")
    outlet = Part()
    for s, w, h in ((6.02, .035, .012), (6.12, .07, .05), (6.48, .075, .055)):
        y = .555 - (s - 6) * .09
        outlet.points += [(.80 - w, y, s), (.80 + w, y - .035, s), (.80 + w, y + h - .03, s), (.80 - w, y + h, s)]
    outlet.faces = [(r * 4 + i, r * 4 + (i + 1) % 4, r * 4 + 4 + (i + 1) % 4, r * 4 + 4 + i) for r in range(2) for i in range(4)] + [(0, 1, 2, 3)]
    pair("AirOutlet", outlet, "Fuselage", "paint")
    pair("AirOutletDark", Part(outlet.points[-4:], [(0, 1, 2, 3)]), "Fuselage", "dark")


def fin_front(y):
    return float(np.interp(y, [.60, .82, .93, 1.05, 2.06], [9.55, 9.98, 10.18, 10.36, 11.76]))


def fin_back(y):
    return 13.245 - .037 * y


def fin_hinge(y):
    return 12.50 + (y - .8) * .18


def fin():
    def sections(heights, front=fin_front):
        return [((0, y, front(y)), fin_back(y) - front(y), float(np.interp(y, [.5, .9, 2.66], [.060, .056, .042])), (1, 0, 0)) for y in heights]

    share = lambda y, s: (s - fin_front(y)) / (fin_back(y) - fin_front(y))
    LOW, HIGH = .64, 1.915
    heights = [.42, LOW - GAP, .82, .93, 1.05, 1.4, 1.7, HIGH + GAP]
    add("Fin", panel(sections(heights), [0] * 8, [share(y, fin_hinge(y)) - .002 for y in heights], count=16), "Tail", "paint")
    for name, ys in (("FinFoot", [.42, LOW - GAP]), ("FinHead", [HIGH + GAP, 2.12])):
        add(name, panel(sections(ys), [share(y, fin_hinge(y)) - .03 for y in ys] if name == "FinFoot" else [0, 0], [1, 1]), "Tail", "paint")
    rudder = list(np.linspace(LOW, HIGH, 7))
    add("Rudder", panel(sections(rudder), [share(y, fin_hinge(y)) + .012 for y in rudder], [1] * 7, nose=True), "Control Surfaces", "paint",
        hinge=[(0, y, fin_hinge(y) + .035) for y in (LOW, HIGH)])
    tip = lambda y: 12.02 + (y - 2.235) * 1.39
    top = [((0, y, tip(y)), (13.175 if y > 2.35 else 13.175 - (2.35 - y) * .9) - tip(y), t, (1, 0, 0)) for y, t in ((2.2, .045), (2.35, .044), (2.62, .04), (2.66, .02))]
    add("FinTip", panel(top, [0] * 4, [1] * 4), "Tail", "paint")
    # The long pod through the fin, with an aerial on either side at its back.
    a = np.linspace(0, 2 * math.pi, 20, endpoint=False)
    shape = [(11.37, .012, .015, 2.185), (11.40, .035, .04, 2.185), (11.5, .055, .065, 2.185), (11.7, .068, .085, 2.18), (12.2, .075, .09, 2.165), (12.9, .072, .085, 2.14),
             (13.15, .06, .068, 2.13), (13.25, .045, .05, 2.13)]
    pod = rings_to_part([np.stack([w * np.cos(a), y + h * np.sin(a)], 1) for _, w, h, y in shape], [s for s, *_ in shape], closed=True)
    pod.faces += [tuple(range(20)), tuple(range(140, 160))]
    add("FinPod", pod, "Tail", "paint", smooth=45)
    pair("FinPodAerial", box((.06, 2.10, 12.55), (.20, 2.118, 13.0)), "Tail", "paint")
    add("FinPodLight", bump((0, 2.215, 13.12), .018, .03, .05), "Tail", "light_white", smooth=60)
    add("FinSensor", rings_to_part([np.stack([w * np.cos(a), 1.69 + .9 * w * np.sin(a)], 1) for w in (.008, .03, .036, .03)], [11.11, 11.14, 11.25, 11.62], closed=True),
        "Tail", "paint", smooth=45)
    add("FinProbe", rod((0, 1.475, 10.25), (0, 1.455, 10.8), .005, .008).joined(rod((0, 1.455, 10.8), (0, 1.445, 11.15), .012, .022)), "Tail", "metal", smooth=40)


def air_brakes():
    """A panel on each side of the tail above the shelf, hinged at its front, and the dark well under it."""
    A, B = 12.08, 13.0
    places = np.linspace(A, B, 8)

    def sheet(out):
        rows = []
        for s in places:
            line = body_ring(s)
            line = line[(line[:, 1] > -.005) & (line[:, 0] > .2)]
            heights = np.linspace(float(np.interp(s, [A, B], [.42, .36])), .06, 9)
            xs = np.interp(heights[::-1], line[::-1, 1], line[::-1, 0])[::-1]
            rows.append(np.stack([xs + out, heights + out * .45], 1))
        return rows
    outer, inner = sheet(.014), sheet(-.03)
    part = rings_to_part([np.concatenate([o, i[::-1]]) for o, i in zip(outer, inner)], places, closed=True)
    part.faces += [tuple(range(18)), tuple(range(7 * 18, 8 * 18))]
    low, high = outer[0][-1], outer[0][0]
    pair("AirBrake", part, "Control Surfaces", "paint", smooth=30, hinge=[(*low, A), (*high, A)])
    well = rings_to_part(sheet(.003), places)
    pair("AirBrakeWell", well, "Fuselage", "dark")
    pair("AirBrakeFairing", teardrop_side(11.85, 12.95), "Fuselage", "paint", smooth=45)


def teardrop_side(start, end):
    rows, places = [], np.linspace(start, end, 16)
    for s in places:
        t = (s - start) / (end - start)
        size = max(math.sin(math.pi * t) ** .6, .02)
        line = body_ring(s)
        line = line[(line[:, 1] > 0) & (line[:, 0] > .2)]
        y = .235
        x = float(np.interp(y, line[::-1, 1], line[::-1, 0]))
        a = np.linspace(-math.pi / 2, math.pi / 2, 11)
        rows.append(np.stack([x - .01 + (.055 * size + .01) * np.cos(a), y + .045 * size * np.sin(a)], 1))
    return rings_to_part(rows, places)


# --- Engine ---

def nozzle():
    PETALS = 12
    turn = 2 * math.pi / PETALS
    circle = lambda r, y, n=60: np.stack([r * np.sin(np.linspace(0, 2 * math.pi, n, endpoint=False)), y + r * np.cos(np.linspace(0, 2 * math.pi, n, endpoint=False))], 1)
    add("NozzleRing", rings_to_part([circle(r, .005) for r in (.443, .449, .449, .442)], [13.41, 13.425, 13.455, 13.47], closed=True), "Engine", "metal_dark", smooth=35)
    petal, seal = Part(), Part()
    shape = [(13.455, .440, .005), (13.6, .434, .002), (13.8, .417, -.004), (13.98, .394, -.012), (14.08, .378, -.018)]
    for i in range(PETALS):
        for target, half, lift in ((petal, turn * .44, .006), (seal, turn * .30, -.008)):
            middle = i * turn + (turn / 2 if target is seal else 0)
            base = len(target.points)
            for s, r, y in shape:
                for k in (-1, -.5, 0, .5, 1):
                    a = middle + k * half
                    out = r + lift + (.007 if target is petal and abs(k) < .9 else 0)
                    target.points.append((out * math.sin(a), y + out * math.cos(a), s - (.05 if target is seal and s > 14 else 0)))
            for row in range(len(shape) - 1):
                for k in range(4):
                    j = base + row * 5 + k
                    target.faces.append((j, j + 1, j + 6, j + 5))
    add("NozzlePetals", petal, "Engine", "petals", smooth=25)
    add("NozzleSeals", seal, "Engine", "metal_dark", smooth=25)
    inside = [(14.078, .376), (13.95, .352), (13.75, .345), (13.45, .385), (12.9, .40), (12.5, .37)]
    part = rings_to_part([circle(r, -.018 * (s > 13.9), 48) for s, r in inside], [s for s, _ in inside], closed=True)
    part.faces.append(tuple(range(5 * 48, 6 * 48)))
    add("NozzleInside", part, "Engine", "nozzle_inside", smooth=40)
    add("NozzleLip", rings_to_part([circle(r, -.018, 48) for r in (.384, .376)], [14.076, 14.078], closed=True), "Engine", "metal_dark", smooth=40)
    end = body_ring(BODY_END)
    a = np.linspace(0, math.pi, len(end))
    hole = np.stack([.43 * np.sin(a), .005 + .43 * np.cos(a)], 1)
    add("BodyEnd", rings_to_part([end, hole], [BODY_END, BODY_END + .002]).mirrored(), "Fuselage", "paint")


# --- Small things ---

def on_body(s, y):
    """Where the body's side is at a height."""
    line = body_ring(s)[9:]
    line = line[np.argsort(line[:, 1])]
    return float(np.interp(y, line[:, 1], line[:, 0]))


def details():
    add("Pitot", rod((0, .004, -.84), (0, 0, -.35), .006, .009).joined(rod((0, 0, -.35), (0, 0, .05), .009, .022)), "Fuselage", "metal", smooth=40)
    # The little plates on either side of the tip, which steady the air at high angles.
    pair("NoseStrake", Part([(.004, .005, -.02), (.10, .005, .17), (.055, .005, .36), (.03, .005, .36), (.004, -.003, -.02), (.10, -.003, .17), (.055, -.003, .36), (.03, -.003, .36)],
                            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2)]), "Fuselage", "paint")
    x = on_body(2.5, .16)
    pair("AoaVane", rod((x - .02, .16, 2.52), (x + .05, .16, 2.52), .014, .012).joined(blade(((x + .05, .16, 2.50), (x + .05, .16, 2.60)), ((x + .13, .16, 2.55), (x + .13, .16, 2.61)), .006, (0, 1, 0))),
         "Fuselage", "metal", smooth=40)
    add("ChinProbe", rod((0, UNDER(2.17) + .01, 2.17), (0, UNDER(2.17) - .09, 2.22), .012, .006), "Fuselage", "metal", smooth=40)
    low = lambda s: UNDER(s) + .012
    add("ChinAerial", blade(((0, low(2.66), 2.66), (0, low(2.86), 2.86)), ((0, -.485, 2.80), (0, -.485, 2.90)), .012), "Fuselage", "paint", smooth=20)
    add("SpineAerial", blade(((0, TOP(6.8) - .01, 6.79), (0, TOP(7.08) - .01, 7.08)), ((0, 1.205, 7.05), (0, 1.205, 7.19)), .013), "Fuselage", "paint", smooth=20)
    add("SpineFin", blade(((0, TOP(7.6) - .01, 7.58), (0, TOP(7.75) - .01, 7.75)), ((0, TOP(7.6) + .05, 7.68), (0, TOP(7.6) + .05, 7.74)), .008), "Fuselage", "paint", smooth=20)
    # The gun lies in a long bulge under the left intake, and its muzzle beside the nose wheel's bay.
    a = np.linspace(0, 2 * math.pi, 24, endpoint=False)
    shape = [(4.02, .030, .030, -.395), (4.1, .05, .05, -.395), (4.6, .065, .06, -.41), (5.1, .085, .08, -.435), (5.6, .125, .125, -.465), (6.1, .15, .15, -.485), (6.6, .135, .135, -.495),
             (6.9, .085, .08, -.50), (7.0, .03, .03, -.505)]
    gun = rings_to_part([np.stack([-.44 + w * np.cos(a), y + h * np.sin(a)], 1) for _, w, h, y in shape], [s for s, *_ in shape], closed=True)
    gun.faces.append(tuple(range(8 * 24, 9 * 24)))
    add("GunFairing", gun, "Fuselage", "paint", smooth=45)
    add("GunMuzzle", rings_to_part([np.stack([-.44 + r * np.cos(a), -.395 + r * np.sin(a)], 1) for r in (.030, .018, .016, .001)], [4.018, 4.016, 4.2, 4.2], closed=True), "Fuselage", "metal_dark", smooth=40)
    # Lights: red left, green right, on a long foot, white at the tail.
    for side, material, name in ((1, "light_green", "Right"), (-1, "light_red", "Left")):
        at = .945
        add("IntakeLight" + name, bump((side * (at + .012), .0, 4.98), .025, .022, .05), "Fuselage", material, smooth=60)
        add("IntakeLightFoot" + name, bump((side * at, .0, 5.12), .03, .025, .17), "Fuselage", "paint", smooth=60)
        add("TailLight" + name, bump((side * .535, -.10, 13.08), .022, .022, .04), "Fuselage", "light_white", smooth=60)
    add("FuelDump", rod((0, UNDER(12.0) + .02, 12.0), (0, UNDER(12.35) - .01, 12.35), .03, .02), "Fuselage", "paint", smooth=40)
    wicks = Part()
    for x in (3.3, 3.6, 3.9):
        s = trailing_edge(x)
        wicks = wicks.joined(rod((x, wing_y(s), s - .01), (x, wing_y(s), s + .10), .003, .002, 5))
    pair("WingWicks", wicks, "Wings", "seal", smooth=60)


def build():
    body()
    intakes()
    wings()
    canards()
    fin()
    air_brakes()
    nozzle()
    details()
