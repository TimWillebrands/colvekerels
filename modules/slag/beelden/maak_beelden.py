"""Draws the pictures of the strokes, for the hand panel.

Run from anywhere:  python3 -I modules/slag/beelden/maak_beelden.py
It writes the PNGs next to itself; Godot imports them and each stroke in
slag.tscn names its own under `icon`. Ink on nothing, in the colours of the
scherm theme (sfeer/papier/beelden/maak_beelden.py): the panel is parchment.
"""

import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))

INK = (43, 33, 24, 255)
BALL = (244, 236, 214, 255)
BALL_SHADE = (205, 191, 159, 255)
WAX = (200, 55, 45, 255)
AMBER = (255, 184, 74, 255)
CHEESE = (242, 194, 48, 255)
GRASS = (110, 132, 74, 255)

SIZE = 128
FINE = 4  # drawn this many times as large, then scaled down, for smooth ink


def sheet():
    img = Image.new("RGBA", (SIZE * FINE, SIZE * FINE), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def at(points):
    return [(x * FINE, y * FINE) for x, y in points]


def box(x0, y0, x1, y1):
    return [x0 * FINE, y0 * FINE, x1 * FINE, y1 * FINE]


def line(d, points, colour=INK, width=4.0):
    d.line(at(points), fill=colour, width=round(width * FINE), joint="curve")
    r = width / 2
    for x, y in (points[0], points[-1]):
        d.ellipse(box(x - r, y - r, x + r, y + r), fill=colour)


def dots(d, points, colour=INK, r=2.4):
    for x, y in points:
        d.ellipse(box(x - r, y - r, x + r, y + r), fill=colour)


def ball(d, x, y, r=13.0, fill=BALL):
    d.ellipse(box(x - r, y - r, x + r, y + r), fill=INK)
    d.ellipse(box(x - r + 3, y - r + 3, x + r - 3, y + r - 3), fill=fill)
    if fill == BALL:
        d.chord(box(x - r + 3, y - r + 3, x + r - 3, y + r - 3), 15, 165, fill=BALL_SHADE)


def ground(d, y, x0=10, x1=118):
    line(d, [(x0, y), (x1, y)], GRASS, 5)


def save(img, name):
    img.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(HERE, name))
    print("wrote", name)


def drijf():
    """The drive: one flat line, a long way, to one mark."""
    img, d = sheet()
    ground(d, 112)
    # the mark it is meant for, far off
    d.ellipse(box(84, 16, 120, 52), outline=INK, width=4 * FINE)
    line(d, [(102, 10), (102, 24)], INK, 4)
    line(d, [(102, 44), (102, 58)], INK, 4)
    line(d, [(78, 34), (92, 34)], INK, 4)
    line(d, [(112, 34), (126, 34)], INK, 4)
    d.ellipse(box(98, 30, 106, 38), fill=WAX)
    # the flight: straight, with the wind it leaves
    line(d, [(12, 96), (58, 62)], INK, 4)
    line(d, [(10, 80), (38, 59)], INK, 3)
    line(d, [(32, 100), (60, 79)], INK, 3)
    ball(d, 68, 55)
    save(img, "slag_drijf.png")


def boog():
    """The lob: high over, and a bang where it comes down."""
    img, d = sheet()
    ground(d, 112)
    arc = []
    for i in range(9):
        t = i / 10.0
        arc.append((14 + t * 92, 104 - math.sin(t * math.pi) * 84))
    dots(d, arc[:7], INK, 3.0)
    ball(d, 68, 22)
    # the bang
    cx, cy = 100, 96
    burst = []
    for i in range(16):
        a = -math.pi / 2 + i * math.tau / 16
        r = 25 if i % 2 == 0 else 12
        burst.append((cx + math.cos(a) * r, cy + math.sin(a) * r * 0.86))
    d.polygon(at(burst), fill=AMBER)
    line(d, burst + [burst[0]], INK, 3.5)
    d.ellipse(box(cx - 6, cy - 5, cx + 6, cy + 5), fill=WAX)
    save(img, "slag_boog.png")


def rol():
    """The roll: along the ground, hotter the further it gets."""
    img, d = sheet()
    ground(d, 108)
    # where it has been: cold, then coloured, then glowing
    for x, colour, r in [(16, INK, 2.6), (30, INK, 3.0), (45, CHEESE, 3.8), (60, AMBER, 4.6)]:
        dots(d, [(x, 100)], colour, r)
    # the fire it drags along
    flame = [(72, 100), (56, 86), (66, 84), (50, 66), (68, 70), (62, 50), (80, 62), (94, 58)]
    d.polygon(at(flame + [(98, 100)]), fill=AMBER)
    line(d, flame, INK, 3.5)
    inner = [(80, 98), (70, 86), (78, 86), (72, 72), (86, 80)]
    d.polygon(at(inner + [(94, 98)]), fill=WAX)
    ball(d, 94, 84, 17.0, CHEESE)
    d.arc(box(84, 74, 104, 94), 200, 290, fill=BALL, width=3 * FINE)
    save(img, "slag_rol.png")


def ratel():
    """The rattle: a stream of small ones, not all of them straight."""
    img, d = sheet()
    ground(d, 112)
    for x0, y0, x1, y1 in [(12, 78, 34, 72), (10, 92, 30, 89), (40, 64, 56, 58), (66, 88, 80, 88)]:
        line(d, [(x0, y0), (x1, y1)], INK, 3)
    for x, y in [(46, 70), (42, 90), (70, 52), (92, 88), (84, 68), (110, 34)]:
        ball(d, x, y, 9.0)
    save(img, "slag_ratel.png")


if __name__ == "__main__":
    drijf()
    boog()
    rol()
    ratel()
