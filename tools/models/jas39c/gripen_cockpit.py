"""Shapes the inside of the JAS 39C 39268 and seats its pilot, with the F-16AM's cockpit tools.

It is built where the F-16AM's cockpit stands, so that the seat, throttle, pedals and pilot fit as they are, and MOVE takes it to its
place in the Gripen. All numbers here are in those axes: x right, y up, z aft, the eye at (0, .88, -3.90).
"""
import math
from functools import cache
from types import SimpleNamespace

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import cockpit
import gripen
import gripen_panels
from cockpit import Frame, Kit, mounted
from exterior import resample
from mesh import to_blender

MOVE = np.array((0, .02, -.565))  # puts the pilot's helmet where nose.jpg shows it
AHEAD = gripen.MIDDLE_S + MOVE[2]  # s = z + AHEAD
BACK = gripen.GLASS_END - AHEAD - .01
BULKHEAD = -3.37  # behind the seat


@cache
def side(z):
    return gripen.front_side(z + AHEAD) - [0, MOVE[1]]


@cache
def ring(z):
    return gripen.body_ring(z + AHEAD) - [0, MOVE[1]]


cockpit.MOVE = MOVE
cockpit.exterior = SimpleNamespace(body_ring=lambda z: ring(float(z)), half_section=lambda z, _: side(float(z)), canopy_line=lambda z: gripen.hood(z + AHEAD) - [0, MOVE[1]],
                                   HOOP=BACK, CANOPY_FRONT=gripen.GLASS_FRONT - AHEAD + .13)  # further forward the frames would cross
cockpit.BROW_FRONT, cockpit.BROW_POWER = gripen.GLASS_FRONT - AHEAD + .015, 7


def brow(z):
    """The glare shield is flat on top and falls off steeply at the sides."""
    x, y = ring(float(z))[8]
    return max(float(np.interp(z + AHEAD, [2.2, 2.35, 2.6, 2.9, 3.18], [.604, .624, .668, .705, .722])) - MOVE[1], y + .005), y + .004, max(x - .012, .01)


cockpit.brow = brow


def glass(s, share, inset=0.0):
    """A point a little inside the glass, in the axes used here."""
    x, y, at = gripen.glass_point(s, share)
    return np.array((max(x - inset * math.cos(share * math.pi / 2), 0), y - inset * math.sin(share * math.pi / 2), at)) - (0, MOVE[1], AHEAD)


def hoop():
    """The padded arch between windscreen and canopy, and the cord along the crown that breaks the glass."""
    kit = Kit()
    a, b = gripen.HOOP - .045, gripen.HOOP + .030
    half = [[glass(a, t, .004), glass(b, t, .004), glass(b, t, .030), glass((a + b) / 2, t, .040), glass(a, t, .030)] for t in np.linspace(0, 1, 26)]
    kit.rings(half + [[p * (-1, 1, 1) for p in row] for row in half[-2::-1]], "pad")
    for kind, t, out in (("steel", .22, 1), ("steel", .22, -1)):  # the bolts that hold it
        f = Frame(glass(b, t, .017) * (out, 1, 1) + (0, 0, .001), (0, 0, 1))
        kit.round(f, 0, 0, [(.006, 0), (.006, .002), (.004, .003)], kind, 12)
    cord = [glass(s, 1, .006) for s in np.linspace(gripen.HOOP + .03, gripen.GLASS_END - .05, 12)]
    kit.tube(cord, .0035, "white", 6)
    tip = [[glass(s, t, .003) for t in np.linspace(0, 1, 9)] for s in np.linspace(gripen.GLASS_FRONT + .004, gripen.GLASS_FRONT + .17, 8)]
    for turn in (1, -1):  # the windscreen's tip is blacked out, where the glare shield runs out under it
        kit.rings([[p * (turn, 1, 1) for p in row] for row in tip], "pad", closed=False, caps=False)
    kit.build("CanopyArch", 50)


def head_up_display():
    """One wide glass with a thin dark edge. Its posts stand on arms from the housing."""
    half, high, middle = .122, .082, .857
    cockpit.head_up_display(half, high, middle, indexer=False)
    kit = Kit()
    f = Frame((0, middle, -4.395), (0, .24, 1))
    edge = [(-half, -high)] + [(x * half, high - .010 * abs(x) ** 5) for x in np.linspace(-1, 1, 41)] + [(half, -high)]
    kit.tube([f.at(x, y) for x, y in resample(np.array(edge), 90)], .0020, "black", 6)
    for a in (-1, 1):
        kit.tube([f.at(a * (half + .0045), -high - .052), f.at(a * (half + .0045), -high - .060, -.030), (a * (half - .004), middle - .145, -4.47)], .0085, "black", 10)
    kit.build("HudFrame")


