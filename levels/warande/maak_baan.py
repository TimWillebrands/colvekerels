#!/usr/bin/env python3
"""Wrote the first levels/warande.tscn. Running this again OVERWRITES every
edit made to the scene in the editor. Kept as a record of the layout and for a
full re-layout only:

    python3 levels/warande/maak_baan.py

The park, seen from above (x to the east, z to the south, 82 x 70 m):

  gate (west) ==== first stretch, along an avenue =====\\
        /========= second stretch ====================/     /==\\
        \\=== third                                         |    |   <- stream
             |        pond with the fountain                |    |      comes in
     bridge  |                                              |    |      from the
             \\============ fourth stretch ================/     |      north-east
   reed bog                                               pavilion

The lane is about 235 m. Stretches that run side by side lie 12 to 13 m apart,
so a tower between two of them (reach 9 to 15 m) covers both. The stream runs
from the top right to the bottom left; the lane crosses it three times over
level bridges, and an arched footbridge crosses it between two stretches.
"""
import math, os, random

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "levels/warande.tscn")
K = 0.5523  # bezier handle factor for a quarter circle
rng = random.Random(1338)

# ---------------------------------------------------------------- writing a scene
ext, subs, nodes = [], [], []


def ext_id(kind, path):
    for _, p, i in ext:
        if p == path:
            return i
    i = "%d_%s" % (len(ext) + 1, os.path.basename(path).split(".")[0])
    ext.append((kind, path, i))
    return i


def res(kind, path):
    return 'ExtResource("%s")' % ext_id(kind, path)


def sub(kind, sid, body):
    subs.append('[sub_resource type="%s" id="%s"]\n%s\n' % (kind, sid, body))


def node(name, kind, parent, props=None, piece=None, instance=None):
    if parent is None:
        head = '[node name="%s" type="%s"]' % (name, kind)
    elif instance:
        head = '[node name="%s" parent="%s" instance=%s]' % (name, parent, res("PackedScene", instance))
    else:
        head = '[node name="%s" type="%s" parent="%s"]' % (name, kind, parent)
    lines = [head]
    if piece:
        lines.append("script = " + res("Script", "res://bouwdoos/%s.gd" % piece))
    lines += ["%s = %s" % kv for kv in (props or {}).items()]
    nodes.append("\n".join(lines) + "\n")


def f(x):
    s = ("%.4f" % x).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def xform(x, y, z, yaw=0.0, scale=1.0):
    c, s = math.cos(math.radians(yaw)) * scale, math.sin(math.radians(yaw)) * scale
    return "Transform3D(%s)" % ", ".join(f(v) for v in [c, 0, s, 0, scale, 0, -s, 0, c, x, y, z])


def v2(x, y):
    return "Vector2(%s, %s)" % (f(x), f(y))


def col(h):
    return "Color(%s, 1)" % ", ".join(f(int(h[i:i + 2], 16) / 255) for i in (1, 3, 5))


def curve(sid, pts):
    """pts: list of ((x, z), (in x, in z), (out x, out z))."""
    data = []
    for p, i, o in pts:
        data += [i[0], 0, i[1], o[0], 0, o[1], p[0], 0, p[1]]
    sub("Curve3D", sid, '_data = {\n"points": PackedVector3Array(%s),\n"tilts": PackedFloat32Array(%s)\n}\npoint_count = %d'
        % (", ".join(f(v) for v in data), ", ".join("0" for _ in pts), len(pts)))


def samples(pts, step=60):
    out = []
    for (p0, _, o0), (p1, i1, _) in zip(pts, pts[1:]):
        c0, c1 = (p0[0] + o0[0], p0[1] + o0[1]), (p1[0] + i1[0], p1[1] + i1[1])
        for k in range(step):
            t = k / step
            w = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
            out.append(tuple(w[0] * p0[n] + w[1] * c0[n] + w[2] * c1[n] + w[3] * p1[n] for n in (0, 1)))
    return out + [pts[-1][0]]


def group(name, parent="."):
    node(name, "Node3D", parent)
    return name if parent == "." else parent + "/" + name


