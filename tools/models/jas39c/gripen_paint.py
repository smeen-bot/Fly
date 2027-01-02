"""Paints the JAS 39C 39268 with the brushes of the F-16AM's paint.py: this file holds only what is the Gripen's own.

Run by build.py's instructions, after bake.py: uv run --with numpy --with pillow python gripen_paint.py SKIN.npz OUT_FOLDER
Everything is drawn from scratch. Greys and markings were placed by measuring photos of the real jet (see SOURCES.md); panel lines follow
the photos where they show and are our own invention elsewhere. Places are in metres, s aft from the tip of the radome as in gripen.py.
"""
import math

import numpy as np

from gripen_layout import KINK, MIDDLE_S, TIP, TOOTH, droop_line, hinge_line, leading_edge, trailing_edge  # first: it sets up layout.py
import layout
import paint
from paint import Decal, noise, smooth, stamp

LIGHT, DARK = np.array([150, 155, 158], np.float32), np.array([104, 110, 116], np.float32)
INK, FAINT, YELLOW, PLATE, BLACK = (70, 75, 82), (92, 98, 105), (226, 205, 122), (172, 178, 180), (26, 27, 29)
SIZES = {"side": (3680, 515), "top": (3680, 545), "bottom": (3680, 545), "wing": (892, 1485), "canard": (350, 692), "fin": (1292, 772), "pod": (660, 86), "cowl": (540, 132)}


# --- Paint ---

def wing_edge(s):
    """How far out the body's light grey reaches on the wing."""
    return np.interp(s, [6.4, 7, 8, 9.5, 10.8, 11.6], [1.06, 1.17, 1.30, 1.41, 1.38, 1.30])


def look(skin, sheet):
    """Light grey with a darker one over it, sprayed with soft edges on the body and hard ones on the wings."""
    x, y, s = np.abs(skin.x), skin.y, skin.z + MIDDLE_S
    if sheet == "tail":
        dark = .55 + .45 * smooth(y, .96, .99)
        radome = np.zeros(len(s), bool)
    else:
        stray = (noise(skin.p, (.5, .5, .6)) - .5) * .16
        nose = smooth(s + stray, 1.95 + 1.1 * np.clip(.5 - y, 0, 1), 2.35 + 1.1 * np.clip(.5 - y, 0, 1)) * (1 - smooth(s, 3.9, 4.15)) * smooth(y + stray * .6, -.16, .03)
        cowl = smooth(s + stray, 4.72, 5.1) * (1 - smooth(s + stray, 6.0, 6.7)) * smooth(y + stray * .6, -.12, .07) * (1 - smooth(y, .44, .58)) * (x > .5)
        dark = np.maximum(nose * .9, cowl * .85)
        wing = (s > 6.1) & (np.abs(y) < .3) & (x > 1.0) & (np.abs(skin.n[:, 1]) > .3)
        dark = np.where(wing, smooth(x - wing_edge(s), -.004, .004) * np.where(skin.n[:, 1] > 0, 1, .62), dark)
        dark[(x > .97) & (y > .3) & (s < 7)] = 1
        dark[x > 4.03] = .75
        radome = s < 1.72
    colour = LIGHT + (DARK - LIGHT) * dark[:, None]
    colour[radome] += 4
    cells = (np.digitize(s, [1.72, 2.22, 3.05, 4.05, 4.87, 5.55, 6.25, 7.2, 8.2, 9.1, 10.0, 10.9, 11.9, 13.08]) * 7 + np.digitize(y, [-.3, -.12, .42, .98, 1.45, 2.0]) * 131
             + np.digitize(x, [.22, .48, 1.0, 1.3, 1.9, 2.54, 2.93, 3.5]) * 31 + (skin.x > 0) * 977 + (skin.n[:, 1] > 0) * 59)
    return colour, radome, cells