def screen(kit, name, f):
    mounted(kit, "display", f)
    half, high = gripen_panels.SCREEN[0] / 2, gripen_panels.SCREEN[1] / 2
    g = f.on(0, gripen_panels.LIFT)
    cockpit.display_rim(kit, g, half, high)
    lit = Kit()
    lit.poly([g.at(x, y, .0106) for x, y in ((-half, -high), (half, -high), (half, high), (-half, high))], "screen", [(0, 0), (1, 0), (1, 1), (0, 1)])
    lit.build(name)


def instrument_panel():
    kit = Kit()
    cockpit.glareshield(kit)
    cockpit.board(kit)
    f = lambda x, y, z, n=(0, .22, 1): Frame((x, y, z), n)
    screen(kit, "MfdLeft", f(-.205, .528, cockpit.PANEL_Z))
    screen(kit, "MfdRight", f(.205, .528, cockpit.PANEL_Z))
    screen(kit, "MfdCentre", f(0, .396, cockpit.PANEL_Z + .004))
    # What the middle screen stands on, down to the floor.
    kit.slab(f(0, .300, cockpit.PANEL_Z), -.098, .098, -.40, .12, -.12, -.010, "black", chamfer=.004)
    mounted(kit, "lower_left", f(-.326, .305, -4.335, (.32, .55, 1)))
    mounted(kit, "lower_right", f(.326, .305, -4.335, (-.32, .55, 1)))
    # The up-front panel on its box, which narrows downwards.
    g = f(0, .606, -4.425, (0, .34, 1))
    mounted(kit, "up_front", g)
    rows = [[g.at(x * w, y, d) for x, y in ((-1, -.0575 - e), (1, -.0575 - e), (1, .068), (-1, .068))] for w, e, d in ((.098, 0, -.075), (.1125, .004, -.012), (.1125, .004, .004), (.1095, 0, .008))]
    kit.rings(rows, "black")
    kit.build("InstrumentPanel")


def stick():
    """Between the knees, as the jet has it, and not on the right console like the F-16AM's."""
    kit = Kit()
    foot = Frame((0, cockpit.FLOOR, -4.43), (0, 1, 0), (0, 0, -1))
    kit.round(foot, 0, 0, [(.070, 0), (.070, .02), (.050, .05), (.036, .10), (.040, .11), (.022, .16)], "pad", 28)
    kit.tube([(0, cockpit.FLOOR + .14, -4.43), (0, .10, -4.435), (0, .205, -4.415), (0, .262, -4.355), (0, .283, -4.325)], [.017, .016, .016, .017, .019], "black", 14)
    cockpit.grip(kit, Frame((0, .278, -4.322), (0, 1, .12), (0, 0, -1)))
    kit.build("Stick")


def behind_seat(kit):
    """The shelf under the canopy's rear: closed boxes, the canopy's jack and its pipes. What is there follows photos, their shapes are ours."""
    rows = []
    for z in np.linspace(BULKHEAD, BACK - .005, 12):
        x, y = ring(float(z))[8]
        rows.append([np.array((a * (x - .030), y - .055, z)) for a in (-1, -.5, 0, .5, 1)])
    kit.rings(rows, "black", closed=False, caps=False)
    front = rows[0]
    kit.poly([front[0], front[-1], front[-1] * (1, 0, 1) + (0, cockpit.FLOOR, 0), front[0] * (1, 0, 1) + (0, cockpit.FLOOR, 0)], "black")
    top = lambda x, z: Frame((x, ring(float(z))[8][1] - .055, z), (0, 1, 0), (0, 0, -1))
    for x, z, w, d, h, look in ((-.15, -3.22, .085, .080, .100, "black"), (.16, -3.24, .070, .070, .125, "grey"), (-.17, -3.02, .070, .060, .070, "grey"), (.15, -3.02, .080, .075, .060, "black"), (0, -2.92, .050, .050, .085, "black")):
        f = top(x, z)
        kit.slab(f, -w, w, -d, d, 0, h, look, chamfer=.006)
        for a in (-1, 1):
            for b in (-1, 1):
                cockpit.screw(kit, f.on(a * (w - .012), b * (d - .012), h), 0, 0, .0035)
        kit.slab(f.on(0, 0, h), -w * .5, w * .5, -d * .25, d * .25, 0, .002, "white" if look == "grey" else "steel", chamfer=.0004)
    y = ring(-3.1)[8][1]
    kit.tube([(0, y + .085, -3.30), (0, y + .088, -3.10)], .024, "steel", 16)
    kit.tube([(0, y + .088, -3.11), (0, y + .078, -2.90)], .013, "steel", 14)
    for x, look in ((-.045, "hose"), (.050, "black"), (.066, "hose")):
        kit.tube([(x, y - .02, -3.34), (x * 1.3, y + .045, -3.24), (x * 1.1, y + .030, -3.10), (x * 1.6, y - .02, -2.95), (x * 2, y - .05, -2.86)], .008, look, 8)


