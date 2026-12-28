"""Draws the pictures of the paper look: parchment, ribbon, bars, little icons.

Run from anywhere:  python3 -I sfeer/papier/beelden/maak_beelden.py
Name pictures to draw only those:  ... maak_beelden.py wiel.png
It writes the PNGs next to itself. Godot imports them; ../thema.tres uses them.

The colours are the palette of docs/design.md. Paper is one mix of perkament
and sepia everywhere, so a blotch or a fibre can only be a little darker or
lighter, never another colour. The theme stretches the middle of a sheet up to
ten times (nine-patch), so all that lies there is soft and slow: a detail of
one pixel would show as a block. Ink is drawn SCALE times too large and shrunk,
which gives it smooth edges.
"""

import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
SCALE = 4

INK = (43, 33, 24)
SEPIA = (90, 61, 40)
PARCHMENT = (244, 236, 214)
WAX = (158, 38, 32)
WAX_LIGHT = (190, 74, 60)
WAX_SHADE = (116, 28, 24)
TIMBER = (107, 74, 47)
TIMBER_LIGHT = (154, 123, 90)
GOLD = (242, 194, 48)
GOLD_LIGHT = (255, 224, 122)
AMBER = (255, 184, 74)
COPPER = (190, 120, 60)
COPPER_LIGHT = (226, 170, 96)
IRON = (74, 74, 82)
IRON_LIGHT = (141, 138, 128)
PEAT = (92, 62, 40)
PEAT_LIGHT = (134, 96, 62)
BONE = (226, 214, 184)

# How much sepia is in the paper: a sheet, a framed sheet, a box pressed into it.
# Old paper, read by firelight: a pale sheet would be the brightest thing in a
# dark town and outshine every lamp.
SHEET = 0.3
SHEET_LIGHT = 0.22
SHEET_DARK = 0.42


class Pen:
    """ImageDraw on a sheet SCALE times too large; picture() shrinks it."""

    def __init__(self, w, h):
        self.size = (w, h)
        self.image = Image.new("RGBA", (w * SCALE, h * SCALE), (0, 0, 0, 0))
        self._draw = ImageDraw.Draw(self.image)

    def __getattr__(self, name):
        shape = getattr(self._draw, name)

        def scaled(points, *args, **kwargs):
            # A whole coordinate is the middle of a pixel, as ImageDraw has it.
            if isinstance(points[0], tuple):
                points = [tuple((v + 0.5) * SCALE for v in point) for point in points]
            else:
                points = [(v + 0.5) * SCALE for v in points]
            for key in ("width", "radius"):
                if key in kwargs:
                    kwargs[key] = round(kwargs[key] * SCALE)
            shape(points, *args, **kwargs)

        return scaled

    def lay(self, other):
        """Puts another pen's drawing on top, see-through where that is."""
        self.image.alpha_composite(other.image)

    def picture(self):
        return self.image.resize(self.size, Image.LANCZOS)


def smooth(field, sigma):
    """Gaussian blur that wraps around, so a field without edges stays so."""
    h, w = field.shape
    fy, fx = np.fft.fftfreq(h)[:, None], np.fft.rfftfreq(w)[None, :]
    kernel = np.exp(-2.0 * (math.pi * sigma) ** 2 * (fx ** 2 + fy ** 2))
    return np.fft.irfft2(np.fft.rfft2(field) * kernel, s=(h, w))


def mottle(w, h, sigma, seed):
    """Slow blotches around 0, mostly within -1..1."""
    field = smooth(np.random.default_rng(seed).standard_normal((h, w)), sigma)
    return np.clip((field - field.mean()) / (field.std() * 2.0), -1.0, 1.0)


def mix(a, b, amount):
    """From colour a to colour b; amount may be a field."""
    amount = np.clip(np.asarray(amount, np.float64), 0.0, 1.0)[..., None]
    return np.asarray(a) * (1.0 - amount) + np.asarray(b) * amount


