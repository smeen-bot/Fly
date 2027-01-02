"""The ground vehicles. Lengths and widths are the published ones; the rest was shaped from memory of how each type looks, not from drawings."""
import math

from mathutils import Matrix, Vector

from kit import FLIP, Model, ring, row, tilt

RUSSIAN, FINNISH, NORWEGIAN, SWEDISH = "#5d6348", "#4b5740", "#4d5743", "#56624a"


def running_gear(m, x, width, wheels, r, y, sprocket, idler, rollers=(), pitch=.15, hub="paint", tyre=.2, front_drive=False, sag=0, pads=True, horn=True):
    """Track, road wheels at these z, and sprocket and idler as (z, y, radius). Outer faces look out."""
    m.wheel(x, y, wheels[0], r, width * .74, tyre, hub, twins=row(wheels))
    z, up, big = sprocket
    with m.at(both=True):
        m.lathe((x - width * .34, up, z), (x + width * .4, up, z), [(0, big * .6), (.02, big * .92), (width * .16, big * .92), (width * .18, big * .55), (width * .52, big * .55), (width * .54, big * .92), (width * .68, big * .92),
                                                              (width * .7, big * .6), (width * .74, big * .3)], "steel", 24)
        teeth = 13
        with m.at(lods=(0, 1)):
            for side in (-.25, .28):
                first = [(x + width * side + dx, up + big * h, z + dz) for dx in (-.02, .02) for h, dz in ((.85, -.05), (.85, .05), (1.06, -.018), (1.06, .018))]
                m.solid(first, "steel", 0, False, [Matrix.Translation((0, up, z)) @ Matrix.Rotation(math.tau * i / teeth, 4, "X") @ Matrix.Translation((0, -up, -z)) for i in range(1, teeth)])
        for i in range(8):
            t = math.tau * i / 8
            with m.at(lods=(0, 0)):
                m.rod((x + width * .34, up + big * .42 * math.sin(t), z + big * .42 * math.cos(t)), (x + width * .385, up + big * .42 * math.sin(t), z + big * .42 * math.cos(t)), .016, "steel", 6)
        if rollers:
            m.lathe((x - width * .25, rollers[1], rollers[0][0]), (x + width * .3, rollers[1], rollers[0][0]), [(0, rollers[2]), (width * .5, rollers[2]), (width * .52, rollers[2] * .5)], "rubber", 14, row(rollers[0]))
    m.wheel(x, idler[1], idler[0], idler[2], width * .7, .1, hub, 6)
    # Swing arms, seen between the wheels.
    with m.at(both=True):
        m.solid([(x - width * .5 + dx, y + up_, wheels[0] + dz) for dx in (-.05, .03) for up_, dz in ((.1, -.42), (-.07, -.42), (.07, .05), (-.07, .05))], "dark", .01, False, row(wheels))
    circles = [(z, y, r) for z in wheels] + [sprocket, idler] + [(z, rollers[1], rollers[2]) for z in (rollers[0] if rollers else ())]
    m.track(x, width, circles, pitch, pads=pads, horn=horn)


def skirt(m, x, low, high, front, back, panels, thick=.02, kind="paint2", bulge=0, lean=0):
    """Side plates in panels, with their bolts and a stiffening rib."""
    step = (back - front) / panels
    for i in range(panels):
        a, b = front + step * i + .008, front + step * (i + 1) - .008
        cut = lean if i == 0 else 0
        with m.at(both=True):
            m.solid([(x + dx, high, z) for dx in (0, thick) for z in (a, b)] + [(x + dx + bulge, low, z) for dx in (0, thick) for z in (a + cut, b)], kind, .006, False)
            m.bolts([(x + thick, high - .05, a + .07), (x + thick, high - .05, b - .07), (x + thick, high - .05, (a + b) / 2)], .016, (1, 0, 0), .012, kind)


def box(m, low, high, kind="paint", straps=0, lid=True, both=None):
    """A stowage box with a lid line, latches and maybe straps."""
    with m.at(both=both):
        m.box(low, high, kind, .012)
        w, h, d = (high[i] - low[i] for i in range(3))
        if lid:
            m.box((low[0] - .008, high[1] - h * .22, low[2] - .008), (high[0] + .008, high[1] + .008, high[2] + .008), kind, .008)
        for i in range(straps):
            t = (i + .5) / straps
            if d >= w:
                z = low[2] + d * t
                m.box((low[0] - .013, low[1], z - .02), (high[0] + .013, high[1] + .013, z + .02), "dark", 0)
            else:
                x = low[0] + w * t
                m.box((x - .02, low[1], low[2] - .013), (x + .02, high[1] + .013, high[2] + .013), "dark", 0)


def machine_gun(m, at, yaw=0, up=3, long=1.5, shield=False, kind="dark"):
    with m.at(tilt(at, up, yaw)):
        m.rod((0, -.16, .1), (0, 0, .1), .03, "paint", 8)
        m.box((-.045, -.03, -.3), (.045, .09, .36), kind, .008)
        m.rod((0, .03, -.3), (0, .03, -long * .75), .021, kind, 8)
        m.rod((0, .03, -long * .7), (0, .03, -long * .75 - .1), .03, kind, 8)
        m.rod((0, .03, -.3), (0, .03, -.62), .034, kind, 8)
        m.box((.05, -.10, -.14), (.19, .09, .12), "paint", .008)
        m.pipe([(-.03, 0, .36), (-.03, -.03, .47)], .012, kind), m.pipe([(.03, 0, .36), (.03, -.03, .47)], .012, kind)
        if shield:
            m.box((-.35, -.05, -.25), (-.06, .28, -.235), "paint", .004), m.box((.06, -.05, -.25), (.35, .28, -.235), "paint", .004)


def grille(m, low, high, slats, kind="dark"):
    """A slatted opening in a deck: a dark floor with slats across it."""
    m.box(low, (high[0], low[1] + .01, high[2]), "soot", 0)
    for a, b in (((low[0], low[1], low[2]), (low[0] + .03, high[1], high[2])), ((high[0] - .03, low[1], low[2]), (high[0], high[1], high[2])),
                 ((low[0], low[1], low[2]), (high[0], high[1], low[2] + .03)), ((low[0], low[1], high[2] - .03), (high[0], high[1], high[2]))):
        m.box(a, b, "paint", .005)
    step = (high[2] - low[2] - .06) / slats
    z = low[2] + .03 + step * .5
    with m.at(lods=(0, 1)):
        m.solid([(x, y, z + dz + (y - low[1]) * .6) for x in (low[0] + .03, high[0] - .03) for y in (low[1] + .01, high[1] - .008) for dz in (-.006, .006)], kind, 0, False,
                [Matrix.Translation((0, 0, step * i)) for i in range(1, slats)])


