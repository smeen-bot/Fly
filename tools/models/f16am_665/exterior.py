"""Shapes the outside of the F-16AM #665. Run by build.py inside Blender.

All numbers are metres in the game's axes: x right, y up, z aft, with the main wheels' axle at z = 1.16 and the ground at
y = -1.8 when parked. Lengths along the body were measured on a side photo of the real jet, scaled by its published 4.0 m
wheelbase; spans, sweep and wing chords follow published figures. The strake, the shelf beside the engine, the flaps and the leading
edge were measured on the plan view in NASA TP-1538 (see SOURCES.md). The body's cross-sections are estimates.
"""
import math

import numpy as np

from mesh import Part, add, pair

TE = 2.95  # the wing's straight trailing edge
SWEEP = math.tan(math.radians(40.0))
CENTRE_CHORD = 4.97
FLAP = [1.07, 3.54], [.80, .41]  # the flaperon's ends, and its depth there
DROOP = [1.35, 4.56], [.76, .39]  # the same for the leading-edge flap
GAP = 0.012  # between a moving surface and what it hangs on


def curve(*points):
    """A smooth line through (z, value) points that never overshoots them (monotone cubic)."""
    x, y = (np.array(c, float) for c in zip(*points))
    h, d = np.diff(x), np.diff(y) / np.diff(x)
    m = np.zeros(len(x))
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, len(x) - 1):
        if d[i - 1] * d[i] > 0:
            a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (a + b) / (a / d[i - 1] + b / d[i])

    def at(z):
        z = min(max(z, x[0]), x[-1])
        i = min(int(np.searchsorted(x, z, "right")) - 1, len(h) - 1)
        t = (z - x[i]) / h[i]
        return ((1 + 2 * t) * (1 - t) ** 2 * y[i] + t * (1 - t) ** 2 * h[i] * m[i]
                + t * t * (3 - 2 * t) * y[i + 1] + t * t * (t - 1) * h[i] * m[i + 1])
    return at


# The body: top without the canopy, bottom, half widths, and the thin blade (strake, wing root, tail shelf) around it.
NOSE, BODY_END = -7.48, 5.92
CANOPY_FRONT, HOOP, CANOPY_END = -5.22, -3.04, -1.98
MIDDLE = curve((NOSE, -.28), (-6.5, -.2), (-5.5, -.08), (-4.7, 0), (6, 0.02))
TOP = curve((NOSE, -.275), (-7.3, -.225), (-7, -.14), (-6.5, .045), (-6.1, .17), (-5.7, .30), (-5.22, .47), (-4.6, .66), (-3.9, .80),
            (-3.04, .92), (-2.5, .93), (-1.98, .87), (-1.3, .765), (-.5, .715), (2, .70), (4, .67), (BODY_END, .61))
UNDER = curve((NOSE, -.285), (-7.3, -.315), (-7, -.345), (-6.5, -.375), (-5.5, -.39), (-4, -.38), (-1.7, -.38), (-1.05, -1.0), (2.6, -1.0),
              (3.6, -.91), (4.8, -.74), (BODY_END, -.58))
WIDE = curve((NOSE, .004), (-7.3, .065), (-7, .145), (-6.5, .255), (-6, .34), (-5.5, .405), (-5, .45), (-4, .53), (-3, .62), (-2, .71),
             (-1, .77), (0, .80), (2, .80), (4, .72), (BODY_END, .60))
WIDE_UNDER = curve((NOSE, .004), (-7.3, .065), (-7, .145), (-6.5, .255), (-6, .34), (-5.5, .405), (-5, .45), (-4, .53), (-3, .60), (-1.7, .62),
                   (-1.05, .76), (2.6, .78), (4, .72), (BODY_END, .60))
ROUND = curve((NOSE, 2), (-5.5, 2.1), (-3.5, 2.4), (-1, 2.2), (6, 2))
ROUND_UNDER = curve((NOSE, 2), (-1.7, 2.2), (-1.05, 2.9), (2.6, 3.0), (4.6, 2.3), (BODY_END, 2))
EDGE = curve((NOSE, .004), (-5.3, .43), (-4.8, .55), (-4.4, .65), (-3.9, .725), (-3.36, .813), (-2.64, .946), (-1.92, 1.136), (-1.2, 1.296),
             (-.90, 1.34), (-.3, 1.34), (0, 1.055), (2.95, 1.041), (BODY_END, 1.035))
