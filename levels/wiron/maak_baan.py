#!/usr/bin/env python3
"""Wrote the first levels/wiron.tscn and rulesets/wiron.tscn. Running it for the
level OVERWRITES every edit made to that scene in the editor.

    GODOT=godot python3 levels/wiron/maak_baan.py --overwrite    level and ruleset
    python3 levels/wiron/maak_baan.py --golven                   ONLY the waves

`--golven` puts the table GOLVEN (below) into the existing rulesets/wiron.tscn
and leaves the level and every other setting of the ruleset as they are. That is
the way to tune the match.

Wiron, seen from above (x to the east, z to the south, 152 x 132 m):

        north wall and rampart ________________________
   mole |  warehouse   houses                          |
   =====|== lane 0 (wave 1) ====\\\\      THE CHURCH     |
   sea  |  warehouses  houses    \\\\___  hill, square   |  east wall
   =====|== lane 1 (wave 3) =\\\\      __> HAVE          |
        |                    ||bridge/  /              |
   ===gate== lane 2 (wave 4) =||======_/   houses      |
        |  harbour basin     ||___ lane 1             |
        |______ gate ________________________ rampart _|
   beach   lane 3 (wave 5) ^

Everybody can walk everywhere; the ramparts, the wall and the roofs make the
fast way round.
"""
import json, math, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "duinen"))
from bouwkist import ROOT, Kist, col, f, v2, xform

# ================================================================ the waves
# label, strength, groups of (kind, count, seconds between two, seconds before the first, lane)
GOLVEN = [
    ("Zeilen zonder licht", 2.0, [("nekker", 12, 1.3, 9.0, 0), ("drenkeling", 4, 4.0, 22.0, 0), ("nekker", 8, 1.0, 40.0, 0)]),
    ("De eerste wacht komt aan land", 2.6, [("drenkeling", 8, 2.6, 0.0, 0), ("dwaallicht", 8, 1.5, 12.0, 0), ("aardman", 5, 3.4, 26.0, 0), ("nekker", 10, 1.0, 42.0, 0)]),
    ("Het tweede schip", 3.2, [("nekker", 12, 1.0, 0.0, 1), ("drenkeling", 8, 2.4, 6.0, 0), ("weerwolf", 4, 3.6, 24.0, 1), ("dwaallicht", 9, 1.3, 36.0, 1), ("mare", 3, 4.0, 46.0, 0)]),
    ("Door de waterpoort", 3.9, [("drenkeling", 10, 2.0, 0.0, 2), ("aardman", 7, 2.8, 8.0, 1), ("witwief", 2, 8.0, 24.0, 0), ("nekker", 14, 0.9, 32.0, 2), ("weerwolf", 5, 3.0, 46.0, 1)]),
    # A breather with a twist: only lights, fast, and from all sides at once.
    ("Iemand draagt een lantaarn", 3.4, [("dwaallicht", 9, 1.6, 0.0, 0), ("dwaallicht", 9, 1.6, 4.0, 1), ("dwaallicht", 9, 1.6, 8.0, 2), ("dwaallicht", 12, 1.2, 12.0, 3), ("mare", 3, 5.0, 30.0, 3)]),
    ("Over het strand, langs de muur", 5.0, [("drenkeling", 12, 1.8, 0.0, 3), ("weerwolf", 6, 2.6, 8.0, 0), ("witwief", 2, 7.0, 18.0, 2), ("nekker", 16, 0.8, 26.0, 1), ("bullebak", 1, 1.0, 34.0, 3), ("aardman", 8, 2.4, 44.0, 0)]),
    ("De hele vloot", 5.8, [("drenkeling", 10, 1.8, 0.0, 1), ("drenkeling", 10, 1.8, 6.0, 2), ("mare", 6, 2.8, 14.0, 0), ("weerwolf", 7, 2.2, 24.0, 3), ("witwief", 3, 6.0, 32.0, 1), ("dwaallicht", 14, 0.9, 40.0, 2), ("bullebak", 2, 9.0, 46.0, 0), ("nekker", 16, 0.8, 58.0, 3)]),
    ("De Schipper", 5.8, [("schipper", 1, 1.0, 6.0, 0), ("drenkeling", 10, 2.2, 14.0, 1), ("drenkeling", 10, 2.2, 22.0, 2), ("aardman", 8, 2.6, 36.0, 3), ("weerwolf", 6, 2.8, 50.0, 1), ("witwief", 2, 8.0, 60.0, 0), ("nekker", 18, 0.9, 70.0, 2), ("mare", 5, 3.4, 78.0, 3)]),
]
RULES = os.path.join(ROOT, "rulesets/wiron.tscn")


