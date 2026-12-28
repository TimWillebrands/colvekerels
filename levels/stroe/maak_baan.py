#!/usr/bin/env python3
"""Wrote the first levels/stroe.tscn and rulesets/stroe.tscn. Running this again
OVERWRITES every edit made to the scenes in the editor. Kept as a record of the
layout and for a full re-layout only:

    GODOT=godot python3 levels/stroe/maak_baan.py

Stroe, seen from above (x to the east, z to the south, 132 x 120 m):

                 peat          lane 1: plank way (from wave 3)
   lane 0 ___   donk            |
   (first)   \\_farm_           /  eel nets
              dike \\    THE TERP: church, Have, barn
       bog         |       /      \\      the Hoeve
                   \\_dike_/        \\____/
                  farm     lane 2: the south road (from wave 4)

The bog holds whoever steps in it; terps, dikes and planks are firm. The dikes
are the roads, so a tower stands on a donk beside them or on the church's terp.
"""
import math, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "duinen"))
from bouwkist import Kist, col, f, ruleset, v2, xform

k = Kist("Stroe", "stroe", 1041)
k.node("Licht", None, ".", instance="res://sfeer/veennacht.tscn")
FIRM = {"firm": "true", "firm_from": 0.12}
HIGHEST, LEVEL = 1, 2

# ================================================================ the land
L = k.group("Land")
# The bog itself lies just under the water, with humps that stick out.
k.heuvel(L, "Veen", 0, 0, 200, -0.34, meets=0, top=190.0)
k.node("Golving", "Path3D", L, {"transform": xform(0, 0, 0), "meets": 0, "radius": "200.0", "height": 0.36, "wave": 9.0}, "golving")
TERP = (9, 0)
k.heuvel(L, "KerkterpVoet", *TERP, 29, 1.3, meets=HIGHEST, top=20.0, rounding=0.6, **FIRM)
k.heuvel(L, "Kerkterp", *TERP, 24.5, 3.6, meets=HIGHEST, top=16.5, rounding=0.35, **FIRM)
# lane, its line, and the height of its dike
WEST = [(-61, -22), (-45, -27), (-31, -16), (-34, 6), (-22, 23), (-3, 27), (9, 19), (10, 10)]
NOORD = [(27, -56), (23, -43), (35, -31), (44, -15), (39, 5), (27, 13), (17, 13), (10, 10)]
ZUID = [(-22, 56), (-5, 47), (16, 50), (36, 45), (43, 30), (33, 17), (21, 14), (10, 10)]
on = lambda pts, hs: [(x, h, z) for (x, z), h in zip(pts, hs)]
k.dijk(L, "WesterDijk", on([(-66, -20)] + WEST[:7], [1.5, 1.6, 1.9, 2.2, 2.2, 2.0, 1.7, 1.6]), crest=5.6, angle_left=32.0, angle_right=32.0, ends=3.0, rounding=0.25, **FIRM)
k.dijk(L, "Plankendam", on([(28, -61)] + NOORD[:6], [0.5, 0.5, 0.5, 0.6, 0.8, 1.2, 1.4]), crest=5.0, angle_left=24.0, angle_right=24.0, ends=3.0, rounding=0.3, **FIRM)
k.dijk(L, "Zuiderweg", on([(-27, 60)] + ZUID[:7], [0.9, 0.9, 1.1, 1.3, 1.4, 1.3, 1.3, 1.4]), crest=5.4, angle_left=28.0, angle_right=28.0, ends=3.0, rounding=0.3, **FIRM)
# Donken: humps of firm ground beside the dikes, for farms and towers.
DONK = {"Westdonk": (-46, -9, 12.5, 1.7), "Zuiddonk": (-15, 38, 12, 1.5), "Noorddonk": (48, -36, 10.5, 1.5), "Oostdonk": (52, 26, 12, 1.7),
        "Veendonk": (-19, -33, 12.5, 1.4), "Middendonk": (-17, 4, 9.5, 1.5), "Roggedonk": (9, -39, 9.5, 1.4), "Pestdonk": (24, 34, 9, 1.5), "Achterdonk": (-46, 34, 8, 1.4)}