BLADE = curve((-5.6, 0), (-4.8, .025), (-3, .045), (-1, .05), (-.6, .058), (-.3, .068), (0, .076), (2, .08), (3.4, .07), (BODY_END, .06))
FILLET = curve((-5.6, 0), (-4.5, .03), (-2, .07), (0, .11), (3, .10), (BODY_END, .05))
FILLET_UNDER = curve((-5.6, 0), (-4.5, .03), (-1.8, .03), (-1.05, .0), (.4, .09), (3, .09), (BODY_END, .05))
SILL = curve((CANOPY_FRONT, .03), (-5.1, .10), (-4.8, .235), (-4.4, .36), (-3.9, .425), (-3.5, .435), (HOOP, .41), (-2.6, .315), (-2.2, .16),
             (CANOPY_END, .03))
GLASS_TOP = curve((CANOPY_FRONT, .47), (-5.0, .625), (-4.65, .84), (-4.2, 1.03), (-3.62, 1.125), (HOOP, 1.085), (-2.5, .98), (CANOPY_END, .872))
# The intake: a duct under the body, whose outside becomes the belly.
LIP, DUCT_END = -3.72, -1.05
DUCT_TOP = curve((LIP, -.45), (-2.2, -.44), (DUCT_END, -.07))
DUCT_MIDDLE = curve((LIP, -.30), (-2.4, -.27), (DUCT_END, 0))
DUCT_WIDE = curve((LIP, .685), (-3.4, .715), (-2.5, .745), (DUCT_END, .76))
DUCT_UNDER = curve((LIP, -1.0), (-3.4, -1.035), (-2.4, -1.03), (DUCT_END, -1.0))
DUCT_ROUND = curve((LIP, 2.5), (-2.5, 2.8), (DUCT_END, 2.9))


def oval(half, height, power, count=120):
    """A quarter of a superellipse from the middle outwards, as (x, height)."""
    a = np.linspace(0, math.pi / 2, count)
    return np.stack([half * np.sin(a) ** (2 / power), height * np.cos(a) ** (2 / power)], 1)


def resample(line, count, crowd=0.0):
    """Even points along a line, or with some of them crowded to both ends."""
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    t = np.linspace(0, 1, count)
    t = (1 - crowd) * t + crowd * (1 - np.cos(math.pi * t)) / 2
    return np.stack([np.interp(t * run[-1], run, line[:, i]) for i in range(line.shape[1])], 1)


def soften(line, radius):
    """Rounds the corners of a line, but keeps its ends."""
    if radius < 1e-3:
        return line
    line = resample(line, 400)
    step = np.linalg.norm(line[1] - line[0])
    reach = int(3 * radius / step) + 1
    weight = np.exp(-.5 * (np.arange(-reach, reach + 1) * step / radius) ** 2)
    weight /= weight.sum()
    long = np.concatenate([2 * line[0] - line[reach:0:-1], line, 2 * line[-1] - line[-2:-reach - 2:-1]])
    return np.stack([np.convolve(long[:, i], weight, "valid") for i in range(2)], 1)


def half_section(z, upper):
    """From the middle of the body's top or bottom out to the edge of the blade."""
    middle = MIDDLE(z)
    height = (TOP(z) - middle) if upper else (middle - UNDER(z))
    line = oval(WIDE(z) if upper else WIDE_UNDER(z), height, ROUND(z) if upper else ROUND_UNDER(z))
    edge, blade = EDGE(z), BLADE(z)
    if edge > line[-1][0] + .004:
        line = line[line[:, 1] > blade]
        out = np.linspace(line[-1][0] + .002, edge, 60)
        run = (out - out[0]) / (out[-1] - out[0])
        # Thin wedge out to a sharp edge ahead of the wing, a flat shelf along it and behind it.
        sharp = float(np.interp(z, [-.8, -.3], [1, 0]))
        line = np.concatenate([line, np.stack([out, blade * (1 - sharp * run * .93)], 1)])
        # Round about the lowest point, mirrored, so that the top stays level in the middle.
        fillet = (FILLET if upper else FILLET_UNDER)(z)
        whole = np.concatenate([line[:0:-1] * [-1, 1], line])
        line = soften(whole, fillet)
        line = line[line[:, 0] >= 0]
        line[0][0] = 0
    return np.stack([line[:, 0], middle + (line[:, 1] if upper else -line[:, 1])], 1)


def body_ring(z, inner=9, outer=30):
    """Half a ring from the top round to the bottom. Point inner - 1 lies on the canopy's sill."""
    top, under = half_section(z, True), half_section(z, False)
    sill = SILL(z) if CANOPY_FRONT <= z <= CANOPY_END else .03
    sill = min(sill, WIDE(z) * .85)
    cut = int(np.searchsorted(top[:, 0], sill))
    at = np.array([[sill, np.interp(sill, top[:, 0], top[:, 1])]])
    head = resample(np.concatenate([top[:cut], at]), inner)
    side = resample(np.concatenate([at, top[cut:]]), outer, .35)[1:]
    return np.concatenate([head, side, resample(under[::-1], outer + 8, .35)])