def rules(source):
    """The ruleset in `source` with the waves of the table."""
    text = open(source).read()
    text = re.sub(r'\[sub_resource type="Resource" id="(?:Groep|Golf)_[\d_]+"\]\n(?:[^\n]+\n)+\n', "", text)
    made, refs = [], []
    for n, (label, hp, groups) in enumerate(GOLVEN, 1):
        ids = []
        for g, (kind, count, interval, delay, lane) in enumerate(groups, 1):
            ids.append('SubResource("Groep_%d_%d")' % (n, g))
            made.append('[sub_resource type="Resource" id="Groep_%d_%d"]\nscript = ExtResource("21_groep")\nkind = "%s"\ncount = %d\ninterval = %s\ndelay = %s\nlane = %d\n' % (n, g, kind, count, interval, delay, lane))
        made.append('[sub_resource type="Resource" id="Golf_%d"]\nscript = ExtResource("20_golf")\nlabel = %s\ngroups = Array[ExtResource("21_groep")]([%s])\nhp_scale = %s\n' % (n, json.dumps(label, ensure_ascii=False), ", ".join(ids), hp))
        refs.append('SubResource("Golf_%d")' % n)
    at = text.index("[node name=")
    text = text[:at] + "\n".join(made) + "\n" + text[at:]
    return re.sub(r'(?m)^waves = .*$', lambda _: 'waves = Array[ExtResource("20_golf")]([%s])' % ", ".join(refs), text, count=1)


def write_rules(text):
    open(RULES, "w").write(text)
    print("written %s: %d waves, %d spirits" % (RULES, len(GOLVEN), sum(g[1] for w in GOLVEN for g in w[2])))


if "--golven" in sys.argv:
    write_rules(rules(RULES))
    sys.exit()
if "--overwrite" not in sys.argv:
    sys.exit("this overwrites the edits in levels/wiron.tscn; add --overwrite if you mean it, or --golven for the waves alone")

text = rules(os.path.join(ROOT, "rulesets/stroe.tscn"))
text = text.replace("res://levels/stroe.tscn", "res://levels/wiron.tscn").replace('[node name="Stroe"', '[node name="Wiron"').replace('track = &"windeken"', 'track = &"springtij"')
text = re.sub(r'(?m)^description = .*$', lambda _: 'description = ' + json.dumps("The third chapter of Wiron, its finale: 40 lanterns of a harbour town at spring tide. Seven waves and then the Schipper; the first two come over the north jetty, from the third on also over the south jetty, then through the water gate, then over the beach."), text, count=1)
write_rules(text)

# ================================================================ the level
k = Kist("Wiron", "wiron", 1042)
k.node("Licht", None, ".", instance="res://sfeer/stormnacht.tscn")
PAVED = {"firm": "true", "firm_from": 0.0}
HIGHEST = 1
M = lambda name: k.res("PackedScene", "res://modellen/%s.glb" % name)

# ================================================================ the land
L = k.group("Land")
HILL = (38, -2)
k.heuvel(L, "Kerkheuvel", *HILL, 24, 2.6, meets=HIGHEST, top=16.5, rounding=0.3, worn=0.5, **PAVED)
# Ramparts inside the wall: a slope to surf on the town's side, a ramp to walk up at each end.
k.dijk(L, "Zuidwal", [(22, 3.9, 35.4), (40, 3.9, 35.4), (60, 3.9, 35.4)], crest=3.0, angle_left=50.0, angle_right=60.0, ends=7.0, rounding=0.12, **PAVED)
k.dijk(L, "Noordwal", [(56, 3.9, -47.4), (30, 3.9, -47.4), (6, 3.9, -47.4)], crest=3.0, angle_left=50.0, angle_right=60.0, ends=7.0, rounding=0.12, **PAVED)
WATER = -0.9
G = k.group("Grond")
k.sloot(G, "Zee", [(-135, -200), (-135, 0), (-135, 200)], 180, 2.5, 18)
k.sloot(G, "Kadegeul", [(-33, -200), (-33, -60), (-33, 32)], 12, 2.3, 1)
k.sloot(G, "Havenkom", [(-40, 18), (-24, 18), (-9, 18)], 14, 2.3, 1)
k.sloot(G, "Helling", [(-3, 18), (2, 18)], 2, 2.3, 8)