def t80():
    """A T-80BV with its bricks of reactive armour."""
    m = Model("tank", paint=RUSSIAN, camo="plain", dust=.55)
    running_gear(m, 1.42, .58, [-2.35, -1.5, -.72, .22, 1.02, 1.95], .335, .385, (2.85, .62, .31), (-3.0, .62, .27), ([-1.7, -.4, .9], .83, .1), hub="paint")
    # Hull: belly, sponsons over the tracks, sloped nose.
    m.solid([(1.02, .45, -2.5), (1.02, .45, 3.1), (1.08, .95, -3.38), (1.08, .8, -3.42), (1.08, 1.3, 3.32), (1.08, .7, 3.3), (1.08, 1.3, -2.25), (1.08, 1.36, -1.9)], "paint", .02)
    m.solid([(1.72, .98, -2.9), (1.72, 1.34, -2.05), (1.72, 1.38, 2.9), (1.72, 1.2, 3.2), (1.72, 1.0, 3.2), (1.72, .98, 3.0)], "paint", .018)
    for side in (1, -1):  # mudguards
        m.solid([(side * x, y, z) for x in (1.10, 1.74) for y, z in ((1.02, -3.3), (.99, -3.3), (1.10, -2.85), (1.07, -2.85))], "paint2", .004, False)
    skirt(m, 1.755, .62, 1.16, -2.95, 3.05, 6, .025, "rubber", .01, .35)
    # Reactive bricks on the nose and along the front of the skirts.
    slope = math.degrees(math.atan2(1.33 - .95, 3.38 - 2.2))
    with m.at(tilt((0, .985, -3.27), -slope)):
        places = [Matrix.Translation((.34 * i, 0, .235 * j)) for j in range(4) for i in range(5)][1:]
        m.box((-.83, .012, .03), (-.53, .085, .235), "paint", .012, places)
    with m.at(both=True):
        m.box((1.79, .72, -2.55), (1.86, .92, -2.26), "paint", .012, [Matrix.Translation((0, .225 * j, .31 * i)) for i in range(5) for j in range(2)][1:])
    m.solid([(.9, 1.16, -2.75), (.9, 1.24, -2.76), (.9, 1.34, -2.28), (.9, 1.3, -2.28)], "paint2", .006)  # splash board
    with m.at(both=True):
        m.lamp((1.02, 1.12, -3.0), .085)
        m.solid([(.72, .78, -3.40), (.86, .78, -3.40), (.72, .92, -3.40), (.86, .92, -3.40), (.79, .80, -3.52), (.79, .90, -3.52)], "steel", .01, False)
        m.pipe([(.79, .82, -3.5), (.79, .78, -3.56), (.79, .88, -3.58), (.79, .93, -3.5)], .022, "steel")
    m.periscope((0, 1.36, -1.98), 0, (.26, .09, .12)), m.periscope((.28, 1.36, -1.93), -25), m.periscope((-.28, 1.36, -1.93), 25)
    m.hatch((0, 1.34, -1.62), .29, high=.045)
    # Fuel cells and boxes along the sponsons, all with lids.
    for z0, z1 in ((-1.72, -.75), (-.68, .30), (.37, 1.35), (1.42, 2.4)):
        box(m, (1.30, 1.37, z0), (1.73, 1.53, z1), straps=2, both=True, lid=False)
    # Engine deck, turbine exhaust, drums, log.
    m.box((-.98, 1.34, 1.0), (.98, 1.40, 3.12), "paint", .01)
    for x0, x1 in ((-.9, -.05), (.05, .9)):
        grille(m, (x0, 1.395, 1.32), (x1, 1.45, 1.95), 9)
    grille(m, (-.9, 1.395, 2.1), (.9, 1.44, 2.45), 6)
    m.box((-.82, .92, 3.2), (.82, 1.40, 3.5), "burnt", .03)
    m.box((-.70, .99, 3.48), (.70, 1.33, 3.515), "soot", 0)
    with m.at(lods=(0, 1)):
        m.box((-.70, 1.005, 3.49), (.70, 1.02, 3.55), "burnt", 0, [Matrix.Translation((0, .055 * i, 0)) for i in range(1, 6)])
    with m.at(both=True):
        m.lathe((.18, 1.62, 3.42), (1.14, 1.62, 3.42), [(0, .2), (.02, .265), (.2, .265), (.21, .28), (.24, .28), (.25, .265), (.7, .265), (.71, .28), (.74, .28), (.75, .265), (.94, .265), (.96, .2)], "paint2", 20)
        m.pipe([(.3, 1.36, 3.14), (.3, 1.32, 3.44), (.3, 1.40, 3.62)], .025, "dark"), m.pipe([(1.0, 1.36, 3.14), (1.0, 1.32, 3.44), (1.0, 1.40, 3.62)], .025, "dark")
    m.rod((-1.35, .86, 3.42), (1.35, .86, 3.42), .1, "wood", 12)
    m.cable([(-1.15, 1.42, 3.0), (-1.2, 1.44, 1.2), (-1.16, 1.43, -.6), (-1.0, 1.41, -1.5)]), m.cable([(1.15, 1.42, 3.0), (1.2, 1.44, 1.2), (1.16, 1.43, -.6), (1.0, 1.41, -1.5)])
    # Turret: a low cast dome, its front a pair of cheeks.
    shape = [(-1.42, .62, 1.50, 1.88), (-1.1, 1.02, 1.46, 2.04), (-.6, 1.32, 1.42, 2.14), (.05, 1.40, 1.42, 2.18), (.6, 1.28, 1.44, 2.14), (1.1, .95, 1.5, 2.02), (1.28, .66, 1.58, 1.9)]
    m.loft([ring(z, 0, w, t, b, 2.7, 36) for z, w, b, t in shape], "paint", 0)
    m.lathe((0, 1.34, .05), (0, 1.5, .05), [(0, 1.16), (.1, 1.16)], "dark", 32)
    # Bricks fan round the cheeks in a wedge, and lie on the roof.
    for i, (x, z, yaw) in enumerate([(.40, -1.66, -12), (.70, -1.50, -24), (.97, -1.27, -38), (1.19, -.98, -52), (1.35, -.65, -66)]):
        for s in (1, -1):
            with m.at(tilt((s * x, 1.72, z), 0, s * yaw)):
                m.solid([(sx * .15, y, zz) for sx in (1, -1) for y, zz in ((.0, -.13), (.24, .16), (.24, .24), (-.02, .2))], "paint", .012, False)
                m.solid([(sx * .15, y, zz) for sx in (1, -1) for y, zz in ((-.015, -.13), (-.20, .12), (-.22, .2), (-.035, .2))], "paint", .012, False)
    for s in (1, -1):
        for x, z in ((.42, -.92), (.74, -.86), (1.0, -.55)):
            with m.at(tilt((s * x, 2.085 - x * .07, z), -9, 0, -s * 7)):
                m.box((-.145, 0, -.14), (.145, .065, .14), "paint", .01)
    # Gun with its sleeve, mantlet and searchlight.
    m.solid([(.24, 1.60, -1.35), (.24, 1.95, -1.35), (.17, 1.66, -1.72), (.17, 1.90, -1.72)], "canvas", .03)
    m.lathe((0, 1.78, -1.5), (0, 1.79, -6.0), [(0, .13), (.3, .12), (.32, .098), (1.2, .098), (1.21, .104), (1.25, .104), (1.26, .096), (2.1, .096), (2.11, .15), (2.16, .155), (2.75, .155), (2.8, .15), (2.81, .092), (3.4, .09),
                                             (3.41, .098), (3.45, .098), (3.46, .086), (4.38, .082), (4.4, .088), (4.5, .088), (4.5, .063), (4.3, .062), (4.3, .002)], "paint2", 20)
    m.lathe((.47, 1.80, -1.72), (.47, 1.80, -2.1), [(0, .1), (.05, .16), (.22, .17), (.23, .155)], "paint", 16)
    m.lathe((.47, 1.80, -1.85), (.47, 1.80, -2.1), [(.1, .155), (.11, .01)], "optic", 16)
    # Roof: commander's cupola with the heavy machine gun, gunner's sight and hatch.
    m.hatch((.52, 2.13, .2), .36, high=.16, handle=False), m.hatch((.52, 2.27, .2), .25, high=.05)
    for i in range(5):
        t = math.radians(-100 + 50 * i)
        m.periscope((.52 + .33 * math.sin(t), 2.25, .2 - .33 * math.cos(t)), -math.degrees(t), (.13, .085, .09))
    machine_gun(m, (.52, 2.50, -.1), 0, 4, 1.7)
    m.hatch((-.5, 2.11, .22), .29, high=.06)
    m.box((-.68, 2.06, -.75), (-.36, 2.32, -.4), "paint", .015), m.box((-.64, 2.12, -.765), (-.40, 2.28, -.74), "optic", 0)
    for s, n in ((1, 4), (-1, 4)):
        for i in range(n):
            t = math.radians(38 + i * 11)
            with m.at(lods=(0, 1)):
                at = Vector((s * 1.43 * math.sin(t), 1.90, -1.35 * math.cos(t) - .15))
                m.smoke_tubes(at, (s * math.sin(t) * .8, .45, -math.cos(t)), 1)
    # Stowage round the back, and the snorkel across it.
    for s in (1, -1):
        with m.at(tilt((s * .98, 1.55, .98), 0, -s * 38)):
            box(m, (-.34, 0, -.14), (.34, .38, .16))
    box(m, (-.5, 1.58, 1.22), (.5, 1.92, 1.56), straps=2)
    m.rod((-.85, 1.78, 1.68), (.85, 1.78, 1.68), .11, "paint2", 16, bevel=.02)
    m.aerial((-.72, 2.02, .8), 1.7)
    m.decal("417", (1.3, 1.84, .32), (1, .1, .25), .21, colour="white"), m.decal("417", (-1.3, 1.84, .32), (-1, .1, .25), .21, colour="white")
    for x in (-.55, 0, .55):
        m.seam([(x, 2, 1.0), (x, 2, 3.1)], .006, "y", facing=(0, 1, 0), box=((-1, 1.35, 1), (1, 1.5, 3.15)))
    m.look["soot"] = [((0, 1.16, 3.6), 1.0)]
    return m


def bmp2(name, paint, camo, number, russian=True):
    """The BMP-2, and Finland's BMP-2MD with its camouflage, sights and screens."""
    m = Model(name, paint=paint, camo=camo, dust=.5)
    running_gear(m, 1.27, .32, [-2.28, -1.45, -.62, .22, 1.05, 1.88], .31, .345, (-2.95, .66, .26), (2.72, .58, .26), ([-1.5, .2, 1.5], .84, .09), pitch=.13)
    # Hull: a long flat nose, sides that lean in, two swelling doors.
    m.solid([(1.08, .40, -2.55), (1.08, .40, 2.9), (1.02, .88, -3.32), (1.02, .80, -3.34), (1.08, 1.30, -1.5), (1.08, .62, 3.2), (1.08, 1.0, 3.2)], "paint", .015)
    m.solid([(1.50, .95, -2.55), (1.02, .93, -3.30), (1.50, 1.02, -2.5), (1.50, 1.28, -1.2), (1.18, 1.66, -.75), (1.18, 1.68, 3.0), (1.18, 1.64, 3.18), (1.50, 1.05, 3.18), (1.50, .95, 3.0), (1.5, 1.18, 3.1), (1.02, 1.0, -3.28)], "paint", .018)
    m.solid([(1.545, .98, -2.5), (1.545, 1.06, -2.5), (1.545, 1.06, 3.05), (1.545, .98, 3.05)], "paint2", .008)
    # Ribs across the nose, over the engine.
    slope = math.degrees(math.atan2(1.66 - 1.0, 3.28 - .75))
    with m.at(tilt((0, 1.01, -3.22), -slope)):
        m.box((-.98, 0, .25), (.98, .035, .29), "paint", .006, [Matrix.Translation((0, 0, .13 * i)) for i in range(1, 9)])
        m.box((-.55, .0, 1.55), (.95, .03, 2.35), "paint", .008)
        for i, x in enumerate((-.45, .85)):
            m.bolts([(x, .03, 1.62), (x, .03, 2.28)], .02)
    m.box((-.9, 1.64, -.62), (.0, 1.67, .0), "paint", .006)
    grille(m, (.25, 1.655, -.62), (1.05, 1.70, .12), 8)
    m.box((.62, 1.60, -.98), (1.12, 1.70, -.66), "burnt", .02), m.box((.67, 1.69, -.93), (1.07, 1.706, -.71), "soot", 0)
    # Driver and the soldier behind, on the left.
    m.hatch((-.62, 1.66, -.72), .27, high=.05), m.hatch((-.62, 1.67, .22), .27, high=.05)
    for yaw in (-35, 0, 35):
        t = math.radians(yaw)
        m.periscope((-.62 - .36 * math.sin(t), 1.63, -.72 - .36 * math.cos(t)), yaw)
    with m.at(both=True):
        m.lamp((.86, 1.15, -2.92), .08)
        m.pipe([(.55, .70, -3.30), (.55, .66, -3.42), (.55, .78, -3.44), (.55, .84, -3.3)], .022, "steel")
        # Firing ports and the troops' periscopes, roof hatches, screens over the track.
        m.lathe((1.38, 1.30, .75), (1.5, 1.33, .75), [(0, .1), (.05, .1), (.07, .07), (.09, .02)], "paint2", 12, row([.75, 1.55, 2.35]))
        for z in (.75, 1.55, 2.35):
            m.periscope((1.05, 1.67, z - .1), -90, (.16, .07, .09))
        m.solid([(x, y, z) for x in (.08, .92) for y in (1.66, 1.715) for z in (1.35, 2.75)], "paint", .012, False)
        m.rod((.95, 1.70, 1.5), (.95, 1.70, 2.6), .02, "dark", 8)
        m.solid([(x, y, z) for x in (.07, .98) for y, z in ((.62, 3.2), (1.58, 3.16), (.68, 3.38), (1.48, 3.34))], "paint", .03, False)
        m.box((.1, 1.0, 3.34), (.14, 1.2, 3.40), "dark", .005), m.lathe((.62, 1.25, 3.3), (.62, 1.25, 3.42), [(0, .09), (.08, .08), (.1, .02)], "paint2", 12)
        m.box((1.2, 1.1, 3.16), (1.32, 1.22, 3.23), "red", .01)
        m.solid([(x, y, z) for x in (1.13, 1.5) for y, z in ((.98, -3.3), (.96, -3.3), (1.02, -2.5), (1.0, -2.5))], "paint2", .004, False)
        m.solid([(1.57, .98, -2.35), (1.545, .98, -2.35), (1.57, .72, -2.15), (1.545, .72, -2.15), (1.57, .98, 2.95), (1.545, .98, 2.95), (1.57, .76, 2.8), (1.545, .76, 2.8)], "paint2", .004, False)
    for x in (-.55, .55):
        m.seam([(x, 0, 1.3), (x, 0, 2.8)], .005, "y", facing=(0, 1, 0), box=((-1, 1.6, 1.2), (1, 1.8, 2.9)))
    m.box((-1.0, 1.67, 2.82), (1.0, 1.80, 3.12), "paint2", .02)
    # Turret: a low cone with a flat roof, the gun between two cheeks.
    m.loft([ring(z, 0, w, t, 1.62, 2.4, 32) for z, w, t in ((-1.15, .30, 1.84), (-.98, .62, 1.98), (-.6, .92, 2.10), (0, 1.05, 2.14), (.5, .95, 2.10), (.82, .66, 1.98), (.96, .34, 1.84))], "paint", 0)
    m.lathe((0, 1.64, -.08), (0, 1.8, -.08), [(0, 1.06), (.05, 1.06)], "dark", 32)
    m.solid([(.16, 1.86, -1.0), (.16, 2.08, -.95), (.11, 1.89, -1.28), (.11, 2.03, -1.28)], "paint", .02)
    m.lathe((0, 1.96, -1.2), (0, 1.98, -3.05), [(0, .07), (.25, .07), (.27, .046), (.95, .043), (1.0, .05), (1.04, .05), (1.06, .035), (1.66, .032), (1.67, .052), (1.85, .052), (1.85, .03), (1.75, .02)], "dark", 14)
    m.rod((.19, 1.95, -1.0), (.19, 1.95, -1.55), .022, "dark", 8)
    m.hatch((-.38, 2.10, .12), .27, high=.05), m.hatch((.42, 2.10, .12), .27, high=.07)
    for x, yaw in ((-.38, 30), (-.38, -25), (.42, -35), (.42, 30), (.42, 0)):
        t = math.radians(yaw)
        m.periscope((x - .33 * math.sin(t), 2.07, .1 - .33 * math.cos(t)), yaw, (.12, .085, .09))
    m.box((-.58, 2.05, -.58), (-.30, 2.27, -.28), "paint", .015), m.box((-.54, 2.10, -.595), (-.34, 2.23, -.57), "optic", 0)
    m.lamp((.55, 2.26, -.46), .1, False)
    m.rod((0, 2.08, .35), (0, 2.30, .30), .05, "paint", 10)
    if russian:  # the anti-tank missile's tube
        m.lathe((0, 2.42, -.62), (0, 2.42, .62), [(0, .075), (.05, .085), (.1, .075), (.95, .075), (1.0, .09), (1.2, .09), (1.24, .07)], "paint2", 14)
        m.box((-.05, 2.27, -.08), (.05, 2.36, .3), "dark", .01)
    else:  # heat sight in a box, and screens on the turret's sides
        m.box((-.16, 2.28, .0), (.16, 2.56, .36), "paint", .02), m.box((-.11, 2.33, -.012), (.11, 2.51, .01), "optic", 0)
        with m.at(both=True):
            m.solid([(1.12, 1.72, -.62), (1.12, 2.02, -.55), (1.15, 1.72, -.62), (1.15, 2.02, -.55), (1.12, 1.72, .6), (1.15, 1.72, .6), (1.12, 2.02, .55), (1.15, 2.02, .55)], "paint2", .008, False)
            skirt_low = [(1.575, .58, -2.0), (1.55, .58, -2.0), (1.575, .80, -2.1), (1.55, .80, -2.1), (1.575, .58, 2.6), (1.55, .58, 2.6), (1.575, .8, 2.7), (1.55, .8, 2.7)]
            m.solid(skirt_low, "rubber", .004, False)
    for i in range(3):
        for s in (1, -1):
            with m.at(lods=(0, 1)):
                m.smoke_tubes((s * .93, 1.95, -.28 + .13 * i), (s * .75, .5, -.55), 1, r=.045, long=.24)
    m.aerial((-.7, 2.03, .55), 1.7)
    box(m, (-.5, 1.72, 1.02), (.5, 1.95, 1.27), "canvas", 2, False)
    m.cable([(-1.25, 1.30, -1.1), (-1.36, 1.5, .2), (-1.34, 1.5, 1.6), (-1.28, 1.5, 2.9)], .014)
    for s in (1, -1):
        m.decal(number, (s * 1.36, 1.38, 2.75 if russian else -.1), (s, .45, 0), .24 if russian else .16, colour="white" if russian else "yellow")
    m.look["soot"] = [((.87, 1.74, -.8), .55), ((1.3, 1.4, -.4), .7)]
    return m


