"""Paints the cockpit of the F-16AM #665: the faces of all panels in panels.py, the altimeter's digits, and the grain of paint and cloth.

Run by build.py's instructions: uv run --with numpy --with pillow python paint_cockpit.py OUT_FOLDER
Everything is drawn from scratch with our own lettering. The instruments follow the published layout, not a drawing or photo of one.
"""
import math
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import panels
from paint import GLYPHS

FINE = 2  # drawn this many times larger, then brought down for soft edges
PANEL, PLATE, EDGE, INK = (40, 42, 45), (47, 49, 52), (20, 21, 22), (214, 216, 210)
DIAL, GREEN, AMBER, RED, YELLOW = (13, 14, 15), (70, 235, 120), (236, 158, 46), (196, 40, 32), (226, 186, 34)


class Face:
    """One panel's picture, drawn in metres from its middle, with its relief and gloss beside it."""

    def __init__(self, name):
        self.w, self.h, self.controls = panels.PANELS[name]
        _, _, w, h = panels.PLACE[name]
        self.k = panels.SCALE * FINE
        size = (w * FINE, h * FINE)
        self.colour = Image.new("RGB", size, PANEL)
        self.relief, self.gloss = Image.new("L", size, 128), Image.new("L", size, 158)  # gloss holds the roughness
        self.pens = [ImageDraw.Draw(i) for i in (self.colour, self.relief, self.gloss)]

    def at(self, points):
        return [((x + self.w / 2) * self.k, (self.h / 2 - y) * self.k) for x, y in points]

    def shape(self, points, colour, relief=None, rough=None):
        for pen, c in zip(self.pens, (colour, relief, rough)):
            if c is not None:
                pen.polygon(self.at(points), fill=c)

    def rect(self, x, y, w, h, colour, relief=None, rough=None):
        self.shape([(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)], colour, relief, rough)

    def disc(self, x, y, r, colour, relief=None, rough=None):
        (a, b), (c, d) = self.at([(x - r, y + r), (x + r, y - r)])
        for pen, k in zip(self.pens, (colour, relief, rough)):
            if k is not None:
                pen.ellipse((a, b, c, d), fill=k)

    def line(self, points, width, colour, relief=None):
        for pen, c in zip(self.pens, (colour, relief)):
            if c is not None:
                pen.line(self.at(points), fill=c, width=max(1, round(width * self.k)), joint="curve")

    def text(self, words, x, y, high, colour=INK, stroke=.16):
        """Centred on a point."""
        step, w = .785 * high, stroke * high
        x -= (len(words) * step - .165 * high) / 2
        for letter in words:
            for line in GLYPHS[letter]:
                self.line([(x + w / 2 + gx / 4 * (.62 * high - w), y - high / 2 + w / 2 + gy / 6 * (high - w)) for gx, gy in line], w, colour)
            x += step

    def label(self, words, x, y, high=.0030, colour=INK, down=True):
        """A caption that grows away from its control: two lines when it is long."""
        lines = words.split(" ", 1) if len(words) > 6 else [words]
        for i, line in enumerate(lines if down else lines[::-1]):
            self.text(line, x, y + (-1 if down else 1) * i * high * 1.45, high, colour)

    def turn(self, x, y, r, degrees):
        """The point r out from x, y at so many degrees clockwise from the top."""
        a = math.radians(degrees)
        return x + r * math.sin(a), y + r * math.cos(a)

    def tick(self, x, y, r0, r1, degrees, width, colour=INK):
        self.line([self.turn(x, y, r0, degrees), self.turn(x, y, r1, degrees)], width, colour)

    def hand(self, x, y, length, degrees, colour=INK, wide=.0014):
        self.shape([self.turn(x, y, wide, degrees - 90), self.turn(x, y, length, degrees), self.turn(x, y, wide, degrees + 90), self.turn(x, y, wide * 3, degrees + 180)], colour)
        self.disc(x, y, wide * 2, (30, 31, 33))

    def dial(self, x, y, r):
        self.disc(x, y, r + .0045, EDGE)
        self.disc(x, y, r, DIAL, None, 52)


def draw(name):
    f = Face(name)
    for kind, x, y, label, *more in f.controls:
        if kind == "box":
            w, h = more
            f.rect(x, y, w, h, EDGE, 90)
            f.rect(x, y, w - .0016, h - .0016, PLATE, 128)
            f.text(label, x, y + h / 2 - .0052, .0034)
    for kind, x, y, label, *more in f.controls:
        PAINT.get(kind, lambda *a: None)(f, x, y, label, *more)
    return f