W = k.group("Wegen")
END = (38, 4.5)
NOORD = [(-62, -30), (-44, -30), (-26, -30), (-8, -29.5), (12, -29.5), (19.5, -24), (20, -10), (26, 1), (33, 4), END]
ZUID = [(-60, 0), (-44, 0), (-26, 0), (-14, -1), (-8.6, 5), (-8, 10), (-8, 26), (-5, 30), (4, 31.6), (13, 29.6), (22, 25), (30, 17), (35, 9), END]
POORT = [(-52, 18), (-26, 18), (3, 18), (13, 17), (22, 12), (30, 7), END]
STRAND = [(-46, 53), (-28, 51), (-6, 50), (6, 47), (10, 41), (10, 34), (15, 28.6), (22, 25), (30, 17), (35, 9), END]
lines = {}
for name, pts, lane, width, more in [("WegNoord", NOORD, 0, 3.4, {}), ("WegZuid", ZUID, 1, 3.4, {}), ("WegPoort", POORT, 2, 3.4, {}), ("WegStrand", STRAND, 3, 3.4, {"wades": "true"})]:
    lines[lane] = k.pad(W, name, pts, lane, width, **more)


def along(line, x, z):
    """Metres along a road to the point nearest to (x, z)."""
    best = min(range(len(line)), key=lambda i: math.dist(line[i], (x, z)))
    return sum(math.dist(a, b) for a, b in zip(line[:best], line[1:best + 1]))


def dek(name, points, model="steigerdek", width=4.4, bend=1.0, parent="Steigers", **more):
    ref, line = k.curve(name + "_curve", points, bend)
    k.node(name, "Path3D", parent, {"curve": ref, "model": M(model), "width": f(width), **more}, "steiger")
    return line


D = k.group("Steigers")
dek("SteigerNoord", [(-62, .05, -30), (-44, .05, -30), (-25.4, .05, -30)])
dek("SteigerZuid", [(-60, .05, 0), (-44, .05, 0), (-25.4, .05, 0)])
dek("SteigerPoort", [(-52, -.3, 18), (-26, -.3, 18), (-2, -.3, 18), (4, -.2, 18), (11.4, .06, 17.3)])
# The high bridge over the harbour basin: the same line as the road.
dek("Brug", [(-14, .03, -1), (-8.6, 1.9, 5), (-8, 3.4, 10), (-8, 3.4, 26), (-5, 2.4, 30), (4, .04, 31.6)], "brugdek", 4.8, only_lane=1)
dek("Havendam", [(-25.4, .05, -44), (-44, .05, -46), (-56, .05, -44), (-63, .05, -38)], "havendam", 5.0, model_width=5.0)
# Out of the water: stairs along the quay and in the basin.
for name, a, b in [("TrapKadeNoord", (-27.6, -2.2, -40), (-27.6, .1, -35)), ("TrapKadeMidden", (-27.6, -2.2, -12), (-27.6, .1, -17)), ("TrapKadeZuid", (-27.6, -2.2, 4), (-27.6, .1, -.5 + 3)), ("TrapKom", (-16, -2.2, 24.9), (-21, .1, 24.9)), ("TrapKomNoord", (-14, -2.2, 11.1), (-19, .1, 11.1))]:
    if name == "TrapKadeZuid":
        a, b = (-29.2, -2.2, 6.2), (-29.2, .05, 1.4)
    dek(name, [a, b], "brugdek", 1.7, carries_road="false")
STAD = {"grass": col("#4a4634"), "grass_shade": col("#2e2f26"), "grass_light": col("#675f42"), "hay": col("#7a6740"), "hay_amount": 0.4, "wear_width": 2.6, "dam_under_roads": "false", "sand_colour": col("#6f6653"), "sand_shade": col("#4a4538"), "sand_light": col("#8b8068")}
k.node("Veld", "StaticBody3D", G, {"size": "Vector2i(152, 132)", **STAD}, "veld")
k.node("Verte", "StaticBody3D", G, {"transform": xform(0, -0.06, 0), "size": "Vector2i(400, 400)", "cell": 2.0, "wear_width": 0.0, "hole": v2(150, 130), "solid": "false", **STAD}, "veld")
k.node("Zeewater", "Node3D", G, {"transform": xform(-190, WATER, 0), "size": v2(420, 640), "deep": col("#04080d"), "shallow": col("#0c1c22"), "light": col("#4a6672"), "wave_height": 0.16, "flow": v2(0.5, 0.12)}, "zee")
k.measure()
k.walls(k.group("Rand", G), 72, 62)

