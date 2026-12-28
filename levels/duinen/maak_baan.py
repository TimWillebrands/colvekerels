#!/usr/bin/env python3
"""Wrote the first levels/duinen.tscn. Running this again OVERWRITES every edit
made to the scene in the editor. Kept as a record
of the layout and for a full re-layout only:

    GODOT=godot python3 levels/duinen/maak_baan.py

De Duinen van Kinhem, seen from above (x to the east, z to the south, 144 x 124 m):

  sea  | nest 3 \\   the high dunes      nest 1      pine wood
       |         \\  (ridge, surf on its  \\          (Uitkijkduin)
  beach|  camp    \\  south side)          \\____
       |  WRECK ----\\_____________________ ____\\====  THE WAGON
       |  (heart)     middle ridge             /
  amber|        \\____ (surf on its south) ____/  iron
       |  nest 2 ____/  wet valley, peat

An attack: three roads run from the nests to the wagon and join late. Each nest
can be reached along its road, slow and in sight, and from a ridge: climb the
gentle side, surf the steep one. The heart lies in a bowl round the wreck.

It is where players learn the game, on a bright morning. The places the agenda
speaks of are the Agendaplek markers; six nekkers sleep on the road (Slaper).
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bouwkist import Kist, col, f, v2, xform

k = Kist("Duinen", "duinen", 1038)
k.node("Licht", None, ".", instance="res://sfeer/zeeochtend.tscn")

# ================================================================ the land
L = k.group("Land")
ADD, HIGHEST, LEVEL = 0, 1, 2
k.node("Golving", "Path3D", L, {"transform": xform(0, 0, 0), "meets": ADD, "radius": "200.0", "height": 1.3, "wave": 24.0, "sand": 0.0}, "golving")
# The wet valley: a long shallow hollow, with pools.
k.heuvel(L, "Vallei", 2, 42, 40, -1.15, 4, meets=ADD, roundness=0.42, top=14.0, rounding=1.0)
# The sand comes from the west and lies thick on everything up to the wood.
k.heuvel(L, "Zandvlakte", -46, -4, 62, 0.8, 90, meets=ADD, roundness=0.8, top=24.0, sand=1.0)
SURF, KLIM = 51.0, 27.0
ridge = lambda name, pts, left, right, **m: k.dijk(L, name, pts, angle_left=left, angle_right=right, **{"crest": 1.4, "ends": 5.0, "rounding": 0.0, "sand": 1.0, **m})
# Going west the left-hand side of a line is its south side.
ridge("Hoofdkam", [(16, 9.0, -20), (0, 10.0, -27), (-18, 8.6, -34), (-36, 6.4, -45), (-52, 3.6, -52)], SURF, KLIM)
ridge("Uitkijkkam", [(47, 6.5, -46), (36, 9.5, -51), (22, 7.8, -55), (6, 5.0, -56)], SURF, KLIM)
ridge("Middenkam", [(25, 5.6, 11.5), (12, 8.4, 14.5), (-4, 7.2, 19), (-22, 4.8, 24)], SURF, KLIM)
ridge("Kampkam", [(-10, 7.6, -16), (-20, 7.4, -13), (-34, 5.0, -17)], SURF, KLIM, ends=4.0)
ridge("Zuidkam", [(34, 5.0, 53), (12, 8.0, 56), (-14, 6.5, 57), (-34, 4.0, 52)], KLIM, SURF)
# The bowl of the camp: outer dunes toward the sea.
ridge("Zeereep", [(-52, 3.6, -29), (-55, 5.2, -20), (-56, 3.4, -13)], 32.0, 30.0, crest=2.5, rounding=0.4)
ridge("ZeereepZuid", [(-56, 3.2, 15), (-53, 5.0, 22), (-46, 3.4, 26)], 32.0, 30.0, crest=2.5, rounding=0.4)
# Rises that close the view: the wood's edge and the dunes beyond.
ridge("Bosrand", [(74, 7.0, -62), (75, 5.0, -20), (75, 5.0, 24), (72, 8.0, 62)], 22.0, 30.0, crest=6.0, rounding=1.0, sand=0.1)
for n, (x, z, r, h) in enumerate([(-30, -84, 36, 15), (30, -92, 44, 13), (90, -70, 40, 15), (-20, 92, 46, 14), (50, 90, 42, 12), (118, 10, 48, 15), (112, 66, 38, 12), (-74, -92, 30, 9), (-70, 86, 30, 8)]):
    k.heuvel(L, "Verte%d" % (n + 1), x, z, r, h, sand=1.0 if x < 60 else 0.15)
# Level places: the wagon's clearing, the camp's floor, and flats for towers.
k.heuvel(L, "Wagenplaats", 57, 6, 17, 0.9, meets=LEVEL, top=11.0, worn=0.5)
k.heuvel(L, "Kampvloer", -36, 3, 17, 1.2, meets=LEVEL, top=11.5, sand=0.9, worn=0.35)
# Broad heads on three ridges: room for a tower, or a mill that passes balls on.
for name, x, z, r, h in [("KopHoofdkam", 15, -21, 11.0, 8.4), ("KopUitkijk", 40, -49, 11.0, 8.6), ("KopMidden", -20, 24, 9.0, 5.4)]:
    k.heuvel(L, name, x, z, r, h, meets=HIGHEST, top=4.0, rounding=0.0, sand=1.0)
PLATS = [(49, -6.5, 0.9), (36, -14, 1.6), (23, -8.5, 1.2), (41, 21, 1.4), (24, 22, 1.0), (19, -39.5, 1.6), (4, -12, 2.2), (-8, 4, 2.0), (4, 28, 0.2), (-24, -24, 2.4), (-34, 30, 1.0), (-14, 9, 1.8)]
for n, (x, z, h) in enumerate(PLATS):
    k.heuvel(L, "Plat%d" % (n + 1), x, z, 7.5, h, meets=LEVEL, top=4.0, sand=0.0 if x > 20 else 0.6)

W = k.group("Wegen")
END = [(47, 1.5), (54, 4.5)]
k.pad(W, "WegNoord", [(6, -44), (17, -46), (28, -37), (34, -24), (40, -9)] + END, 0)
k.pad(W, "WegVallei", [(-16, 41), (-4, 37), (12, 36), (26, 30), (36, 16), (41, 6)] + END, 1)
k.pad(W, "WegStrand", [(-46, -36), (-44, -26), (-30, -24), (-16, -22), (-4, -14), (8, -7), (24, 1), (38, 0.5)] + END, 2)
k.pad(W, "WegKamp", [(-36, 4), (-27, 7), (-18, 1), (-8, -2), (6, 0), (15, -0.4), (24, 1), (32, 1.2), (38, 0.5)] + END, 3)

G = k.group("Grond")
k.sloot(G, "Zee", [(-79, -90), (-80, 0), (-79, 90)], 24, 3.4, 14)
k.sloot(G, "PoelOost", [(10, 45), (17, 43)], 5, 0.7, 2.5)
k.sloot(G, "PoelMidden", [(-3, 45.5), (2, 44)], 4, 0.7, 2.5)
k.sloot(G, "PoelWest", [(-22, 48), (-17, 47)], 3, 0.6, 2)
DUIN = {"grass": col("#6f7a45"), "grass_shade": col("#4b5733"), "grass_light": col("#97955a"), "hay": col("#b89a58"), "hay_amount": 0.6, "wear_width": 1.8, "sand_green": 0.45, "dam_under_roads": "false"}
k.node("Veld", "StaticBody3D", G, {"size": "Vector2i(152, 132)", **DUIN}, "veld")
k.node("Verte", "StaticBody3D", G, {"transform": xform(0, -0.5, 0), "size": "Vector2i(480, 480)", "cell": 2.0, "wear_width": 0.0, "hole": v2(144, 124), "solid": "false", **DUIN}, "veld")
k.node("Water", "Node3D", G, {"transform": xform(0, -0.75, 0), "size": v2(480, 480), "deep": col("#1f4d66"), "shallow": col("#4f8f96"), "light": col("#f2ead2"), "wave_height": 0.07, "flow": v2(0.35, 0.05)}, "water")
k.measure()
k.walls(k.group("Rand", G), 71, 61)

# ================================================================ the wagon
K = k.group("Wagen")
k.prop(K, "korpswagen", 57.5, 6.5, 200, name="Korpswagen", clear=None)
k.marker(K, "Have", "have", 56, 4.6, lives=20, one='"vat"', many='"vaten"', taken=k.res("PackedScene", "res://modellen/ton.glb"), taken_scale=0.62)
k.node("Stukken", "Node3D", K + "/Have")
c, s = math.cos(math.radians(200)), math.sin(math.radians(200))
base = k.height(57.5, 6.5)
lives = [(57.5 + c * a + s * b, base + 0.98, 6.5 - s * a + c * b) for a in (-1.6, -1.1, -0.6, -0.1, 0.4) for b in (0.35, -0.2)]
yard = [(53.4 + (i % 4) * 0.52 + (i // 4) * 0.26, k.height(54, 8) + (0.62 if i >= 7 else 0.0), 8.2 + (i % 2) * 0.12) for i in range(10)]
lives += yard[:7] + [(x - 1.56, y, z) for x, y, z in yard[7:]]
for n, (x, y, z) in enumerate(lives):
    k.prop(K + "/Have/Stukken", "ton", x - 56, z - 4.6, k.rng.uniform(0, 360), solid=False, at=y - k.height(56, 4.6), name="Vat%d" % (n + 1), scale=0.62, clear=None)
k.bans += [(55, 5, 9.5)]
k.marker(K, "Bouwverbod", "bouwverbod", 55, 5, radius=9.0)
k.marker(K, "Gildetafel", "gildetafel", 60.5, -2.6, yaw=-60, kind="StaticBody3D", reach=4.5)
k.marker(K, "TafelVrij", "bouwverbod", 60.5, -2.6, radius=4.0)
k.bans += [(60.5, -2.6, 4.5)]
S = k.group("Start", K)
for n, (x, z) in enumerate([(48.5, 8), (47.6, 10.5), (49.8, 11.6), (51, 13.8), (46.5, 13), (53, 15.2)]):
    k.marker(S, "Startplek%d" % (n + 1), "startplek", x, z, 0.3, yaw=90)
for x, z, y in [(63.4, 12, 0), (64.3, 11.2, 0), (63.8, 11.6, 0.8), (49.4, -3.6, 0)]:
    k.prop(K, "kist", x, z, k.rng.uniform(-20, 20), y=y - 0.03)
k.prop(K, "kar", 65, 1, 70, name="Kar", y=-0.02, foot=1)
k.prop(K, "vaandel", 59.6, 11.8, 215, name="Vaandel", y=-0.05)
k.prop(K, "wegwijzer", 44.2, 7.6, 250, name="Wegwijzer")
k.words(K, "NaarHetStrand", "Naar het strand\nNaar de vallei", 44.2, 7.6, letters=40, pixel=0.004, seen_from=14.0)

# ================================================================ nests, camp, veins
N = k.group("Nesten")
def nest(name, x, z, lane, label, hp, heart=False):
    more = {"heart": "true"} if heart else {}
    k.marker(N, name, "nestplek", x, z, lane=lane, distance=3.0, label='"%s"' % label, hp_scale=hp, **more)
def camp(spots, model="kamptent"):
    for x, z, yaw in spots:
        k.prop(N, model, x, z, yaw, y=-0.08, foot=0.6, clear=0.2)
nest("NestNoord", 8.8, -44.7, 0, "Het nest in het bos", 0.7)
nest("NestVallei", -13.2, 40.1, 1, "Het nest in de vallei", 1.0)
nest("NestStrand", -45.6, -33, 2, "Het nest aan het strand", 1.3)
nest("Hart", -33.3, 5.2, 3, "Het hart van het kamp", 2.2, True)
camp([(3.4, -41.2, -30), (-20.4, 38.4, 20), (-51, -36.5, 10), (-41.5, -38.5, 120), (-43.6, 9.2, 40), (-30.4, -4.6, -70), (-44.4, -2.4, 5), (-29.6, 13.4, 110)])
camp([(9.6, -40.8, 200), (2.4, -47.4, 100), (-17.6, 44.8, 60), (-10, 43.4, 210), (-49.8, -31.2, 90), (-41, -33, 250), (-29, 1.4, 60), (-31.6, 9.4, 150), (-39.5, 13.6, 200)], "bottotem")
k.prop(N, "scheepswrak", -39.5, 2.2, 66, name="Scheepswrak", y=-0.55, foot=2.5, clear=None)
k.words(N, "Naambord", "Goede Verwachting\nMedemblik", -36.2, -4.8, 2.9, letters=32, pixel=0.005, seen_from=9.0)
# Six nekkers asleep on the last stretch, in a triangle: the first stroke.
k.marker(N, "Kegels", "slaper", 32, 1.2, lane=3, distance=71.0, rows=3)
# What the agenda speaks of.
P = k.group("Agenda")
for id_, x, z, radius in [("weg", 32, 1.2, 5.0), ("toren", 49, -6.5, 4.0), ("ader", 47.5, 16.5, 5.0), ("tafel", 60.5, -2.6, 4.0), ("uitkijk", 40, -49, 6.0), ("vallei", -13.2, 40.1, 6.0)]:
    k.marker(P, id_.capitalize(), "agendaplek", x, z, id='"%s"' % id_, radius=radius)
A = k.group("Aders")
def ader(name, x, z, stof, model, yaw, ox, oz, every, ready=4):
    k.marker(A, name, "ader", x, z, stof='"%s"' % stof, every_seconds=every, ready_max=ready)
    k.prop(A, model, x + ox, z + oz, yaw, name=name + "Bank", y=-0.12, foot=1.0)
ader("IJzerWagen", 47.5, 16.5, "ijzer", "ijzerbank", 200, 1.6, 1.9, 4.0, 5)
ader("IJzerBos", 42.6, -30.5, "ijzer", "ijzerbank", -100, 2.4, -0.6, 5.0)
ader("TurfVallei", 21, 36.6, "turf", "turfbank", 185, 0.4, 2.6, 4.5)
ader("TurfWest", -7.5, 31.4, "turf", "turfbank", 10, -0.2, -2.7, 5.0)
ader("BarnsteenStrand", -47.5, 36, "barnsteen", "barnsteenbult", 90, -2.8, 0.2, 5.0)
ader("BarnsteenVloed", -57.5, -20.5, "barnsteen", "barnsteenbult", 70, -2.7, 0.0, 6.0)
for n, (x, z) in enumerate([(47.5, 16.5), (42.6, -30.5), (21, 36.6), (-7.5, 31.4), (-47.5, 36), (-57.5, -20.5)]):
    k.bans.append((x, z, 3.2))
    k.marker(A, "AderVrij%d" % (n + 1), "bouwverbod", x, z, radius=2.2)
k.bans += [(x, z, 5.0) for x, z, _ in PLATS] + [(15, -21, 5), (40, -49, 5), (-20, 24, 5)] + [(-36, 3, 13), (8, -44, 6), (-14, 41, 6), (-46, -34, 6)]

# ================================================================ wood, marram, wrack
B = k.group("Bos", on_ground=True)
k.scatter(B, ["den", "den", "den_krom"], k.spots(50, -28, 20, 20, 80), clear=2.2)
k.scatter(B, ["den", "den", "den", "den_krom"], k.spots(56, 34, 15, 20, 56), clear=2.2)
k.scatter(B, ["den", "den_krom"], k.spots(66, 4, 5, 20, 16), clear=2.2)
k.scatter(B, ["den_krom", "den"], k.spots(24, -28, 13, 9, 14), clear=2.4)
k.scatter(B, "den_krom", [(30, 38), (12, 50), (-26, 34), (-2, 6), (14, -32), (-12, -8), (-40, 24), (28, 13)], clear=2.0)
k.scatter(B, "drijfhout", [(-56, 30), (-60, 12), (-61, -8), (-58, -38), (-50, 46), (-62, 40), (-56, 1), (-44, 44)], clear=0.8, foot=0.8)
k.scatter(B, "duindoorn", k.spots(0, -4, 36, 20, 60) + k.spots(-34, 34, 16, 12, 22), clear=1.2, steepest=24, solid=False)
Q = k.group("Strooisel")
for n, (x, z, r, count) in enumerate([(4, -28, 24, 620), (-24, -36, 22, 520), (30, -52, 20, 380), (8, 14, 24, 520), (-14, 22, 18, 330), (-50, -4, 20, 520), (8, 56, 26, 420), (-24, 54, 18, 260), (-36, 26, 16, 240), (-16, -10, 16, 300)]):
    k.strew(Q, "Helm%d" % (n + 1), "helm", x, z, r, int(count * 1.4), 10 + n, 0.7, 1.35, steepest=40.0, road_margin=0.9)
for n, (x, z, r, count) in enumerate([(50, -26, 24, 520), (56, 30, 22, 420), (24, 28, 20, 460), (-4, 40, 22, 520), (30, -8, 18, 330)]):
    k.strew(Q, "Gras%d" % (n + 1), "graspol", x, z, r, count, 40 + n, 0.8, 1.5)
for n, (x, z, r, count) in enumerate([(48, -34, 20, 46), (57, 36, 17, 40), (30, -30, 14, 22)]):
    k.strew(Q, "Ondergroei%d" % (n + 1), "struik", x, z, r, count, 60 + n, 0.7, 1.5, throws_shadow="true")
for n, (x, z, r, count) in enumerate([(13.5, 44, 8, 150), (-0.5, 44.8, 6.5, 110), (-19.5, 47.5, 6, 90)]):
    k.strew(Q, "Riet%d" % (n + 1), "riet", x, z, r, count, 70 + n, 0.8, 1.35, water_margin=-1.0, sink=0.1, to_height=-0.35)
LA = k.group("Lantaarns")
for x, z in [(62.8, 13.8), (27.6, -33.6)]:
    k.prop(LA, "lantaarn", x, z, k.to_lane(x, z), y=-0.04)

# ================================================================ nobody looks here
Z = k.group("Geheim")
# On the seaward side of the southern dunes three hats hold a meeting.
gx, gz = -52, 53.5
k.prop(Z, "kaas", gx, gz, 0, name="DeVoorzitter", y=-0.02, scale=1.2)
for n, hat in enumerate(["puntmuts", "kaasbol", "theepot", "bloempot"]):
    a = n * math.tau / 4 + 0.4
    k.prop(Z, "ton", gx + math.cos(a) * 1.25, gz + math.sin(a) * 1.25, 0, name="Zetel%d" % (n + 1), y=-0.03, scale=0.5)
    k.prop(Z, "hoed_" + hat, gx + math.cos(a) * 1.25, gz + math.sin(a) * 1.25, -math.degrees(a), name="Lid%d" % (n + 1), y=0.47, scale=1.1, solid=False)
k.words(Z, "Notulen", "Vergadering.\nNiet storen.", gx, gz, 1.7, letters=36, pixel=0.004, seen_from=7.0)

k.write()