def toggle(f, x, y, label):
    f.disc(x, y, .0068, EDGE)
    f.label(label, x, y - .0118)


def guard(f, x, y, label):
    f.rect(x, y, .020, .031, YELLOW)
    for i in range(-3, 4):
        f.shape([(x - .010, y + i * .0056 - .002), (x + .010, y + i * .0056 + .002), (x + .010, y + i * .0056 + .0046), (x - .010, y + i * .0056 + .0006)], EDGE)
    f.label(label, x, y + .0190, down=False)


def knob(f, x, y, label, r):
    for i in range(-3, 4):
        f.tick(x, y, r * 1.2, r * 1.45, i * 40, .0005)
    f.label(label, x, y + r * 1.45 + .0030, .0026 if r < .009 else .0030, down=False)


def key(f, x, y, label):
    f.rect(x, y, .021, .019, (74, 78, 82), None, 120)
    top, _, under = label.partition(" ")
    if under:
        f.text(top, x, y + .0030, .0056)
        f.text(under, x, y - .0048, .0032)
    else:
        f.text(top, x, y, .0062 if len(top) < 3 else .0040)


def round_key(f, x, y, label):
    f.disc(x, y, .0096, (74, 78, 82), None, 120)
    f.text(label, x, y, .0038 if len(label) < 4 else .0033)


def small_key(f, x, y, label):
    f.rect(x, y, .0136, .0136, (84, 88, 93), None, 130)
    if label:
        f.label(label, x, y - .0100, .0026)


def gauge(f, x, y, label, r, numbers, unit, value):
    f.dial(x, y, r)
    at = lambda share: -135 + 270 * share
    for i in range((len(numbers) - 1) * 5 + 1):
        share = i / ((len(numbers) - 1) * 5)
        f.tick(x, y, r * (.80 if i % 5 == 0 else .87), r * .95, at(share), .0007 if i % 5 == 0 else .0004)
    for i, n in enumerate(numbers):
        f.text(str(n), *f.turn(x, y, r * .62, at(i / (len(numbers) - 1))), r * .145)
    f.text(label, x, y + r * .26, r * .13)
    f.text(unit, x, y - r * .74, r * .11)
    f.hand(x, y, r * .82, at(value))