# ================================================================ quay wall and town wall
R = k.group("Muren")


def loop(name, points, model, spacing, height, thick, top, inward, breast=0.0, **more):
    """A row of wall pieces along a straight line, and one solid box for it.
    Going along it, the outside lies to the left."""
    (x0, z0), (x1, z1) = points
    ref, _ = k.curve(name + "_curve", points)
    k.node(name, "Path3D", R, {"curve": ref})
    k.rij(R + "/" + name, "Stukken", model, spacing, from_metres=f(spacing / 2), turn=90.0, follows_slope="false", **more)
    long = math.dist(points[0], points[1])
    dx, dz = (x1 - x0) / long, (z1 - z0) / long
    out = (dz, -dx)
    yaw = math.degrees(math.atan2(dx, dz))
    for part, tall, wide, off, base in [("Vorm", height, thick, -inward, top)] + ([("Borst", breast, .4, .82, top + breast)] if breast else []):
        body = name + part
        k.node(body, "StaticBody3D", R, {"transform": xform((x0 + x1) / 2 + out[0] * off, base - tall / 2, (z0 + z1) / 2 + out[1] * off, yaw)})
        k.node("Vorm", "CollisionShape3D", R + "/" + body, {"shape": k.sub("BoxShape3D", body, "size = Vector3(%s, %s, %s)" % (f(wide), f(tall), f(long)))})


# along x to the east the outside is north; along z to the south it is east.
QX = -26.9
quay = lambda name, a, b: loop(name, (a, b), "kademuur", 2.0, 3.0, 1.0, .1, .5)
quay("KadeNoord", (QX, 6), (QX, -52))
quay("KadeZuid", (QX, 38), (QX, 30))
quay("KomNoord", (-3, 10.1), (-23.4, 10.1))
quay("KomZuid", (-23.4, 25.9), (-3, 25.9))
wall = lambda name, a, b: loop(name, (a, b), "stadsmuur", 4.0, 5.6, 2.1, 4.05, 0.0, .9)
wall("MuurNoord", (-26, -51), (70, -51))
wall("MuurOost", (70, -51), (70, 38))
wall("MuurZuidOost", (70, 38), (15, 38))
wall("MuurZuidWest", (5, 38), (-27, 38))
k.prop(R, "stadspoort", 10, 38, 0, name="Stadspoort", clear=None)
for name, x, z, yaw in [("TorenNoord", -27, 9.1, -90), ("TorenZuid", -27, 26.9, -90), ("TorenHoekNW", -26.5, -50.5, -45), ("TorenHoekNO", 69.5, -50.5, -135), ("TorenHoekZO", 69.5, 37.5, 135), ("TorenHoekZW", -26.5, 38, 45)]:
    k.prop(R, "muurtoren", x, z, yaw, name=name, clear=None, at=0)
k.prop(R, "waterpoort", -27, 18, -90, name="Waterpoort", clear=None, at=0)
k.bans += [(-27, 9, 4.5), (-27, 27, 4.5), (10, 38, 7)]

# ================================================================ the square, the church, the Have
P = k.group("Kerkplein")
TOP = k.height(38, 4)
k.prop(P, "kerk_wiron", 37, -10, 0, name="Kerk", clear=None, y=-.05, foot=6)
k.node("Plein", "Node3D", P, {"transform": xform(38, TOP, 4), "size": v2(24, 11)}, "plein")
k.marker(P, "Have", "have", *END, lives=40, one='"licht"', many='"lichten"', icon='"res://sfeer/papier/beelden/lantaarn.png"')
k.node("Stukken", "Node3D", P + "/Have")
k.marker(P, "Bouwverbod", "bouwverbod", *END, radius=5.0)
k.bans += [(END[0], END[1], 6), (37, -10, 11)]
k.marker(P, "Gildetafel", "gildetafel", 46.6, 3, yaw=-80, kind="StaticBody3D")
k.marker(P, "TafelVrij", "bouwverbod", 46.6, 3, radius=3.4)
S = k.group("Start", P)
for n, (x, z) in enumerate([(42, 7.6), (44, 6.6), (44.4, 9.2), (41.8, 10), (43.2, 1), (45, -.4)]):
    k.marker(S, "Startplek%d" % (n + 1), "startplek", x, z, 0.3, yaw=100)
k.prop(P, "put", 31.6, 9.6, 20, name="Put", y=-.04)

