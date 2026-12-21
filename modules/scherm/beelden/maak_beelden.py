"""Draws the textures of the scherm theme: parchment, ribbon, bars, little icons.

Run from anywhere:  python3 -I modules/scherm/beelden/maak_beelden.py
Name pictures to draw only those:  ... maak_beelden.py wiel.png
It writes the PNGs next to itself. Godot imports them; thema.tres uses them.
Colours follow the palette in the contract / docs (no pure black or white).
"""

import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))

INK = (43, 33, 24)
PARCH = (232, 220, 192)
PARCH_LIGHT = (244, 236, 214)
PARCH_SHADE = (205, 191, 159)
TIMBER = (122, 86, 56)
TIMBER_SHADE = (90, 61, 40)
TIMBER_LIGHT = (154, 123, 90)
WAX = (200, 55, 45)
WAX_SHADE = (150, 38, 32)
CHEESE = (242, 194, 48)
CHEESE_SHADE = (224, 160, 32)
CHEESE_LIGHT = (255, 224, 122)
AMBER = (255, 184, 74)
COPPER = (190, 120, 60)
COPPER_LIGHT = (226, 170, 96)
IRON = (74, 74, 82)


def noise(w, h, scale, seed):
    """Smooth value noise in 0..1."""
    rng = np.random.default_rng(seed)
    gw, gh = max(2, w // scale + 2), max(2, h // scale + 2)
    grid = rng.random((gh, gw))
    img = Image.fromarray((grid * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(img).astype(np.float32) / 255.0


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


def paper(w, h, base, seed, fibres=True):
    """Parchment fill: blotchy, fibrous, darker towards the edges."""
    n = noise(w, h, 24, seed) * 0.6 + noise(w, h, 6, seed + 1) * 0.4
    fine = np.random.default_rng(seed + 2).random((h, w)) * 0.5
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)).astype(np.float32)
    vign = np.clip(edge / 18.0, 0.0, 1.0)
    shade = 0.80 + 0.14 * n + 0.04 * fine
    shade = shade * (0.84 + 0.16 * vign)
    rgb = np.zeros((h, w, 3), np.float32)
    for i in range(3):
        rgb[..., i] = base[i] * shade
    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))
    if fibres:
        d = ImageDraw.Draw(img)
        rnd = random.Random(seed)
        for _ in range(w * h // 260):
            x, y = rnd.uniform(0, w), rnd.uniform(0, h)
            a = rnd.uniform(-0.4, 0.4)
            ln = rnd.uniform(3, 9)
            c = tuple(int(v * rnd.uniform(0.86, 0.95)) for v in base)
            d.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=c, width=1)
    return img


def framed(w, h, base, seed, border=3, inset=4, amp=0.8, double=False, hatch=True):
    """A parchment sheet with a wobbly ink border and woodcut hatching at its edge."""
    fill = paper(w, h, base, seed)
    mask = Image.new("L", (w, h), 0)
    poly = wobble_rect(w, h, inset, amp, seed)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.paste(fill, (0, 0), mask)
    d = ImageDraw.Draw(out)
    if hatch:
        rnd = random.Random(seed + 9)
        # short diagonal strokes just inside the border, like a woodcut's cut edge
        for x in range(inset + 4, w - inset - 4, 3):
            ln = rnd.uniform(2, 5)
            d.line([(x, h - inset - 3), (x - ln, h - inset - 3 - ln)], fill=INK + (90,), width=1)
        for y in range(inset + 4, h - inset - 4, 3):
            ln = rnd.uniform(2, 5)
            d.line([(w - inset - 3, y), (w - inset - 3 - ln, y + ln)], fill=INK + (90,), width=1)
    d.line(poly + [poly[0]], fill=INK + (255,), width=border, joint="curve")
    if double:
        inner = wobble_rect(w, h, inset + border + 3, amp * 0.6, seed + 3)
        d.line(inner + [inner[0]], fill=INK + (200,), width=1)
    return out