for name, (x, z, r, h) in DONK.items():
    k.heuvel(L, name, x, z, r, h, meets=HIGHEST, top=r * 0.62, rounding=0.35, **FIRM)
# Low dams that join the donken: the quick way round, off the spirits' road.
for name, pts, h in [("VeenPad", [(-29, -25), (-19, -33), (-5, -33), (3, -24)], 0.6), ("MiddenPad", [(-32, 2), (-17, 4), (-8, 3)], 0.8), ("RoggePad", [(9, -26), (9, -39), (24, -42)], 0.6),
                     ("AchterPad", [(-32, 13), (-46, 34), (-24, 43)], 0.5), ("PestPad", [(20, 25), (24, 34), (26, 46)], 0.8), ("WestPad", [(-46, -24), (-46, -9), (-35, -3)], 0.9),
                     ("OostPad", [(44, -8), (54, 8), (52, 26)], 0.6)]:
    k.dijk(L, name, [(x, h, z) for x, z in pts], crest=2.6, angle_left=30.0, angle_right=30.0, ends=2.0, rounding=0.3, **FIRM)
W = k.group("Wegen")
k.pad(W, "WegDijk", WEST, 0, 3.4)
k.pad(W, "WegPlanken", NOORD, 1, 3.0)
k.pad(W, "WegZuid", ZUID, 2, 3.4)

G = k.group("Grond")
POOLS = [("Zwarte", [(-60, 8), (-50, 14), (-58, 24)], 8), ("Kerkpoel", [(-20, -14), (-10, -15)], 7), ("Palingpoel", [(27, -27), (28, -20)], 7), ("Doodpoel", [(59, -14), (62, 2)], 7),
         ("Zuidpoel", [(3, 38), (10, 40)], 5), ("Wierpoel", [(-36, 50), (-42, 54)], 7), ("Noordpoel", [(-8, -50), (-30, -52)], 7), ("Oostpoel", [(58, 46), (50, 54)], 6)]
for name, pts, width in POOLS:
    k.sloot(G, name, pts, width, 1.1, 2.5)
VEEN = {"grass": col("#5c5f35"), "grass_shade": col("#3a4028"), "grass_light": col("#86804a"), "hay": col("#9a8148"), "hay_amount": 0.55, "wear_width": 1.4, "dam_under_roads": "false"}
k.node("Veld", "StaticBody3D", G, {"size": "Vector2i(140, 128)", "boggy": "true", **VEEN}, "veld")
k.node("Verte", "StaticBody3D", G, {"transform": xform(0, -0.16, 0), "size": "Vector2i(400, 400)", "cell": 2.0, "wear_width": 0.0, "hole": v2(132, 120), "solid": "false", **VEEN}, "veld")
k.node("Water", "Node3D", G, {"transform": xform(0, -0.2, 0), "size": v2(400, 400), "deep": col("#0d1a1c"), "shallow": col("#1c3231"), "light": col("#6f949a"), "wave_height": 0.02, "flow": v2(0.04, 0.02)}, "water")
k.measure()
k.walls(k.group("Rand", G), 65, 59)

