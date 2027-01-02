"""Draws assets/models/stencils.png: each text of STENCILS in build.gd on a row of its own, white on nothing, a little worn.

Run: uv run --with numpy --with pillow python tools/models/paint_stencils.py
"""
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / "assets"
SIZE = 2048

source = (HERE / "build.gd").read_text(encoding="utf8")
texts = re.findall(r'"([^"]+)"', re.search(r"STENCILS: PackedStringArray = \[(.*?)\]\n", source, re.S)[1])
rows, letter = int(re.search(r"ROWS := (\d+)", source)[1]), float(re.search(r"LETTER := ([\d.]+)", source)[1])
row = SIZE // rows
font = ImageFont.truetype(str(ASSETS / "fonts/ShareTechMono-Regular.ttf"), 1000)
font = font.font_variant(size=row * letter * 1000 / font.getlength("M"))
ink = Image.new("L", (SIZE, SIZE))
for i, text in enumerate(texts):
    assert font.getlength(text) < SIZE and i < rows, text
    ImageDraw.Draw(ink).text((0, (i + .5) * row), text, font=font, fill=255, anchor="lm")
worn = np.random.default_rng(7).random((SIZE // 6, SIZE // 6), np.float32)
worn = np.asarray(Image.fromarray(worn).resize((SIZE, SIZE), Image.BICUBIC))
alpha = (np.asarray(ink, np.float32) * np.clip((worn - .02) / .18, 0, 1)).astype(np.uint8)
Image.merge("RGBA", [Image.new("L", (SIZE, SIZE), 255)] * 3 + [Image.fromarray(alpha)]).save(ASSETS / "models/stencils.png")
print(f"wrote {len(texts)} stencils")