def grime(skin, sheet, streaks, middle, patchy):
    x, y, s = np.abs(skin.x), skin.y, skin.z + MIDDLE_S
    if sheet == "tail":
        return 0
    rear = np.clip((s - 11.6) / 1.9, 0, 1) * (x < 1)
    belly = np.clip((-y - .22) / .35, 0, 1) * (s > 2.4) * np.clip(-skin.n[:, 1] + .3, 0, 1)
    gun = (skin.x < 0) * np.exp(-((y + .27) / .11) ** 2) * smooth(s, 2.9, 3.6) * (1 - smooth(s, 4.1, 6.2))
    # The small turbine's exhaust on the left, ahead of the air brake, which smokes back over it.
    smoke = (skin.x < 0) * np.exp(-((y - .20) / .09) ** 2) * smooth(s, 11.5, 11.75) * np.exp(-np.maximum(s - 11.9, 0) / .7)
    walk = (x < 1.8) & (x > .8) & (s > 6.5) & (skin.n[:, 1] > .5)
    dirt = (rear * (.05 + .24 * streaks ** 2) + belly * (.08 + .55 * streaks * middle) + gun * (.16 + .5 * streaks) + smoke * (.15 + .5 * middle)
            + walk * smooth(patchy * .6 + middle * .4, .5, .75) * .13)
    wing = (x > .87) & (x < 4.05) & (s > 10) & (np.abs(y) < .3)
    behind = s - hinge_line(x)
    return dirt + wing * np.clip(behind * 60, 0, 1) * np.exp(-np.maximum(behind, 0) / .22) * .32 * streaks


# --- Panels ---

def region(skin, name):
    return skin.within(name, *((540, 250) if name.startswith("cowl_side") else SIZES[name.split("_")[0]]))


def hole(skin, i, away):
    """A dark opening or window, where away is less than 0."""
    texel = 1 / skin.scale
    skin.seal[i] = np.maximum(skin.seal[i], np.clip(.5 - away / texel, 0, 1) * 1.25)


