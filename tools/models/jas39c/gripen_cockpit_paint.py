"""Paints the JAS 39C's panels with the F-16AM's brushes. The looks that repeat are the F-16AM's own pictures.

Run by build.py's instructions: uv run --with numpy --with pillow python gripen_cockpit_paint.py OUT_FOLDER
"""
import sys
from pathlib import Path

sys.path[:0] = [str(Path(__file__).resolve().parents[1] / "f16am_665")]
sys.dont_write_bytecode = True

import gripen_panels
import paint_cockpit
from paint import GLYPHS
from paint_cockpit import AMBER, EDGE, INK, PAINT, PLATE, small_key

GLYPHS["+"] = [[(.6, 3), (3.4, 3)], [(2, 1.6), (2, 4.4)]]
GLYPHS[">"] = [[(.6, 1), (3.4, 3), (.6, 5)]]
MENU_RED, RADIO_YELLOW, LIT = (196, 24, 48), (238, 172, 30), (255, 226, 170)


def lines(f, x, y, rows, w, h, back, ink, high, centred=1):
    """A small lit screen with lines of text from the left; the first ones stand in the middle."""
    f.rect(x, y, w + .006, h + .006, EDGE, 90)
    f.rect(x, y, w, h, back, None, 50)
    step = h / len(rows)
    for i, row in enumerate(rows):
        wide = len(row) * .785 * high
        f.text(row, x if i < centred else x - w / 2 + .002 + wide / 2, y + h / 2 - (i + .5) * step, high, ink)


def warnings(f, x, y, names, w, h):
    across, rows = 3, len(names) // 3
    for i, n in enumerate(names):
        a, b = x + (i % across - 1) * w / across, y + ((rows - 1) / 2 - i // across) * h / rows
        f.rect(a, b, w / across, h / rows, EDGE, 90)
        f.rect(a, b, w / across - .0014, h / rows - .0014, (22, 15, 14), 150, 70)
        f.text(n, a, b, .0048, (168, 44, 38) if i % 4 else (150, 104, 40))


def side_key(f, x, y, label):
    small_key(f, x, y, label)
    f.disc(x, y, .0013, LIT)


PAINT |= {"display": lambda f, x, y, _, w, h: f.rect(x, y, w + .012, h + .012, EDGE), "warnings": warnings, "side_key": side_key,
          "menu": lambda f, x, y, rows, w, h: lines(f, x, y, rows, w, h, MENU_RED, LIT, .0062),
          "radio": lambda f, x, y, rows, w, h: lines(f, x, y, rows, w, h, RADIO_YELLOW, EDGE, .0062),
          "bar": lambda f, x, y, _, w, h: f.rect(x, y, w, h, AMBER, 150),
          "slot": lambda f, x, y, _, w, h: (f.rect(x, y, w, h, PLATE, 100), f.rect(x, y, w - .008, h - .014, EDGE, 60), f.text("DTU", x, y - h / 2 - .007, .0036, INK))}

if __name__ == "__main__":
    used = {i[0] for _, _, items in gripen_panels.FACES.values() for i in items}
    assert used <= PAINT.keys() | {"box"}, used - PAINT.keys()
    paint_cockpit.main(sys.argv[1], "jas39c", tiles=False)