def rings_to_part(rings, stations, closed=False):
    """Skins a row of rings, each at one z or at its own z for every point."""
    part = Part()
    for ring, z in zip(rings, stations):
        zs = np.broadcast_to(z, len(ring))
        part.points += [(x, y, w) for (x, y), w in zip(ring, zs)]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n if closed else n - 1):
            k = (j + 1) % n
            part.faces.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
    return part


def stations(*spans):
    """Places along z: (from, to, how many steps) after each other."""
    out = [spans[0][0]]
    for a, b, n in spans:
        out += list(np.linspace(a, b, n + 1)[1:])
    return out


def canopy_line(z):
    """The canopy's outline at z, from the sill up to the middle or the other way round, as oval() runs."""
    sill = body_ring(z)[8]
    line = oval(sill[0], max(GLASS_TOP(z) - sill[1], .001), float(np.interp(z, [-5.2, -4.2, HOOP, -2], [1.9, 2.15, 2.15, 2.0])))
    line[:, 1] += sill[1]
    return line


def body():
    places = stations((NOSE, -7.3, 5), (-7.3, -5.5, 14), (-5.5, CANOPY_FRONT, 3), (CANOPY_FRONT, HOOP, 24), (HOOP, CANOPY_END, 12),
                      (CANOPY_END, -1.7, 3), (-1.7, DUCT_END, 6), (DUCT_END, 2.95, 26), (2.95, BODY_END, 20))
    inner = 9
    rings = [body_ring(z, inner) for z in places]
    part = rings_to_part(rings, places)
    n = len(rings[0])
    # Leave the cockpit open under the glass.
    part.faces = [f for f in part.faces if not (f[0] % n < inner - 1 and CANOPY_FRONT <= places[f[0] // n] < HOOP - .01)]
    add("Body", part.mirrored(), "Fuselage", "paint", smooth=55)
    radome = -5.52
    add("RadomeJoint", ring_band(radome, .008), "Fuselage", "seal", smooth=30)

    glass, frame, rear = [], [], []
    for z in places:
        if CANOPY_FRONT <= z <= CANOPY_END:
            (glass if z < HOOP + .001 else rear).append((resample(canopy_line(z), 17), z))
            if abs(z - HOOP) < .001:
                rear.append(glass[-1])
    rear.sort(key=lambda r: r[1])
    add("CanopyGlass", rings_to_part([r for r, _ in glass], [z for _, z in glass]).mirrored(), "Cockpit", "glass", smooth=60)
    add("CanopyRearGlass", rings_to_part([r for r, _ in rear], [z for _, z in rear]).mirrored(), "Cockpit", "glass_rear", smooth=60)
    # The hoop between them, and the frame that follows the sill.
    at_hoop = glass[-1][0]
    band = [at_hoop * [1.004, 1] + [0, .004]] * 2
    add("CanopyHoop", rings_to_part(band, [HOOP - .035, HOOP + .06]).mirrored(), "Cockpit", "seal", smooth=60)
    low, high = [], []
    for ring, z in glass + rear[1:]:
        out = ring[-1] + [.006, -.012]
        low.append((*out, z))
        up = ring[-3] if len(ring) > 3 else ring[-1]
        step = (up - ring[-1]) / max(np.linalg.norm(up - ring[-1]), 1e-6)
        high.append((*(ring[-1] + step * min(.035, np.linalg.norm(up - ring[-1])) + [.004, .002]), z))
    strip = Part(low + high, [(i, i + 1, len(low) + i + 1, len(low) + i) for i in range(len(low) - 1)])
    add("CanopyFrame", strip.mirrored(), "Cockpit", "seal", smooth=60)


def ring_band(z, width):
    rings = [body_ring(w) * [1.001, 1.001] for w in (z, z + width)]
    return rings_to_part(rings, [z, z + width]).mirrored()


def intake():
    def ring(z, inset=0.0):
        half, low, power = DUCT_WIDE(z) - inset, DUCT_UNDER(z) + inset, DUCT_ROUND(z)
        high, middle = DUCT_TOP(z) - inset, DUCT_MIDDLE(z)
        side = oval(half, middle - low, power)
        side = np.stack([side[:, 0], middle - side[:, 1]], 1)
        side = side[side[:, 1] < high - .05]
        if inset > .02:  # inside, the floor climbs over the nose wheel's bay
            side[:, 1] = np.maximum(side[:, 1], np.interp(z, [-3.45, -3.05, -2], [-1.0, -.750, -.72]))
        # The top corner, then the roof, which dips in the middle to follow the body above it.
        corner = side[-1]
        roof = [[corner[0] - .015, high - .015], [corner[0] - .06, high]]
        roof += [[x, high - .035 * (1 - x / half) ** 2] for x in np.linspace(corner[0] - .15, 0, 10)]
        return np.concatenate([resample(side, 26), roof])

    def raked(line, z):
        return z + np.clip((DUCT_TOP(LIP) - line[:, 1]) * .32, 0, .3) * max(0, 1 - (z - LIP) / .8)

    rows, places = [], []
    # Out of the dark, round the lip, and back along the outside.
    for z, inset in ((-2.0, .16), (-2.5, .12), (-3.0, .08), (-3.4, .05), (-3.6, .035), (-3.69, .024), (-3.715, .012), (LIP, .005)):
        rows.append(ring(z, inset)); places.append(raked(rows[-1], z))
    for z in (-3.71, -3.66, -3.55, -3.4, -3.2, -2.9, -2.6, -2.2, -1.8, -1.4, DUCT_END):
        rows.append(ring(z)); places.append(raked(rows[-1], z))
    outside = rings_to_part(rows[7:], places[7:])
    inside = rings_to_part(rows[:8], places[:8])
    n = len(rows[0])
    # Further in it bends up to the engine and narrows to its round face.
    deep = [inside.points[j] for j in range(n)]
    for z, share in ((-1.0, .6), (-.03, 1.0)):
        base = len(inside.points)
        for j, (x, y, _) in enumerate(deep):
            a = math.pi * j / (n - 1)
            inside.points.append((x + (.40 * math.sin(a) - x) * share, y + (-.25 - .40 * math.cos(a) - y) * share, z))
        before = 0 if share < 1 else base - n
        inside.faces += [(before + j, before + j + 1, base + j + 1, base + j) for j in range(n - 1)]
    add("EngineFace", Part(inside.points[-n:], [tuple(range(n))]).mirrored(), "Engine", "dark", smooth=30)
    add("IntakeOutside", outside.mirrored(), "Fuselage", "paint", smooth=40)
    add("IntakeDuct", inside.mirrored(), "Fuselage", "duct", smooth=40)
    # Carries the duct under the body and splits the slow air away to both sides.
    wedge = Part([(0, -.36, -3.45), (.40, -.36, -2.2), (.40, -.36, -1.2), (0, -.36, -1.2),
                  (0, -.50, -3.45), (.40, -.47, -2.2), (.40, -.47, -1.2), (0, -.50, -1.2)], [(0, 1, 5, 4), (1, 2, 6, 5)])
    add("IntakeDiverter", wedge.mirrored(), "Fuselage", "paint", smooth=20)


# --- Wings and tail ---

def foil(chord_at, thickness, camber=.0):
    """Height of a thin wing section's top and bottom at a share of the chord."""
    s = min(max(chord_at, 0.0), 1.0)
    # NACA's published thickness polynomial, closed at the back.
    t = 5 * thickness * (.2969 * math.sqrt(s) - .1260 * s - .3516 * s ** 2 + .2843 * s ** 3 - .1036 * s ** 4)
    c = 4 * camber * s * (1 - s)
    return c + t, c - t


def panel(sections, front, back, nose=False, count=12):
    """A closed slice of a wing: sections are (origin, chord, thickness, up vector); front and back give the share of the
    chord it covers in each. A slice that starts behind the front edge gets a round nose for its hinge."""
    part = Part()
    rings = []
    for i, (origin, chord, thick, up) in enumerate(sections):
        a, b = front[i], back[i]
        run = [a + (b - a) * (1 - math.cos(math.pi / 2 * k / count)) if a <= 0 else a + (b - a) * k / count for k in range(count + 1)]
        high = [(s, foil(s, thick, .006)[0]) for s in run]
        low = [(s, foil(s, thick, .006)[1]) for s in run]
        ring = high + low[::-1]
        if a <= 0:
            ring.pop()
        elif nose:
            top, bottom = high[0][1], low[0][1]
            middle, reach = (top + bottom) / 2, (top - bottom) / 2
            ring += [(a - reach * math.sin(g), middle - reach * math.cos(g)) for g in (math.pi / 4, math.pi / 2, 3 * math.pi / 4)]
        rings.append([tuple(np.array(origin) + np.array([0, 0, chord * s]) + np.array(up) * chord * h) for s, h in ring])
    n = len(rings[0])
    for ring in rings:
        part.points += ring
    for i in range(len(rings) - 1):
        part.faces += [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for j in range(n)]
    part.faces += [tuple(range(n)), tuple(range((len(rings) - 1) * n, len(rings) * n))]
    return part


def wing_chord(x):
    return CENTRE_CHORD - SWEEP * x


def wing_sections(xs):
    return [((x, 0, TE - wing_chord(x)), wing_chord(x), .04, (0, 1, 0)) for x in xs]


def droop_line(x):
    """Share of the chord where the leading-edge flap ends."""
    return float(np.interp(x, *DROOP)) / wing_chord(x)


def flap_line(x):
    """Share of the chord where the flaperon begins."""
    return 1 - float(np.interp(x, *FLAP)) / wing_chord(x)


def wings():
    (ROOT, TIP), (FLAP_IN, FLAP_OUT) = DROOP[0], FLAP[0]
    gap = lambda x: GAP / wing_chord(x)
    add_pair = lambda name, part, group, **k: pair(name, part, group, "paint", smooth=30, **k)
    xs = [FLAP_IN, ROOT, 1.9, 2.35, 2.8, 3.2, FLAP_OUT]
    # Fixed parts: between the flaps, and outside the flaperon.
    front = [droop_line(x) + gap(x) for x in xs]
    add_pair("WingBox", panel(wing_sections(xs), front, [flap_line(x) - gap(x) for x in xs]), "Wings")
    outer = [FLAP_OUT + GAP, 4.1, TIP + .04]
    add_pair("WingOuter", panel(wing_sections(outer), [droop_line(x) + gap(x) for x in outer], [1] * 3), "Wings")
    span = list(np.linspace(ROOT, TIP - .01, 8))
    add_pair("LeadingEdge", panel(wing_sections(span), [0] * 8, [droop_line(x) for x in span]), "Control Surfaces",
             hinge=[(x, 0, TE - wing_chord(x) * (1 - droop_line(x))) for x in (ROOT, TIP)])
    xs[0], xs[-1] = FLAP_IN, FLAP_OUT
    add_pair("Flap", panel(wing_sections(xs), [flap_line(x) + .6 * gap(x) + .0055 for x in xs], [1] * 7, nose=True), "Control Surfaces",
             hinge=[(x, 0, TE - wing_chord(x) * (1 - flap_line(x)) + .03) for x in (FLAP_IN, FLAP_OUT)])
    # The missile rail on the tip.
    rail = []
    places = [.55, .62, .80, 1.2, 2.85, 3.0, 3.08]
    size = [(.012, .010), (.035, .030), (.055, .048), (.06, .055), (.06, .055), (.045, .045), (.02, .025)]
    for z, (w, h) in zip(places, size):
        rail.append(np.array([[4.65 + w * math.copysign(abs(math.cos(a)) ** .5, math.cos(a)), h * math.copysign(abs(math.sin(a)) ** .5, math.sin(a))]
                              for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)]))
    part = rings_to_part(rail, places, closed=True)
    part.faces += [tuple(range(16)), tuple(range(96, 112))]
    add_pair("TipRail", part, "Wings")
    shoe = box((4.70, -.02, 1.0), (4.805, .02, 2.75))
    add_pair("TipRailShoe", shoe, "Wings")


def box(low, high):
    (a, b, c), (d, e, f) = low, high
    points = [(a, b, c), (d, b, c), (d, e, c), (a, e, c), (a, b, f), (d, b, f), (d, e, f), (a, e, f)]
    return Part(points, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])


def stabilisers():
    down = math.tan(math.radians(10))
    ROOT, TIP, BACK = 1.06, 2.785, 6.98
    chord = lambda x: 2.75 - SWEEP * (x - ROOT)
    up = (math.sin(math.radians(10)), math.cos(math.radians(10)), 0)
    sections = []
    for x in (ROOT, 1.4, 1.75, 2.1, 2.42, 2.6, TIP):
        # The rear corner of the tip is cut off.
        back = BACK - max(0, x - 2.42) * .72
        sections.append(((x, -.02 - (x - ROOT) * down, BACK - chord(x)), back - (BACK - chord(x)), .045 - .012 * (x - ROOT) / (TIP - ROOT), up))
    pair("Stabiliser", panel(sections, [0] * 7, [1] * 7), "Control Surfaces", "paint", smooth=30,
         hinge=[(ROOT, -.02, 5.72), (TIP, -.02 - (TIP - ROOT) * down, 5.72)])


FIN_FOOT, FIN_TIP = 1.10, 3.30


def fin_edges(y):
    """The fin's front edge, its hinge line and the rudder's rear edge at a height."""
    t = (y - 1.2) / (3.39 - 1.2)
    return 3.86 + 2.16 * t, 5.80 + 1.0 * t, 6.62 + .72 * t


def fin():
    def sections(heights):
        return [((0, y, fin_edges(y)[0]), fin_edges(y)[2] - fin_edges(y)[0], float(np.interp(y, [1.1, 3.4], [.052, .032])), (1, 0, 0)) for y in heights]

    def share(y, z):
        a, _, c = fin_edges(y)
        return (z - a) / (c - a)
    heights = [FIN_FOOT, 1.6, 2.1, 2.6, 3.12]
    LOW, HIGH = 1.30, 3.10
    hinge = lambda y: share(y, fin_edges(y)[1])
    symmetric = {"count": 14}
    add("Fin", panel(sections(heights), [0] * 5, [hinge(y) - .002 for y in heights], **symmetric), "Tail", "paint", smooth=30)
    add("FinFoot", panel(sections([FIN_FOOT, LOW - GAP]), [hinge(y) - .03 for y in (FIN_FOOT, LOW)], [1, 1]), "Tail", "paint", smooth=30)
    rudder = list(np.linspace(LOW, HIGH, 6))
    add("Rudder", panel(sections(rudder), [hinge(y) + .012 for y in rudder], [1] * 6, nose=True), "Control Surfaces", "paint", smooth=30,
        hinge=[(0, y, fin_edges(y)[1] + .03) for y in (LOW, HIGH)])
    # The tip carries aerials and overhangs the rudder.
    top = [((0, y, fin_edges(y)[0] + d), 7.44 - fin_edges(y)[0] - d, t, (1, 0, 0)) for y, d, t in ((3.12, 0, .034), (3.30, 0, .032), (3.375, .06, .02))]
    add("FinTip", panel(top, [0] * 3, [1] * 3), "Tail", "paint", smooth=30)

    # The fairing under the fin, which ends in the drag chute's box.
    places = stations((2.0, 3.86, 10), (3.86, 5.9, 6), (5.9, 7.0, 4), (7.0, 7.17, 3))
    crest = curve((2.0, .66), (2.6, .80), (3.3, 1.0), (3.86, 1.20), (4.5, 1.235), (7.0, 1.22), (7.1, 1.19), (7.17, 1.12))
    foot = curve((2.0, .45), (5.2, .5), (5.85, .66), (6.2, .71), (7.0, .72), (7.1, .75), (7.17, .82))
    half = curve((2.0, .02), (2.6, .055), (3.86, .125), (5.0, .20), (6.0, .235), (7.0, .215), (7.1, .19), (7.17, .13))
    rows = []
    for z in places:
        middle, high = (crest(z) + foot(z)) / 2, (crest(z) - foot(z)) / 2
        a = np.linspace(math.pi / 2, -math.pi / 2, 22)
        p = 2 / float(np.interp(z, [2, 3.86, 6], [2, 2.2, 3]))
        rows.append(np.stack([half(z) * np.abs(np.cos(a)) ** p, middle + high * np.sign(np.sin(a)) * np.abs(np.sin(a)) ** p], 1))
    part = rings_to_part(rows, places)
    part.faces.append(tuple(range(len(part.points) - 22, len(part.points))))
    add("ChuteFairing", part.mirrored(), "Tail", "paint", smooth=35)


def ventral_fins():
    lean = math.radians(15)
    out = (math.sin(lean), -math.cos(lean))
    sections = []
    # Cut short of the real fins' depth, so that the nozzle touches the runway before them.
    for down, front, back in ((-.06, 2.72, 4.12), (.34, 2.915, 4.11)):
        sections.append(((.56 + out[0] * down, -.72 + out[1] * down, front), back - front, .03, (math.cos(lean), math.sin(lean), 0)))
    pair("VentralFin", panel(sections, [0, 0], [1, 1]), "Tail", "paint", smooth=30)


def air_brakes():
    """Upper and lower doors on both sides of the nozzle, behind the shelf that carries the tail."""
    A, B = BODY_END + .012, 7.02
    for name, side in (("AirBrakeUpper", 1), ("AirBrakeLower", -1)):
        line = half_section(BODY_END, side > 0)
        xs = np.array([.625, .66, .70, .75, .82, .90, .97, 1.018, 1.033])
        high = np.abs(np.interp(xs, line[:, 0], line[:, 1]) - .02)
        rows, places = [], [A, 6.2, 6.5, 6.8, B]
        for z in places:
            s = (z - A) / (B - A)
            top = np.minimum(high, .33) * (1 - s) ** .8 * (1 - .35 * s) + .007
            top = np.minimum(top, .10 + (top - .10) * (1 - s) ** 2)
            rows.append(np.concatenate([np.stack([xs, .02 + side * (.003 + top)], 1), [[xs[-1], .02 + side * .003], [xs[0], .02 + side * .003]]]))
        n = len(rows[0])
        part = rings_to_part(rows, places, closed=True)
        part.faces += [tuple(range(n)), tuple(range(4 * n, 5 * n))]
        pair(name, part, "Control Surfaces", "paint", smooth=30, hinge=[(.66, .02 + side * min(high.max() + .007, .34), A), (1.02, .02 + side * min(high.max() + .007, .34), A)])


def nozzle():
    N = 15
    turn = 2 * math.pi / N
    rear = Part()
    # The bare metal ring, then the petals: broad outer flaps with a seal in each gap, and the dark inside.
    ring = [(5.90, .585), (5.96, .605), (6.18, .607), (6.24, .59), (6.30, .575)]
    steps = 60
    rows = [np.array([[r * math.sin(a), .02 + r * math.cos(a)] for a in np.linspace(0, 2 * math.pi, steps, endpoint=False)]) for _, r in ring]
    add("NozzleRing", rings_to_part(rows, [z for z, _ in ring], closed=True), "Engine", "metal", smooth=35)
    petal, seal = Part(), Part()
    shape = [(6.27, .572), (6.55, .56), (6.82, .515), (7.02, .462), (7.09, .440)]
    for i in range(N):
        for target, half, lift in ((petal, turn * .455, .006), (seal, turn * .30, -.008)):
            middle = i * turn + (turn / 2 if target is seal else 0)
            base = len(target.points)
            for z, r in shape:
                for s in (-1, -.5, 0, .5, 1):
                    a = middle + s * half * (1 if target is petal else 1.0)
                    crown = lift + (.010 if target is petal and abs(s) < .9 else 0)
                    target.points.append(((r + crown) * math.sin(a), .02 + (r + crown) * math.cos(a), z - (.03 if target is seal and z > 7 else 0)))
            for row in range(len(shape) - 1):
                for s in range(4):
                    k = base + row * 5 + s
                    target.faces.append((k, k + 1, k + 6, k + 5))
    add("NozzlePetals", petal, "Engine", "petals", smooth=25)
    add("NozzleSeals", seal, "Engine", "metal_dark", smooth=25)
    inner = [(7.09, .436), (6.85, .40), (6.62, .385), (6.3, .47), (5.7, .50), (5.3, .47)]
    rows = [np.array([[r * math.sin(a), .02 + r * math.cos(a)] for a in np.linspace(0, 2 * math.pi, 45, endpoint=False)]) for _, r in inner]
    rear = rings_to_part(rows, [z for z, _ in inner], closed=True)
    rear.faces.append(tuple(range(5 * 45, 6 * 45)))
    add("NozzleInside", rear, "Engine", "nozzle_inside", smooth=40)
    # The lip that joins outside and inside.
    rows = [np.array([[r * math.sin(a), .02 + r * math.cos(a)] for a in np.linspace(0, 2 * math.pi, 45, endpoint=False)]) for r in (.444, .436)]
    add("NozzleLip", rings_to_part(rows, [7.088, 7.09], closed=True), "Engine", "metal_dark", smooth=40)
    # Closes the body around the engine.
    a = np.linspace(0, math.pi, 40)
    end = body_ring(BODY_END)
    hole = np.stack([.57 * np.sin(np.linspace(0, math.pi, len(end))), .02 + .57 * np.cos(np.linspace(0, math.pi, len(end)))], 1)
    add("BodyEnd", rings_to_part([end, hole], [BODY_END, BODY_END + .002]).mirrored(), "Fuselage", "paint", smooth=30)


# --- Small things ---

def rod(start, end, r0, r1, sides=12):
    start, end = np.array(start, float), np.array(end, float)
    way = (end - start) / np.linalg.norm(end - start)
    side = np.cross(way, (0, 1, 0) if abs(way[1]) < .9 else (1, 0, 0))
    side /= np.linalg.norm(side)
    other = np.cross(way, side)
    part = Part()
    for at, r in ((start, r0), (end, r1)):
        part.points += [tuple(at + r * (math.cos(t) * side + math.sin(t) * other)) for t in np.linspace(0, 2 * math.pi, sides, endpoint=False)]
    part.faces = [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)] + [tuple(range(sides)), tuple(range(sides, 2 * sides))]
    return part