def fibres(w, h, seed):
    """Soft strands in the pulp, 0..1."""
    strands = Image.new("L", (w * SCALE, h * SCALE), 0)
    d = ImageDraw.Draw(strands)
    rnd = random.Random(seed)
    for _ in range(w * h // 420):
        x, y, a, ln = rnd.uniform(0, w), rnd.uniform(0, h), rnd.uniform(-0.6, 0.6), rnd.uniform(5, 14)
        d.line([(x * SCALE, y * SCALE), ((x + math.cos(a) * ln) * SCALE, (y + math.sin(a) * ln) * SCALE)],
               fill=int(255 * rnd.uniform(0.4, 1.0)), width=SCALE)
    field = np.asarray(strands.resize((w, h), Image.BOX)).astype(np.float64) / 255.0
    return smooth(field, 1.3)


def paper(w, h, sepia, seed):
    """Parchment: slow blotches, faint fibres, a little darker towards the edges."""
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)) / 18.0
    edge = 1.0 - np.clip(edge, 0.0, 1.0)
    amount = sepia + 0.045 * mottle(w, h, 13.0, seed) + 0.018 * mottle(w, h, 6.0, seed + 1)
    amount += 0.09 * edge * edge * (3.0 - 2.0 * edge) + 0.05 * fibres(w, h, seed + 2)
    return as_image(mix(PARCHMENT, SEPIA, amount))


def as_image(rgb):
    return Image.fromarray(np.clip(np.rint(rgb), 0, 255).astype(np.uint8))


def fill_with(pen, sheet, outline):
    """Cuts a sheet to an outline and lays it on the pen's drawing."""
    cut = Pen(*pen.size)
    cut.polygon(outline, fill=(255, 255, 255, 255))
    large = sheet.convert("RGBA").resize(pen.image.size, Image.BICUBIC)
    large.putalpha(cut.image.getchannel("A"))
    pen.image.alpha_composite(large)


def wobble_rect(w, h, inset, amp, seed, step=6):
    """A closed polygon roughly along a rectangle, a little hand-drawn."""
    rnd = random.Random(seed)
    pts = []
    x0, y0, x1, y1 = inset, inset, w - 1 - inset, h - 1 - inset
    for x in range(int(x0), int(x1), step):
        pts.append((x, y0 + rnd.uniform(-amp, amp)))
    for y in range(int(y0), int(y1), step):
        pts.append((x1 + rnd.uniform(-amp, amp), y))
    for x in range(int(x1), int(x0), -step):
        pts.append((x, y1 + rnd.uniform(-amp, amp)))
    for y in range(int(y1), int(y0), -step):
        pts.append((x0 + rnd.uniform(-amp, amp), y))
    return pts


def framed(w, h, sepia, seed, border=3, inset=4, amp=0.8, double=False, hatch=True):
    """A parchment sheet with a wobbly ink border and woodcut hatching at its edge."""
    d = Pen(w, h)
    poly = wobble_rect(w, h, inset, amp, seed)
    fill_with(d, paper(w, h, sepia, seed), poly)
    if hatch:
        cuts = Pen(w, h)
        rnd = random.Random(seed + 9)
        # short diagonal strokes just inside the border, like a woodcut's cut edge
        for x in range(inset + 4, w - inset - 4, 3):
            ln = rnd.uniform(2, 5)
            cuts.line([(x, h - inset - 3), (x - ln, h - inset - 3 - ln)], fill=INK + (130,), width=1)
        for y in range(inset + 4, h - inset - 4, 3):
            ln = rnd.uniform(2, 5)
            cuts.line([(w - inset - 3, y), (w - inset - 3 - ln, y + ln)], fill=INK + (130,), width=1)
        d.lay(cuts)
    d.line(poly + poly[:2], fill=INK + (255,), width=border, joint="curve")
    if double:
        line = Pen(w, h)
        inner = wobble_rect(w, h, inset + border + 3, amp * 0.6, seed + 3)
        line.line(inner + inner[:2], fill=INK + (200,), width=1, joint="curve")
        d.lay(line)
    return d.picture()