def btr82a():
    m = Model("btr82a", paint=RUSSIAN, camo="plain", dust=.55)
    places = [-2.62, -1.25, .58, 1.95]
    m.tyre(1.19, .56, places[0], .56, .34, twins=row(places))
    # A boat's hull, widest at the shoulder over the wheels.
    m.solid([(.72, .47, -2.6), (.72, .47, 3.1), (1.0, .95, -3.5), (.95, 1.18, -3.80), (1.0, .95, 3.5), (.95, 1.25, 3.80), (1.0, 1.3, -3.5), (1.0, 1.3, 3.6)], "paint", .02)
    m.solid([(.95, 1.20, -3.80), (1.38, 1.28, -2.9), (1.44, 1.30, -2.2), (1.44, 1.30, 3.2), (1.02, 1.28, 3.82), (1.38, 1.14, -2.9), (1.44, 1.14, 3.2), (1.0, 1.12, -3.74), (1.0, 1.16, 3.78),
             (1.04, 1.95, -1.95), (1.04, 1.96, 1.4), (1.04, 1.86, 3.1), (.96, 1.70, 3.6), (.95, 1.52, -2.86)], "paint", .02)
    with m.at(both=True):  # wheel arches' rims, axles and arms
        m.box((1.05, 1.12, -3.2), (1.45, 1.16, -2.0), "paint2", .008, row([-3.2, -1.85, -.05, 1.35]))
        m.rod((.5, .56, places[0]), (1.1, .56, places[0]), .07, "dark", 10, row(places))
        m.solid([(x, y, z) for x in (.70, .95) for y, z in ((.62, -2.62), (.50, -2.62), (.85, -2.95), (.7, -2.95))], "dark", .01, False, row(places))
    # Trim board on the nose, windows with shutters, lamps, winch.
    m.solid([(.82, 1.28, -3.70), (.82, 1.32, -3.72), (.82, 1.50, -2.92), (.82, 1.46, -2.90)], "paint2", .008)
    for z in (-3.55, -3.25, -2.98):
        m.seam([(-.82, 0, z), (.82, 0, z)], .005, "y", facing=(0, 1, 0), box=((-.9, 1.2, -3.8), (.9, 1.6, -2.8)))
    with m.at(both=True):
        front = math.degrees(math.atan2(1.95 - 1.52, 2.86 - 1.95))
        with m.at(tilt((.48, 1.60, -2.70), -front)):
            m.box((-.27, 0, .02), (.27, .035, .36), "paint", .01), m.box((-.21, .03, .07), (.21, .045, .31), "optic", 0)
            m.box((-.28, .05, .37), (.28, .085, .71), "paint", .01)
            m.rod((-.2, .05, .36), (.2, .05, .36), .018, "dark", 8)
        m.lamp((.78, 1.50, -3.02), .085), m.lamp((.98, 1.42, -3.1), .06, False)
        m.pipe([(.62, .98, -3.62), (.62, .92, -3.76), (.62, 1.04, -3.80), (.62, 1.10, -3.72)], .024, "steel")
        for z in (-1.95, .95, 1.75, 2.45):
            m.lathe((1.18, 1.60, z), (1.35, 1.68, z), [(0, .10), (.06, .10), (.08, .07), (.11, .02)], "paint2", 12)
        # The side door between the second and third wheels: the lower half folds down.
        m.solid([(1.455, 1.30, -.68), (1.455, 1.30, .02), (1.13, 1.84, -.68), (1.13, 1.84, .02), (1.435, 1.28, -.68), (1.435, 1.28, .02), (1.105, 1.82, -.68), (1.105, 1.82, .02)], "paint", .012, False)
        m.solid([(1.0, .62, -.66), (1.0, .62, 0), (1.45, 1.27, -.66), (1.45, 1.27, 0), (.97, .64, -.66), (.97, .64, 0), (1.42, 1.28, -.66), (1.42, 1.28, 0)], "paint", .012, False)
        m.pipe([(1.33, 1.52, -.1), (1.37, 1.50, -.1), (1.40, 1.45, -.1)], .012, "dark")
        # Exhausts along the rear corners, with their heat shields.
        m.lathe((1.18, 1.72, 2.1), (1.10, 1.66, 3.5), [(0, .06), (.05, .1), (1.1, .1), (1.15, .06), (1.35, .06), (1.35, .045)], "burnt", 14)
        m.box((.06, 1.93, -.85), (.56, 1.985, -.25), "paint", .012), m.box((.06, 1.93, .25), (.66, 1.985, 1.0), "paint", .012)
        m.box((1.0, 1.35, 3.68), (1.1, 1.45, 3.82), "red", .01)
        for z in (-2.35, -1.5, 1.3, 2.9):
            with m.at(lods=(0, 1)):
                m.pipe([(1.32, 1.42, z - .14), (1.38, 1.46, z - .14), (1.38, 1.46, z + .14), (1.32, 1.42, z + .14)], .012, "dark", 5)
    grille(m, (-.85, 1.90, 1.75), (-.08, 1.95, 2.55), 8), grille(m, (.08, 1.90, 1.75), (.85, 1.95, 2.55), 8)
    m.box((-.8, 1.80, 2.7), (.8, 1.88, 3.2), "paint", .01)
    m.hatch((-.5, 1.95, -1.62), .25, high=.05), m.hatch((.5, 1.95, -1.62), .25, high=.05)
    m.lathe((0, 1.0, 3.6), (0, 1.0, 3.84), [(0, .28), (.2, .28), (.22, .25), (.23, .02)], "paint2", 20)
    # Turret: a small cone with the gun's cradle on top of it.
    m.loft([ring(z, 0, w, t, 1.93, 2.3, 24) for z, w, t in ((-1.72, .34, 2.08), (-1.5, .58, 2.24), (-1.1, .70, 2.34), (-.65, .62, 2.32), (-.35, .36, 2.12))], "paint", 0)
    m.solid([(.20, 2.28, -1.45), (.20, 2.58, -1.38), (.20, 2.28, -.45), (.20, 2.56, -.45), (.12, 2.36, -1.72), (.12, 2.52, -1.72)], "paint", .02)
    m.lathe((0, 2.45, -1.65), (0, 2.47, -3.72), [(0, .06), (.3, .055), (.32, .036), (1.2, .034), (1.24, .042), (1.3, .042), (1.32, .03), (1.88, .028), (1.89, .046), (2.07, .046), (2.07, .025), (1.98, .018)], "dark", 14)
    m.rod((.15, 2.42, -1.6), (.15, 2.42, -2.05), .02, "dark", 8)
    m.box((.26, 2.30, -1.35), (.52, 2.68, -1.02), "paint", .018), m.box((.30, 2.42, -1.365), (.48, 2.62, -1.34), "optic", 0)
    m.box((-.42, 2.30, -1.0), (-.24, 2.5, -.55), "paint2", .012)
    for s in (1, -1):
        m.smoke_tubes((s * .55, 2.16, -.62), (s * .7, .55, .1), 3, r=.042, long=.22, way=(0, 0, .11))
    m.aerial((-.75, 1.93, 1.35), 1.6)
    for s in (1, -1):
        m.decal("214", (s * 1.25, 1.64, -1.3), (s, .6, 0), .28, colour="white")
    for z in (-1.9, .15, 1.45, 3.1):
        m.seam([(-1.05, 1.95, z), (1.05, 1.95, z)], .014, "y", weld=True, facing=(0, 1, 0))
    m.look["soot"] = [((1.14, 1.68, 3.4), .5), ((-1.14, 1.68, 3.4), .5)]
    return m