# ---------------------------------------------------------------- lane and water
def arc(p, a, b, r):
    """A point of the lane where it runs in along `a` and out along `b`."""
    return (p, (-a[0] * K * r, -a[1] * K * r), (b[0] * K * r, b[1] * K * r))


E_, W_, N_, S_, NO = (1, 0), (-1, 0), (0, -1), (0, 1), (0, 0)
WIDTH = 3.2
LANE = [
    ((-39.5, -27), NO, NO),
    arc((-8, -27), NO, E_, 6), arc((-2, -21), S_, S_, 6), arc((-8, -15), W_, NO, 6),
    arc((-26, -15), NO, W_, 6), arc((-32, -9), S_, S_, 6), arc((-26, -3), E_, NO, 6),
    arc((-19, -3), NO, E_, 6), arc((-13, 3), S_, NO, 6),
    arc((-13, 15), NO, S_, 6), arc((-7, 21), E_, NO, 6),
    arc((9, 21), NO, E_, 6), arc((15, 15), N_, NO, 6),
    arc((15, -19), NO, N_, 6.5), arc((21.5, -25.5), E_, E_, 6.5), arc((28, -19), S_, NO, 6.5),
    ((28, 4), NO, (0, 5)), ((30, 15.5), (0, -5), NO),
]
STREAM_IN = [((190, -96), NO, (-60, 30)), ((28, -11), (14, -3), (-5, 1)), ((15, -8), (4, -0.4), (-4, 0.4)), ((4, 0), (4, -4), NO)]
POND = [((-2.5, 4.5), NO, NO), ((4.5, -0.5), NO, NO)]
STREAM_OUT = [((-2, 4), NO, (-3, 3)), ((-13, 9), (4, -0.4), (-5, 0.6)), ((-28, 18), (5, -5), (-5, 5)), ((-34, 32), (3, -5), (-7, 14)), ((-70, 190), (10, -50), NO)]
curve("Laan_curve", LANE)
curve("BeekIn_curve", STREAM_IN)
curve("Vijver_curve", POND)
curve("BeekUit_curve", STREAM_OUT)
LANE_AT = samples(LANE)
WATERS = [(samples(STREAM_IN), 3.2 / 2 + 1.9), (samples(POND), 4.5 + 2.5), (samples(STREAM_OUT), 3.2 / 2 + 1.9)]


def near(points, x, z):
    return min(points, key=lambda q: math.hypot(q[0] - x, q[1] - z))


def off_lane(x, z):
    q = near(LANE_AT, x, z)
    return math.hypot(q[0] - x, q[1] - z) - WIDTH / 2


def off_water(x, z):
    return min(math.hypot(q[0] - x, q[1] - z) - r for pts, r in WATERS for q in [near(pts, x, z)])


def to_lane(x, z):
    """The yaw that turns a model's +Z toward the nearest point of the lane."""
    q = near(LANE_AT, x, z)
    return math.degrees(math.atan2(q[0] - x, q[1] - z))


def crossing(x):
    """Where the stream passes under the lane's stretch along this x."""
    return min((q for pts, _ in WATERS for q in pts), key=lambda q: abs(q[0] - x))[1]


# ---------------------------------------------------------------- pieces
SCENES = {"lantaarn", "geestenpoort", "huis_trapgevel", "huis_scheef", "huis_klein", "koepel"}
used, problems = {}, []


def prop(parent, model, x, z, yaw=0.0, solid=True, y=0.0, name=None, scale=1.0, clear=0.4, dry=True):
    """A Model piece. `clear`: metres its middle must stay off the lane's edge."""
    used[model] = used.get(model, 0) + 1
    name = name or "%s%d" % (model.capitalize(), used[model])
    if clear is not None and off_lane(x, z) < clear:
        problems.append("%s stands on the lane (%.1f, %.1f)" % (name, x, z))
    if clear is not None and dry and off_water(x, z) < 0:
        problems.append("%s stands in the water (%.1f, %.1f)" % (name, x, z))
    path = "res://sfeer/%s.tscn" if model in SCENES else "res://modellen/%s.glb"
    props = {"transform": xform(x, y, z, yaw, scale), "model": res("PackedScene", path % model)}
    if not solid:
        props["solid"] = "false"
    node(name, "StaticBody3D", parent, props, "model")


