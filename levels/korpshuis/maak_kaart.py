#!/usr/bin/env python3
"""Ages docs/wereld/gouwen.jpg into levels/korpshuis/kaart.png, the map on the
map table: fewer colours, sallow, stained, with a torn rim. Needs Pillow.

    python3 levels/korpshuis/maak_kaart.py
"""
import math, random
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

HERE = Path(__file__).resolve().parent
SIZE = 768
r = random.Random(1038)
sheet = Image.open(HERE.parent.parent / "docs/wereld/gouwen.jpg").convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
sheet = ImageEnhance.Color(sheet).enhance(0.55)
sheet = ImageEnhance.Contrast(sheet).enhance(1.15)
sheet = ImageChops.multiply(sheet, Image.new("RGB", sheet.size, "#e4cfa0"))   # perkament, sallow
stains = Image.new("L", sheet.size, 255)
pen = ImageDraw.Draw(stains)
for _ in range(16):
    x, y, d = r.randrange(SIZE), r.randrange(SIZE), r.randrange(30, 150)
    pen.ellipse((x - d, y - d * .8, x + d, y + d * .8), fill=r.randrange(195, 235))
for x, y, d in ((600, 560, 46), (150, 330, 42)):   # a tankard stood here
    pen.ellipse((x - d, y - d, x + d, y + d), outline=130, width=6)
for at in (SIZE // 3, 2 * SIZE // 3):
    pen.line((at, 0, at + 3, SIZE), fill=165, width=3); pen.line((0, at, SIZE, at - 3), fill=165, width=3)
stains = stains.filter(ImageFilter.GaussianBlur(3))
sheet = ImageChops.multiply(sheet, Image.merge("RGB", (stains, stains.point(lambda v: int(v * .97)), stains.point(lambda v: int(v * .9)))))
sheet = sheet.quantize(48, dither=Image.Dither.NONE).convert("RGBA")
rim, at = [], 0
for side in range(4):
    for step in range(48):
        t, inward = step / 48 * SIZE, r.randrange(2, 13) + (r.randrange(8, 26) if r.random() < .06 else 0)
        rim.append(((t, inward), (SIZE - inward, t), (SIZE - t, SIZE - inward), (inward, SIZE - t))[side])
torn = Image.new("L", sheet.size, 0)
ImageDraw.Draw(torn).polygon(rim, fill=255)
sheet.putalpha(torn)
sheet.save(HERE / "kaart.png", optimize=True)
print("-> levels/korpshuis/kaart.png")