def leopard(name, wedges):
    """Norway's Leopard 2A4NO, or Sweden's Strv 122 with wedges of armour, a thicker roof and splinter camouflage."""
    m = Model(name, paint=SWEDISH if wedges else NORWEGIAN, camo="splinter" if wedges else "norwegian", dust=.4)
    running_gear(m, 1.49, .635, [-2.72, -1.86, -1.02, -.18, .66, 1.48, 2.28], .35, .395, (3.28, .78, .31), (-3.32, .70, .30), ([-2.1, -.7, .7, 2.0], .93, .09), pitch=.184)
    m.solid([(1.14, .50, -2.95), (1.14, .50, 3.3), (1.14, 1.0, -3.86), (1.14, .88, -3.84), (1.14, 1.30, -2.6), (1.14, 1.5, 3.80), (1.14, .85, 3.72)], "paint", .02)
    m.solid([(1.76, 1.03, -3.50), (1.76, 1.13, -3.55), (1.76, 1.58, -2.0), (1.76, 1.70, -1.55), (1.76, 1.72, 2.6), (1.76, 1.68, 3.74), (1.76, 1.02, 3.60), (1.10, 1.06, -3.84)], "paint", .018)
    # Heavy front skirts in three blocks, then thin ones with ribs.
    with m.at(both=True):
        m.solid([(1.77, .72, -3.18), (1.77, 1.42, -3.05), (1.85, .72, -3.18), (1.85, 1.40, -3.05), (1.77, .72, -2.50), (1.85, .72, -2.50), (1.77, 1.42, -2.50), (1.85, 1.40, -2.50)], "paint", .014, False)
        m.box((1.77, .72, -2.48), (1.85, 1.40, -1.72), "paint", .014, row([-2.48, -1.70]))
        m.solid([(1.50, .98, -3.95), (1.78, .98, -3.95), (1.50, 1.18, -3.40), (1.78, 1.18, -3.40), (1.50, 1.15, -3.40), (1.78, 1.15, -3.40), (1.5, .95, -3.95), (1.78, .95, -3.95)], "rubber", .006, False)
        m.lamp((1.28, 1.33, -3.02), .09), m.box((1.47, 1.24, -3.16), (1.56, 1.29, -3.06), "amber", .01)
        m.pipe([(.72, .80, -3.84), (.72, .72, -4.0), (.72, .92, -4.03), (.72, .98, -3.86)], .03, "steel")
        m.solid([(.60, .74, -3.82), (.84, .74, -3.82), (.60, 1.0, -3.84), (.84, 1.0, -3.84), (.66, .8, -3.93), (.78, .8, -3.93), (.66, .94, -3.93), (.78, .94, -3.93)], "steel", .012, False)
        m.box((1.22, 1.70, -.9), (1.74, 1.77, -.2), "paint", .012), m.box((1.50, 1.70, .0), (1.74, 1.84, 1.35), "paint", .015), m.box((1.50, 1.70, 1.42), (1.74, 1.84, 2.45), "paint", .015)
    skirt(m, 1.79, .80, 1.42, -.90, 3.35, 6, .022, "paint2")
    m.hatch((.62, 1.68, -1.95), .30, high=.05)
    for yaw in (-28, 0, 28):
        t = math.radians(yaw)
        m.periscope((.62 - .38 * math.sin(t), 1.60, -1.95 - .38 * math.cos(t)), yaw, (.16, .1, .11))
    # Rear deck: two round fans under mesh, slats, the grille right across the back.
    m.box((-1.1, 1.69, 1.55), (1.1, 1.745, 3.60), "paint", .012)
    with m.at(both=True):
        m.lathe((.62, 1.74, 2.95), (.62, 1.8, 2.95), [(0, .42), (.045, .42), (.05, .38), (.02, .37), (.02, .02)], "paint2", 28)
        with m.at(lods=(0, 1)):
            m.box((.26, 1.765, 2.94), (.98, 1.775, 2.955), "dark", 0, [Matrix.Translation((0, 0, .07 * i)) for i in (-4, -3, -2, -1, 1, 2, 3, 4)])
        grille(m, (.1, 1.74, 1.75), (1.0, 1.785, 2.35), 7)
    m.box((-1.66, 1.18, 3.72), (1.66, 1.60, 3.84), "paint", .015)
    m.box((-1.56, 1.22, 3.835), (1.56, 1.55, 3.845), "soot", 0)
    with m.at(lods=(0, 1)):
        m.solid([(1.56, 1.24, 3.84), (1.56, 1.25, 3.84), (1.56, 1.20, 3.885), (1.56, 1.21, 3.885)], "paint2", 0, True, [Matrix.Translation((0, .05 * i, 0)) for i in range(1, 7)])
    with m.at(both=True):
        m.box((1.50, 1.02, 3.66), (1.68, 1.10, 3.76), "red", .012)
        m.cable([(1.0, 1.10, 3.80), (.5, 1.02, 3.84), (.1, 1.06, 3.84)], .02)
    # Turret: flat slabs all round.
    roof = 2.49
    front = -1.95 if not wedges else -1.62
    m.lathe((0, 1.64, 0), (0, 1.8, 0), [(0, 1.02), (.1, 1.02)], "dark", 32)
    m.solid([(1.24, 1.74, front), (1.12, roof - .03, front), (1.40, 1.74, -1.2), (1.32, roof, -1.1), (1.40, 1.74, 1.55), (1.32, roof, 1.6), (1.26, 1.86, 2.85), (1.20, roof - .03, 2.85), (1.3, 1.74, 1.7)], "paint", .02)
    for s in (1, -1):  # boxes along the sides of the bustle, apart since they carry the number
        m.solid([(s * x, y, z) for x in (1.30, 1.52) for y in (1.80, 2.32) for z in (1.15, 2.75)], "paint", .018, False)
    with m.at(both=True):
        m.seam([(1.53, 1.8, 1.95), (1.53, 2.32, 1.95)], .008, "x")
        m.bolts([(1.52, 2.22, 1.3), (1.52, 2.22, 1.8), (1.52, 2.22, 2.1), (1.52, 2.22, 2.6)], .02, (1, 0, 0), .02)
    # Gun: mantlet, sleeve, smoke extractor, and a coaxial port.
    nose = front - (.28 if not wedges else 0)
    m.solid([(.42, 1.80, front + .05), (.42, 2.36, front + .05), (.36, 1.86, nose), (.36, 2.28, nose)], "paint", .025)
    m.lathe((0, 2.05, nose + .1), (0, 2.06, -5.98 if not wedges else -6.1), [(0, .17), (.35, .15), (.36, .108), (1.3, .106), (1.31, .116), (1.35, .116), (1.36, .104), (1.95, .102), (1.97, .145), (2.02, .15), (2.52, .148), (2.57, .14), (2.58, .098), (3.2, .096),
                                            (3.21, .104), (3.25, .104), (3.26, .092), (3.72 + (.3 if wedges else 0), .088), (3.73 + (.3 if wedges else 0), .096), (3.83 + (.3 if wedges else 0), .096), (3.83 + (.3 if wedges else 0), .062), (3.6, .06), (3.6, .002)], "paint2", 22)
    m.box((-.05, 2.15, -5.88 if not wedges else -6.0), (.05, 2.22, -5.78 if not wedges else -5.9), "dark", .008)
    # Gunner's sight in its notch on the right, commander's periscope, hatches, loader's gun.
    lift = 0
    if wedges:
        lift = .10
        with m.at(both=True):
            m.solid([(.34, 2.06, -2.98), (.34, 2.14, -2.98), (1.0, 2.06, -2.62), (1.0, 2.14, -2.62), (.34, 1.76, -1.55), (.34, 2.56, -1.55), (1.42, 1.76, -1.3), (1.34, 2.56, -1.3)], "paint", .02, False)
            m.solid([(1.42, 1.78, -1.28), (1.55, 1.78, -.3), (1.55, 2.44, -.3), (1.36, 2.52, -1.28), (1.40, 1.78, -.3), (1.34, 2.50, -.3)], "paint", .016, False)
            m.solid([(.06, roof - .01, -1.1), (1.24, roof - .01, -1.1), (.06, roof + .10, -1.0), (1.20, roof + .10, -1.0), (.06, roof + .10, 1.5), (1.20, roof + .10, 1.5), (.06, roof, 1.56), (1.24, roof, 1.56)], "paint", .016, False)
    m.box((.28, roof - .02, -1.35), (.78, roof + .24 + lift, -.72), "paint", .025), m.box((.34, roof + .05 + lift * .6, -1.37), (.72, roof + .19 + lift, -1.34), "optic", 0)
    m.box((.27, roof + .235 + lift, -1.40), (.79, roof + .26 + lift, -.70), "paint2", .006)
    high = .34 if not wedges else .52
    z = -.42 if not wedges else .62
    m.lathe((.52, roof + lift - .02, z), (.52, roof + 2, z), [(0, .17), (high * .5, .17), (high * .52, .14), (high * .6, .16), (high, .16), (high + .03, .12), (high + .035, .01)], "paint", 18)
    m.box((.43, roof + lift + high * .62, z - .165), (.61, roof + lift + high * .92, z - .12), "optic", 0)
    m.hatch((.56, roof + lift, .12 if not wedges else .18), .31, high=.09), m.hatch((-.52, roof + lift, .15), .31, high=.08)
    for i in range(6):
        t = math.radians(-125 + 50 * i)
        m.periscope((.56 - .40 * math.sin(t), roof + lift - .01, (.12 if not wedges else .18) - .40 * math.cos(t)), math.degrees(t), (.14, .09, .09))
    machine_gun(m, (-.72, roof + lift + .28, -.15), 8, 4, 1.25)
    with m.at(lods=(0, 1)):
        m.pipe([(-.52 + .40 * math.cos(t), roof + lift + .11, .15 + .40 * math.sin(t)) for t in (math.tau * i / 18 for i in range(19))], .018, "dark", 5)
    # Smoke launchers on both sides, basket at the back with its load, wind mast, aerials.
    for s in (1, -1):
        for j in range(2):
            m.smoke_tubes((s * 1.38, 2.05 + .16 * j, .55), (s * .75, .42, -.45), 4, r=.045, long=.21, way=(0, 0, .12))
        m.box((min(s * 1.34, s * 1.44), 1.95, .48), (max(s * 1.34, s * 1.44), 2.30, 1.0), "paint2", .01)
    with m.at(lods=(0, 2)):
        for y in (1.98, 2.2, 2.42):
            m.pipe([(-1.16, y, 2.85), (-1.1, y, 3.22), (1.1, y, 3.22), (1.16, y, 2.85)], .014, "dark", 5)
        m.rod((-1.1, 1.97, 3.22), (-1.1, 2.43, 3.22), .012, "dark", 5, [Matrix.Translation((.275 * i, 0, 0)) for i in range(1, 9)])
    m.box((-1.06, 1.96, 2.86), (1.06, 1.985, 3.2), "dark", 0)
    m.box((-.95, 1.99, 2.88), (-.2, 2.3, 3.17), "canvas", .05), m.box((-.1, 1.99, 2.9), (.45, 2.22, 3.15), "paint2", .02), m.rod((.55, 2.08, 3.0), (1.02, 2.08, 3.0), .09, "canvas", 12, bevel=.03)
    m.rod((-.1, roof, 2.6), (-.1, roof + .55, 2.6), .016, "dark", 6)
    m.aerial((-1.0, roof - .02, 2.45), 1.9), m.aerial((1.0, roof - .02, 2.45), 1.9)
    m.cable([(-1.62, 1.75, -1.2), (-1.68, 1.86, 1.0), (-1.62, 1.86, 2.4), (-1.4, 1.74, 3.2)], .018)
    for s in (1, -1):
        m.decal("31" if not wedges else "124", (s * 1.5, 2.06, 2.2), (s, 0, 0), .24, colour="white" if wedges else "yellow", depth=.2)
    for x in (-.4, .4):
        m.seam([(x, 2, 1.0), (x, 2, 2.8)], .007, "y", rivets=.12, facing=(0, 1, 0), box=((-1, roof - .1, .8), (1, roof + .2, 2.84)))
    m.look["soot"] = [((1.2, 1.4, 3.9), .6), ((-1.2, 1.4, 3.9), .6)]
    return m