def strew(parent, name, model, x, z, radius, count, seed, smin=0.8, smax=1.2, y=0.0, **more):
    props = {"transform": xform(x, y, z), "model": res("PackedScene", "res://modellen/%s.glb" % model),
             "count": count, "radius": f(radius), "random_seed": seed, "scale_min": smin, "scale_max": smax,
             "keep_off_bouwverbod": "true"}
    props.update(more)
    node(name, "Node3D", parent, props, "strooisel")


# ================================================================ the level
node("Warande", "Node3D", None, {"ruleset": '"warande"'}, "baan")
node("Licht", None, ".", instance="res://sfeer/schemer.tscn")

LAAN = group("Laan")
node("Pad", "Path3D", LAAN, {"curve": 'SubResource("Laan_curve")', "width": WIDTH}, "pad")
# A shell path: small, pale and firm underfoot.
SHELLS = {"cobble": v2(0.4375, 0.3125), "stone": col("#b3a688"), "stone_shade": col("#938770"), "stone_light": col("#d2c6a8")}
node("Schelpen", "Node3D", LAAN + "/Pad", {"firm": "true", "kerb": 0.15, **SHELLS}, "straat")

# ---------------------------------------------------------------- ground and water
G = group("Grond")
for name, wide, depth, bank in [("BeekIn", 3.2, 1.1, 1.9), ("Vijver", 9.0, 1.2, 2.5), ("BeekUit", 3.2, 1.1, 1.9)]:
    node(name, "Path3D", G, {"curve": 'SubResource("%s_curve")' % name, "width": wide, "depth": depth, "bank": bank}, "sloot")
# No dams: the lane crosses on bridges, so the ground sinks under it.
LAWN = {"dam_under_roads": "false", "grass": col("#5f8a3c"), "grass_shade": col("#3b6434"), "grass_light": col("#7fa64a"), "patchiness": 0.45}
node("Gazon", "StaticBody3D", G, {"size": "Vector2i(120, 104)", **LAWN}, "veld")
# The park has gone to bog where nobody mowed: two boggy fields a hair above
# the lawn. A bog holds a kolver fast; the rest of the park is firm.
BOG = {"boggy": "true", **LAWN, "grass": col("#6a7a3c"), "grass_shade": col("#46582f"), "grass_light": col("#8f9450")}
node("VijverMoeras", "StaticBody3D", G, {"transform": xform(1, 0.03, 2, 35.5), "size": "Vector2i(18, 15)", **BOG}, "veld")
node("Rietland", "StaticBody3D", G, {"transform": xform(-28, 0.03, 17), "size": "Vector2i(20, 18)", **BOG}, "veld")
node("Verte", "StaticBody3D", G, {"transform": xform(0, -0.06, 0), "size": "Vector2i(480, 480)", "cell": 4.0,
     "wear_width": 0.0, "hole": v2(116, 100), "solid": "false", **LAWN}, "veld")
node("Water", "Node3D", G, {"transform": xform(0, -0.45, 0), "size": v2(400, 400), "deep": col("#1f4a66"),
     "shallow": col("#2f7388"), "light": col("#8cc6d6"), "wave_height": 0.04, "flow": v2(-0.12, 0.1)}, "water")

# Unseen walls round the park, tall enough for a blast jump.
sub("BoxShape3D", "Wand_ns", "size = Vector3(84, 60, 1)")
sub("BoxShape3D", "Wand_ow", "size = Vector3(1, 60, 72)")
R = group("Rand", G)
for name, x, z, shape in [("Noord", 0, -35.5, "ns"), ("Zuid", 0, 35.5, "ns"), ("West", -41.5, 0, "ow"), ("Oost", 41.5, 0, "ow")]:
    node(name, "StaticBody3D", R, {"transform": xform(x, 29, z)})
    node("Vorm", "CollisionShape3D", R + "/" + name, {"shape": 'SubResource("Wand_%s")' % shape})