def speed(f, x, y, _, r):
    f.dial(x, y, r)
    for knots in range(0, 851, 20):
        f.tick(x, y, r * (.86 if knots % 100 else .80), r * .97, panels.between(panels.SPEED, knots), .0005 if knots % 100 else .0009)
    for knots in range(100, 801, 100):
        f.text(str(knots // 100), *f.turn(x, y, r * .70, panels.between(panels.SPEED, knots)), .0052)
    f.text("KNOTS", *f.turn(x, y, r * .70, 0), .0028)


def mach_disc(f, x, y, _, r):
    f.rect(x, y, f.w, f.h, DIAL, None, 90)
    for i in range(1, 26):
        f.tick(x, y, r * (.84 if i % 5 else .76), r * .96, panels.between(panels.MACH, i / 10), .0004 if i % 5 else .0007)
    for i in (5, 10, 15, 20, 25):
        f.text(f"{i // 10}.{i % 10}", *f.turn(x, y, r * .57, panels.between(panels.MACH, i / 10)), .0034)
    f.text("MACH", x, y + r * .30, .0030)


def altitude(f, x, y, _, r):
    f.dial(x, y, r)
    for i in range(50):
        f.tick(x, y, r * (.88 if i % 5 else .82), r * .97, i * 7.2, .0005 if i % 5 else .0009)
    for i in range(10):
        f.text(str(i), *f.turn(x, y, r * .70, i * 36), .0058)
    f.rect(x - .0144, y, .0256, .0150, (70, 72, 74))
    f.rect(x - .0144, y, .0240, .0134, (4, 4, 5))
    f.text("ALT", x - .008, y + .0125, .0034)
    f.text("100 FT", x + .010, y - .0125, .0026)
    f.rect(x, y - r * .50, .017, .0060, (60, 62, 64))
    f.text("29.92", x, y - r * .50, .0036)


def ball(f, x, y, _, r):
    f.disc(x, y, r + .0045, EDGE)
    f.disc(x, y, r, DIAL)


def tape(f, x, y, label, w, h):
    f.rect(x, y, w, h, DIAL, None, 60)
    f.text(label, x, y + h / 2 + .0062, .0034)
    aoa = label == "AOA"
    if aoa:
        f.rect(x + w * .36, y + h * .12, w * .20, h * .20, (40, 170, 70))
    for i in range(-5, 6):
        high = y + i * h * .088
        f.line([(x + w * .10, high), (x + w * .45, high)], .0005, INK)
        if i % 2 == 0:
            f.text(str(10 + i if aoa else abs(i) // 2), x - w * .18, high, .0038)
    f.line([(x - w / 2, y), (x + w / 2, y)], .0008, AMBER)


def heading(f, x, y, _, r):
    f.dial(x, y, r)
    for i in range(72):
        f.tick(x, y, r * (.88 if i % 2 else .84), r * .95, i * 5, .0004 if i % 2 else .0007)
    for i, n in enumerate(("N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33")):
        f.text(n, *f.turn(x, y, r * .73, i * 30), .0050)
    f.disc(x, y, r * .56, (24, 25, 27), None, 52)
    f.line([(x, y - r * .5), (x, y - r * .22)], .0010, INK)
    f.shape([(x, y + r * .52), (x - .0028, y + r * .38), (x + .0028, y + r * .38)], INK)
    f.line([(x, y + r * .22), (x, y + r * .4)], .0010, INK)
    f.line([(x + .0015, y - r * .20), (x + .0015, y + r * .20)], .0010, AMBER)
    for i in (-2, -1, 1, 2):
        f.disc(x + i * r * .16, y, .0009, INK)
    # The aeroplane in the middle.
    f.line([(x, y - .006), (x, y + .007)], .0011, INK)
    f.line([(x - .006, y), (x + .006, y)], .0011, INK)
    f.line([(x - .003, y - .005), (x + .003, y - .005)], .0009, INK)


def standby_horizon(f, x, y, _, r):
    f.dial(x, y, r)
    half = [f.turn(x, y, r * .82, a) for a in range(90, 271, 6)]
    f.disc(x, y, r * .82, (96, 120, 140), None, 52)
    f.shape(half, (74, 56, 42))
    for i in (-2, -1, 0, 1, 2):
        wide = r * (.8 if i == 0 else .26 if i % 2 else .4)
        f.line([(x - wide, y + i * r * .22), (x + wide, y + i * r * .22)], .0005, INK)
    f.line([(x - r * .5, y), (x - r * .18, y), (x, y - r * .14), (x + r * .18, y), (x + r * .5, y)], .0010, AMBER)


def scope(f, x, y, _, r):
    f.dial(x, y, r)
    f.disc(x, y, r * .97, (5, 16, 9), None, 40)
    for share in (.90, .55, .20):
        f.pens[0].ellipse([c for p in f.at([(x - r * share, y + r * share), (x + r * share, y - r * share)]) for c in p], outline=(38, 120, 62), width=round(.0005 * f.k))
    for i in range(12):
        f.tick(x, y, r * .82, r * .90, i * 30, .0005, (38, 120, 62))
    f.line([(x - r * .08, y), (x + r * .08, y)], .0005, GREEN)
    f.line([(x, y - r * .08), (x, y + r * .08)], .0005, GREEN)


def counter(f, x, y, label, digits):
    f.rect(x, y, len(digits) * .0072 + .005, .0140, EDGE, 100)
    f.rect(x, y, len(digits) * .0072 + .003, .0120, (6, 6, 7), None, 50)
    f.text(digits, x, y, .0078)
    if label:
        f.text(label, x, y + .0125, .0034)
        f.text("PPH", x, y - .0125, .0030)


def text(f, x, y, lines):
    f.rect(x, y, .106, .033, EDGE, 90)
    f.rect(x, y, .103, .030, (5, 12, 7), None, 45)
    for i, line in enumerate(lines):
        f.text(line, x, y + (1 - i) * .0088, .0054, GREEN)


def screen(f, x, y, _, size):
    f.rect(x, y, size + .012, size + .012, EDGE)


def lamps(f, x, y, title, names):
    across = 3 if title else 2
    w, h = (.0250, .0125) if title else (.0560, .0092)
    rows = math.ceil(len(names) / across)
    for i, n in enumerate(names):
        a, b = x + (i % across - (across - 1) / 2) * w, y + ((rows - 1) / 2 - i // across) * h
        f.rect(a, b, w, h, EDGE, 90)
        f.rect(a, b, w - .0012, h - .0012, (24, 23, 20), 150, 70)
        f.text(n, a, b, .0040, (120, 96, 52) if title or "CAUTION" in n else (132, 58, 46) if "FIRE" in n or "HYD" in n else (120, 96, 52))
    if title:
        f.text(title, x, y + rows * h / 2 + .0042, .0034)


def gear_handle(f, x, y, label):
    f.rect(x, y, .034, .078, EDGE)
    f.rect(x, y, .032, .076, PLATE)
    f.text("UP", x - .0115, y + .030, .0036)
    f.text("DN", x - .0115, y - .026, .0036)
    f.text(label, x, y - .0345, .0036)


def lights3(f, x, y, label):
    f.rect(x, y, .046, .040, EDGE, 100)
    f.rect(x, y, .044, .038, PLATE)
    for dx, dy, n in ((0, .011, "NOSE"), (-.012, -.009, "LEFT"), (.012, -.009, "RIGHT")):
        f.disc(x + dx, y + dy, .0060, EDGE)
        f.disc(x + dx, y + dy, .0048, GREEN, None, 60)
    f.label(label, x, y + .0240, .0030, down=False)


def jettison(f, x, y, label):
    f.disc(x, y, .0190, YELLOW)
    for i in range(12):
        f.shape([f.turn(x, y, r, i * 30 + d) for r, d in ((.0140, 0), (.0192, 0), (.0192, 15), (.0140, 15))], EDGE)
    f.disc(x, y, .0140, EDGE)
    f.label(label, x, y - .0232, .0030)


def indicator(f, x, y, label):
    f.rect(x, y, .022, .015, EDGE, 100)
    f.text("CLOSED", x, y, .0036)
    f.text(label, x, y + .0108, .0030)


def compass(f, x, y, _, r):
    f.dial(x, y, r)
    for i in range(-4, 5):
        f.line([(x + i * r * .2, y - r * .3), (x + i * r * .2, y - r * (.05 if i % 2 else -.02))], .0005, INK)
    for dx, n in ((-.5, "33"), (0, "N"), (.5, "3")):
        f.text(n, x + dx * r, y + r * .22, r * .26)
    f.line([(x, y - r * .7), (x, y + r * .7)], .0006, AMBER)


def clock(f, x, y, _, r):
    f.dial(x, y, r)
    for i in range(60):
        f.tick(x, y, r * (.88 if i % 5 else .82), r * .95, i * 6, .0003 if i % 5 else .0006)
    for i in range(12):
        f.text(str(i or 12), *f.turn(x, y, r * .66, i * 30), r * .17)
    f.hand(x, y, r * .50, 73, wide=.0011)
    f.hand(x, y, r * .76, 156, wide=.0008)


def sphere(f, *_):
    degree = f.h / 180
    f.rect(0, f.h / 4, f.w, f.h / 2, (104, 128, 146), None, 120)
    f.rect(0, -f.h / 4, f.w, f.h / 2, (66, 50, 38), None, 120)
    f.line([(-f.w / 2, 0), (f.w / 2, 0)], .0007, INK)
    for up in [d for d in range(-80, 81, 5) if d]:
        wide = (.0105 if up % 10 == 0 else .0055) / max(.3, math.cos(math.radians(up)))
        f.line([(-wide, up * degree), (wide, up * degree)], .00035, INK)
        if up % 20 == 0:
            for side in (-1, 1):
                f.text(str(abs(up)), side * (wide + .0045), up * degree, .0036)


def handle_text(f, *_):
    f.rect(0, 0, f.w, f.h, YELLOW)
    f.text("PULL TO EJECT", 0, 0, .0052, EDGE)


def under(high):
    return lambda f, x, y, label, *_: f.label(label, x, y - high, .0026) if label else None


PAINT = {"toggle": toggle, "guard": guard, "knob": knob, "key": key, "round_key": round_key, "side_key": small_key, "push": small_key, "gauge": gauge, "speed": speed,
         "mach_disc": mach_disc, "altitude": altitude, "ball": ball, "tape": tape, "heading": heading, "standby_horizon": standby_horizon, "scope": scope, "counter": counter,
         "text": text, "screen": screen, "lamps": lamps, "gear_handle": gear_handle, "lights3": lights3, "jettison": jettison, "indicator": indicator, "compass": compass,
         "clock": clock, "sphere": sphere, "handle_text": handle_text, "wheel": under(.0165), "rocker": under(.0118), "cross": under(.0128),
         "plate": lambda f, x, y, label: f.text(label, x, y, .0034)}


def normal(height, strength, wrap=False):
    """A relief as a normal map, y up."""
    step = (lambda a, axis: (np.roll(a, -1, axis) - np.roll(a, 1, axis)) / 2) if wrap else (lambda a, axis: np.gradient(a, axis=axis))
    n = np.stack([-step(height, 1) * strength, step(height, 0) * strength, np.ones_like(height)], 2)
    return Image.fromarray(np.uint8(np.round((n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5) * 255)))


def smooth_noise(rng, size, blur):
    """Noise that repeats without a seam, from -1 to 1."""
    away = np.fft.fftfreq(size)[:, None] ** 2 + np.fft.fftfreq(size)[None] ** 2
    a = np.fft.ifft2(np.fft.fft2(rng.normal(size=(size, size))) * np.exp(-away * (blur * math.pi) ** 2 * 2)).real
    return a / np.abs(a).max()


def main(out, name="f16am_665", tiles=True):
    """Paints a jet's panels, and the looks that repeat, which all jets share."""
    size = (panels.SHEET, panels.SHEET)
    colour, relief, rough = Image.new("RGB", size, PANEL), Image.new("L", size, 128), Image.new("L", size, 158)
    for panel, (x, y, w, h) in panels.PLACE.items():
        f = draw(panel)
        for sheet, part in ((colour, f.colour), (relief, f.relief), (rough, f.gloss)):
            small = part.resize((w, h), Image.LANCZOS)
            # Its edge pixels run out into the gap, so that no neighbour shows from afar.
            sheet.paste(small.resize((w + 8, h + 8)), (x - 4, y - 4))
            sheet.paste(small, (x, y))
    rng = np.random.default_rng(665)
    # Light wear: hands dull the paint in patches.
    patches = np.tile(smooth_noise(rng, 1024, 14), (4, 4))
    # Hairline scratches, here and there: noise drawn out along two slants.
    noisy = rng.normal(size=(panels.SHEET, panels.SHEET)).astype(np.float32)
    scratches = np.zeros_like(noisy)
    for along, across in ((1, 3), (2, -1)):
        line = sum(np.roll(noisy, (k * along, k * across), (0, 1)) for k in range(24)) / 24 ** .5
        scratches = np.maximum(scratches, np.clip((line - 2.9) / .8, 0, 1) * np.clip(patches * 2 + .3, 0, 1))
    c = np.asarray(colour, np.float32) * (1 + .16 * patches[..., None]) + 46 * scratches[..., None]
    r = np.asarray(rough, np.float32) - 14 + 34 * patches - 30 * scratches
    Image.fromarray(np.uint8(np.clip(c, 0, 255))).save(f"{out}/{name}_cockpit_color.png", optimize=True)
    orm = np.stack([np.full_like(r, 255), np.clip(r, 0, 255), np.zeros_like(r)], 2)
    Image.fromarray(np.uint8(orm)).save(f"{out}/{name}_cockpit_orm.png", optimize=True)
    grain = np.tile(smooth_noise(rng, 1024, 1.3), (4, 4)) * .05 - scratches * .04  # sprayed paint is never quite smooth
    grain *= np.asarray(rough, np.float32) > 130  # but glass is
    normal(np.asarray(relief.filter(ImageFilter.GaussianBlur(.8)), np.float32) / 255 + grain, 5).save(f"{out}/{name}_cockpit_normal.png", optimize=True)
    if not tiles:
        return
    # The drum's strip, 0 to 9 from the top down.
    strip = Image.new("RGB", (192, 2880), (8, 8, 9))
    pen = ImageDraw.Draw(strip)
    for i in range(10):
        for line in GLYPHS[str(i)]:
            pen.line([(46 + gx * 25, i * 288 + 240 - gy * 32) for gx, gy in line], fill=INK, width=30, joint="curve")
    strip.resize((96, 1440), Image.LANCZOS).save(f"{out}/f16am_665_cockpit_digits.png")
    # Two reliefs that repeat: sprayed paint, and woven cloth.
    normal(smooth_noise(rng, 512, 1.2), .22, True).save(f"{out}/f16am_665_cockpit_grain_normal.png")
    y, x = np.mgrid[0:1024, 0:1024] / 1024 * 2 * math.pi * 128
    weave = np.where(np.sin(x / 2) * np.sin(y / 2) > 0, np.abs(np.sin(x / 2)), np.abs(np.sin(y / 2)))
    normal(weave * .22 + smooth_noise(rng, 1024, 30) * 2.5, 1, True).save(f"{out}/f16am_665_cockpit_cloth_normal.png")


if __name__ == "__main__":
    used = {i[0] for _, _, items in panels.PANELS.values() for i in items}
    assert used <= PAINT.keys() | {"box"}, used - PAINT.keys()
    main(sys.argv[1])