def cv90(name, forty):
    """Norway's CV9030N with the 30 mm gun, or Sweden's CV9040 with the 40 mm one in a bigger turret."""
    m = Model(name, paint=SWEDISH if forty else NORWEGIAN, camo="splinter" if forty else "norwegian", dust=.42)
    running_gear(m, 1.26, .53, [-2.12, -1.38, -.64, .10, .84, 1.58, 2.30], .32, .365, (-2.82, .72, .28), (2.86, .55, .26), (), pitch=.145)
    m.solid([(.98, .45, -2.5), (.98, .45, 3.0), (.98, .78, -3.24), (.98, .9, -3.27), (.98, 1.15, -2.9), (.98, 1.5, 3.2), (.98, .7, 3.25)], "paint", .018)
    m.solid([(1.50, .98, -3.0), (1.50, 1.10, -3.02), (.95, .95, -3.26), (1.50, 1.60, -1.25), (1.40, 1.73, -.9), (1.40, 1.80, 3.1), (1.50, 1.62, 3.25), (1.50, .98, 3.2), (1.5, 1.6, 3.0)], "paint", .018)
    skirt(m, 1.515, .66, 1.22, -2.85, 3.05, 5, .025, "paint2", .01, .3)
    slope = math.degrees(math.atan2(1.73 - 1.0, 3.2 - .9))
    with m.at(tilt((0, 1.03, -3.12), -slope)):  # engine hatch and its slats on the right of the nose
        m.box((-.15, .0, .45), (1.25, .04, 1.95), "paint", .012)
        m.box((-1.3, .0, .9), (-.35, .03, 1.5), "paint2", .01)
        with m.at(lods=(0, 1)):
            m.solid([(x, y, .62 + d + y * .5) for x in (.1, 1.0) for y in (.035, .065) for d in (-.008, .008)], "dark", 0, False, [Matrix.Translation((0, 0, .06 * i)) for i in range(1, 9)])
        m.bolts([(x, .04, z) for x in (-.1, 1.2) for z in (.5, 1.2, 1.9)], .02)
    with m.at(both=True):
        m.lamp((1.12, 1.16, -2.98), .08)
        m.pipe([(.6, .75, -3.24), (.6, .68, -3.38), (.6, .84, -3.40), (.6, .90, -3.26)], .025, "steel")
        m.solid([(x, y, z) for x in (1.02, 1.52) for y, z in ((1.0, -3.28), (.97, -3.28), (1.12, -2.9), (1.08, -2.9))], "rubber", .005, False)
        m.solid([(x, y, z) for x in (.06, .78) for y in (1.77, 1.83) for z in (1.95, 2.95)], "paint", .012, False)
        m.box((1.05, .80, 3.2), (1.48, 1.50, 3.50), "paint", .02), m.box((1.12, 1.52, 3.24), (1.3, 1.6, 3.3), "red", .01)
        box(m, (1.02, 1.74, .9), (1.40, 1.98, 2.6), "paint", 2)
    m.box((.55, 1.50, -1.02), (1.35, 1.60, -.72), "burnt", .015)
    m.hatch((-.78, 1.70, -1.05), .28, high=.05)
    for yaw in (-30, 0, 30):
        t = math.radians(yaw)
        m.periscope((-.78 - .37 * math.sin(t), 1.64, -1.05 - .37 * math.cos(t)), yaw, (.16, .1, .1))
    m.box((-.68, .66, 3.22), (.68, 1.72, 3.30), "paint", .02), m.box((-.60, .74, 3.29), (.60, 1.64, 3.33), "paint", .012)
    m.rod((-.66, .75, 3.33), (-.66, 1.6, 3.33), .025, "dark", 8), m.pipe([(.45, 1.1, 3.33), (.45, 1.12, 3.38), (.25, 1.12, 3.38)], .014, "dark")
    # Turret.
    w, top = (1.18, 2.50) if forty else (1.02, 2.46)
    m.lathe((0, 1.72, .1), (0, 1.9, .1), [(0, .95), (.08, .95)], "dark", 32)
    m.solid([(w * .62, 1.84, -1.45), (w * .55, 2.22, -1.40), (w * 1.02, 1.80, -.75), (w * .86, top, -.55), (w, 1.80, 1.35), (w * .88, top, 1.45), (w * .8, 1.9, 1.80), (w * .72, top - .06, 1.80)], "paint", .018)
    with m.at(both=True):  # plates bolted on
        m.solid([(w * 1.02, 1.85, -.70), (w * 1.05, 1.85, -.70), (w * .90, 2.40, -.55), (w * .93, 2.40, -.55), (w * 1.0, 1.85, .60), (w * 1.03, 1.85, .60), (w * .905, 2.40, .60), (w * .935, 2.40, .60)], "paint", .01, False)
    for side in (Matrix(), FLIP):  # apart, since they carry the number
        with m.at(side):
            m.solid([(w * 1.0, 1.85, .64), (w * 1.03, 1.85, .64), (w * .905, 2.40, .64), (w * .935, 2.40, .64), (w * 1.0, 1.85, 1.35), (w * 1.03, 1.85, 1.35), (w * .9, 2.40, 1.35), (w * .93, 2.40, 1.35)], "paint", .01, False)
    m.solid([(.24, 1.90, -1.35), (.24, 2.34, -1.25), (.17, 1.96, -1.72), (.17, 2.24, -1.68)], "paint", .02)
    if forty:
        m.lathe((0, 2.10, -1.6), (0, 2.12, -4.10), [(0, .11), (.35, .10), (.37, .07), (1.0, .066), (1.02, .078), (1.1, .078), (1.12, .058), (1.9, .05), (2.2, .048), (2.36, .078), (2.5, .088), (2.5, .05), (2.35, .03)], "paint2", 18)
    else:
        m.lathe((0, 2.10, -1.6), (0, 2.12, -3.45), [(0, .095), (.4, .09), (.42, .055), (.9, .052), (.92, .064), (1.0, .064), (1.02, .044), (1.62, .040), (1.63, .062), (1.85, .062), (1.85, .032), (1.75, .02)], "paint2", 16)
    m.rod((-.28, 2.05, -1.3), (-.28, 2.05, -1.62), .024, "dark", 8)
    m.box((.24, top - .03, -.72), (.66, top + .28, -.25), "paint", .022), m.box((.29, top + .06, -.735), (.61, top + .23, -.71), "optic", 0)
    m.box((.235, top + .27, -.76), (.665, top + .295, -.23), "paint2", .006)
    m.hatch((-.45, top, .25), .29, high=.08), m.hatch((.45, top, .25), .28, high=.06)
    for i in range(6):
        t = math.radians(-125 + 50 * i)
        m.periscope((-.45 - .38 * math.sin(t), top - .01, .25 - .38 * math.cos(t)), math.degrees(t), (.13, .09, .09))
    if forty:  # search radar's post and the muzzle velocity box
        m.lathe((-.1, top, 1.2), (-.1, top + 1, 1.2), [(0, .1), (.18, .1), (.2, .17), (.34, .17), (.36, .05)], "paint", 16)
    else:
        m.box((-.62, top, -.62), (-.30, top + .20, -.28), "paint", .02), m.box((-.58, top + .04, -.635), (-.34, top + .16, -.61), "optic", 0)
    for s in (1, -1):
        for j in range(2):
            m.smoke_tubes((s * w * .93, 2.0 + .15 * j, -.55), (s * .7, .4, -.55), 3, r=.045, long=.21, way=(0, 0, .12))
    with m.at(lods=(0, 2)):
        for y in (1.95, 2.15, 2.35):
            m.pipe([(-w * .74, y, 1.80), (-w * .72, y, 2.15), (w * .72, y, 2.15), (w * .74, y, 1.80)], .013, "dark", 5)
        m.rod((-w * .72, 1.94, 2.15), (-w * .72, 2.36, 2.15), .011, "dark", 5, [Matrix.Translation((w * .24 * i, 0, 0)) for i in range(1, 7)])
    m.box((-w * .68, 1.95, 1.82), (w * .1, 2.26, 2.12), "canvas", .05), m.box((w * .15, 1.95, 1.84), (w * .66, 2.2, 2.1), "paint2", .02)
    m.aerial((-w * .6, top - .04, 1.55), 1.9), m.aerial((w * .6, top - .04, 1.55), 1.6)
    for s in (1, -1):
        m.decal("126" if forty else "22", (s * w * .97, 2.12, 1.0), (s, .2, 0), .24, colour="white" if forty else "yellow")
    m.look["soot"] = [((1.0, 1.6, -.85), .5)]
    return m


# --- Against aircraft. Their turrets are meshes of their own, turning round the pivot, with guns and tubes raised a little. ---

