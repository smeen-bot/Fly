"""The pilot's measures and bare shapes, in the game's axes: x right, y up, z aft."""
import math

import numpy as np

from cockpit import Frame
from pilot_shapes import Shape, mirrored

HEAD = np.array((0, .895, -3.835))
# The chest, from the hips up: height, middle, half width, half depth.
CHEST = np.array(((.17, -3.985, .165, .105), (.28, -3.965, .160, .118), (.40, -3.930, .163, .120), (.52, -3.895, .180, .124), (.61, -3.868, .188, .116),
                  (.68, -3.848, .160, .096), (.725, -3.842, .098, .076), (.76, -3.842, .064, .062)))
SHOULDER, ELBOW, WRIST = (.180, .655, -3.850), (.266, .420, -3.885), (.330, .325, -4.115)
HIP, KNEE, ANKLE = (.090, .250, -3.985), (.150, .335, -4.385), (.172, -.015, -4.610)


def chest(y, grow=0.0):
    z, w, d = (float(np.interp(y, CHEST[:, 0], CHEST[:, k])) for k in (1, 2, 3))
    return z, w + grow, d + grow


def chest_ring(y, grow=0.0, count=28):
    z, w, d = chest(y, grow)
    bend = lambda v: math.copysign(abs(v) ** .8, v)
    return [np.array((w * bend(math.cos(a)), y, z + d * bend(math.sin(a)))) for a in np.linspace(0, 2 * math.pi, count, endpoint=False)]


def on_chest(x, y, off=0.0):
    """A frame on the front of the chest; its x runs to the pilot's left."""
    def point(x, y):
        z, w, d = chest(y)
        return np.array((x, y, z - d * max(1 - abs(x / w) ** 2.5, 0) ** .4))
    across, up = point(x + .004, y) - point(x - .004, y), point(x, y + .006) - point(x, y - .006)
    n = np.cross(up, across)
    f = Frame(point(x, y), n * (-1 if n[2] > 0 else 1))
    return Frame(f.at(0, 0, off), f.n)


def suit():
    s = Shape()
    s.rings([chest_ring(y, -.004) for y in np.linspace(.18, .745, 14)], "-")
    for side in (-1, 1):
        a, e, w = (mirrored(p, side) for p in (SHOULDER, ELBOW, WRIST))
        s.tube([mirrored((.045, .705, -3.846), side), mirrored((.105, .682, -3.850), side), a, a * .5 + e * .5 + (side * .008, 0, .004), e, e * .5 + w * .5, w],
               [.040, .053, .066, .058, .053, .050, .038], "-", 14)
    return s


def suit_held(x, y, z):
    return y < .20 or y > .735 or z < -4.10


def legs():
    s = Shape()
    s.rings([chest_ring(y, .006) for y in np.linspace(.165, .30, 5)], "-")
    for side in (-1, 1):
        h, k, a = (mirrored(p, side) for p in (HIP, KNEE, ANKLE))
        s.tube([h, h * .5 + k * .5 + (side * .006, .004, 0), k, k * .55 + a * .45 + (0, 0, .012), a], [.090, .081, .065, .060, .046], "-", 14)
    return s


def legs_held(x, y, z):
    return z > -3.97 or (y < .02 and z < -4.5)