# ---------------------------------------------------------------- the pavilion
KO = group("Koepelhof")
GRAVEL = {**SHELLS, "cobble": v2(0.4375, 0.4375)}
node("Voorhof", "Node3D", KO, {"transform": xform(30, 0, 20), "size": v2(18, 13), **GRAVEL}, "plein")
node("Bouwverbod", "Marker3D", KO, {"transform": xform(30, 0, 19), "radius": 8.5}, "bouwverbod")
prop(KO, "koepel", 30, 25, 180, name="Koepel")
node("Kaasmarkt", "Marker3D", KO, {"transform": xform(30, 0, 18)}, "kaasmarkt")
node("Kazen", "Node3D", KO + "/Kaasmarkt")
# Twenty cheeses, not yet in the cellar: number 1 goes last. Two stacks by the
# door, then the pile on the lane's end.
ring = lambda n, r, y, turn: [(math.cos(i / n * math.tau + turn) * r, y, math.sin(i / n * math.tau + turn) * r) for i in range(n)]
cheeses = [(-1.6, 0, 1.9), (-1.6, 0.22, 1.9), (1.6, 0, 1.9), (1.6, 0.22, 1.9)]
cheeses += ring(7, 0.68, 0, 0) + ring(5, 0.4, 0.22, 0.3) + ring(3, 0.18, 0.44, 0.9) + [(0, 0.66, 0)]
for i, (x, y, z) in enumerate(cheeses):
    prop(KO + "/Kaasmarkt/Kazen", "kaas", x, z, rng.uniform(0, 360), solid=False, y=y, name="Kaas%d" % (i + 1), clear=None)
prop(KO, "kaasberrie", 34.2, 16, 65, name="Berrie")
prop(KO, "kar", 25.4, 15.2, 200, name="Kar")
for x, z, y in [(36.6, 23.4, 0), (37.4, 23.7, 0), (37.0, 23.5, 0.8)]:
    prop(KO, "kist", x, z, rng.uniform(-15, 15), y=y)
ST = group("Start", KO)
for i, (x, z) in enumerate([(27, 18.4), (33, 18.4), (25.4, 19.4), (34.6, 19.4), (23.8, 20.4), (36.2, 20.4)]):
    node("Startplek%d" % (i + 1), "Marker3D", ST, {"transform": xform(x, 0.3, z)}, "startplek")
# Kept open for the guild table (west) and the gate to the guild's yard (east):
# firm, level and no tower on it.
node("Gildehoek", "Node3D", KO, {"transform": xform(18.5, 0, 28), "size": v2(8, 6), "build_from_edges": "false", **GRAVEL}, "plein")
node("GildehoekVrij", "Marker3D", KO, {"transform": xform(18.5, 0, 28), "radius": 4.5}, "bouwverbod")
node("PoorthoekVrij", "Marker3D", KO, {"transform": xform(37.2, 0, 29), "radius": 3.0}, "bouwverbod")

# ---------------------------------------------------------------- gate and bridges
P = group("Parkpoort")
prop(P, "geestenpoort", -37, -27, 90, name="Geestenpoort", clear=None)
node("Bouwverbod", "Marker3D", P, {"transform": xform(-37, 0, -27), "radius": 5.0}, "bouwverbod")
prop(P, "wegwijzer", -30.5, -23.6, 200, name="Wegwijzer")
B = group("Bruggen")
for name, x in [("BrugWest", -13), ("BrugMidden", 15), ("BrugOost", 28)]:
    prop(B, "parkbrug", x, crossing(x), name=name, clear=None)
prop(B, "brug", 21.5, crossing(21.5), 8, name="Voetbrug", dry=False)

# ---------------------------------------------------------------- the garden
T = group("Tuin")
prop(T, "standbeeld", 21.5, 8.5, 0, name="Standbeeld")
prop(T, "fontein", 1, 2, 20, y=-0.15, name="Fontein", dry=False)
for x, z in [(-20, -23.6), (-15, -11.6), (-9.6, 0.5), (-1, 17.6), (18.4, -20.5), (24.6, 3.5), (6.5, 24.4)]:
    prop(T, "parkbank", x, z, to_lane(x, z))