def save(img, name):
    if len(sys.argv) > 1 and name not in sys.argv[1:]:
        return
    img.save(os.path.join(HERE, name))
    print("wrote", name)


def ribbon():
    w, h = 256, 72
    d = Pen(w, h)
    notch = 18
    top, bot = 8, h - 8
    body = [(0, top), (w - 1, top), (w - 1 - notch, (top + bot) / 2), (w - 1, bot), (0, bot), (notch, (top + bot) / 2)]
    # The theme repeats what lies between the two ends (40 px each): blotches
    # that go around in that width show no seam.
    around = w - 2 * 40
    blotches = np.take(mottle(around, h, 9.0, 41), np.arange(w) - 40, axis=1, mode="wrap")
    fill_with(d, as_image(mix(WAX, WAX_SHADE, 0.3 + 0.3 * blotches)), body)
    # a fold line and a light sheen along the top
    folds = Pen(w, h)
    folds.line([(notch + 6, top + 6), (w - notch - 6, top + 6)], fill=WAX_LIGHT + (160,), width=2)
    folds.line([(notch + 6, bot - 6), (w - notch - 6, bot - 6)], fill=WAX_SHADE + (200,), width=2)
    d.lay(folds)
    d.line(body + body[:2], fill=INK + (255,), width=3, joint="curve")
    save(d.picture(), "lint.png")


def bars():
    w, h = 48, 18
    d = Pen(w, h)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=4, fill=(58, 44, 32, 235), outline=INK + (255,), width=2)
    d.line([(3, 3), (w - 4, 3)], fill=(30, 22, 16, 200), width=1)
    save(d.picture(), "balk_bak.png")
    for name, base, light in (("balk_vul.png", AMBER, (255, 224, 160)), ("balk_vul_goud.png", GOLD, GOLD_LIGHT),
                              ("balk_vul_ijs.png", (143, 208, 234), (230, 247, 252))):
        d = Pen(w, h)
        d.rounded_rectangle([2, 2, w - 3, h - 3], radius=3, fill=base + (255,))
        d.line([(4, 4), (w - 5, 4)], fill=light + (255,), width=2)
        cuts = Pen(w, h)
        for x in range(-h, w, 5):
            cuts.line([(x, h - 3), (x + 6, 3)], fill=tuple(int(c * 0.86) for c in base) + (150,), width=1)
        # the strokes stay inside the bar
        cuts.image.putalpha(ImageChops.multiply(cuts.image.getchannel("A"), d.image.getchannel("A")))
        d.lay(cuts)
        save(d.picture(), name)


def icon_barrel():
    """What the korps brings along and calls army supplies."""
    s = 64
    d = Pen(s, s)
    side = [(16, 8), (48, 8), (54, 20), (56, 32), (54, 44), (48, 56), (16, 56), (10, 44), (8, 32), (10, 20)]
    d.polygon(side, fill=TIMBER)
    d.polygon([(16, 8), (26, 8), (22, 32), (26, 56), (16, 56), (10, 44), (8, 32), (10, 20)], fill=TIMBER_LIGHT)
    for x0, x1 in ((26, 22), (38, 42)):
        d.line([(x0, 9), (x1, 32), (x0, 55)], fill=INK, width=1, joint="curve")
    for y, half in ((15, 20), (49, 20)):
        d.line([(32 - half, y), (32 + half, y)], fill=INK, width=7)
        d.line([(32 - half, y), (32 + half, y)], fill=IRON_LIGHT, width=3)
    d.line(side + side[:2], fill=INK, width=3, joint="curve")
    d.ellipse([27, 27, 37, 37], fill=AMBER, outline=INK, width=2)
    save(d.picture(), "vat.png")