def blade(foot, tip, thickness, across=(1, 0, 0)):
    """A little aerial: foot and tip are (front, back) pairs of points."""
    across = np.array(across, float)
    part = Part()
    for (a, b), t in ((foot, thickness), (tip, thickness * .5)):
        a, b = np.array(a, float), np.array(b, float)
        middle = a + (b - a) * .35
        part.points += [tuple(a), tuple(middle + across * t), tuple(b), tuple(middle - across * t)]
    part.faces = [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)] + [(0, 1, 2, 3), (4, 5, 6, 7)]
    return part


def surface(x, z, upper=True):
    line = half_section(z, upper)
    return float(np.interp(x, line[:, 0], line[:, 1]))


def details():
    add("Pitot", rod((0, -.28, -7.98), (0, -.28, -7.62), .010, .013).joined(rod((0, -.28, -7.62), (0, -.28, -7.42), .013, .036)), "Fuselage", "metal", smooth=40)
    # Four aerials ahead of the windscreen, two angle of attack cones, and blades under and on top of the body.
    slicers = Part()
    for x in (-.135, -.045, .045, .135):
        y = surface(abs(x), -5.42)
        slicers = slicers.joined(blade(((x, y - .01, -5.50), (x, y + .01, -5.28)), ((x, y + .062, -5.42), (x, y + .075, -5.29)), .006))
    add("SlicerAerials", slicers, "Fuselage", "paint", smooth=20)
    pair("AoaProbe", rod((.415, -.06, -5.46), (.53, -.06, -5.50), .022, .008), "Fuselage", "metal", smooth=40)
    add("ChinAerial", blade(((0, -.37, -5.30), (0, -.37, -5.12)), ((0, -.50, -5.22), (0, -.50, -5.12)), .012), "Fuselage", "paint", smooth=20)
    y = surface(0, -.9)
    add("SpineAerial", blade(((0, y - .01, -.98), (0, y - .01, -.74)), ((0, y + .15, -.80), (0, y + .15, -.68)), .012), "Fuselage", "paint", smooth=20)
    add("BellyAerial", blade(((0, -1.0, .1), (0, -1.0, .38)), ((0, -1.17, .27), (0, -1.17, .39)), .013), "Fuselage", "paint", smooth=20)
    # The gun's muzzle: a dark trough in the left strake's root, with the barrel's mouth in it.
    muzzle = Part()
    for z, r in ((-3.42, .012), (-3.32, .040), (-3.1, .055), (-2.9, .052), (-2.78, .02)):
        x = -(WIDE(z) + .012)
        muzzle.points += [(x - .35 * r * math.cos(t), .17 + r * math.sin(t), z) for t in np.linspace(0, 2 * math.pi, 14, endpoint=False)]
    for row in range(4):
        muzzle.faces += [(row * 14 + i, row * 14 + (i + 1) % 14, (row + 1) * 14 + (i + 1) % 14, (row + 1) * 14 + i) for i in range(14)]
    add("GunPort", muzzle, "Fuselage", "metal_dark", smooth=40)
    # The hook under the tail.
    hook = rod((0, -.95, 3.25), (0, -.66, 5.35), .032, .026).joined(rod((0, -.66, 5.35), (0, -.75, 5.47), .045, .03))
    add("ArrestingHook", hook, "Fuselage", "metal", smooth=40)
    # Lights: red left, green right, white at the back.
    for side, material in ((1, "light_green"), (-1, "light_red")):
        add("IntakeLight" + ("Right" if side > 0 else "Left"), bump((side * DUCT_WIDE(-3.2), -.62, -3.2), .012, .025, .06), "Fuselage", material, smooth=60)
    add("TailLight", bump((0, 1.0, 7.17), .03, .03, .025), "Tail", "light_white", smooth=60)
    add("FinLight", bump((0, 3.375, 6.45), .012, .022, .05), "Tail", "light_white", smooth=60)
    # Discharge wicks on the rear edges.
    wicks = Part()
    for x in (3.85, 4.1, 4.35):
        wicks = wicks.joined(rod((x, 0, TE - .01), (x, 0, TE + .11), .003, .002, 5))
    pair("WingWicks", wicks, "Wings", "seal", smooth=60)
    wicks = Part()
    for y in (2.2, 2.6, 2.95):
        wicks = wicks.joined(rod((0, y, fin_edges(y)[2] - .01), (0, y - .02, fin_edges(y)[2] + .12), .003, .002, 5))
    add("RudderWicks", wicks, "Tail", "seal", smooth=60)


def bump(at, rx, ry, rz, rows=6, sides=12):
    part = Part()
    for i in range(rows + 1):
        a = math.pi * i / rows
        part.points += [(at[0] + rx * math.sin(a) * math.cos(t), at[1] + ry * math.sin(a) * math.sin(t), at[2] + rz * math.cos(a)) for t in np.linspace(0, 2 * math.pi, sides, endpoint=False)]
    part.faces = [(r * sides + i, r * sides + (i + 1) % sides, (r + 1) * sides + (i + 1) % sides, (r + 1) * sides + i) for r in range(rows) for i in range(sides)]
    return part


def build():
    body()
    intake()
    wings()
    stabilisers()
    fin()
    ventral_fins()
    air_brakes()
    nozzle()
    details()