# ================================================================ houses
H = k.group("Stad")
HOUSES = [
    # name, model, x, z, yaw (0: the front to the south)
    ("PakhuisNoord", "pakhuis", -12, -40.5, -90), ("PakhuisMidden", "pakhuis", -12, -20.4, -90), ("PakhuisZuid", "pakhuis", -12, -9.6, -90),
    ("NoordEen", "stadshuis_steen", 1, -37.4, 0), ("NoordTwee", "stadshuis_hout", 9, -37.2, 0), ("NoordDrie", "stadshuis_steen", 17.2, -36.6, 4), ("NoordVier", "stadshuis_laag", 26, -33.4, 0),
    ("NoordVijf", "stadshuis_hout", 35, -34, 0), ("NoordZes", "stadshuis_steen", 43.4, -33.6, -5), ("NoordZeven", "stadshuis_laag", 52.4, -32, -14),
    ("MiddenEen", "stadshuis_laag", 1.4, -21, 180), ("MiddenTwee", "stadshuis_steen", 9.6, -21.4, 180),
    ("MarktEen", "stadshuis_hout", 1.2, -11, 0), ("MarktTwee", "stadshuis_laag", 9.6, -11.4, 0),
    ("OostEen", "stadshuis_steen", 63, -19, -90), ("OostTwee", "stadshuis_hout", 63.6, -9.6, -90), ("OostDrie", "stadshuis_laag", 63.6, 9, -90), ("OostVier", "stadshuis_steen", 63, 18.4, -90),
    ("ZuidEen", "stadshuis_hout", 40, 25.6, 180), ("ZuidTwee", "stadshuis_steen", 48.4, 25.8, 180), ("ZuidDrie", "stadshuis_laag", 56.6, 25.4, 184), ("ZuidWest", "stadshuis_laag", -16.6, 32, 180),
]
for name, model, x, z, yaw in HOUSES:
    k.prop(H, model, x, z, yaw, name=name, clear=None, y=-.05, foot=3)
    k.bans.append((x, z, 6))
turned = lambda x, z, yaw, dx, dz: (x + math.cos(math.radians(yaw)) * dx + math.sin(math.radians(yaw)) * dz, z - math.sin(math.radians(yaw)) * dx + math.cos(math.radians(yaw)) * dz)

# Where a tower may stand high up.
T = k.group("Daken")


def dak(name, x, y, z, w, d, yaw=0.0):
    k.node(name, "Marker3D", T, {"transform": xform(x, y, z, yaw), "size": v2(w, d)}, "bouwdak")


for name, model, x, z, yaw in HOUSES:
    base = k.lowest(x, z, 3) - .05
    if model == "stadshuis_laag":
        dak("Dak" + name, *[(p[0], base + 3.52, p[1]) for p in [turned(x, z, yaw, 0, -2.2)]][0], 7.3, 4.2, yaw)
    if model == "pakhuis":
        dak("Dak" + name, *[(p[0], base + 4.21, p[1]) for p in [turned(x, z, yaw, 0, 7.7)]][0], 6, 3.3, yaw)
for name, x, z in [("DakTorenNoord", -27, 9.1), ("DakTorenZuid", -27, 26.9), ("DakTorenNW", -26.5, -50.5), ("DakTorenNO", 69.5, -50.5), ("DakTorenZO", 69.5, 37.5), ("DakTorenZW", -26.5, 38)]:
    dak(name, x, 7.03, z, 6.4, 6.4)
dak("DakPoort", 10, 7.07, 38, 10, 5.4)
dak("DakZuidwal", 40, 3.9, 35.4, 32, 3)
dak("DakNoordwal", 30, 3.9, -47.4, 32, 3)