def icon_lantern():
    s = 64
    d = Pen(s, s)
    d.arc([24, 2, 40, 18], 180, 360, fill=INK, width=3)
    d.polygon([(32, 6), (48, 19), (16, 19)], fill=IRON, outline=INK)
    d.rectangle([18, 19, 46, 51], fill=AMBER, outline=INK, width=3)
    d.polygon([(32, 24), (39, 38), (36, 46), (28, 46), (25, 38)], fill=GOLD_LIGHT)
    d.line([(32, 20), (32, 26)], fill=INK, width=2)
    d.line([(18, 35), (46, 35)], fill=INK, width=2)
    d.rounded_rectangle([13, 50, 51, 58], radius=2, fill=IRON, outline=INK, width=3)
    save(d.picture(), "lantaarn.png")


def icon_villager():
    """A head in a hood, seen from the front."""
    s = 64
    d = Pen(s, s)
    d.polygon([(8, 60), (12, 44), (24, 38), (40, 38), (52, 44), (56, 60)], fill=(96, 84, 66), outline=INK)
    d.line([(8, 60), (12, 44), (24, 38), (40, 38), (52, 44), (56, 60)], fill=INK, width=3, joint="curve")
    d.polygon([(32, 3), (47, 13), (50, 32), (44, 45), (20, 45), (14, 32), (17, 13)], fill=WAX_SHADE)
    d.line([(32, 3), (47, 13), (50, 32), (44, 45), (20, 45), (14, 32), (17, 13), (32, 3), (47, 13)],
           fill=INK, width=3, joint="curve")
    d.ellipse([21, 15, 43, 43], fill=(222, 176, 136), outline=INK, width=2)
    d.line([(26, 28), (28, 28)], fill=INK, width=3)
    d.line([(36, 28), (38, 28)], fill=INK, width=3)
    d.line([(29, 37), (35, 37)], fill=INK, width=2)
    save(d.picture(), "dorpeling.png")


def icon_skull():
    """A nest of spirits, for the count of what still stands."""
    s = 64
    d = Pen(s, s)
    d.rounded_rectangle([20, 38, 44, 56], radius=4, fill=BONE, outline=INK, width=3)
    d.ellipse([9, 6, 55, 46], fill=BONE, outline=INK, width=3)
    d.rectangle([23, 38, 41, 44], fill=BONE)
    d.ellipse([16, 21, 29, 35], fill=INK)
    d.ellipse([35, 21, 48, 35], fill=INK)
    d.polygon([(32, 33), (36, 41), (28, 41)], fill=INK)
    for x in (28, 36):
        d.line([(x, 46), (x, 54)], fill=INK, width=2)
    save(d.picture(), "schedel.png")


def icon_quill():
    """The pen of the korps's notulist: where the point of the agenda is."""
    s = 64
    d = Pen(s, s)
    vane = [(54, 5), (58, 14), (52, 30), (38, 44), (24, 50), (20, 46), (24, 32), (36, 16)]
    d.polygon(vane, fill=BONE)
    d.line(vane + vane[:2], fill=INK, width=3, joint="curve")
    d.line([(54, 6), (30, 38), (10, 60)], fill=INK, width=3, joint="curve")
    for a, b in (((44, 20), (52, 24)), ((38, 28), (46, 33)), ((32, 36), (37, 42))):
        d.line([a, b], fill=INK, width=2)
    save(d.picture(), "veer.png")


def icon_moon():
    """Over a tower whose spirit has been sung to sleep."""
    s = 64
    d = Pen(s, s)
    outer = [(34 + math.cos(math.radians(a)) * 25, 32 + math.sin(math.radians(a)) * 25) for a in range(50, 311, 10)]
    inner = [(44 + math.cos(math.radians(a)) * 19, 32 + math.sin(math.radians(a)) * 19) for a in range(300, 59, -10)]
    d.polygon(outer + inner, fill=(200, 212, 226))
    d.line(outer + inner + outer[:2], fill=INK, width=3, joint="curve")
    save(d.picture(), "slaap.png")