def save(img, name):
    if len(sys.argv) > 1 and name not in sys.argv[1:]:
        return
    img.save(os.path.join(HERE, name))
    print("wrote", name)


def ribbon():
    w, h = 256, 72
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    notch = 18
    top, bot = 8, h - 8
    body = [(0, top), (w - 1, top), (w - 1 - notch, (top + bot) / 2), (w - 1, bot), (0, bot), (notch, (top + bot) / 2)]
    cloth = paper(w, h, WAX, 41, fibres=False)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).polygon(body, fill=255)
    img.paste(cloth, (0, 0), mask)
    # a fold line and a light sheen along the top
    d.line([(notch + 6, top + 6), (w - notch - 6, top + 6)], fill=(222, 100, 80, 160), width=2)
    d.line([(notch + 6, bot - 6), (w - notch - 6, bot - 6)], fill=WAX_SHADE + (200,), width=2)
    d.line(body + [body[0]], fill=INK + (255,), width=3, joint="curve")
    save(img, "lint.png")


def bars():
    w, h = 48, 18
    trough = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(trough)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=4, fill=(58, 44, 32, 235), outline=INK + (255,), width=2)
    d.line([(3, 3), (w - 4, 3)], fill=(30, 22, 16, 200), width=1)
    save(trough, "balk_bak.png")
    for name, base, light in (("balk_vul.png", AMBER, (255, 224, 160)), ("balk_vul_kaas.png", CHEESE, CHEESE_LIGHT),
                              ("balk_vul_ijs.png", (143, 208, 234), (230, 247, 252))):
        fill = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(fill)
        d.rounded_rectangle([2, 2, w - 3, h - 3], radius=3, fill=base + (255,))
        d.line([(4, 4), (w - 5, 4)], fill=light + (255,), width=2)
        for x in range(-h, w, 5):
            d.line([(x, h - 3), (x + 6, 3)], fill=tuple(int(c * 0.86) for c in base) + (150,), width=1)
        save(fill, name)


def icon_cheese():
    s = 64
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # a whole wheel seen from three quarters: side band, top face, a wax stamp
    d.rectangle([5, 26, 59, 44], fill=CHEESE_SHADE)
    d.ellipse([5, 34, 59, 56], fill=CHEESE_SHADE, outline=INK, width=3)
    d.rectangle([7, 26, 57, 45], fill=CHEESE)
    d.line([(5, 26), (5, 45)], fill=INK, width=3)
    d.line([(59, 26), (59, 45)], fill=INK, width=3)
    d.ellipse([5, 14, 59, 38], fill=CHEESE_LIGHT, outline=INK, width=3)
    d.arc([12, 18, 52, 34], 200, 330, fill=(255, 240, 180), width=2)
    d.rounded_rectangle([24, 38, 40, 48], radius=2, fill=WAX, outline=INK, width=2)
    save(img, "kaas.png")


def icon_coin():
    s = 64
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([10, 12, 56, 58], fill=(140, 84, 40), outline=INK, width=3)
    d.ellipse([6, 6, 52, 52], fill=COPPER, outline=INK, width=3)
    d.ellipse([13, 13, 45, 45], outline=(120, 70, 34), width=2)
    d.arc([15, 15, 43, 43], 200, 290, fill=COPPER_LIGHT, width=3)
    # a little "D" stamped in the middle (duit)
    d.line([(24, 20), (24, 38)], fill=INK, width=3)
    d.arc([16, 20, 36, 38], -90, 90, fill=INK, width=3)
    save(img, "duit.png")


def icon_lock():
    s = 64
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.arc([18, 6, 46, 38], 180, 360, fill=INK, width=7)
    d.arc([18, 6, 46, 38], 180, 360, fill=IRON, width=3)
    d.line([(18, 22), (18, 30)], fill=INK, width=7)
    d.line([(46, 22), (46, 30)], fill=INK, width=7)
    d.rounded_rectangle([10, 28, 54, 58], radius=5, fill=TIMBER, outline=INK, width=3)
    d.line([(14, 34), (50, 34)], fill=TIMBER_LIGHT, width=2)
    d.ellipse([28, 38, 36, 46], fill=INK)
    d.polygon([(30, 44), (34, 44), (35, 52), (29, 52)], fill=INK)
    save(img, "slot.png")