# Stairs up to them, and planks from one to the next: the way over the roofs.
stairs = lambda name, a, b, width=1.8: dek(name, [a, b], "brugdek", width, carries_road="false")
stairs("OpMarktTwee", (18.0, 0, -13.6), (13.0, 3.5, -13.6))
stairs("OpPakhuisZuid", (-19.8, 0, -.9 - 1.6), (-19.8, 4.2, -7.2), 1.6)
stairs("PakhuisBrug", (-19.8, 4.2, -12.2), (-19.8, 4.2, -17.8), 2.0)
stairs("DakBrug", (9.6, 3.5, -15.4), (4.4, 3.5, -17.2), 1.6)
stairs("OpZuidWest", (-8.2, 0, 34.4), (-13.2, 3.5, 34.4), 1.7)
stairs("OpPoort", (23.4, 4.05, 37.7), (15.0, 8.2, 37.7), 1.6)
stairs("OpToren", (-17.6, 3.5, 33.9), (-23.9, 8.0, 28.4), 1.6)
stairs("OpTorenZuid", (-27, 7.03, 20.8), (-27, 8.0, 23.2), 1.7)
stairs("OpTorenNoord", (-27, 7.03, 15.2), (-27, 8.0, 12.8), 1.7)
stairs("OpPakhuisNoord", (-19.8, 0, -32.4), (-19.8, 4.2, -37.8), 1.6)
stairs("OpNoordwest", (-14, 4.05, -50.8), (-23.0, 8.0, -50.6), 1.6)
stairs("OpNoordoost", (69.8, 4.05, -39), (69.6, 8.0, -47), 1.6)
stairs("OpZuidoost", (69.8, 4.05, 26), (69.6, 8.0, 34), 1.6)
B = k.group("Bokken", D)
for n, (x, z, y, yaw) in enumerate([(-8, 9.4, 3.3, 0), (-8, 13.6, 3.4, 0), (-8, 22.4, 3.4, 0), (-8, 26.4, 3.35, 0), (-3.6, 30.6, 2.0, 70)]):
    k.prop(B, "brugbok", x, z, yaw, at=y, clear=None, solid=False, name="Bok%d" % (n + 1))
for name, x, y, z, far in [("Kabelbaan", 7.4, 7.07, 36.4, (28.5, 11.6))]:
    down = k.height(*far) - y
    k.node(name, "Marker3D", D, {"transform": xform(x, y, z), "kind": '"tokkelbaan"', "far": "Vector3(%s, %s, %s)" % (f(far[0] - x), f(down), f(far[1] - z))}, "bouwwerk")

# ================================================================ cobbles
for lane, name, x, z, lift in [(0, "WegNoord", -25.6, -30, .03), (1, "WegZuid", -25.6, 0, .038), (2, "WegPoort", 11, 17.4, .046), (3, "WegStrand", 10, 46, .022)]:
    more = {"from_metres": f(along(lines[lane], x, z)), "lift": f(lift), "extra": "0.5"}
    if lane == 1:
        more["to_metres"] = f(along(lines[1], -14.5, -1))
        k.node("KeienStad", "Node3D", W + "/" + name, {**more, "from_metres": f(along(lines[1], 4.4, 31.6)), "to_metres": "0.0"}, "keienweg")
    k.node("Keien", "Node3D", W + "/" + name, more, "keienweg")
for name, x, z, w, d in [("Vismarkt", 5.5, -1.4, 19, 10), ("Kade", -21, -34.9, 9, 6), ("KadeZuid", -18, 5.6, 9, 7), ("Poortplein", 18, 31, 9, 5), ("Kaaipunt", 16, 22, 7, 5)]:
    k.node(name, "Node3D", R, {"transform": xform(x, k.height(x, z), z), "size": v2(w, d), "lift": 0.014}, "plein")

# ================================================================ veins
A = k.group("Aders")
for name, x, z, stof, model, yaw, ox, oz, every, ready in [
        ("IJzerPlein", 50.5, 9.5, "ijzer", "ijzerbank", -60, 1.6, 1.8, 5.0, 4), ("IJzerNoord", 28, -24.5, "ijzer", "ijzerbank", 0, 0, -2.4, 5.0, 4),
        ("TurfZuidwal", 30, 27.6, "turf", "turfbank", 180, 0, 2.2, 4.0, 5), ("TurfOostmuur", 58, -29, "turf", "turfbank", -40, 2.0, -1.8, 4.0, 5),
        ("BarnsteenStrand", -14, 56, "barnsteen", "barnsteenbult", 0, 0, 2.4, 6.0, 4), ("BarnsteenKom", -19, 20.6 + 8, "barnsteen", "barnsteenbult", 90, 0, 0, 7.0, 3)]:
    if name == "BarnsteenKom":
        x, z = 2.6, 7.4
        ox, oz = 0, 2.2
    k.marker(A, name, "ader", x, z, stof='"%s"' % stof, every_seconds=every, ready_max=ready)
    k.prop(A, model, x + ox, z + oz, yaw, name=name + "Bank", y=-.1, foot=.8, clear=.2)
    k.marker(A, name + "Vrij", "bouwverbod", x, z, radius=2.0)
    k.bans.append((x, z, 3))
