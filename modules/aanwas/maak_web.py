#!/usr/bin/env python3
"""Writes modules/aanwas/groeiweb.tres, the growth web of the aanwas module.

The layout is computed: three arms, one per class, start near the middle and
fan outward; two kinds of bridge join each pair of neighbouring arms (a short
one near the middle, a long one along the outside). The content is the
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

# One node: (id, label, description, mods). Every description says exactly
# what the node gives.
ARMS = [
    {
        "class": "mepper", "angle": -90,
        "start": ("eerste_klap", "Eerste klap", "Hier begint de Mepper. Je ballen doen 5% meer schade.", {"slag.schade": 0.05}),
        "trunk": ("vaste_hand", "Vaste hand", "Je ballen doen 8% meer schade.", {"slag.schade": 0.08}),
        "flank_next": ("aanloop", "Aanloop", "Je loopt 4% harder en je ballen vliegen 3% harder.", {"loop.snelheid": 0.04, "slag.kracht": 0.03}),
        "flank_prev": ("smidsvuur", "Smidsvuur", "Je ballen vliegen 5% harder.", {"slag.kracht": 0.05}),
        "mid": [
            ("zware_kop", "Zware kop", "Je ballen doen 10% meer schade.", {"slag.schade": 0.1}),
            ("dwars_erdoor", "Dwars erdoor", "Een bal die door een geest heen gaat, verliest 30% minder vaart.", {"slag.doorslag": 0.3}),
            ("stoommoker", "Stoommoker", "Je ballen doen 30% meer schade.", {"slag.schade": 0.3}),
        ],
        "side_next": [
            ("plof", "Plof", "Waar je boogslag neerkomt, raakt hij geesten in een 15% wijdere kring.", {"slag.inslag": 0.15}),
            ("kanonskogel", "Kanonskogel", "Waar je boogslag neerkomt, trekt hij geesten 50% harder naar zich toe.", {"slag.zuig": 0.5}),
        ],
        "side_prev": [
            ("losse_pols", "Losse pols", "Je windt 12% sneller op en bent 10% eerder toe aan de volgende slag.", {"slag.opwinden": 0.12, "slag.herstel": 0.1}),
            ("volle_zwaai", "Volle zwaai", "Een slag die helemaal is opgewonden, geeft de bal 25% extra vaart.", {"slag.vol": 0.25}),
        ],
    },
    {
        "class": "hardrijder", "angle": 30,
        "start": ("ijsbaan", "IJsbaan", "Hier begint de Hardrijder. Je loopt 5% harder.", {"loop.snelheid": 0.05}),
        "trunk": ("rappe_benen", "Rappe benen", "Je loopt 6% harder.", {"loop.snelheid": 0.06}),
        "flank_next": ("raapnet", "Raapnet", "Je raapt duiten op van 30% verder weg.", {"loop.raap": 0.3}),
        "flank_prev": ("kruitzak", "Kruitzak", "Je knallen laden 10% sneller op.", {"knal.herladen": 0.1}),
        "mid": [
            ("wijde_streek", "Wijde streek", "Je loopt 6% harder.", {"loop.snelheid": 0.06}),
            ("klompen_uit", "Klompen uit", "Je springt 10% hoger.", {"loop.sprong": 0.1}),
            ("elfstedenbenen", "Elfstedenbenen", "Je loopt 20% harder.", {"loop.snelheid": 0.2}),
        ],
        "side_next": [
            ("gesmeerde_katrol", "Gesmeerde katrol", "Aan de tokkelbaan glijd je 20% sneller.", {"tokkel.snelheid": 0.2}),
            ("kermisvlucht", "Kermisvlucht", "Een springplank gooit je 35% harder weg.", {"springplank.kracht": 0.35}),
        ],
        "side_prev": [
            ("trippen", "Trippen onder", "In het moeras loop je 25% sneller.", {"loop.dras": 0.25}),
            ("wadloper", "Wadloper", "In het moeras loop je 60% sneller.", {"loop.dras": 0.6}),
        ],
    },
    {
        "class": "bouwkundige", "angle": 150,
        "start": ("tekentafel", "Tekentafel", "Hier begint de Bouwkundige. Torens kosten jou 5% minder.", {"bouw.korting": 0.05}),
        "trunk": ("vlijt", "Vlijt", "Je torens staan 15% sneller overeind.", {"bouw.tempo": 0.15}),
        "flank_next": ("eelt", "Eelt", "Torens die jij bouwt doen 5% meer schade.", {"bouw.toren_schade": 0.05}),
        "flank_prev": ("lichte_planken", "Lichte planken", "Bouwstukken zoals vlonders kosten jou 5% minder.", {"bouwsel.korting": 0.05}),
        "mid": [
            ("scherp_gesteld", "Scherp gesteld", "Torens die jij bouwt schieten 8% sneller.", {"bouw.toren_tempo": 0.08}),
            ("hoge_kijk", "Hoge kijk", "Torens die jij bouwt reiken 10% verder.", {"bouw.toren_bereik": 0.1}),
            ("meesterhand", "Meesterhand", "Torens die jij bouwt doen 30% meer schade.", {"bouw.toren_schade": 0.3}),
        ],
        "side_next": [
            ("zuinig", "Zuinig", "Torens kosten jou 8% minder.", {"bouw.korting": 0.08}),
            ("koopmansgeest", "Koopmansgeest", "Torens kosten jou 15% minder.", {"bouw.korting": 0.15}),
        ],
        "side_prev": [
            ("vlonderwerk", "Vlonderwerk", "Bouwstukken zoals vlonders kosten jou 10% minder.", {"bouwsel.korting": 0.1}),
            ("lange_arm", "Lange arm", "Je zet bouwstukken 50% verder weg neer.", {"bouwsel.bereik": 0.5}),
        ],
    },
]

# Bridges from arm i to arm i + 1 (the next one clockwise), in ARMS order.
INNER = [
    [("korte_lont", "Korte lont", "Je knallen laden 8% sneller op.", {"knal.herladen": 0.08}),
     ("bokkesprong", "Bokkesprong", "Je springt 6% hoger.", {"loop.sprong": 0.06})],
    [("loopplank", "Loopplank", "Een springplank gooit je 10% harder weg.", {"springplank.kracht": 0.1}),
     ("plankier", "Plankier", "Je zet bouwstukken 15% verder weg neer.", {"bouwsel.bereik": 0.15})],
    [("aambeeld", "Aambeeld", "Je torens staan 10% sneller overeind.", {"bouw.tempo": 0.1}),
     ("hamerslag", "Hamerslag", "Je ballen doen 6% meer schade.", {"slag.schade": 0.06})],
]
OUTER = [
    [("buskruit", "Buskruit", "Je knallen laden 10% sneller op.", {"knal.herladen": 0.1}),
     ("kanonnier", "Kanonnier", "Waar je boogslag neerkomt, raakt hij geesten in een 8% wijdere kring, en je springt 5% hoger.",
      {"slag.inslag": 0.08, "loop.sprong": 0.05}),
     ("polsstok", "Polsstok", "Je springt 8% hoger.", {"loop.sprong": 0.08})],
    [("glijlijn", "Glijlijn", "Aan de tokkelbaan glijd je 15% sneller.", {"tokkel.snelheid": 0.15}),
     ("steigerloper", "Steigerloper", "Je loopt 4% harder en je zet bouwstukken 10% verder weg neer.",
      {"loop.snelheid": 0.04, "bouwsel.bereik": 0.1}),
     ("timmerwerf", "Timmerwerf", "Bouwstukken zoals vlonders kosten jou 8% minder.", {"bouwsel.korting": 0.08})],
    [("vestingbouw", "Vestingbouw", "Torens die jij bouwt reiken 6% verder.", {"bouw.toren_bereik": 0.06}),
     ("geschutgieterij", "Geschutgieterij", "Torens die jij bouwt en je ballen doen allebei 6% meer schade.",
      {"bouw.toren_schade": 0.06, "slag.schade": 0.06}),
     ("gietijzer", "Gietijzer", "Een bal die door een geest heen gaat, verliest 15% minder vaart.", {"slag.doorslag": 0.15})],
]

nodes = []  # dicts in the order they are written
by_id = {}


def polar(radius, degrees):
    a = math.radians(degrees)
    return (round(radius * math.cos(a)), round(radius * math.sin(a)))


def add(entry, pos, size="klein", start_for="", links=()):
    node_id, label, description, mods = entry
    assert node_id not in by_id, "id used twice: " + node_id
    node = {"id": node_id, "label": label, "description": description, "mods": mods,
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
# Start nodes are never taken, so the web must hold together without them.
assert len(seen) == len(nodes) - len(ARMS), "the web falls apart without its starts"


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
    lines += [
        '[sub_resource type="Resource" id="Knoop_%s"]' % n["id"],
        "resource_name = %s" % text(n["label"]),
        'script = ExtResource("2_knoop")',
        "id = %s" % text(n["id"]),
        "label = %s" % text(n["label"]),
        "description = %s" % text(n["description"]),
        "mods = {\n%s\n}" % mods,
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