def gm_hull(m, long, wheels, sponson, top):
    """The tracked carrier under the Tunguska and the Tor."""
    running_gear(m, 1.38, .42, wheels, .33, .385, (long - .55, .72, .28), (-long + .62, .66, .27), ([-1.9, -.5, .9, 2.0], .92, .09), pitch=.14)
    m.solid([(1.15, .48, -long + .9), (1.15, .48, long - .7), (1.15, .85, -long + .02), (1.15, .98, -long), (1.15, 1.35, -long + 1.0), (1.15, 1.4, long - .1), (1.15, .75, long - .05)], "paint", .02)
    m.solid([(1.16, .98, -long), (sponson, 1.04, -long + .45), (sponson, 1.16, -long + .42), (sponson, top - .08, -long + 1.55), (1.45, top, -long + 1.7), (1.45, top, long - .15), (sponson, top - .08, long - .12), (sponson, 1.02, long - .25), (1.45, 1.05, long)], "paint", .018)
    with m.at(both=True):
        m.solid([(x, y, z) for x in (1.12, sponson + .01) for y, z in ((.98, -long + .02), (.95, -long + .02), (1.08, -long + .5), (1.05, -long + .5))], "paint2", .005, False)
        m.lamp((1.25, 1.24, -long + .72), .085), m.pipe([(.7, .8, -long + .03), (.7, .74, -long - .08), (.7, .88, -long - .10), (.7, .94, -long + .02)], .024, "steel")
        m.solid([(sponson + dx, y, z) for dx in (0, .02) for y, z in ((1.03, -long + .8), (.84, -long + 1.0), (.84, long - .9), (1.03, long - .7))], "rubber", .004, False)
        box(m, (1.18, top, long - 2.0), (sponson - .02, top + .17, long - .5), "paint", 2, False)
        m.box((sponson - .2, 1.3, long - .03), (sponson - .08, 1.4, long + .03), "red", .008)
        m.cable([(sponson - .12, top + .02, -long + 1.9), (sponson - .08, top + .03, 0), (sponson - .12, top + .02, long - 2.1)], .016)
    m.hatch((-.62, top, -long + 2.05), .28, high=.05)
    for yaw in (-28, 0, 28):
        t = math.radians(yaw)
        m.periscope((-.62 - .36 * math.sin(t), top - .04, -long + 2.05 - .36 * math.cos(t)), yaw)
    grille(m, (-.95, top - .005, long - 1.35), (-.08, top + .045, long - .55), 9), grille(m, (.08, top - .005, long - 1.35), (.95, top + .045, long - .55), 9)
    m.box((.5, top - .18, -long + 1.55), (1.1, top + .02, -long + 1.95), "burnt", .015)
    m.cable([(-.9, 1.1, long + .01), (-.4, 1.0, long + .03), (.4, 1.0, long + .03), (.9, 1.1, long + .01)], .018)
    m.box((-.45, .62, long - .06), (.45, .9, long + .02), "paint2", .015)
    for z in (-long + 1.8, 0, long - 1.5):
        m.seam([(-1.5, 0, z), (1.5, 0, z)], .014, "y", weld=True, facing=(0, 1, 0), box=((-1.6, top - .06, -4), (1.6, top + .02, 4)))
    m.box((.35, top, -long + 2.35), (1.05, top + .035, -long + 2.95), "paint", .01), m.bolts([(x, top + .035, z) for x in (.42, .98) for z in (-long + 2.42, -long + 2.88)], .018)
    with m.at(both=True):  # shovel, axe and spare links on the slope, boxes along the sides
        m.box((sponson, 1.14, -.9), (sponson + .01, 1.36, .5), "paint2", .004)
    nose = tilt((0, 1.0, -long + .02), math.degrees(math.atan2(-(top - .98), 1.7)))
    with m.at(nose):
        m.box((-.5, .03, .55), (-.36, .09, .95), "track", .01, [Matrix.Translation((.17 * i, 0, 0)) for i in range(1, 6)])
        m.rod((.78, .06, .5), (.78, .06, 1.45), .018, "wood", 8), m.box((.70, .035, 1.4), (.86, .06, 1.68), "dark", .008)
    m.look["soot"] = [((.8, top, -long + 1.7), .6)]