# The seventh lies out on the mole, on its deck.
k.node("BarnsteenHavendam", "Marker3D", A, {"transform": xform(-60.6, .05, -40.6), "stof": '"barnsteen"', "every_seconds": 3.5, "ready_max": 6}, "ader")
k.prop(A, "barnsteenbult", -62.4, -38.4, 40, at=0.0, clear=None, name="BarnsteenHavendamBank", scale=.8)

# ================================================================ the ships
V = k.group("Vloot")


def schip(name, lane, points, **more):
    ref, _ = k.curve(name + "_curve", [(x, WATER, z) for x, z in points])
    k.node(name, "Path3D", V, {"curve": ref, "model": M("koggeschip"), "lane": lane, **more}, "schip")


schip("SchipNoord", 0, [(-175, -64), (-130, -48), (-92, -36), (-69.4, -30)])
schip("SchipZuid", 1, [(-180, 22), (-130, 10), (-92, 2), (-67.4, 0)])
schip("SchipPoort", 2, [(-172, 60), (-130, 40), (-90, 22), (-59.4, 18)])
schip("SchipStrand", 3, [(-168, 96), (-130, 78), (-90, 60), (-53, 54.5)])
schip("Schipper", 0, [(-190, -20), (-140, -14), (-96, -16), (-62, -22.4)], opens_wave=-1, ship_size=1.55, sail_seconds=38.0, lamp=k.res("PackedScene", "res://sfeer/schipperslamp.tscn"), lamp_at="Vector3(0, 3.1, -5.4)")
for n, (x, z, yaw, s) in enumerate([(-142, -78, 80, 1.1), (-160, -4, 100, 1.2), (-150, 44, 85, 1.0), (-186, -40, 95, 1.2), (-190, 74, 70, 1.1)]):
    k.prop(V, "koggeschip", x, z, yaw, name="Zeil%d" % (n + 1), at=WATER, solid=False, clear=None, scale=s, tip=(0, 5 - n * 2.4))

# ================================================================ forty lights
# The highest number goes out first: from the sea to the church.
own = lambda name: 'NodePath("../../../../Stad/%s")' % name
LIGHTS = []
light = lambda x, z, post=True, y=0.0, house=None, **more: LIGHTS.append((x, z, post, y, house, more))
for name, model, x, z, yaw in HOUSES:
    lx, lz = turned(x, z, yaw, {"stadshuis_steen": 2.7, "stadshuis_hout": 3.1, "stadshuis_laag": 3.2, "pakhuis": 5.4}[model], {"stadshuis_steen": 5.1, "stadshuis_hout": 5.2, "stadshuis_laag": 5.0, "pakhuis": 7.6}[model])
    light(lx, lz, house=name)
for x, z in [(-24.6, -26.8), (-24.6, -33.4), (-24.6, 3.2), (-24.8, -8), (-5, -26.9), (13.4, -26.4), (17.4, -5), (-4.4, 8.6), (13.6, 20.4), (7.4, 33.4), (13.6, 32.6), (26.4, 24.4), (24, 5.4), (29.6, -1.0), (33.2, 1.0), (42.2, 2.2), (47.6, 9), (3.4, 28.6)]:
    light(x, z)
LIGHTS.sort(key=lambda l: math.dist(l[:2], END))
assert len(LIGHTS) == 40, len(LIGHTS)
home = k.height(*END)
for n, (x, z, post, y, house, more) in enumerate(LIGHTS):
    if k.off_lane(x, z) < .25:
        k.problems.append("light %d stands on a road (%.1f, %.1f)" % (n, x, z))
    props = {"transform": xform(x - END[0], k.height(x, z) + y - home, z - END[1]), **more}
    if house:
        props["windows"] = "Array[NodePath]([%s])" % own(house)
    if n in (0, 3, 7, 14, 24, 33):
        props["shadows"] = "true"
    k.node("Licht%d" % (n + 1), "Node3D", P + "/Have/Stukken", props, "stadslicht")
    k.stood.append((x, z))

# ================================================================ what lies about
Q = k.group("Kade")
r = k.rng
for x, z, y in [(-22.6, -36.4, 0), (-21.7, -36.8, 0), (-22.2, -36.6, .8), (-23.4, -14, 0), (-23.6, -12.8, 0), (-15.4, 8.2, 0), (-16.3, 8, 0), (-15.8, 8.1, .8), (16.4, -16.6, 0), (-1.2, 3.2, 0), (21, 31.6, 0), (22, 31.9, 0)]:
    k.prop(Q, "kist", x, z, r.uniform(-20, 20), y=y - .03, clear=.1)