def body_panels(skin):
    x, y, s = skin.x, skin.y, skin.z + MIDDLE_S
    sides, top, bottom = (np.concatenate([region(skin, name) for name in names]) for names in (
        ("side_left", "side_right", "cowl_side_left", "cowl_side_right"), ("top", "cowl_top_left", "cowl_top_right"), ("bottom", "cowl_bottom_left", "cowl_bottom_right")))
    everywhere = np.concatenate([sides, top, bottom])
    for at, low, high in ((2.22, -.06, 9), (3.05, -9, -.24), (4.87, -9, 9), (5.55, -9, 9), (6.25, -9, 9), (7.2, -9, 9), (8.2, .1, 9), (9.1, -9, 9), (10.0, .1, 9), (10.55, -9, -.1),
                          (10.9, .1, 9), (11.9, -9, 9), (13.08, -9, 9)):
        i = everywhere[(np.abs(s[everywhere] - at) < .06) & (y[everywhere] > low) & (y[everywhere] < high)]
        skin.line(i, s[i] - at, np.abs(x[i]) + y[i])
    for level, a, b in ((-.06, 1.74, 2.22), (-.24, 2.0, 3.9), (.50, 1.74, 3.5), (.44, 4.87, 6.25), (-.14, 4.87, 6.9), (.43, 6.25, 11.9), (-.30, 7.2, 13.08)):
        i = sides[(s[sides] > a) & (s[sides] < b) & (np.abs(y[sides] - level) < .06)]
        skin.line(i, y[i] - level, s[i])
    for out, a, b, group in ((.47, 6.6, 12.4, top), (.23, 6.6, 9.9, top), (.24, 4.95, 7.2, bottom), (.33, 7.2, 13.08, bottom), (.62, 9.1, 11.9, bottom)):
        i = group[(s[group] > a) & (s[group] < b) & (np.abs(np.abs(x[group]) - out) < .06)]
        skin.line(i, np.abs(x[i]) - out, s[i])
    # Doors of the landing gear. Stage 4 cuts them here.
    skin.hatch(bottom, s[bottom], x[bottom], 3.18, 4.87, -.24, .24, r=.001, rivets=0)
    for side in (1, -1):
        skin.hatch(bottom, s[bottom], x[bottom] * side, 7.25, 8.95, .36, .80, r=.06, rivets=0)
    skin.hatch(sides, s[sides], y[sides], 2.27, 2.62, -.02, .28, r=.07)  # round the vane
    for s0, s1, y0, y1, tone in ((5.60, 6.15, -.10, .38, 0), (4.95, 5.3, -.20, -.08, 1), (5.33, 5.52, -.22, -.06, -1), (6.5, 6.9, .48, .60, 1), (7.5, 8.1, .48, .62, -1), (8.5, 8.95, .46, .60, 0),
                                 (9.3, 9.9, .46, .58, 1), (11.1, 11.75, .24, .40, 0), (6.5, 7.1, -.42, -.22, -1), (9.4, 10.3, -.44, -.24, 1), (12.1, 12.9, -.34, -.2, 0), (2.75, 2.98, -.2, -.1, 1)):
        i = sides[(s[sides] > s0 - .1) & (s[sides] < s1 + .6)]
        skin.hatch(i, s[i], y[i], s0, s1, y0, y1, tone=tone)
    for s0, s1, x0, x1 in ((5.1, 5.9, -.28, .28), (2.3 - .48, 2.12, -.18, .18)):
        skin.hatch(top, s[top], x[top], s0, s1, x0, x1, tone=1)
    for s0, s1, x0, x1 in ((2.35, 2.52, -.12, -.03), (2.0, 2.12, -.06, .06), (5.1, 5.7, -.2, .2), (9.2, 9.75, -.28, .05), (10.15, 10.45, -.02, .20), (10.9, 11.4, -.25, .25), (12.2, 12.9, -.28, .28)):
        skin.hatch(bottom, s[bottom], x[bottom], s0, s1, x0, x1, tone=-1)
    # Openings: three slots on the back, louvres beside it, vents and drains below.
    for at, out, r in ((9.45, .15, .065), (3.32, -.09, .05), (4.72, -.07, .028), (5.35, .05, .018), (10.85, .0, .018)):
        hole(skin, bottom, np.hypot(s[bottom] - at, x[bottom] - out) - r)
    for at, out, long, wide in ((9.85, -.40, .08, .022), (11.85, 0, .15, .014), (10.3, .09, .05, .012), (10.3, .13, .05, .012)):
        hole(skin, bottom, np.maximum(np.abs(s[bottom] - at) - long, np.abs(x[bottom] - out) - wide))
    for k in range(5):
        hole(skin, sides, np.maximum(np.abs(s[sides] - 9.95 - k * .035) - .010, np.abs(y[sides] - .37) - .035))
    gun = bottom[(x[bottom] < -.2) & (s[bottom] > 5.5) & (s[bottom] < 6.5)]
    for k in range(6):
        hole(skin, gun, np.maximum(np.abs(s[gun] - 5.95 - k * .045) - .014, np.abs(x[gun] + .45) - .05))
    # The narrow strips of the ring in front of the nozzle.
    i = everywhere[(s[everywhere] > 13.1) & (s[everywhere] < 13.41)]
    round_it = np.arctan2(x[i], y[i]) * .46 / .06
    skin.line(i, (round_it - np.round(round_it)) * .06, s[i], rivets=0)