def icons_stof():
    """What towers eat: a rough iron ball, a cut turf, a lump of amber."""
    s = 64
    d = Pen(s, s)
    d.ellipse([8, 8, 56, 56], fill=IRON, outline=INK, width=3)
    d.arc([15, 14, 45, 44], 180, 280, fill=IRON_LIGHT, width=5)
    for x, y, r in ((39, 41, 4), (27, 46, 2), (44, 27, 3), (24, 33, 2)):
        d.ellipse([x - r, y - r, x + r, y + r], fill=INK)
    save(d.picture(), "stof_ijzer.png")

    d = Pen(s, s)
    d.polygon([(6, 28), (38, 14), (58, 24), (26, 40)], fill=PEAT_LIGHT)
    d.polygon([(6, 28), (26, 40), (26, 56), (6, 44)], fill=PEAT)
    d.polygon([(26, 40), (58, 24), (58, 40), (26, 56)], fill=(70, 46, 30))
    edge = [(6, 28), (38, 14), (58, 24), (58, 40), (26, 56), (6, 44)]
    d.line(edge + edge[:2], fill=INK, width=3, joint="curve")
    d.line([(6, 28), (26, 40), (58, 24)], fill=INK, width=2, joint="curve")
    d.line([(26, 40), (26, 56)], fill=INK, width=2)
    for x, y in ((14, 38), (18, 46), (34, 46), (44, 38), (50, 34)):
        d.line([(x, y), (x + 5, y - 2)], fill=PEAT_LIGHT, width=2)
    save(d.picture(), "stof_turf.png")

    d = Pen(s, s)
    lump = [(30, 5), (46, 12), (57, 28), (52, 46), (36, 58), (18, 54), (7, 38), (12, 18)]
    d.polygon(lump, fill=(214, 128, 36))
    d.polygon([(30, 5), (46, 12), (38, 26), (22, 24), (12, 18)], fill=GOLD_LIGHT)
    d.polygon([(38, 26), (46, 12), (57, 28), (52, 46), (40, 42)], fill=AMBER)
    d.line([(12, 18), (22, 24), (38, 26), (46, 12)], fill=(150, 84, 24), width=2, joint="curve")
    d.line([(38, 26), (40, 42), (52, 46)], fill=(150, 84, 24), width=2, joint="curve")
    d.line([(22, 24), (18, 40), (36, 58)], fill=(150, 84, 24), width=2, joint="curve")
    d.line([(27, 34), (31, 40)], fill=INK, width=3)
    d.line([(27, 40), (31, 34)], fill=INK, width=2)
    d.line(lump + lump[:2], fill=INK, width=3, joint="curve")
    save(d.picture(), "stof_barnsteen.png")


def icon_coin():
    s = 64
    d = Pen(s, s)
    d.ellipse([10, 12, 56, 58], fill=(140, 84, 40), outline=INK, width=3)
    d.ellipse([6, 6, 52, 52], fill=COPPER, outline=INK, width=3)
    d.ellipse([13, 13, 45, 45], outline=(120, 70, 34), width=2)
    d.arc([15, 15, 43, 43], 200, 290, fill=COPPER_LIGHT, width=3)
    # a little "D" stamped in the middle (duit)
    d.line([(24, 20), (24, 38)], fill=INK, width=3)
    d.arc([16, 20, 36, 38], -90, 90, fill=INK, width=3)
    save(d.picture(), "duit.png")


def icon_lock():
    s = 64
    d = Pen(s, s)
    d.arc([18, 6, 46, 38], 180, 360, fill=INK, width=7)
    d.arc([18, 6, 46, 38], 180, 360, fill=IRON, width=3)
    d.line([(18, 22), (18, 30)], fill=INK, width=7)
    d.line([(46, 22), (46, 30)], fill=INK, width=7)
    d.rounded_rectangle([10, 28, 54, 58], radius=5, fill=TIMBER, outline=INK, width=3)
    d.line([(14, 34), (50, 34)], fill=TIMBER_LIGHT, width=2)
    d.ellipse([28, 38, 36, 46], fill=INK)
    d.polygon([(30, 44), (34, 44), (35, 52), (29, 52)], fill=INK)
    save(d.picture(), "slot.png")