H = group("Heggen", T)
hedge = lambda x, z, yaw, **k: prop(H, "heg", x, z, yaw, **k)
# round the statue, open at the corners
for x, z, yaw in [(21.5, 5.4, 0), (21.5, 11.6, 180), (18.6, 8.5, 90), (24.4, 8.5, 270)]:
    hedge(x, z, yaw)
# behind the pavilion, round the guild's corner
for i in range(4):
    hedge(24 + i * 3, 30.6, 0)
for i in range(3):
    hedge(15.5 + i * 3, 31.6, 180)
# a broken line along the second stretch
for x in (-25, -22, -13):
    hedge(x, -18.2, 0)
# the park's edge, with a gap for the gate
for i in range(27):
    hedge(-39 + i * 3, -34.4, 0, scale=1.15, name="RandNoord%d" % (i + 1))
    if not -40 < -39 + i * 3 < -34:
        if off_water(-39 + i * 3, 34.4) > 0:  # the stream leaves here
            hedge(-39 + i * 3, 34.4, 180, scale=1.15, name="RandZuid%d" % (i + 1))
for i in range(23):
    z = -33 + i * 3
    if abs(z + 27) > 3.5:
        hedge(-40.4, z, 90, scale=1.15, name="RandWest%d" % (i + 1))
    if abs(z + 23) > 3:
        hedge(40.4, z, 270, scale=1.15, name="RandOost%d" % (i + 1), dry=False)
F = group("Hekken", T)
for i in range(4):
    prop(F, "hek", -24.5 + i * 2.05, 3.4 + (0.12 if i % 2 else 0), rng.uniform(-3, 3))
for i, (x, z, yaw) in enumerate([(-17.6, 20, 90), (-17.4, 22.1, 84), (-17.7, 26.4, 97)]):
    prop(F, "hek", x, z, yaw)

LA = group("Lantaarns")
for x, z in [(-29, -24.4), (-18, -29.6), (-6, -29.4), (-9, -12.4), (-20, -12.4), (-28.6, -9), (-22, -0.4), (-15.6, 2.4),
             (-10.4, 15.6), (1, 23.6), (12.4, 14), (17.6, 0), (12.4, -16), (21.5, -22.8), (25.4, -16), (30.6, -3), (25.3, 11.6), (33, 11.4)]:
    prop(LA, "lantaarn", x, z, to_lane(x, z))

# ---------------------------------------------------------------- green
GR = group("Groen")
BO = group("Bomen", GR)
TREES = [
    # the avenue along the first stretch
    (-32, -31.4), (-25, -31.6), (-11, -31.5), (-3, -31.6),
    # clumps between the stretches: they stop a ball, and leave room for towers beside them
    (-19.6, -20.4), (-16.8, -21.6), (-21.5, -9.6), (-18.8, -8.4),
    (3.5, -22), (6.4, -19.8), (7.6, -23.6), (4.5, -13.5),
    (23.8, -16.6), (20, -1.5), (19.2, -4.2),
    # the south lawn and the east side
    (-3, 28.4), (0.6, 30.6), (10.6, 29.4), (4, 14.6), (36, -5), (34.6, -8), (37.4, 6), (36, -28), (32, -30.6),
    # the wild west
    (-36, 3), (-33.5, 0.6), (-38, 24), (-24, 30.5), (-21, 28.6), (-36.6, -17),
]
for x, z in TREES:
    prop(BO, "boom", x, z, rng.uniform(0, 360), scale=rng.uniform(0.85, 1.15), clear=1.0)
KW = group("Knotwilgen", GR)
for x, z in [(-19, 5.4), (-9.2, 13.4), (-31, 13), (-24.4, 21.6), (9.6, -10.6), (35, -20.6), (33.4, -7.4), (11.4, 6.6)]:
    prop(KW, "knotwilg", x, z, rng.uniform(0, 360), scale=rng.uniform(0.85, 1.05))