def wing_panels(skin):
    for name in ("wing_top_right", "wing_top_left", "wing_bottom_right", "wing_bottom_left"):
        i = region(skin, name)
        x, s = np.abs(skin.x[i]), skin.z[i] + MIDDLE_S
        upper = "top" in name
        outer = x > TOOTH
        grid = np.linspace(.8, 4.3, 400)
        front = np.where(outer, np.interp(x, grid, [droop_line(g, True) for g in grid]), np.interp(x, grid, [droop_line(g) for g in grid]))
        nose = np.where(outer, np.interp(x, grid, [leading_edge(g, True) for g in grid]), np.interp(x, grid, [leading_edge(g) for g in grid]))
        hinge = hinge_line(x)
        slats, box = (x > 1.3) & (x < TIP) & (s < front), (s > front) & (s < hinge) & (x < TIP)
        elevon = (s > hinge) & (x < TIP + .02)
        main = box & (x > 1.3)
        # Dark sealant beside the gaps.
        skin.line(i[main], ((s - front - .045) * .6)[main], x[main], rivets=.045, seal=.45 if upper else .2)
        skin.line(i[box], (s - hinge + .045)[box], x[box], rivets=.045, seal=.40 if upper else .2)
        for share in (.30, .55, .78):  # spars
            skin.line(i[main], ((s - front - (hinge - front) * share) * .85)[main], x[main], width=.003)
        # The grey's edge runs along a joint; outside it many ribs show through the skin as thin lines.
        skin.line(i[box], (x - wing_edge(s))[box], s[box])
        for rib in np.arange(1.62, TIP - .1, .30):
            skin.line(i[main], (x - rib)[main], s[main], width=.0025 if upper else .002, rivets=.06)
        root = box & (x < wing_edge(9.05))  # it is in two pieces
        skin.line(i[root], (s - 9.05)[root], x[root])
        for rib in (1.75, 2.15, TOOTH + .5):
            skin.line(i[slats], (x - rib)[slats], s[slats], rivets=0)
        for rib in (1.6, 2.1, 3.0, 3.5):
            skin.line(i[elevon], (x - rib)[elevon], s[elevon])
        skin.line(i[elevon], (trailing_edge_at(x) - s - .05)[elevon], x[elevon], rivets=.05)
        skin.line(i[slats], ((s - nose - .07) * .6)[slats], x[slats], width=.003, rivets=0)
        for cx, cs in ((1.15, 8.0), (1.15, 9.5), (1.7, 9.2), (1.7, 10.2), (2.4, 9.6), (2.4, 10.4)):  # round covers
            skin.line(i, np.hypot(x - cx, s - cs) - .05, x, rivets=0)
        skin.tone[i[slats]] -= 1.5
        skin.tone[i[elevon]] += 1.2
    for name in ("canard_top_right", "canard_top_left", "canard_bottom_right", "canard_bottom_left"):
        i = region(skin, name)
        x, s = np.abs(skin.x[i]), skin.z[i] + MIDDLE_S
        front, back = 4.42 + (x - .97) * 1.617, 6.34 + np.maximum(x - 1.25, 0) * .585  # as in gripen.py
        skin.line(i, (s - front - .13) * .52, x, rivets=.045)
        skin.line(i, (back - s - .12) * .85, x, rivets=.045)
        keep = s > front + .13
        skin.line(i[keep], x[keep] - 1.25, s[keep])


def trailing_edge_at(x):
    return np.where(x > KINK, trailing_edge(KINK) - (x - KINK) * .059, trailing_edge(KINK) + (KINK - x) * .76)