def icon_star():
    s = 64
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        r = 28 if i % 2 == 0 else 12
        pts.append((32 + math.cos(a) * r, 33 + math.sin(a) * r))
    d.polygon(pts, fill=AMBER)
    d.line(pts + [pts[0]], fill=INK, width=3, joint="curve")
    save(img, "ster.png")


def seal():
    """A round wax seal: the emblem behind a letter when a picture is missing."""
    s = 128
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rnd = random.Random(7)
    pts = []
    for i in range(36):
        a = i * math.tau / 36
        r = 58 + rnd.uniform(-3, 3)
        pts.append((64 + math.cos(a) * r, 64 + math.sin(a) * r))
    # drawn in light grey so modulate tints it with the class or tower colour
    d.polygon(pts, fill=(230, 230, 230, 255))
    d.line(pts + [pts[0]], fill=INK + (255,), width=4, joint="curve")
    d.ellipse([20, 20, 108, 108], outline=(150, 150, 150, 255), width=3)
    d.arc([26, 26, 102, 102], 200, 300, fill=(255, 255, 255, 200), width=4)
    save(img, "zegel.png")


def wheel():
    """The round sheet of the build wheel: parchment with an inked, wobbly rim."""
    s = 384
    mid = (s - 1) / 2.0
    rnd = random.Random(21)
    fill = np.asarray(paper(s, s, PARCH, 21)).astype(np.float32)
    # darker toward the rim, as the square sheets are toward their edges
    yy, xx = np.mgrid[0:s, 0:s]
    out_of = np.hypot(xx - mid, yy - mid)
    fill *= (0.86 + 0.14 * np.clip((180.0 - out_of) / 26.0, 0.0, 1.0))[..., None]
    sheet = Image.fromarray(np.clip(fill, 0, 255).astype(np.uint8))

    def ring(radius, amp, steps=120):
        return [(mid + math.cos(i * math.tau / steps) * (radius + rnd.uniform(-amp, amp)),
                 mid + math.sin(i * math.tau / steps) * (radius + rnd.uniform(-amp, amp))) for i in range(steps)]

    rim = ring(182, 1.1)
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).polygon(rim, fill=255)
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    img.paste(sheet, (0, 0), mask)
    d = ImageDraw.Draw(img)
    # woodcut hatching just inside the lower right of the rim
    for i in range(150):
        a = math.radians(-35 + i * 1.0)
        r = 176
        x, y = mid + math.cos(a) * r, mid + math.sin(a) * r
        ln = rnd.uniform(3, 7)
        d.line([(x, y), (x - ln, y - ln)], fill=INK + (90,), width=1)
    d.line(rim + [rim[0]], fill=INK + (255,), width=4, joint="curve")
    inner = ring(172, 0.7)
    d.line(inner + [inner[0]], fill=INK + (200,), width=1)
    save(img, "wiel.png")


def main():
    save(framed(128, 128, PARCH, 11, border=3, inset=4), "perkament.png")
    save(framed(128, 128, PARCH_LIGHT, 12, border=4, inset=5, double=True), "perkament_rand.png")
    save(framed(96, 96, PARCH, 13, border=3, inset=3, hatch=False), "knop.png")
    save(framed(96, 96, PARCH_SHADE, 14, border=2, inset=3, hatch=False), "vak.png")
    save(framed(64, 64, PARCH_LIGHT, 15, border=2, inset=2, amp=0.5, hatch=False), "toets.png")
    ribbon()
    bars()
    icon_cheese()
    icon_coin()
    icon_lock()
    icon_star()
    seal()
    wheel()


if __name__ == "__main__":
    main()