def icon_star():
    s = 64
    d = Pen(s, s)
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        r = 28 if i % 2 == 0 else 12
        pts.append((32 + math.cos(a) * r, 33 + math.sin(a) * r))
    d.polygon(pts, fill=AMBER)
    d.line(pts + pts[:2], fill=INK, width=3, joint="curve")
    save(d.picture(), "ster.png")


def seal():
    """A round wax seal: the emblem behind a letter when a picture is missing."""
    s = 128
    d = Pen(s, s)
    rnd = random.Random(7)
    pts = []
    for i in range(36):
        a = i * math.tau / 36
        r = 58 + rnd.uniform(-3, 3)
        pts.append((64 + math.cos(a) * r, 64 + math.sin(a) * r))
    # drawn in light grey so modulate tints it with the class or tower colour
    d.polygon(pts, fill=(230, 230, 230, 255))
    d.line(pts + pts[:2], fill=INK + (255,), width=4, joint="curve")
    d.ellipse([20, 20, 108, 108], outline=(150, 150, 150, 255), width=3)
    d.arc([26, 26, 102, 102], 200, 300, fill=(250, 250, 250), width=4)
    save(d.picture(), "zegel.png")


def wheel():
    """The round sheet of the build wheel: parchment with an inked, wobbly rim."""
    s = 384
    mid = (s - 1) / 2.0
    rnd = random.Random(21)
    # darker toward the rim, as the square sheets are toward their edges
    yy, xx = np.mgrid[0:s, 0:s]
    rim_shade = np.clip((np.hypot(xx - mid, yy - mid) - 154.0) / 26.0, 0.0, 1.0)
    amount = SHEET + 0.045 * mottle(s, s, 26.0, 21) + 0.02 * mottle(s, s, 10.0, 22)
    amount += 0.09 * rim_shade * rim_shade * (3.0 - 2.0 * rim_shade) + 0.05 * fibres(s, s, 23)

    def ring(radius, amp, steps=120):
        return [(mid + math.cos(i * math.tau / steps) * (radius + rnd.uniform(-amp, amp)),
                 mid + math.sin(i * math.tau / steps) * (radius + rnd.uniform(-amp, amp))) for i in range(steps)]

    d = Pen(s, s)
    rim = ring(182, 1.1)
    fill_with(d, as_image(mix(PARCHMENT, SEPIA, amount)), rim)
    cuts = Pen(s, s)
    # woodcut hatching just inside the lower right of the rim
    for i in range(150):
        a = math.radians(-35 + i * 1.0)
        r = 176
        x, y = mid + math.cos(a) * r, mid + math.sin(a) * r
        ln = rnd.uniform(3, 7)
        cuts.line([(x, y), (x - ln, y - ln)], fill=INK + (130,), width=1)
    inner = ring(172, 0.7)
    cuts.line(inner + inner[:2], fill=INK + (200,), width=1, joint="curve")
    d.lay(cuts)
    d.line(rim + rim[:2], fill=INK + (255,), width=4, joint="curve")
    save(d.picture(), "wiel.png")


def main():
    save(framed(128, 128, SHEET, 11, border=3, inset=4), "perkament.png")
    save(framed(128, 128, SHEET_LIGHT, 12, border=4, inset=5, double=True), "perkament_rand.png")
    save(framed(96, 96, SHEET, 13, border=3, inset=3, hatch=False), "knop.png")
    save(framed(96, 96, SHEET_DARK, 14, border=2, inset=3, hatch=False), "vak.png")
    save(framed(64, 64, SHEET_LIGHT, 15, border=2, inset=2, amp=0.5, hatch=False), "toets.png")
    ribbon()
    bars()
    icon_barrel()
    icon_lantern()
    icon_villager()
    icon_skull()
    icon_moon()
    icon_quill()
    icons_stof()
    icon_coin()
    icon_lock()
    icon_star()
    seal()
    wheel()


if __name__ == "__main__":
    main()