for x, z in [(-24.2, -23.6), (-23.4, -23.9), (-23.8, -22.9), (-18.4, 8.4), (-24.3, 5), (15.4, -7.2), (16.2, -6.6), (13.4, 24.2), (-22.6, 33.6), (26.6, -28.6), (52, 16.4), (46, -20)]:
    k.prop(Q, "ton", x, z, r.uniform(0, 360), y=-.03, scale=r.uniform(.9, 1.05), clear=.1)
for x, z, a in [(8.6, .6, 10), (3, 1.2, -8)]:
    k.prop(Q, "marktkraam", x, z, a, foot=1)
for x, z, a in [(-18, -26, 80), (15.6, 4, 30), (54, -3, 100)]:
    k.prop(Q, "kar", x, z, a, foot=1, clear=.6)
for x, z, a in [(-24.2, -5.2, 80), (-21.6, -46.4, 100), (-20, 55.4, 20), (-33.6, 47, 70)]:
    k.prop(Q, "fuikenrek", x, z, a, foot=.8, y=-.05, clear=.6)
for x, z, a in [(-24, 47, 30), (-18, 46.4, 80), (-2, 55.6, 10), (-30, 57, 120)]:
    k.prop(Q, "drijfhout", x, z, a, foot=.6, y=-.05, clear=.4)
k.prop(Q, "scheepswrak", 18, 54, 20, name="Wrak", foot=2, y=-.3)
BO = k.group("Bomen", on_ground=True)
k.scatter(BO, "dode_boom", [(54, -13), (56, 4), (22.6, -40.4), (30, 57), (44, 52), (60, 46), (55, 31), (-6, 44), (36, 44), (66, 56), (52, 58), (62, 29)], clear=1.6)
k.scatter(BO, "knotwilg", [(24, 18), (52, 20), (30, -19.4), (57, -24), (46, 17)], clear=1.4)
ST = k.group("Strooisel")
for n, (x, z, rad, count) in enumerate([(40, 50, 22, 420), (8, 55, 12, 160), (60, 2, 9, 110), (28, 20, 8, 80), (50, -24, 10, 110), (22, 57, 9, 120)]):
    k.strew(ST, "Gras%d" % (n + 1), "graspol", x, z, rad, count, 60 + n, .7, 1.3)
for n, (x, z, rad, count) in enumerate([(4, 58, 7, 110), (0, 43, 6, 60)]):
    k.strew(ST, "Riet%d" % (n + 1), "riet", x, z, rad, count, 80 + n, .8, 1.4, sink=.08)

# ================================================================ who came, and in which coat
C = k.group("Spoor")
k.prop(C, "jassenhoop", -21.6, -25.4, 20, name="Jassen", y=-.03, clear=.3)
k.prop(C, "natte_jas", -24.2, -19.6, 100, name="NatteJas")
k.words(C, "JassenBord", "Aangespoeld goed.\nOp te halen door de eigenaar.", -21.6, -25.4, 2.2, letters=32, pixel=.004, seen_from=8.0)
k.prop(C, "naambord", -21, 1.9 + 4.4, 180, name="Register", y=-.04, clear=.3)
k.words(C, "Namen", "Uitgevaren naar Eirland, 1036\nWobbe Tammes · Geertrui Wobbes\nSyvert de Kuiper en zes kinderen\nMachteld van der Laan\nNoch 214. De schipper heeft de lijst.", -21, 6.3, 3.5, letters=30, pixel=.004, seen_from=9.0)
k.words(C, "KlokBord", "Luiden bij onraad.\nBij twijfel ook.", 30, -3.6, 2.4 - 0, letters=30, pixel=.004, seen_from=7.0)
k.words(C, "MuurBord", "Muur tegen de Denen.\nTot op heden geen Denen.", 14.4, 34.2, 2.4, letters=30, pixel=.004, seen_from=8.0)

# ================================================================ nobody looks here
Z = k.group("Geheim")
# On the far corner tower stands the guard against Danes, who was never relieved.
k.prop(Z, "standbeeld", 70.4, 38.4, -120, name="Torenwacht", at=7.03, clear=None, scale=.5)
k.node("WachtBord", "Node3D", Z, {"transform": xform(70.4, 9.3, 38.4), "text": json.dumps("Aflossing volgt.\n- het stadsbestuur, 987", ensure_ascii=False), "letters": 30, "pixel": .004, "seen_from": 8.0}, "bordje")
k.prop(Z, "kist", 71.4, 36.6, 20, name="Avondeten", at=7.0, clear=None)
k.write()
