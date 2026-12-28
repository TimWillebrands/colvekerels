#!/usr/bin/env python3
"""Writes modules/aanwas/groeiweb.tres, the growth web of the aanwas module.

The layout is computed: three arms, one each for the Mepper, the Hardrijder and
the Bouwkundige, start near the middle and fan outward; two kinds of bridge join each pair of neighbouring arms (a short
one near the middle, a long one along the outside). A class without an arm (the
Ratelaar) starts between two arms, on their bridges, with a short twig of its
own that joins the inner bridge to the outer one. The content is the
tables below. After writing, the web can be edited in the inspector; running
this again OVERWRITES those edits.

    python3 modules/aanwas/maak_web.py

Positions are in book units (pixels at the book's normal zoom), y down, the
middle of the web at (0, 0).
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "groeiweb.tres")

# Radii and angles of the layout, in book units and degrees.
START_R = 150      # start nodes
FLANK_R = 200      # the two flank nodes beside each start
FLANK_DEG = 35
TRUNK_R = 250      # the first node out from the start
SIDE_R = (340, 440)          # side branch: one small node, then its groot node
SIDE_DEG = (22, 28)
MID_R = (340, 430, 530)      # middle branch: two small nodes, then its groot node
INNER_R = 250      # the short bridge between two arms
INNER_DEG = (52, 68)         # from the arm's angle toward the next arm
OUTER_R = (480, 500, 480)    # the long bridge along the outside
OUTER_DEG = (45, 60, 75)

# One node: (id, label, description, mods, shows). Every description says
# exactly what the node gives. `shows` is what the node changes on the doll of
# whoever takes it, by the names of `trimmings` (1: worn) and `accents` (a limb
# that much thicker or leaner) on modules/kolvers/figuren/pop.tscn. A start is
# given, not taken, and shows nothing.
ARMS = [
    {
        "class": "mepper", "angle": -90,
        "start": ("eerste_klap", "Eerste klap", "Startbonus  ·  Balschade +5%", {"slag.schade": 0.05}),
        "trunk": ("vaste_hand", "Vaste hand", "Schade per bal +8%", {"slag.schade": 0.08}, {"armen": 0.08}),
        "flank_next": ("aanloop", "Aanloop", "Loopsnelheid +4%  ·  Balsnelheid +3%", {"loop.snelheid": 0.04, "slag.kracht": 0.03}, {"armen": 0.04, "benen": -0.04}),
        "flank_prev": ("smidsvuur", "Smidsvuur", "Balsnelheid +5%", {"slag.kracht": 0.05}, {"schort": 1}),
        "mid": [
            ("zware_kop", "Zware kop", "Schade per bal +10%", {"slag.schade": 0.1}, {"handen": 0.12}),
            ("dwars_erdoor", "Dwars erdoor", "30% minder snelheidsverlies bij doorboren", {"slag.doorslag": 0.3}, {"armen": 0.08}),
            ("stoommoker", "Stoommoker", "Schade per bal +30%", {"slag.schade": 0.3}, {"ketel": 1, "armen": 0.08}),
        ],
        "side_next": [
            ("plof", "Plof", "Boogslag  ·  Straal +15%", {"slag.inslag": 0.15}, {"romp": 0.05}),
            ("kanonskogel", "Kanonskogel", "Boogslag  ·  Trekt geesten 50% harder aan", {"slag.zuig": 0.5}, {"bandelier": 1, "romp": 0.05}),
        ],
        "side_prev": [
            ("losse_pols", "Losse pols", "12% sneller opwinden  ·  10% sneller herstellen", {"slag.opwinden": 0.12, "slag.herstel": 0.1}, {"handen": 0.12}),
            ("volle_zwaai", "Volle zwaai", "Volle slag  ·  Balsnelheid +25%", {"slag.vol": 0.25}, {"epauletten": 1, "armen": 0.12}),
        ],
    },
    {
        "class": "hardrijder", "angle": 30,
        "start": ("ijsbaan", "IJsbaan", "Startbonus  ·  Loopsnelheid +5%", {"loop.snelheid": 0.05}),
        "trunk": ("rappe_benen", "Rappe benen", "Loopsnelheid +6%", {"loop.snelheid": 0.06}, {"benen": -0.07}),
        "flank_next": ("raapnet", "Raapnet", "Duiten oprapen  ·  Bereik +30%", {"loop.raap": 0.3}, {"gordel": 1}),
        "flank_prev": ("kruitzak", "Kruitzak", "Knallen  ·  10% sneller herladen", {"knal.herladen": 0.1}, {"romp": -0.05}),
        "mid": [
            ("wijde_streek", "Wijde streek", "Loopsnelheid +6%", {"loop.snelheid": 0.06}, {"sjaal": 1}),
            ("klompen_uit", "Klompen uit", "Spronghoogte +10%", {"loop.sprong": 0.1}, {"benen": -0.07}),
            ("elfstedenbenen", "Elfstedenbenen", "Loopsnelheid +20%", {"loop.snelheid": 0.2}, {"schaatsen": 1, "medaille": 1, "benen": -0.07}),
        ],
        "side_next": [
            ("gesmeerde_katrol", "Gesmeerde katrol", "Snelheid op de tokkelbaan +20%", {"tokkel.snelheid": 0.2}, {"armen": -0.08}),
            ("kermisvlucht", "Kermisvlucht", "Springplank  ·  Kracht +35%", {"springplank.kracht": 0.35}, {"vleugels": 1, "romp": -0.05}),
        ],
        "side_prev": [
            ("trippen", "Trippen onder", "Loopsnelheid in het veen +25%", {"loop.dras": 0.25}, {"benen": -0.05}),
            ("wadloper", "Wadloper", "Loopsnelheid in het veen +60%", {"loop.dras": 0.6}, {"waadlaarzen": 1}),
        ],
    },
    {
        "class": "bouwkundige", "angle": 150,
        "start": ("tekentafel", "Tekentafel", "Startbonus  ·  Torenkosten −5%", {"bouw.korting": 0.05}),
        "trunk": ("vlijt", "Vlijt", "Torens 15% sneller bouwen", {"bouw.tempo": 0.15}, {"gordel": 1}),
        "flank_next": ("eelt", "Eelt", "Torenschade +5%", {"bouw.toren_schade": 0.05}, {"handen": 0.12}),
        "flank_prev": ("lichte_planken", "Lichte planken", "Kosten van bouwstukken −5%", {"bouwsel.korting": 0.05}, {"armen": 0.05}),
        "mid": [
            ("scherp_gesteld", "Scherp gesteld", "Torens schieten 8% sneller", {"bouw.toren_tempo": 0.08}, {"planrol": 1}),
            ("hoge_kijk", "Hoge kijk", "Torenbereik +10%", {"bouw.toren_bereik": 0.1}, {"romp": 0.05}),
            ("meesterhand", "Meesterhand", "Torenschade +30%", {"bouw.toren_schade": 0.3}, {"gildeketen": 1, "handen": 0.1}),
        ],
        "side_next": [
            ("zuinig", "Zuinig", "Torenkosten −8%", {"bouw.korting": 0.08}, {"romp": 0.05}),
            ("koopmansgeest", "Koopmansgeest", "Torenkosten −15%", {"bouw.korting": 0.15}, {"buidel": 1, "romp": 0.08}),
        ],
        "side_prev": [
            ("vlonderwerk", "Vlonderwerk", "Kosten van bouwstukken −10%", {"bouwsel.korting": 0.1}, {"schort": 1}),
            ("lange_arm", "Lange arm", "Bouwstukken 50% verder plaatsen", {"bouwsel.bereik": 0.5}, {"meetlat": 1, "armen": 0.05}),
        ],
    },
]

# Bridges from arm i to arm i + 1 (the next one clockwise), in ARMS order.
INNER = [
    [("korte_lont", "Korte lont", "Knallen  ·  8% sneller herladen", {"knal.herladen": 0.08}, {"handen": 0.06}),
     ("bokkesprong", "Bokkesprong", "Spronghoogte +6%", {"loop.sprong": 0.06}, {"benen": -0.05})],
    [("loopplank", "Loopplank", "Springplank  ·  Kracht +10%", {"springplank.kracht": 0.1}, {"benen": -0.04}),
     ("plankier", "Plankier", "Bouwstukken 15% verder plaatsen", {"bouwsel.bereik": 0.15}, {"gordel": 1})],
    [("aambeeld", "Aambeeld", "Torens 10% sneller bouwen", {"bouw.tempo": 0.1}, {"schort": 1}),
     ("hamerslag", "Hamerslag", "Schade per bal +6%", {"slag.schade": 0.06}, {"armen": 0.06})],
]
OUTER = [
    [("buskruit", "Buskruit", "Knallen  ·  10% sneller herladen", {"knal.herladen": 0.1}, {"romp": 0.04}),
     ("kanonnier", "Kanonnier", "Boogslag  ·  Straal +8%  ·  Spronghoogte +5%",
      {"slag.inslag": 0.08, "loop.sprong": 0.05}, {"armen": 0.04, "benen": -0.04}),
     ("polsstok", "Polsstok", "Spronghoogte +8%", {"loop.sprong": 0.08}, {"benen": -0.06})],
    [("glijlijn", "Glijlijn", "Snelheid op de tokkelbaan +15%", {"tokkel.snelheid": 0.15}, {"sjaal": 1}),
     ("steigerloper", "Steigerloper", "Loopsnelheid +4%  ·  Bouwstukken 10% verder plaatsen",
      {"loop.snelheid": 0.04, "bouwsel.bereik": 0.1}, {"benen": -0.04, "armen": 0.04}),
     ("timmerwerf", "Timmerwerf", "Kosten van bouwstukken −8%", {"bouwsel.korting": 0.08}, {"planrol": 1})],
    [("vestingbouw", "Vestingbouw", "Torenbereik +6%", {"bouw.toren_bereik": 0.06}, {"romp": 0.04}),
     ("geschutgieterij", "Geschutgieterij", "Torenschade +6%  ·  Balschade +6%",
      {"bouw.toren_schade": 0.06, "slag.schade": 0.06}, {"armen": 0.05, "romp": 0.04}),
     ("gietijzer", "Gietijzer", "15% minder snelheidsverlies bij doorboren", {"slag.doorslag": 0.15}, {"armen": 0.07})],
]

# Classes that start between two arms: from the inner bridge `after` that arm of
# ARMS, out along a twig to the middle of the outer one.
TWIG_R = (335, 415)
TWIGS = [
    {
        "class": "ratelaar", "after": 2,
        "start": ("knikkerzak", "Knikkerzak", "Startbonus  ·  Balschade +5%", {"slag.schade": 0.05}),
        "nodes": [
            ("strakke_pols", "Strakke pols", "Ratelslag  ·  Spreiding −25%", {"slag.spreiding": 0.3333}, {"armen": 0.05}),
            ("vlugge_vingers", "Vlugge vingers", "Slagen  ·  10% sneller herstellen", {"slag.herstel": 0.1}, {"handen": 0.12}),
        ],
    },
]

nodes = []  # dicts in the order they are written
by_id = {}


def polar(radius, degrees):
    a = math.radians(degrees)
    return (round(radius * math.cos(a)), round(radius * math.sin(a)))


def add(entry, pos, size="klein", start_for="", links=()):
    node_id, label, description, mods, *rest = entry
    shows = rest[0] if rest else {}
    assert bool(shows) != (size == "start"), "a node taken shows something, a start does not: " + node_id
    assert node_id not in by_id, "id used twice: " + node_id
    node = {"id": node_id, "label": label, "description": description, "mods": mods, "shows": shows,
            "pos": pos, "links": list(links), "size": size, "start_for": start_for}
    nodes.append(node)
    by_id[node_id] = node
    return node_id


ends = []  # per arm: (flank_prev, flank_next, side_prev groot, side_next groot)
for arm in ARMS:
    t = arm["angle"]
    start = add(arm["start"], polar(START_R, t), "start", arm["class"])
    flank_prev = add(arm["flank_prev"], polar(FLANK_R, t - FLANK_DEG), links=[start])
    flank_next = add(arm["flank_next"], polar(FLANK_R, t + FLANK_DEG), links=[start])
    trunk = add(arm["trunk"], polar(TRUNK_R, t), links=[start])
    last = trunk
    for index, entry in enumerate(arm["mid"]):
        last = add(entry, polar(MID_R[index], t), "groot" if index == len(arm["mid"]) - 1 else "klein", links=[last])
    side_ends = {}
    for side, sign, flank in (("side_prev", -1, flank_prev), ("side_next", 1, flank_next)):
        last = trunk
        for index, entry in enumerate(arm[side]):
            size = "groot" if index == len(arm[side]) - 1 else "klein"
            # The first side node also joins the flank, so a ring goes round
            # the start and the arm can be entered from either bridge.
            joined = [last, flank] if index == 0 else [last]
            last = add(entry, polar(SIDE_R[index], t + sign * SIDE_DEG[index]), size, links=joined)
        side_ends[side] = last
    ends.append((flank_prev, flank_next, side_ends["side_prev"], side_ends["side_next"]))

for index, arm in enumerate(ARMS):
    t = arm["angle"]
    after = (index + 1) % len(ARMS)
    last = ends[index][1]
    for step, entry in enumerate(INNER[index]):
        last = add(entry, polar(INNER_R, t + INNER_DEG[step]), links=[last])
    by_id[ends[after][0]]["links"].append(last)
    last = ends[index][3]
    for step, entry in enumerate(OUTER[index]):
        last = add(entry, polar(OUTER_R[step], t + OUTER_DEG[step]), links=[last])
    by_id[ends[after][2]]["links"].append(last)

for twig in TWIGS:
    index = twig["after"]
    t = ARMS[index]["angle"] + 60
    start = add(twig["start"], polar(START_R, t), "start", twig["class"], links=[entry[0] for entry in INNER[index]])
    last = start
    for step, entry in enumerate(twig["nodes"]):
        last = add(entry, polar(TWIG_R[step], t), links=[last])
    by_id[last]["links"].append(OUTER[index][1][0])


# --- checks ---------------------------------------------------------------

closest = min(math.dist(a["pos"], b["pos"]) for i, a in enumerate(nodes) for b in nodes[i + 1:])
assert closest >= 60, "two nodes are only %.0f apart" % closest
neighbours = {n["id"]: set() for n in nodes}
for n in nodes:
    for other in n["links"]:
        neighbours[n["id"]].add(other)
        neighbours[other].add(n["id"])
seen, todo = set(), [nodes[1]["id"]]
while todo:
    here = todo.pop()
    if here not in seen and by_id[here]["size"] != "start":
        seen.add(here)
        todo.extend(neighbours[here])
worn = [{name for name, amount in n["shows"].items() if amount >= 1} for n in nodes if n["size"] == "groot"]
others = [set(n["shows"]) for n in nodes if n["size"] == "klein"]
for index, mine in enumerate(worn):
    assert mine.difference(*(w for i, w in enumerate(worn) if i != index), *others), "a groot node shows nothing of its own"
# Start nodes are never taken, so the web must hold together without them.
assert len(seen) == len(nodes) - len(ARMS) - len(TWIGS), "the web falls apart without its starts"


# --- writing --------------------------------------------------------------

def text(value):
    return '"%s"' % value.replace("\\", "\\\\").replace('"', '\\"')


def number(value):
    return ("%.4f" % value).rstrip("0").rstrip(".") if value != int(value) else "%d.0" % value


lines = ['[gd_resource type="Resource" script_class="Groeiweb" format=3]', "",
         '[ext_resource type="Script" path="res://modules/aanwas/groeiweb.gd" id="1_web"]',
         '[ext_resource type="Script" path="res://modules/aanwas/webknoop.gd" id="2_knoop"]', ""]
for n in nodes:
    mods = ",\n".join("%s: %s" % (text(k), number(v)) for k, v in sorted(n["mods"].items()))
    shows = ",\n".join("%s: %s" % (text(k), number(v)) for k, v in sorted(n["shows"].items()))
    lines += [
        '[sub_resource type="Resource" id="Knoop_%s"]' % n["id"],
        "resource_name = %s" % text(n["label"]),
        'script = ExtResource("2_knoop")',
        "id = %s" % text(n["id"]),
        "label = %s" % text(n["label"]),
        "description = %s" % text(n["description"]),
        "mods = {\n%s\n}" % mods,
        "shows = Dictionary[String, float]({\n%s\n})" % shows,
        "position = Vector2(%d, %d)" % n["pos"],
        "links = PackedStringArray(%s)" % ", ".join(text(l) for l in n["links"]),
        "size = %s" % text(n["size"]),
        "start_for = %s" % text(n["start_for"]),
        "",
    ]
lines += ["[resource]", 'script = ExtResource("1_web")',
          'nodes = Array[ExtResource("2_knoop")]([%s])' % ", ".join('SubResource("Knoop_%s")' % n["id"] for n in nodes), ""]
with open(OUT, "w") as f:
    f.write("\n".join(lines))
groot = sum(1 for n in nodes if n["size"] == "groot")
print("wrote %s: %d nodes (%d groot, %d start), closest pair %.0f apart" % (
    OUT, len(nodes), groot, sum(1 for n in nodes if n["size"] == "start"), closest))
