"""What paint.py can put on a vehicle: words, and the marks named here."""
import importlib.util
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

# The F-16AM's lettering. Its painter has the same name as ours, so it is loaded by its place.
_where = importlib.util.spec_from_file_location("f16am_paint", Path(__file__).resolve().parent.parent / "f16am_665/paint.py")
_painter = importlib.util.module_from_spec(_where)
_where.loader.exec_module(_painter)
GLYPHS = _painter.GLYPHS

INK = {"white": (.80, .80, .76), "black": (.07, .07, .07), "yellow": (.72, .58, .14), "red": (.58, .10, .08), "blue": (.15, .25, .5)}
BIG = 384


def words(text, colour):
    """Stencil letters 4 wide and 6 high with a gap between."""
    unit = BIG / 7.2
    wide = int(unit * (len(text) * 5.4 + .6))
    cover = Image.new("L", (wide, BIG))
    draw = ImageDraw.Draw(cover)
    for i, letter in enumerate(text):
        for line in GLYPHS[letter]:
            draw.line([((.6 + i * 5.4 + x + .2) * unit, (6.6 - y) * unit) for x, y in line], fill=255, width=int(unit * 1.0), joint="curve")
    return cover, INK[colour or "white"]


def draw_mark(what, colour=None):
    """Red, green, blue, each times the cover, and the cover."""
    if what == "star":  # Russia's: red, edged in white and thin red
        image = Image.new("RGBA", (BIG, BIG))
        draw = ImageDraw.Draw(image)
        for r, c in ((.98, (178, 30, 32)), (.90, (226, 226, 222)), (.72, (178, 30, 32))):
            pts = []
            for i in range(10):
                t, far = np.pi / 2 + i * np.pi / 5, r if i % 2 == 0 else r * .382
                pts.append((BIG / 2 * (1 + far * np.cos(t)), BIG / 2 * (1.05 - far * np.sin(t))))
            draw.polygon(pts, fill=(*c, 255))
        got = np.asarray(image, np.float32) / 255
        return np.dstack([got[..., :3] * got[..., 3:], got[..., 3]])
    if what in ("triangle", "bar", "square"):  # plain tactical signs
        cover = Image.new("L", (BIG, BIG))
        draw, e = ImageDraw.Draw(cover), BIG * .06
        points = {"triangle": [(BIG / 2, e), (BIG - e, BIG - e), (e, BIG - e)], "bar": [(BIG * .4, e), (BIG * .6, e), (BIG * .6, BIG - e), (BIG * .4, BIG - e)],
                  "square": [(e, e), (BIG - e, e), (BIG - e, BIG - e), (e, BIG - e)]}[what]
        draw.line(points + points[:2], fill=255, width=int(BIG * .07))
        ink = INK[colour or "white"]
    else:
        cover, ink = words(what, colour)
    a = np.asarray(cover, np.float32) / 255
    return np.dstack([a * c for c in ink] + [a])