def head_box(kit):
    """The Mk 10's tall box behind the head, with the two horns that break the canopy, and its orange strap."""
    f = Frame((0, .900, -3.640), (0, .22, -1))
    back = Frame((0, .905, -3.53), (0, 1, 0), (0, 0, -1))
    kit.rings([[back.at(x * w, y, d) for x, y in ((-1, -.125), (1, -.125), (1, .060), (-1, .060))] for w, d in ((.118, -.22), (.118, .075), (.105, .098))], "seat")
    for a in (-1, 1):
        kit.slab(Frame((a * .120, .93, -3.54), (a, 0, 0)), -.055, .055, -.135, .075, 0, .012, "black", chamfer=.004)
        kit.rings([[back.at(a * .098 + x * w, y * w * 1.6 + .02, d) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for w, d in ((.013, .07), (.011, .122), (.004, .138))], "steel")
    kit.slab(Frame((-.128, .880, -3.640), (0, .22, -1)), -.018, .018, -.100, .100, .0, .012, "strap_orange", chamfer=.003)
    kit.slab(f.on(0, .088, -.02), -.100, .100, -.012, .012, 0, .035, "black", chamfer=.004)


def seat(light):
    kit = cockpit.seat(light=True) if light else None
    if not light:
        cockpit.seat()
        kit = Kit()
    head_box(kit)
    behind_seat(kit)
    return kit if light else kit.build("SeatTop", 40)


# --- The pilot: the F-16AM's, turned left to right so that the hose comes from the left, his right hand on the stick in the middle ---

SHOULDER, ELBOW, WRIST, PALM = (np.array(p) for p in ((.180, .655, -3.850), (.266, .420, -3.885), (.330, .325, -4.115), (.354, .334, -4.200)))
HOLD = np.array((.004, .345, -4.288))  # the palm on the stick
TURN = math.radians(42)  # how far the hand turns in
STRETCH = 1.10


def eased(v):
    v = np.clip(v, 0, 1)
    return v * v * (3 - 2 * v)


def spun(a, b):
    """The smallest turn that takes direction a to b."""
    return np.array(Vector(a).rotation_difference(Vector(b)).to_matrix())


def posed(thing):
    """Mirrors the pilot and bends his right arm to the stick. Every loose part moves with the hand, or the sleeve bends, or it stays."""
    mesh = thing.data
    work = bmesh.new()
    work.from_mesh(mesh)
    work.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    bmesh.ops.reverse_faces(work, faces=work.faces)
    work.verts.ensure_lookup_table()
    there = np.array([v.co for v in work.verts])
    p = np.stack([there[:, 0], there[:, 2], -there[:, 1]], 1)  # the game's axes
    # Seams share a place but not a vertex: weld them for finding parts.
    _, weld = np.unique(np.round(p, 5), axis=0, return_inverse=True)
    weld = weld.ravel()
    links = weld[np.array([[v.index for v in e.verts] for e in work.edges])]
    part = np.arange(weld.max() + 1)
    while True:
        new = part.copy()
        np.minimum.at(new, links[:, 0], part[links[:, 1]])
        np.minimum.at(new, links[:, 1], part[links[:, 0]])
        new = new[new]
        if (new == part).all():
            break
        part = new
    part = part[weld]
    yaw = np.array(((math.cos(TURN), 0, math.sin(TURN)), (0, 1, 0), (-math.sin(TURN), 0, math.cos(TURN))))
    hand = lambda q: HOLD + (q - PALM) @ yaw.T
    wrist = hand(WRIST)
    # Where the elbow goes: out and down from the line between shoulder and wrist.
    upper, lower = (np.linalg.norm(v) * STRETCH for v in (ELBOW - SHOULDER, WRIST - ELBOW))
    way = wrist - SHOULDER
    far = np.linalg.norm(way)
    assert far < upper + lower, f"his arm is {far - upper - lower:.3f} m too short"
    way /= far
    along = (far ** 2 + upper ** 2 - lower ** 2) / (2 * far)
    out = np.array((.75, -.6, .25))
    out -= way * out.dot(way)
    elbow = SHOULDER + way * along + out / np.linalg.norm(out) * math.sqrt(upper ** 2 - along ** 2)
    hands = sleeves = 0
    for k in np.unique(part):
        mine = part == k
        q = p[mine]
        middle, size = (q.min(0) + q.max(0)) / 2, np.ptp(q, 0).max()
        if size < .26 and np.linalg.norm(middle - PALM) < .115:
            p[mine] = hand(q)
            hands += 1
        elif (np.linalg.norm(q - ELBOW, axis=1) < .09).any() and (q[:, 0] < 0).any():  # the suit, which has both arms
            p[mine] = bent(q, mine, weld, links, elbow, wrist)
            sleeves += 1
    assert hands >= 3 and sleeves == 1, (hands, sleeves)
    for v, (x, y, z) in zip(work.verts, p + MOVE):
        v.co = to_blender((x, y, z))
    work.to_mesh(mesh)
    work.free()


def bent(q, mine, weld, links, elbow, wrist):
    """The suit's points with its right arm bent. How much a point belongs to the arm spreads along the cloth from what surely does."""
    chest = np.array([max(abs(x) / .200, abs(z + 3.88) / .17) for x, _, z in q])
    along = (q - SHOULDER) @ (ELBOW - SHOULDER) / np.dot(ELBOW - SHOULDER, ELBOW - SHOULDER)
    reach = np.minimum(*(np.linalg.norm(q - (a + np.clip((q - a) @ (b - a) / np.dot(b - a, b - a), 0, 1)[:, None] * (b - a)), axis=1) for a, b in ((SHOULDER, ELBOW), (ELBOW, WRIST))))
    sure = (q[:, 0] > .255) & (reach < .10) & (along > .3)
    never = (q[:, 0] < .125) | ((chest < .9) & (along > .5))
    near = np.zeros(weld.max() + 1, bool)
    near[weld[mine]] = True
    inside = links[near[links[:, 0]]]
    value, fixed = np.full(len(near), .5), np.zeros(len(near), bool)
    for who, v in ((never, 0), (sure, 1)):
        value[weld[mine][who]], fixed[weld[mine][who]] = v, True
    count = np.bincount(inside.ravel(), minlength=len(near)).clip(1)
    for _ in range(600):
        total = np.bincount(inside[:, 0], value[inside[:, 1]], len(near)) + np.bincount(inside[:, 1], value[inside[:, 0]], len(near))
        value = np.where(fixed, value, total / count)
    arm = eased(value[weld[mine]])[:, None]
    first, second = ELBOW - SHOULDER, WRIST - ELBOW
    a, b = spun(first, elbow - SHOULDER), spun(second, wrist - elbow)
    longer = lambda v, axis, by: v + np.outer(v @ axis, axis) * (by - 1) / axis.dot(axis)
    on_upper = SHOULDER + longer(q - SHOULDER, first, STRETCH) @ a.T
    on_lower = elbow + longer(q - ELBOW, second, STRETCH) @ b.T
    fold = first / np.linalg.norm(first) + second / np.linalg.norm(second)
    share = eased(((q - ELBOW) @ (fold / np.linalg.norm(fold))) / .10 + .5)[:, None]
    return q * (1 - arm) + (on_upper * (1 - share) + on_lower * share) * arm


def interior():
    """The view from outside: the pilot in a lighter seat, and a plain panel with its three dark screens."""
    kit = seat(light=True)
    cockpit.glareshield(kit)
    cockpit.deck_end(kit)
    cockpit.board(kit)
    for x, y in ((-.205, .528), (.205, .528), (0, .396)):
        f = Frame((x, y, cockpit.PANEL_Z), (0, .22, 1))
        kit.slab(f, -.098, .098, -.119, .119, 0, .01, "black")
        kit.slab(f, -.0785, .0785, -.10, .1115, .01, .011, "screen", chamfer=.0002)
    kit.slab(Frame((0, .606, -4.425), (0, .34, 1)), -.1125, .1125, -.06, .068, -.07, .008, "black", chamfer=.004)
    for a in (-1, 1):
        kit.slab(Frame((a * .340, .205, -3.95), (0, 1, 0), (0, 0, -1)), -.085, .085, -.38, .38, -.2, 0, "black")
    shell = kit.build("Interior", 45)
    man = cockpit.pilot()
    posed(man)
    cockpit.joined(shell, man)


def build():
    strap = bpy.data.materials["cockpit_strap"].copy()
    strap.name = "cockpit_strap_orange"
    shader = next(n for n in strap.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (.60, .17, .02, 1)
    cockpit.walls()
    hoop()
    instrument_panel()
    head_up_display()
    kit = Kit()
    cockpit.console_boxes(kit)
    cockpit.throttle(kit)
    kit.tube([(-.30, .215, -3.72), (-.285, .29, -3.74), (-.25, .34, -3.70), (-.215, .40, -3.62), (-.18, .46, -3.60)], .0125, "hose", 14)  # the oxygen hose to the seat
    kit.build("Consoles")
    stick()
    seat(light=False)
    cockpit.pedals()
    interior()