SR = group("Strooisel", GR)
strew(SR, "GrasNoordwest", "graspol", -22, -21, 14, 240, 1)
strew(SR, "GrasNoord", "graspol", 6, -22, 11, 170, 2)
strew(SR, "GrasWest", "graspol", -26, -7, 12, 170, 3)
strew(SR, "GrasMidden", "graspol", 1, 10, 13, 190, 4)
strew(SR, "GrasTussen", "graspol", 21.5, -5, 14, 150, 5)
strew(SR, "GrasOost", "graspol", 35, -6, 12, 170, 6)
strew(SR, "GrasZuid", "graspol", -4, 29, 14, 200, 7)
strew(SR, "GrasRiet", "graspol", -28, 17, 13, 260, 8, 1.0, 1.7)
strew(SR, "BloemenPerk", "bloemen", 21.5, 8.5, 2.7, 46, 9, falloff=0.0)
strew(SR, "BloemenNoord", "bloemen", 4, -28, 8, 45, 10)
strew(SR, "BloemenWest", "bloemen", -20, -20, 9, 35, 11)
strew(SR, "BloemenZuid", "bloemen", 2, 28, 9, 50, 12)
strew(SR, "BloemenOost", "bloemen", 35, 0, 7, 35, 13)
strew(SR, "StruikenWest", "struik", -34, 4, 8, 9, 14, 0.8, 1.3)
strew(SR, "StruikenZuid", "struik", -12, 30, 9, 9, 15, 0.8, 1.3)
strew(SR, "StruikenOost", "struik", 36, -14, 7, 6, 16, 0.8, 1.3)
strew(SR, "StruikenNoord", "struik", 6, -30, 9, 8, 17, 0.8, 1.2)
# Reed stands with its feet in the water, so it is sunk and does not mind water.
for i, (x, z, r, n) in enumerate([(-7.6, 7.2, 2.6, 22), (8.6, -5.2, 2.6, 22), (7.4, 4.8, 1.8, 11), (-5.4, -1.2, 1.8, 11), (0.6, 8.4, 1.5, 7)]):
    strew(SR, "RietVijver%d" % (i + 1), "riet", x, z, r, n, 30 + i, 0.8, 1.2, y=-0.35, water_margin=-1.0)
strew(SR, "RietBeek", "riet", -27, 18, 8, 130, 19, 0.8, 1.3, y=-0.35, water_margin=-1.0)
strew(SR, "RietMonding", "riet", -36, 29, 5, 40, 20, 0.8, 1.3, y=-0.35, water_margin=-1.0)
strew(SR, "RietOost", "riet", 37, -15, 4, 26, 21, 0.8, 1.2, y=-0.35, water_margin=-1.0)

# ---------------------------------------------------------------- beyond the hedge
VE = group("Omtrek")
far = lambda model, x, z, yaw, **k: prop(VE, model, x, z, yaw, clear=None, **k)
far("huis_trapgevel", 58, 8, -90, name="Herenhuis")
far("huis_scheef", 57, 19, -90)
far("huis_klein", 55, 29, -95)
far("huis_klein", -56, 14, 90)
far("huis_scheef", 20, 48, 180)
for i in range(46):
    a = i / 46 * math.tau
    x, z = math.cos(a) * rng.uniform(50, 60), math.sin(a) * rng.uniform(42, 52)
    if off_water(x, z) < 1 or abs(z + 27) < 5 and x < 0 or x > 48 and -2 < z < 36 or 12 < x < 28 and z > 40:
        continue
    far("boom", x, z, rng.uniform(0, 360), solid=False, scale=rng.uniform(1.0, 1.5))

# ---------------------------------------------------------------- write
if problems:
    raise SystemExit("not written:\n  " + "\n  ".join(problems))
out = ["[gd_scene format=3]\n"]
out += ['[ext_resource type="%s" path="%s" id="%s"]' % e for e in ext]
open(OUT, "w").write("\n".join(out + [""] + subs + nodes))
length = sum(math.dist(a, b) for a, b in zip(LANE_AT, LANE_AT[1:]))
print("written %s: %d nodes, lane %.0f m, bridges at z %s" % (OUT, len(nodes), length, [round(crossing(x), 1) for x in (-13, 15, 28, 21.5)]))