def tunguska():
    m = Model("tunguska", pivot=(0, 1.6, .1), paint=RUSSIAN, camo="plain", dust=.5)
    gm_hull(m, 3.95, [-2.55, -1.62, -.68, .26, 1.2, 2.12], 1.62, 1.58)
    with m.at(Matrix.Translation(m.pivot), group="turret"):
        m.lathe((0, -.04, 0), (0, .2, 0), [(0, 1.05), (.12, 1.05), (.13, .95)], "dark", 32)
        m.solid([(.55, .06, -1.55), (.48, .95, -1.35), (.86, .05, -.95), (.80, 1.48, -.55), (.86, .05, 1.5), (.80, 1.52, 1.35), (.72, .1, 1.95), (.66, 1.30, 1.9)], "paint", .022)
        with m.at(both=True):
            m.box((.84, .25, .75), (.98, .95, 1.75), "paint", .02), m.seam([(.99, .25, 1.25), (.99, .95, 1.25)], .008, "x")
            m.box((.80, 1.0, .9), (.88, 1.3, 1.4), "paint2", .01)
            grille(m, (.12, 1.47, .55), (.66, 1.53, 1.15), 6)
        # Tracking radar: a dish under a drum-shaped cover on the front.
        m.lathe((0, .88, -1.15), (0, .88, -2.0), [(0, .36), (.12, .50), (.34, .52), (.36, .49), (.52, .43), (.66, .27), (.72, .02)], "radome", 28)
        m.lathe((0, .88, -1.15), (0, .88, -2.0), [(.30, .535), (.33, .545), (.37, .545), (.39, .50)], "paint", 28)
        m.box((-.24, .24, -1.75), (.24, .46, -1.4), "paint", .02)
        # Search radar, a curved lattice dish on its arm behind.
        m.solid([(.16, 1.48, 1.25), (.16, 1.48, 1.75), (.10, 2.02, 1.5), (.10, 2.02, 1.78)], "paint", .018)
        with m.at(tilt((0, 2.08, 1.56), 12)):
            m.loft([[(x, y, -.10 - .28 * (1 - (x / 1.0) ** 2) * 0 + .30 * (x / 1.0) ** 2 * -1 + dz) for y, dz in ((-.34, -.08), (.40, -.14), (.44, -.10), (-.34, -.03))] for x in (-1.0, -.75, -.5, -.25, 0, .25, .5, .75, 1.0)], "paint", 0)
            m.box((-.8, -.10, -.12), (.8, .0, .02), "dark", .01, [Matrix.Translation((0, .26, -.02))])
            m.rod((-.3, -.3, -.06), (-.1, -.05, -.72), .02, "dark", 6), m.rod((.3, -.3, -.06), (.1, -.05, -.72), .02, "dark", 6), m.box((-.3, -.12, -.80), (.3, .0, -.70), "dark", .012)
        # Commander's hatch and sights, gunner's sight head.
        m.hatch((-.38, 1.48, .15), .27, high=.09)
        for i in range(5):
            t = math.radians(-100 + 50 * i)
            m.periscope((-.38 - .36 * math.sin(t), 1.46, .15 - .36 * math.cos(t)), math.degrees(t), (.13, .09, .09))
        m.lathe((.38, 1.46, -.2), (.38, 2, -.2), [(0, .2), (.14, .2), (.16, .16), (.36, .16), (.40, .1), (.41, .01)], "paint", 18), m.box((.28, 1.64, -.38), (.48, 1.80, -.32), "optic", 0)
        m.aerial((.6, 1.5, 1.25), 1.5)
        for side in (1, -1):
            m.solid([(side * x, y, z) for x in (.80, 1.06) for y in (.72, 1.16) for z in (-.28, .32)], "paint2", .02, False)
            with m.at(tilt((side * 1.27, .95, 0), 11.5)):
                m.solid([(sx * .23, y, z) for sx in (1, -1) for y, z in ((-.27, -.75), (.20, -.95), (.27, -.7), (.27, .85), (-.27, .85), (.12, 1.0), (-.27, -.9))], "paint", .02, False)
                m.seam([(.24, .05, -.9), (.24, .05, .85)], .008, "x"), m.bolts([(side * .23, .2, z) for z in (-.6, -.2, .2, .6)], .018, (side, 0, 0))
                for up_ in (-.10, .10):
                    m.lathe((0, up_, -.8), (0, up_, -3.3), [(0, .085), (.35, .08), (.37, .055), (1.0, .052), (1.02, .066), (1.08, .066), (1.1, .046), (2.05, .042), (2.07, .075), (2.45, .085), (2.5, .08), (2.5, .05), (2.35, .03)], "dark", 14)
                m.box((-.03, -.17, -2.2), (.03, .17, -2.1), "dark", .01)
                for tube in range(4):  # the missiles under the guns
                    x, y = side * (.10 + .215 * (tube % 2)), -.42 - .215 * (tube // 2)
                    m.lathe((x, y, 1.15), (x, y, -1.4), [(0, .085), (.03, .1), (.2, .1), (.21, .09), (.8, .09), (.81, .1), (.88, .1), (.89, .09), (1.9, .09), (1.91, .1), (2.4, .1), (2.42, .088), (2.41, .01)], "paint2", 14)
                m.box((min(0, side * .42), -.74, -.3), (max(0, side * .42), -.26, -.22), "dark", .01, [Matrix.Translation((0, 0, .75))])
        m.decal("531", (.86, .62, .2), (1, 0, 0), .26, colour="white"), m.decal("531", (-.86, .62, .2), (-1, 0, 0), .26, colour="white")
        for mark in m.decals:
            mark["at"][1], mark["at"][2] = mark["at"][1] + 1.6, mark["at"][2] + .1
    return m


def pantsir():
    """On the eight-wheeled KamAZ-6560."""
    m = Model("pantsir", pivot=(0, 1.75, 2.4), paint=RUSSIAN, camo="plain", dust=.45, size=1.3)
    places = [-3.75, -1.95, 2.05, 3.5]
    m.tyre(1.03, .62, places[0], .62, .40, twins=row(places), points=30)
    with m.at(both=True):  # frame, axles, springs, mudguards, tanks
        m.box((.36, .78, -5.0), (.48, 1.08, 5.25), "dark", .01)
        m.rod((.05, .62, places[0]), (.9, .62, places[0]), .09, "dark", 10, row(places))
        m.lathe((.0, .62, places[0]), (.24, .62, places[0]), [(0, .24), (.12, .24), (.22, .12)], "dark", 14, row(places))
        m.pipe([(.66, .86, places[0] - .6), (.66, .72, places[0]), (.66, .86, places[0] + .6)], .05, "dark", 6, row(places))
        m.lathe((.72, .95, -.95), (.72, .95, .55), [(0, .27), (.03, .31), (1.47, .31), (1.5, .27)], "paint2", 18)
        m.box((.5, .7, .75), (1.15, 1.15, 1.25), "paint2", .03)
        for z0 in (2.05, 3.5):
            arch = [(z0 + .78 * math.cos(t), .62 + .74 * math.sin(t)) for t in (math.pi * i / 10 for i in range(1, 10))]
            m.loft([[(.82, y, z), (1.25, y, z), (1.25, y - .03, z), (.82, y - .03, z)] for z, y in arch], "rubber", 0)
        m.box((.5, .72, 4.75), (1.2, .78, 4.85), "dark", .01), m.box((.85, .85, 5.22), (1.15, .98, 5.28), "red", .01)
    m.box((-.5, .6, -.5), (.5, .8, 1.6), "dark", .03)
    # Cab: flat front, two big panes, a roof hatch and mirrors.
    m.solid([(1.24, .98, -5.18), (1.22, 1.9, -5.24), (1.12, 2.78, -5.02), (1.10, 2.92, -4.8), (1.12, 2.95, -3.25), (1.24, 1.9, -3.15), (1.24, .98, -4.75), (1.24, 1.32, -3.15), (1.24, 1.32, -4.5)], "paint", .035)
    m.solid([(1.25, .55, -5.28), (1.25, .95, -5.32), (1.25, .55, -5.0), (1.25, .95, -4.98), (1.0, .50, -5.30)], "paint2", .03)
    with m.at(both=True):
        m.solid([(.05, 2.0, -5.235), (1.10, 2.0, -5.235), (.05, 2.68, -5.065), (1.04, 2.68, -5.065), (.05, 2.0, -5.19), (1.1, 2.0, -5.19), (.05, 2.68, -5.02), (1.04, 2.68, -5.02)], "optic", .008, False)
        m.solid([(1.228, 1.95, -4.85), (1.228, 1.95, -4.02), (1.16, 2.62, -4.78), (1.16, 2.62, -4.02), (1.2, 1.95, -4.85), (1.2, 1.95, -4.02), (1.13, 2.62, -4.78), (1.13, 2.62, -4.02)], "optic", .008, False)
        m.seam([(1.25, 1.1, -4.95), (1.25, 1.85, -4.98), (1.15, 2.75, -4.9), (1.15, 2.75, -3.9), (1.25, 1.85, -3.9), (1.25, 1.35, -3.9), (1.25, 1.1, -4.45)], .014, "x")
        m.box((1.22, 1.78, -4.1), (1.27, 1.82, -3.95), "dark", .006)
        m.pipe([(1.16, 2.72, -5.0), (1.48, 2.68, -5.12), (1.48, 2.1, -5.12), (1.24, 2.05, -5.1)], .014, "dark", 5), m.box((1.36, 2.15, -5.16), (1.56, 2.6, -5.10), "dark", .02)
        m.lamp((.95, .76, -5.28), .10, False), m.lamp((.68, .76, -5.28), .085, False)
        m.box((.9, .42, -4.95), (1.2, .46, -4.65), "dark", .008), m.pipe([(.7, .6, -5.3), (.7, .56, -5.42), (.7, .68, -5.42), (.7, .74, -5.3)], .025, "red")
        m.pipe([(.55, 2.08, -5.25), (.25, 2.06, -5.26), (.35, 2.55, -5.13)], .010, "dark", 5)
    m.box((-.75, 1.25, -5.245), (.75, 1.72, -5.21), "dark", .01)
    with m.at(lods=(0, 1)):
        m.box((-.72, 1.29, -5.27), (.72, 1.33, -5.23), "paint", .004, [Matrix.Translation((0, .085 * i, 0)) for i in range(1, 5)])
    m.hatch((.45, 2.94, -4.0), .28, high=.05), m.lathe((0, 2.94, -4.6), (0, 3.2, -4.6), [(0, .09), (.03, .07), (.16, .07), (.18, .01)], "amber", 12)
    # Behind the cab: air intake, exhaust, generator and control cabin with door, louvres and ladder.
    m.rod((-1.08, 1.2, -2.98), (-1.08, 3.05, -2.98), .09, "burnt", 12), m.box((.75, 1.3, -3.08), (1.15, 2.8, -2.85), "paint", .03)
    m.box((-1.25, 1.14, -2.78), (1.25, 2.72, .85), "paint", .03)
    m.box((-1.18, 2.71, -2.6), (1.18, 2.77, .7), "paint2", .012)
    for s in (1, -1):  # the door that carries the number
        m.box((min(s * 1.245, s * 1.275), 1.25, -1.5), (max(s * 1.245, s * 1.275), 2.55, -.45), "paint", .012)
    with m.at(both=True):
        m.box((1.245, 1.25, -2.6), (1.275, 2.55, -1.65), "paint", .012), m.box((1.245, 1.25, 4.9), (1.275, 1.6, 5.2), "paint", .012)
        with m.at(lods=(0, 1)):
            m.solid([(1.27, 1.95, -.25), (1.27, 1.95, .65), (1.27, 1.965, -.25), (1.27, 1.965, .65), (1.31, 1.91, -.25), (1.31, 1.91, .65)], "paint2", 0, False, [Matrix.Translation((0, .075 * i, 0)) for i in range(1, 8)])
        m.box((1.243, 1.9, -.28), (1.252, 2.52, .68), "soot", 0)
        m.bolts([(1.275, y, z) for z in (-2.5, -1.75, -1.4, -.55) for y in (1.35, 1.9, 2.45)], .02, (1, 0, 0))
        m.box((1.22, 1.15, 1.0), (1.27, 1.72, 5.3), "paint", .012)
        for z in (1.1, 2.3, 3.5, 4.7):
            m.seam([(1.28, 1.15, z), (1.28, 1.72, z)], .01, "x")
        # Jacks.
        m.box((1.0, .75, .95), (1.2, 1.5, 1.15), "dark", .02, [Matrix.Translation((0, 0, 4.0))]), m.rod((1.1, .45, 1.05), (1.1, .8, 1.05), .06, "steel", 10, [Matrix.Translation((0, 0, 4.0))]), m.lathe((1.1, .40, 1.05), (1.1, .5, 1.05), [(0, .15), (.04, .15), (.06, .06)], "dark", 12, [Matrix.Translation((0, 0, 4.0))])
    m.box((-1.22, 1.22, .85), (1.22, 1.68, 5.3), "paint", .02)
    m.box((-1.1, 1.67, .9), (1.1, 1.70, 1.35), "dark", 0), m.box((-.9, 1.68, 4.2), (.9, 1.95, 5.1), "paint", .03)
    with m.at(Matrix.Translation(m.pivot), group="turret"):
        m.lathe((0, -.06, 0), (0, .4, 0), [(0, .98), (.16, .98), (.18, .86), (.36, .86)], "dark", 32)
        m.solid([(.50, .28, -1.25), (.45, 1.25, -1.15), (.74, .25, -.7), (.66, 1.95, -.35), (.74, .25, 1.25), (.66, 1.95, 1.05), (.6, .5, 1.5), (.55, 1.55, 1.4)], "paint", .025)
        with m.at(both=True):
            m.box((.69, .55, .25), (.80, 1.25, 1.15), "paint", .02), grille(m, (.1, 1.93, -.05), (.52, 1.99, .45), 5)
            m.seam([(.8, .55, .7), (.8, 1.25, .7)], .008, "x")
        # Tracking radar: an eight-sided array; search radar: two arrays back to back on a mast; optical sight.
        m.lathe((0, 1.05, -1.05), (0, 1.05, -1.6), [(0, .36), (.14, .47), (.30, .47), (.32, .42), (.36, .40), (.37, .01)], "radome", 8)
        m.lathe((0, 1.05, -1.05), (0, 1.05, -1.6), [(.13, .485), (.29, .485), (.33, .45), (.33, .41)], "paint", 8)
        m.box((-.14, 1.9, .65), (.14, 2.32, .95), "paint", .02)
        with m.at(tilt((0, 2.48, .8), 8)):
            m.solid([(.85, -.34, -.13), (.78, .46, -.10), (.85, -.34, .13), (.78, .46, .10)], "paint", .03), m.box((-.76, -.24, -.145), (.76, .38, -.12), "dark", .01)
            m.box((-.76, -.07, -.155), (.76, -.06, -.14), "paint2", 0, [Matrix.Translation((0, .15 * i, 0)) for i in (1, 2)])
        m.lathe((.42, 1.9, -.35), (.42, 2.5, -.35), [(0, .15), (.1, .15), (.12, .19), (.40, .19), (.46, .1), (.47, .01)], "paint", 18), m.box((.31, 2.06, -.56), (.53, 2.28, -.50), "optic", 0)
        m.aerial((-.5, 1.93, 1.0), 1.3)
        for side in (1, -1):
            m.solid([(side * x, y, z) for x in (.62, .95) for y in (1.0, 1.42) for z in (-.3, .35)], "paint2", .025, False)
            with m.at(tilt((side * 1.05, 1.2, 0), 17)):
                m.solid([(sx * .17, y, z) for sx in (1, -1) for y, z in ((-.24, -.7), (.18, -.8), (.24, -.5), (.24, .75), (-.24, .75))], "paint", .02, False)
                for up_ in (-.18, 0):
                    m.lathe((0, up_, -.6), (0, up_, -2.9), [(0, .07), (.3, .07), (.32, .044), (1.1, .04), (1.12, .052), (1.18, .052), (1.2, .036), (1.95, .034), (1.97, .055), (2.28, .06), (2.3, .055), (2.3, .035), (2.2, .02)], "dark", 12)
                for tube in range(6):
                    x, y = side * (.33 + .225 * (tube % 2)), -.25 + .225 * (tube // 2)
                    m.lathe((x, y, 1.5), (x, y, -1.75), [(0, .085), (.04, .1), (.22, .1), (.23, .092), (1.0, .092), (1.01, .102), (1.08, .102), (1.09, .092), (2.1, .092), (2.11, .102), (2.18, .102), (2.19, .092), (3.05, .092), (3.06, .102), (3.22, .102), (3.25, .09), (3.24, .01)], "paint2", 14)
                for z in (-.75, .55):
                    m.box((min(side * .2, side * .68), -.37, z - .04), (max(side * .2, side * .68), .32, z + .04), "dark", .01)
    for s in (1, -1):
        m.decal("738", (s * 1.28, 1.62, -1.0), (s, 0, 0), .28, colour="white"), m.decal("star", (s * 1.2, 1.55, -3.55), (s, .05, 0), .3)
    m.look["soot"] = [((-1.08, 3.05, -2.98), .4)]
    return m


def tor():
    m = Model("tor", pivot=(0, 1.65, 0), paint=RUSSIAN, camo="plain", dust=.5)
    gm_hull(m, 3.75, [-2.45, -1.55, -.65, .25, 1.15, 2.02], 1.65, 1.62)
    with m.at(Matrix.Translation(m.pivot), group="turret"):
        m.lathe((0, -.05, 0), (0, .1, 0), [(0, 1.15), (.1, 1.15)], "dark", 36)
        m.solid([(1.15, .04, -1.62), (1.05, 1.35, -1.50), (1.40, .04, -1.15), (1.32, 1.84, -.95), (1.40, .04, 1.7), (1.32, 1.84, 1.65), (1.3, .1, 2.0), (1.24, 1.55, 1.98)], "paint", .025)
        with m.at(both=True):
            for z0, z1 in ((-.95, -.1), (-.02, .8), (.88, 1.62)):  # doors along the sides; the middle one comes below
                if z0 != -.02:
                    m.solid([(x, y, z) for x, y in ((1.385, .30), (1.415, .30), (1.315, 1.60), (1.345, 1.60)) for z in (z0, z1)], "paint", .012, False)
                m.pipe([(1.36, 1.12, z1 - .22), (1.41, 1.12, z1 - .22), (1.41, 1.12, z1 - .08), (1.36, 1.12, z1 - .08)], .01, "dark", 5)
            m.box((.30, 1.83, .95), (1.1, 1.92, 1.6), "paint", .015)
            # Two banks of four lids over the missiles that stand upright inside.
            m.box((.06, 1.84, -.70), (.50, 1.90, .72), "paint2", .012)
            m.box((.09, 1.895, -.66), (.47, 1.925, -.35), "paint", .012, [Matrix.Translation((0, 0, .35 * i)) for i in range(1, 4)])
        for s in (1, -1):  # apart, since it carries the number
            m.solid([(s * x, y, z) for x, y in ((1.385, .30), (1.415, .30), (1.315, 1.60), (1.345, 1.60)) for z in (-.02, .8)], "paint", .012, False)
        m.bolts([(x, 1.9, z) for x in (-.53, .53) for z in (-.6, -.25, .1, .45)], .018)
        # Tracking radar: a big flat array in a frame, on trunnions at the front, a small one over it.
        with m.at(tilt((0, .98, -1.80), 6)):
            m.solid([(.82, -.62, -.12), (.62, -.82, -.12), (.82, .62, -.12), (.62, .82, -.12), (.82, -.62, .12), (.62, -.82, .12), (.82, .62, .12), (.62, .82, .12)], "paint", .025)
            m.solid([(.72, -.56, -.145), (.56, -.72, -.145), (.72, .56, -.145), (.56, .72, -.145), (.72, -.56, -.1), (.56, -.72, -.1), (.72, .56, -.1), (.56, .72, -.1)], "radome", .01)
            m.seam([(-.72, 0, -.15), (.72, 0, -.15)], .008, "z", facing=(0, 0, -1)), m.seam([(0, -.72, -.15), (0, .72, -.15)], .008, "z", facing=(0, 0, -1))
        m.box((-.95, .7, -1.68), (.95, 1.2, -1.45), "paint2", .03)
        with m.at(both=True):
            m.box((.84, .78, -1.9), (1.0, 1.18, -1.4), "paint", .02)
        m.lathe((-.85, 1.83, -.55), (-.85, 2.4, -.55), [(0, .15), (.1, .15), (.12, .18), (.36, .18), (.42, .1), (.43, .01)], "paint", 18), m.box((-.95, 1.98, -.75), (-.75, 2.16, -.70), "optic", 0)
        m.hatch((.88, 1.84, -.35), .26, high=.07), m.hatch((.88, 1.84, .4), .26, high=.05)
        # Search radar: a curved dish with a feed in front, and its friend-or-foe bar on top.
        m.solid([(.20, 1.83, 1.2), (.20, 1.83, 1.72), (.12, 2.62, 1.38), (.12, 2.62, 1.62)], "paint", .02)
        with m.at(tilt((0, 2.98, 1.5), 14)):
            m.loft([[(x, y, -.05 - .22 * x * x + dz) for y, dz in ((-.38, -.12), (0, .02), (.44, -.14), (.46, -.09), (0, .08), (-.38, -.06))] for x in (-1.08, -.8, -.5, -.25, 0, .25, .5, .8, 1.08)], "paint", 0)
            m.box((-.95, -.20, .0), (.95, -.13, .10), "dark", .008, [Matrix.Translation((0, .36, -.01))]), m.box((-.45, .44, -.18), (.45, .54, -.06), "paint2", .012)
            m.rod((-.25, -.36, 0), (-.06, -.12, -.72), .02, "dark", 6), m.rod((.25, -.36, 0), (.06, -.12, -.72), .02, "dark", 6), m.box((-.32, -.16, -.80), (.32, -.05, -.70), "dark", .012)
        m.aerial((1.1, 1.84, 1.5), 1.4)
    for s in (1, -1):
        m.decal("645", (s * 1.36, 2.95, .4), (s, .1, 0), .27, colour="white")
    return m


def nasams():
    """A NASAMS II launcher set down on its legs."""
    m = Model("nasams", sheet=2048, pivot=(0, .75, -.2), paint="#56614a", camo="plain", dust=.3)
    m.box((-1.12, .48, -3.0), (1.12, .74, 3.0), "paint", .02)
    for s in (1, -1):
        m.box((min(s * .78, s * 1.16), .44, -3.03), (max(s * .78, s * 1.16), .50, 3.03), "dark", .01)
    with m.at(both=True):
        m.box((1.1, .52, -2.9), (1.16, .70, 2.9), "paint2", .01)
        for z in (-2.7, 2.7):
            m.box((1.10, .50, z - .13), (1.42, .70, z + .13), "paint2", .015), m.rod((1.62, .05, z), (1.62, 1.02, z), .05, "steel", 12)
            m.box((1.36, .42, z - .1), (1.72, .80, z + .1), "paint", .02), m.lathe((1.62, 0, z), (1.62, 1, z), [(0, .24), (.04, .24), (.06, .09), (.14, .07)], "dark", 18), m.pipe([(1.62, 1.0, z), (1.62, 1.03, z + .2), (1.72, 1.05, z + .2)], .014, "dark", 5)
        for z in (-2.0, -1.0, 1.1):
            m.lathe((1.16, .61, z), (1.2, .61, z), [(0, .07), (.03, .07), (.032, .04), (.01, .035)], "dark", 12)
        m.pipe([(.6, .76, -2.9), (.6, .9, -2.9), (.95, .9, -2.9), (.95, .76, -2.9)], .016, "dark", 5)
    for z in (-2.2, -1.2, 1.3):
        m.seam([(-1.1, .74, z), (1.1, .74, z)], .008, "y", rivets=.14, facing=(0, 1, 0))
    # Generator, electronics, cable drum.
    m.box((-.92, .74, 1.95), (.55, 1.50, 2.9), "paint", .025), m.box((.62, .74, 2.05), (1.02, 1.28, 2.85), "paint", .025)
    m.box((-.86, .95, 2.895), (-.1, 1.4, 2.905), "soot", 0)
    with m.at(lods=(0, 1)):
        m.solid([(x, y, z) for x in (-.86, -.1) for y, z in ((.96, 2.90), (.975, 2.90), (.93, 2.94), (.945, 2.94))], "paint2", 0, False, [Matrix.Translation((0, .06 * i, 0)) for i in range(1, 8)])
    m.seam([(-.15, 1.5, 1.9), (-.15, 1.5, 3)], .01, "y"), m.rod((-.7, 1.5, 2.2), (-.7, 1.72, 2.2), .045, "burnt", 10), m.pipe([(-.4, 1.5, 2.1), (-.4, 1.58, 2.1), (.3, 1.58, 2.1), (.3, 1.5, 2.1)], .014, "dark", 5)
    m.lathe((-.85, 1.0, -2.45), (-.35, 1.0, -2.45), [(0, .25), (.03, .25), (.04, .17), (.46, .17), (.47, .25), (.5, .25)], "dark", 18), m.pipe([(-.5, .84, -2.3), (-.2, .78, -1.8), (.1, .78, -1.0)], .025, "dark")
    with m.at(Matrix.Translation(m.pivot), group="turret"):
        m.lathe((0, 0, 0), (0, .3, 0), [(0, .82), (.12, .82), (.14, .74), (.25, .74)], "dark", 36)
        m.box((-.82, .22, -.45), (.82, .36, .75), "paint", .02)
        with m.at(both=True):
            m.solid([(.66, .34, -.4), (.66, .34, .72), (.66, 1.32, .02), (.66, 1.32, .38), (.80, .34, -.4), (.80, .34, .72), (.80, 1.32, .02), (.80, 1.32, .38)], "paint", .018, False)
            m.lathe((.62, 1.25, .2), (.86, 1.25, .2), [(0, .13), (.22, .13), (.24, .08)], "steel", 16), m.rod((.45, .42, -.35), (.45, 1.32, -.95), .055, "steel", 12), m.rod((.45, .38, -.32), (.45, .9, -.66), .08, "paint2", 12)
            m.box((.84, .5, .3), (1.0, .95, .7), "paint2", .015)
        with m.at(tilt((0, 1.45, .2), 30)):
            first = (-.62 - .28, -.38, -2.0)
            twins = [Matrix.Translation((.62 * c, .62 * r, 0)) for r in range(2) for c in range(3)][1:]
            m.box(first, (-.62 + .28, .18, 1.9), "paint", .03, twins)  # the canisters
            m.box((-.62 - .30, -.40, -2.02), (-.62 + .30, .20, -1.9), "paint2", .02, twins), m.box((-.62 - .30, -.40, 1.82), (-.62 + .30, .20, 1.93), "paint2", .02, twins)
            m.box((-.62 - .24, -.34, -2.05), (-.62 + .24, .14, -2.0), "dark", .015, twins), m.box((-.62 - .29, -.39, -.9), (-.62 + .29, .19, -.84), "paint2", .008, [t @ Matrix.Translation((0, 0, d)) for t in [Matrix()] + twins for d in (0, .9, 1.7)][1:])
            m.solid([(-.62 + x, -.10 + y, -2.06) for x, y in ((-.2, -.2), (.2, -.2), (.2, .2), (-.2, .2))] + [(-.62, -.10, -2.09)], "paint2", 0, False, twins)
            m.box((-.98, -.48, -1.45), (.98, -.38, -1.25), "paint2", .012, [Matrix.Translation((0, 0, z)) for z in (1.35, 2.6)])
            with m.at(both=True):
                m.box((.92, -.48, -1.45), (.99, .86, -1.25), "paint2", .012, [Matrix.Translation((0, 0, z)) for z in (1.35, 2.6)]), m.box((.66, -.56, -1.7), (.80, -.46, 1.6), "paint", .012)
            m.box((-.98, .80, -1.45), (.98, .87, -1.25), "paint2", .012, [Matrix.Translation((0, 0, z)) for z in (1.35, 2.6)])
            m.pipe([(-.3, .88, 1.4), (-.3, .95, 1.9), (-.3, .4, 2.05), (-.2, -.4, 1.7)], .022, "dark"), m.pipe([(.3, .88, 1.4), (.3, .95, 1.95), (.3, .4, 2.1), (.2, -.4, 1.7)], .022, "dark")
    return m


ALL = {"tank": t80, "ifv": lambda: bmp2("ifv", RUSSIAN, "plain", "352"), "bmp2md": lambda: bmp2("bmp2md", FINNISH, "finnish", "41", False), "btr82a": btr82a,
       "leopard2a4no": lambda: leopard("leopard2a4no", False), "strv122": lambda: leopard("strv122", True),
       "cv9030n": lambda: cv90("cv9030n", False), "cv9040": lambda: cv90("cv9040", True),
       "tunguska": tunguska, "pantsir": pantsir, "tor": tor, "nasams": nasams}