def tail_panels(skin):
    for name in ("fin_left", "fin_right"):
        i = region(skin, name)
        y, s = skin.y[i], skin.z[i] + MIDDLE_S
        front = np.interp(y, [.60, .82, .93, 1.05, 2.06], [9.55, 9.98, 10.18, 10.36, 11.76])  # as in gripen.py
        hinge = 12.50 + (y - .8) * .18
        fixed, high = (s < hinge) & (y < 2.1), y > 2.2
        skin.line(i[fixed], ((s - front - .22) * .6)[fixed], y[fixed], rivets=.045)
        skin.line(i[fixed], (s - hinge + .05)[fixed], y[fixed], rivets=.05, seal=.35)
        skin.line(i[y < 2.1], (y - .975)[y < 2.1], s[y < 2.1])
        for at in (10.65, 11.35, 11.95):
            keep = y < .975
            skin.line(i[keep], s[keep] - at, y[keep])
        skin.line(i[fixed], (y - 1.93)[fixed], s[fixed])
        rudder = ~fixed & (y < 2.0)
        for level in (1.12, 1.62):
            skin.line(i[rudder], (y - level)[rudder], s[rudder])
        for level in (1.39, 1.72):  # the rudder's hinges
            hole(skin, i[y < 2], np.maximum(np.abs(s - hinge - .02) - .02, np.abs(y - level) - .025)[y < 2])
        skin.line(i[high], (y - 2.30)[high], s[high], rivets=.04)
        skin.line(i[high], ((s - 12.02 - (y - 2.235) * 1.39 - .12) * .6)[high], y[high])
    i = np.concatenate([region(skin, "pod_left"), region(skin, "pod_right")])
    y, s = skin.y[i], skin.z[i] + MIDDLE_S
    for at in (11.62, 12.18, 12.5):
        skin.line(i, s - at, y)


def panels(skin, sheet):
    if sheet == "body":
        body_panels(skin)
        wing_panels(skin)
    else:
        tail_panels(skin)


# --- Finish ---

def finish(skin, sheet, baked, usual=paint.finish):
    """The F-16AM's wear, a little less on the edges, and a radome as smooth as a moulded one is."""
    colour, rough, metal, sky, height = usual(skin, sheet, (baked[0], baked[1] * .85))
    if sheet == "body":
        height = np.where(skin.z + MIDDLE_S < 1.72, height * .25, height)
    return colour, rough, metal, sky, height


def metals(image, usual=paint.metals):
    """The nozzle's petals are an even brown grey, without the F-16AM's heat colours."""
    usual(image)
    left, top, width, height = (k * paint.FINER for k in layout.METAL_AT)
    petals = image[top + height:top + 2 * height, left:left + width, :3]
    petals[:] = petals * .2 + petals.mean(2, keepdims=True) * np.array([.86, .81, .75]) * .95


# --- Markings ---

def words(d, text, middle, y, height, colour, **how):
    """Text round its middle."""
    wide, gap = how.get("wide", .62), how.get("gap", .30)
    d.text(text, middle - (len(text) * (wide + gap * .55) - gap * .55) * height / 2, y, height, colour, **how)


def roundel(r=.18):
    """Sweden's, toned down: a ring with three crowns, two above one."""
    d = Decal(-r, r, -r, r)
    a = np.linspace(0, 2 * math.pi, 97)
    d.stroke(list(zip(np.cos(a) * r * .925, np.sin(a) * r * .925)), r * .14, INK)
    for cx, cy in ((-.36, .175), (.36, .175), (0, -.375)):
        d.fill([((cx + u * .48) * r, (cy + v * .38) * r) for u, v in ((-.36, -.5), (.36, -.5), (.56, .36), (.27, .08), (.17, .24), (0, .5), (-.17, .24), (-.27, .08), (-.56, .36))], INK)
    return d


def arc(cx, cy, rx, ry, a, b):
    return [(cx + rx * math.cos(t), cy + ry * math.sin(t)) for t in np.radians(np.linspace(a, b, 40))]


BOW = [(1 - t) ** 2 * np.array((.42, .93)) + 2 * t * (1 - t) * np.array((.075, .70)) + t * t * np.array((.065, .285)) for t in np.linspace(0, 1, 30)]
# The round numerals, one high and .54 wide.
ROUND = {"2": [arc(.27, .725, .205, .21, 168, -32) + [(.07, .065), (.49, .065)]], "6": [[tuple(p) for p in BOW] + arc(.27, .285, .205, .22, 180, 560)],
         "8": [arc(.27, .275, .205, .21, 0, 380), arc(.27, .71, .175, .225, 0, 380)]}