# ================================================================ the church's terp
K = k.group("Dorp")
k.prop(K, "kerk_stroe", 8, -5.5, 0, name="Kerk", y=-0.06, foot=5, clear=None)
HX, HZ = 9.6, 7.4
k.marker(K, "Have", "have", HX, HZ, lives=25, one='"dorpeling"', many='"dorpelingen"', taken=k.res("PackedScene", "res://modellen/dorpeling.glb"), taken_scale=0.7)
k.node("Stukken", "Node3D", K + "/Have")
spots = [(3.6 + (i % 5) * 1.0 + k.rng.uniform(-.2, .2), 3.0 + (i // 5) * 0.95 + k.rng.uniform(-.2, .2)) for i in range(15)] + [(12.4 + (i % 5) * 0.95 + k.rng.uniform(-.2, .2), 3.0 + (i // 5) * 0.95 + k.rng.uniform(-.2, .2)) for i in range(10)]
for n, (x, z) in enumerate(spots):
    k.prop(K + "/Have/Stukken", "dorpeling", x - HX, z - HZ, k.rng.uniform(-35, 35), solid=False, at=k.height(x, z) - k.height(HX, HZ), name="Dorpeling%d" % (n + 1), scale=k.rng.choice([.72, .92, 1, 1, 1.06]), clear=None)
k.marker(K, "Bouwverbod", "bouwverbod", HX, HZ - 1, radius=8.0)
k.bans += [(HX, 4, 9), (8, -5.5, 10)]
k.marker(K, "Gildetafel", "gildetafel", 20.4, 4.2, yaw=-70, kind="StaticBody3D", reach=4.5)
k.marker(K, "TafelVrij", "bouwverbod", 20.4, 4.2, radius=3.6)
k.bans += [(20.4, 4.2, 4)]
S = k.group("Start", K)
for n, (x, z) in enumerate([(0.6, 5.5), (0.6, 8.5), (3, 10.6), (17.4, 5.8), (18.4, 8.2), (15.6, 8.4)]):
    k.marker(S, "Startplek%d" % (n + 1), "startplek", x, z, 0.3, yaw=180)
k.prop(K, "boerderij_schuur", -5.6, -7, 62, name="Schuur", y=-0.08, foot=3)
k.words(K, "SchuurBord", "Verboden toegang.\nGebonden geesten.", -2.4, -5.2, 2.6, letters=36, pixel=0.004, seen_from=9.0)
k.prop(K, "wegwijzer", 13.4, 13.6, 200, name="Wegwijzer", clear=0.2)
k.words(K, "Wegen", "Westerdijk\nPlankenpad\nZuiderweg", 13.4, 13.6, letters=40, pixel=0.004, seen_from=14.0)
k.prop(K, "put", -2.6, 1.8, 0, name="Put", y=-0.04)
k.prop(K, "kar", 22, -6, 40, name="Kar", foot=1)
k.prop(K, "heg", 24.6, 0.4, 90, name="Heg", foot=.6)
for x, z, a in [(18.8, -11.5, 20), (0.5, -13.8, -30)]:
    k.prop(K, "knotwilg", x, z, a, foot=.4)
for x, z, s in [(20.6, -8.6, 1), (17.6, -13.8, .8), (-1.4, -13.2, .9)]:
    k.prop(K, "ton", x, z, k.rng.uniform(0, 360), scale=s, y=-0.03)

# ================================================================ farms and what people do here
H = k.group("Hoeven")
k.prop(H, "boerderij_lang", -48.5, -8.5, 84, name="Westhoeve", y=-0.1, foot=4)
k.prop(H, "boerderij_lang", -16.5, 41, 176, name="Zuidhoeve", y=-0.1, foot=4)
k.prop(H, "boerderij_schuur", 54.5, 27, -78, name="Oosthoeve", y=-0.1, foot=3)
k.prop(H, "boerderij_schuur", 51, -38.5, -40, name="Noordhoeve", y=-0.1, foot=3)
for x, z, a in [(-41.5, -3, 30), (-10, 34.5, 200), (47.5, 20.5, 120), (12, -36, 70), (-14, 6.6, 160)]:
    k.prop(H, "koe", x, z, a, foot=.4)
for x, z, a in [(30.5, -16.5, 20), (22.5, -30.5, -70), (45.5, -29.5, 40), (15.8, 38, 100), (-24.6, -12.4, 60)]:
    k.prop(H, "fuikenrek", x, z, a, foot=.8, y=-0.05)
for x, z, a in [(-41, -13.4, 0), (-19.6, 33, 90), (46, 31, 30)]:
    k.prop(H, "kar", x, z, a, foot=1)
for x, z in [(-40.6, -11, ), (-41.6, -11.6), (-9.6, 40.6), (47, 32.8), (43.6, -36.4)]:
    k.prop(H, "ton", x, z, 0, y=-0.03)
for x, z, y in [(6.6, -42, 0), (7.6, -41.6, 0), (7, -41.8, .8), (26.6, 36.4, 0), (-48, 36, 0)]:
    k.prop(H, "kist", x, z, 14, y=y - 0.03)
k.words(H, "Pest", "Geheel onbeschadigd\ndoor de overstroming", 24, 30.4, 1.6, letters=30, pixel=0.004, seen_from=8.0)

A = k.group("Aders")
for name, x, z, stof, model, yaw, ox, oz, every, ready in [("TurfVeendonk", -19, -31, "turf", "turfbank", 0, 0, -3.0, 4.0, 5), ("IJzerRogge", 10, -41.5, "ijzer", "ijzerbank", 180, .4, -2.4, 5.0, 4),
                                                          ("IJzerAchter", -46, 32.4, "ijzer", "ijzerbank", 0, .6, 2.6, 5.0, 4), ("TurfPest", 23, 36.4, "turf", "turfbank", 0, -.4, 2.6, 5.0, 4),
                                                          ("BarnsteenNoord", 46.6, -39, "barnsteen", "barnsteenbult", 0, .4, -2.6, 5.0, 4), ("BarnsteenMidden", -20, 6, "barnsteen", "barnsteenbult", -60, -2.4, .6, 6.0, 4)]:
    k.marker(A, name, "ader", x, z, stof='"%s"' % stof, every_seconds=every, ready_max=ready)
    k.prop(A, model, x + ox, z + oz, yaw, name=name + "Bank", y=-0.1, foot=.8)
    k.marker(A, name + "Vrij", "bouwverbod", x, z, radius=2.0)
    k.bans.append((x, z, 3))

# ================================================================ planks, posts, reed
P = k.group("Planken")
k.rij(W + "/WegPlanken", "Knuppelpad", "knuppelplank", 0.98, to_metres=54.0, stray_turn=2.0, gaps=0.03, lift=0.03, firm="true")
k.rij(L + "/RoggePad", "Knuppels", "knuppelplank", 0.98, from_metres=11.0, stray_turn=3.0, gaps=0.06, lift=0.02, size="Vector3(0.7, 1, 1)")
k.rij(L + "/VeenPad", "Knuppels", "knuppelplank", 0.98, stray_turn=3.0, gaps=0.08, lift=0.02, size="Vector3(0.7, 1, 1)")
B = k.group("Bomen", on_ground=True)
k.scatter(B, "dode_boom", [(-56, -10), (-38, 20), (-25, -22), (-8, -24), (-28, 34), (4, 34), (31, -48), (56, -24), (61, 12), (33, 28), (-6, 55), (45, 53), (-55, 44), (-52, -44), (-34, -40), (14, -51), (-24, -4), (52, 8), (39, -47), (34, -6), (-59, -34), (62, 36)], clear=1.6)
k.scatter(B, "knotwilg", [(-38, -28), (-26, 12), (-40, 3), (-14, 29), (24, 44), (44, 38), (-22, 46), (56, 20), (-50, -17), (31, 8.6)], clear=1.4)
Q = k.group("Strooisel")
for n, (x, z, r, count) in enumerate([(-54, 14, 14, 420), (-16, -15, 12, 330), (27, -23, 11, 300), (58, -6, 12, 320), (6, 39, 9, 230), (-38, 51, 13, 300), (-18, -51, 16, 340), (54, 50, 12, 260), (-28, -2, 9, 130), (-6, 14, 9, 130), (40, -2, 10, 90)]):
    k.strew(Q, "Riet%d" % (n + 1), "riet", x, z, r, count, 10 + n, 0.8, 1.45, water_margin=-1.6, sink=0.08, to_height=0.32, road_margin=1.6)
for n, (x, z, r, count) in enumerate([(9, 0, 27, 620), (-46, -9, 16, 300), (-15, 38, 16, 300), (48, -34, 15, 260), (50, 27, 16, 280), (-19, -32, 16, 280), (-30, 6, 18, 330), (24, 34, 15, 260), (9, -39, 13, 230), (30, 48, 18, 260), (-44, 32, 14, 200)]):
    k.strew(Q, "Gras%d" % (n + 1), "graspol", x, z, r, count, 40 + n, 0.7, 1.35)
LA = k.group("Lantaarns")
# Few throw shadows: the church's own lights and these.
for x, z in [(18.6, 10.8), (5.6, 10.2), (15.4, 1.4), (-0.4, 20.2), (-37.2, -1.4), (-32.6, -25), (41, 13.4)]:
    k.prop(LA, "lantaarn", x, z, k.to_lane(x, z), y=-0.04, clear=0.2)

# ================================================================ the clue: wet feet, and a coat
C = k.group("Spoor")
ref, _ = k.curve("Voeten_curve", [(-11.5, -17.5), (-14, -23), (-19, -27.4), (-23.6, -28.4)])
k.node("Voeten", "Path3D", C, {"curve": ref})
k.rij(C + "/Voeten", "Voetstappen", "voetstap", 0.8, aside=0.0, lift=0.03, stray=0.06, stray_turn=8.0)
k.prop(C, "natte_jas", -24.4, -29, 30, name="NatteJas", y=0)
k.words(C, "JasBord", "Merk van de Volksplanting,\nEirland. Nog nat.", -24.4, -29, 2.6, letters=32, pixel=0.004, seen_from=6.0)
k.prop(C, "drijfhout", -26, -30.5, 60, foot=.6)

# ================================================================ nobody looks here
Z = k.group("Geheim")
# Behind the peat bank a saint of one ell high, who has a cow for a parish.
sx, sz = -10.4, -39.2
k.heuvel(Z, "Hobbel", sx, sz, 3.4, 0.9, meets=HIGHEST, top=1.8, rounding=.3, **FIRM)
k.prop(Z, "standbeeld", sx, sz, 160, name="HeiligeStroeier", at=0.88, scale=0.3, clear=None)
k.prop(Z, "koe", sx + 0.8, sz + 0.9, 215, name="Gemeente", at=0.86, scale=0.32, clear=None, solid=False)
k.words(Z, "Preek", "Heilige Stroeier,\npatroon van één koe.", sx, sz, 2.0, letters=30, pixel=0.004, seen_from=6.0)

k.write()

# ================================================================ the waves
# kind, count, seconds between two, seconds before the first, lane
GOLVEN = [
    ("Geritsel op de dijk", 1.4, [("nekker", 9, 1.6, 0.0, 0), ("nekker", 6, 1.2, 20.0, 0)]),
    ("Lichtjes boven het veen", 1.9, [("nekker", 10, 1.3, 0.0, 0), ("dwaallicht", 7, 1.8, 10.0, 0), ("aardman", 3, 5.0, 26.0, 0)]),
    ("Ook over de planken", 2.4, [("nekker", 9, 1.4, 0.0, 0), ("dwaallicht", 8, 1.5, 12.0, 1), ("nekker", 9, 1.2, 24.0, 1), ("weerwolf", 2, 6.0, 38.0, 1)]),
    ("Een onverwacht grote groep", 3.0, [("aardman", 5, 3.5, 0.0, 0), ("nekker", 12, 1.0, 8.0, 2), ("dwaallicht", 8, 1.4, 20.0, 1), ("weerwolf", 4, 4.0, 32.0, 2), ("witwief", 1, 1.0, 40.0, 0)]),
    ("Van drie kanten", 3.8, [("nekker", 12, 1.0, 0.0, 1), ("weerwolf", 5, 3.0, 8.0, 0), ("mare", 4, 3.5, 18.0, 2), ("witwief", 2, 8.0, 24.0, 1), ("aardman", 6, 3.0, 34.0, 2), ("dwaallicht", 10, 1.2, 44.0, 0)]),
    ("De bullebak van Stroe", 4.6, [("nekker", 14, 0.9, 0.0, 2), ("dwaallicht", 10, 1.1, 8.0, 1), ("aardman", 7, 2.6, 16.0, 0), ("witwief", 2, 6.0, 22.0, 2), ("mare", 5, 3.0, 30.0, 1), ("bullebak", 1, 1.0, 36.0, 0), ("weerwolf", 6, 2.4, 48.0, 2)]),
]
ruleset("stroe", "Stroe", "The second chapter of Wiron, a defence: 25 villagers on the church's terp of Stroe, in the bog. Six waves; the first two come over the west dike, from the third on also over the plank way, from the fourth also over the south road.", "windeken", GOLVEN)