def number(d, middle, y, height):
    for k, digit in enumerate("268"):
        for line in ROUND[digit]:
            d.stroke([(middle + (u - .99 + k * .72) * height, y + v * height) for u, v in line], .13 * height, INK)


def crest(d, middle, y, size):
    """The wing's badge, much simplified: a rampant griffin, pale in front and dark behind, with a 1. It faces left on both sides."""
    at = lambda points: [(middle + (u - .5) * size, y + v * size) for u, v in points]
    pale, deep = (164, 170, 174), (62, 66, 74)
    d.fill(at([(.28, .95), (.42, 1), (.58, .92), (.61, .70), (.55, .52), (.36, .46), (.20, .50), (.05, .40), (.01, .50), (.18, .62), (.25, .75), (.19, .88)]), pale)
    d.stroke(at([(.34, .88), (.46, .90)]), .035 * size, deep).stroke(at([(.34, .72), (.48, .76), (.56, .70)]), .025 * size, FAINT)
    d.fill(at([(.44, .57), (.62, .56), (.80, .42), (.88, .20), (.85, .03), (.58, .02), (.60, .09), (.74, .13), (.69, .29), (.52, .31), (.42, .21), (.32, .09), (.12, .01), (.14, .10), (.27, .20),
               (.34, .36)]), deep)
    d.stroke(at([(.74, .42), (.86, .50), (.80, .62), (.87, .72)]), .055 * size, deep)
    d.fill(at([(.84, .64), (.80, .80), (.87, .76), (.91, .88), (.96, .76), (1, .68), (.93, .62)]), deep)
    d.stroke(at([(.02, .88), (.10, .96), (.10, .60)]), .055 * size, deep).stroke(at([(.03, .60), (.17, .60)]), .04 * size, deep)
    for u, v in ((.77, .92), (.05, .27)):
        d.disc(*at([(u, v)])[0], .035 * size, pale)


def markings():
    out = []
    for facing in (-1, 1):
        flip = -facing  # on the right side the jet's nose points right
        S = lambda s: flip * (s - MIDDLE_S)

        def decal(s0, s1, y0, y1, sheet="body"):
            d = Decal(*sorted((S(s0), S(s1))), y0, y1)
            out.append((sheet, facing, d, flip))
            return d

        def strip(sheet, s, y):
            """A light strip for flying in formation, on its plate."""
            d = decal(s - .14, s + .14, y - .06, y + .06, sheet)
            for a, b, colour in ((.125, .047, FAINT), (.119, .041, (128, 133, 137)), (.096, .028, YELLOW)):
                d.fill([(S(s - a), y - b), (S(s + a), y - b), (S(s + a), y + b), (S(s - a), y + b)], colour)

        def frame(d, points, width, colour=FAINT):
            d.stroke([(S(s), y) for s, y in [*points, points[0], points[1]]], width, colour)
        ring = roundel(.182)
        ring.box = (S(3.12) - .182, S(3.12) + .182, .175 - .182, .175 + .182)
        out.append(("body", facing, ring, flip))
        for s, y in ((2.72, .12), (5.74, .17), (6.02, -.02)):
            strip("body", s, y)
        for s, y in ((10.83, .80), (11.10, .845)):
            strip("tail", s, y)
        d = decal(3.33, 3.71, .32, .42)  # how to open the canopy from outside
        plate = [(3.34, .33), (3.70, .33), (3.70, .41), (3.34, .41)]
        d.fill([(S(s), y) for s, y in plate], PLATE)
        frame(d, plate, .004, INK)
        star = S(3.34 if flip > 0 else 3.70) + .035
        d.fill([(star + r * math.sin(k * math.pi / 5), .372 + r * math.cos(k * math.pi / 5)) for k in range(10) for r in [.022 if k % 2 == 0 else .009]], INK)
        words(d, "EMERGENCY OPENING", S(3.52) + .025, .377, .019, INK)
        words(d, "FOR URGENT RESCUE", S(3.52) - .025, .358, .010, INK)
        words(d, "BREAK CANOPY", S(3.52) - .050, .342, .010, INK)
        d = decal(4.22, 4.74, -.20, .36)
        d.stroke([(S(4.32), .32), (S(4.68), .09), (S(4.36), -.16)], .020, FAINT)
        words(d, "DANGER", S(4.455), .055, .078, FAINT, wide=.58, stroke=.19)
        d = decal(4.90, 5.28, .05, .15)
        words(d, "39268", S(5.10), .075, .046, INK, stroke=.13)
        for s, y, size, boxed in ((5.42, .25, .062, True), (11.45, .44, .05, True), (3.80, .50, .07, False)):  # warning triangles
            d = decal(s - 1.5 * size, s + 1.5 * size, y - 1.5 * size, y + 1.5 * size)
            if boxed:
                frame(d, [(s - size, y - size), (s + size, y - size), (s + size, y + size), (s - size, y + size)], .004)
            else:
                frame(d, [(s - 1.1 * size, y - .7 * size), (s + 1.1 * size, y - .7 * size), (s, y + 1.1 * size)], .005)
            frame(d, [(s - .4 * size, y - .15 * size), (s + .4 * size, y - .15 * size), (s, y + .55 * size)], .006, INK)
            words(d, "DANGER", S(s), y - .52 * size, .010, FAINT)
        d = decal(11.60, 12.46, 1.24, 1.68, "tail")
        number(d, S(12.03), 1.28, .36)
        d = decal(12.50, 12.86, 2.29, 2.63, "tail")
        crest(d, S(12.68), 2.32, .28)
    return out


MARKS = markings()
WING_ROUNDEL = roundel(.18)
BELLY_NUMBER = Decal(-.2, .2, -.1, .1)
number(BELLY_NUMBER, 0, -.082, .165)
NO_STEP = Decal(-.18, .18, -.03, .03).text("NO STEP", -.14, -.015, .03, FAINT, stroke=.15)


def mark(skin, sheet, colour, rough, middle, streaks):
    x, y, z, s = skin.x, skin.y, skin.z, skin.z + MIDDLE_S

    def put(i, decal, right, up):
        stamp(colour, rough, i, decal, right[i], up[i], skin.scale, middle, streaks)
    for where, facing, decal, flip in MARKS:
        if where == sheet:
            s0, s1, y0, y1 = decal.box
            put(np.nonzero((z * flip > s0) & (z * flip < s1) & (y > y0) & (y < y1) & (skin.n[:, 0] * facing > .1))[0], decal, z * flip, y)
    if sheet != "body":
        return
    for side in (1, -1):
        for level in (1, -1):  # above and below; the crowns' tops point forward
            put(np.nonzero((np.hypot(x - 3.38 * side, s - 10.40) < .2) & (skin.n[:, 1] * level > .5))[0], WING_ROUNDEL, (x - 3.38 * side) * level, 10.40 - s)
        for at in (7.9, 10.1):
            put(np.nonzero((np.abs(x - 1.08 * side) < .03) & (np.abs(s - at) < .18) & (skin.n[:, 1] > .5))[0], NO_STEP, (s - at) * -side, (x - 1.08 * side) * -side)
    put(np.nonzero((np.abs(x) < .2) & (np.abs(s - 3.50) < .1) & (skin.n[:, 1] < -.5))[0], BELLY_NUMBER, -x, 3.50 - s)


paint.NAME, paint.GREY = "jas39c", LIGHT
paint.look, paint.panels, paint.grime, paint.mark, paint.finish, paint.metals = look, panels, grime, mark, finish, metals
if __name__ == "__main__":
    paint.main()
