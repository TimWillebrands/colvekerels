#!/usr/bin/env python3
"""Wrote the first levels/kaasmarkt.tscn. The scene is now edited in the
editor and holds things this script does not know: the guild table, the gate
back to the hub, the banners and pennants, the turned start spots. Running this
again LOSES all of that. Kept as a record of the layout (road, stream, market)
and for a full re-layout only, so it asks for a word:

    python3 levels/kaasmarkt/maak_baan.py --overwrite
"""
import math, os, random, sys

if "--overwrite" not in sys.argv:
    sys.exit("this overwrites the edits in levels/kaasmarkt.tscn; add --overwrite if you mean it")

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "levels/kaasmarkt.tscn")
K = 0.5523  # bezier handle factor for a quarter circle

rng = random.Random(1338)

def have(name):
    return os.path.exists(os.path.join(ROOT, "modellen", name + ".glb"))

# ---------------------------------------------------------------- resources
ext = []  # (type, path, id)
def ext_id(kind, path):
    for t, p, i in ext:
        if p == path:
            return i
    i = "%d_%s" % (len(ext) + 1, os.path.basename(path).split(".")[0][:10])
    ext.append((kind, path, i))
    return i

def script(name):
    return ext_id("Script", "res://bouwdoos/%s.gd" % name)

def glb(name):
    return ext_id("PackedScene", "res://modellen/%s.glb" % name)

subs = []  # strings
def sub(kind, sid, body):
    subs.append('[sub_resource type="%s" id="%s"]\n%s\n' % (kind, sid, body))
    return sid

nodes = []
def node(name, kind, parent, props=None, script_name=None, instance=None):
    head = '[node name="%s" type="%s" parent="%s"]' % (name, kind, parent)
    if parent is None:
        head = '[node name="%s" type="%s"]' % (name, kind)
    if instance:
        head = '[node name="%s" parent="%s" instance=ExtResource("%s")]' % (name, parent, instance)
    lines = [head]
    if script_name:
        lines.append('script = ExtResource("%s")' % script(script_name))
    for k, v in (props or {}).items():
        lines.append("%s = %s" % (k, v))
    nodes.append("\n".join(lines) + "\n")

def f(x):
    s = ("%.4f" % x).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s

def xform(x, y, z, yaw=0.0, scale=1.0, pitch=0.0, roll=0.0):
    """Rows of R = Ry(yaw) * Rx(pitch) * Rz(roll) * scale."""
    cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    cp, sp = math.cos(math.radians(pitch)), math.sin(math.radians(pitch))
    cr, sr = math.cos(math.radians(roll)), math.sin(math.radians(roll))
    ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rx = [[1, 0, 0], [0, cp, -sp], [0, sp, cp]]
    rz = [[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]]
    def mul(a, b):
        return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    m = mul(mul(ry, rx), rz)
    vals = [m[i][j] * scale for i in range(3) for j in range(3)] + [x, y, z]
    return "Transform3D(%s)" % ", ".join(f(v) for v in vals)

def col(h):
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return "Color(%s, %s, %s, 1)" % (f(r), f(g), f(b))

def v3(x, y, z):
    return "Vector3(%s, %s, %s)" % (f(x), f(y), f(z))

def v2(x, y):
    return "Vector2(%s, %s)" % (f(x), f(y))

def curve(sid, pts):
    """pts: list of ((x,z), (inx,inz), (outx,outz))."""
    data = []
    for (p, i, o) in pts:
        data += [i[0], 0, i[1], o[0], 0, o[1], p[0], 0, p[1]]
    body = '_data = {\n"points": PackedVector3Array(%s),\n"tilts": PackedFloat32Array(%s)\n}\npoint_count = %d' % (
        ", ".join(f(v) for v in data), ", ".join("0" for _ in pts), len(pts))
    return sub("Curve3D", sid, body)

# ---------------------------------------------------------------- stand-ins
# Model sizes (w along x, d along z, h) for stand-ins, from contract section 10.
SIZES = {
    "huis_trapgevel": (6.7, 9.9, 9.6), "huis_scheef": (5, 7, 8), "huis_klein": (5, 5, 5.5),
    "waag": (10, 8, 10), "geestenpoort": (5, 2, 5), "brug": (4, 8, 1.6),
    "marktkraam": (3.2, 2.2, 2.6), "kaasberrie": (2.25, 0.84, 0.89), "kar": (2.5, 1.4, 1.3),
    "ton": (0.7, 0.7, 1.0), "kist": (0.8, 0.8, 0.8), "boom": (5.5, 4.9, 5.8),
    "knotwilg": (3.1, 2.9, 4.4), "struik": (1.4, 1.2, 1.1), "lantaarn": (0.6, 0.6, 3.0),
    "put": (1.6, 1.6, 2.4), "hek": (2.0, 0.22, 1.0), "wegwijzer": (0.6, 0.6, 2.2),
    "kaas": (0.6, 0.6, 0.22),
}
STANDIN_COLOR = {
    "boom": "#d08a2e", "knotwilg": "#8fb84a", "struik": "#3f6e33", "lantaarn": "#4a4a52",
    "geestenpoort": "#6f6c64", "brug": "#8d8a80", "kaas": "#f2c230", "put": "#8d8a80",
}
HOUSES = {"huis_trapgevel", "huis_scheef", "huis_klein", "waag"}
WALLS = ["#9c4a32", "#e8dcc0", "#b5593c", "#cdbf9f", "#7d3a28"]

used = {}
def prop(parent, model, x, z, yaw=0.0, solid=True, y=0.0, name=None, scale=1.0):
    """A Model piece, or a stand-in when the model has not landed yet."""
    n = used.get(model, 0) + 1
    used[model] = n
    name = name or "%s%d" % (model.capitalize(), n)
    if have(model):
        props = {"transform": xform(x, y, z, yaw, scale), "model": 'ExtResource("%s")' % glb(model)}
        if not solid:
            props["solid"] = "false"
        node(name, "StaticBody3D", parent, props, "model")
        return name
    w, d, h = SIZES[model]
    w, d, h = w * scale, d * scale, h * scale
    if model in HOUSES:
        node(name, "StaticBody3D", parent, {
            "transform": xform(x, y, z, yaw - 90.0),
            "size": v3(d, h * 0.6, w),
            "wall_color": col(rng.choice(WALLS)),
            "roof_color": col("#9a3f22" if model != "huis_klein" else "#8f7537"),
        }, "huis")
        return name
    props = {"transform": xform(x, y + h * 0.5, z, yaw), "size": v3(w, h, d),
             "color": col(STANDIN_COLOR.get(model, "#7a5638"))}
    if not solid:
        props["solid"] = "false"
    node(name, "StaticBody3D", parent, props, "blok")
    return name

def group(name, parent="."):
    node(name, "Node3D", parent)
    return name if parent == "." else parent + "/" + name

def strooi(parent, name, model, x, z, radius, count, seed, smin=0.8, smax=1.2, roundness=1.0, yaw=0.0, road=0.6, falloff=0.3, verbod=False):
    if not have(model):
        return
    props = {"transform": xform(x, 0, z, yaw), "model": 'ExtResource("%s")' % glb(model),
             "count": str(count), "radius": f(radius), "random_seed": str(seed),
             "scale_min": f(smin), "scale_max": f(smax), "road_margin": f(road), "falloff": f(falloff)}
    if roundness != 1.0:
        props["roundness"] = f(roundness)
    if verbod:
        props["keep_off_bouwverbod"] = "true"
    node(name, "Node3D", parent, props, "strooisel")

# ================================================================ the level
# Map: x -50..50, z -40..40. The harbour lies along the south (z > 30), a
# stream runs north-south at x ~ 27 and the market sits east of it.

sky = sub("ProceduralSkyMaterial", "Lucht_mat", "\n".join([
    "sky_top_color = Color(0.36, 0.52, 0.76, 1)",
    "sky_horizon_color = Color(0.96, 0.7, 0.5, 1)",
    "sky_curve = 0.12",
    "sky_energy_multiplier = 1.0",
    "ground_bottom_color = Color(0.66, 0.6, 0.5, 1)",
    "ground_horizon_color = Color(0.9, 0.72, 0.55, 1)",
    "sun_angle_max = 18.0",
    "sun_curve = 0.08",
]))
sub("Sky", "Lucht_sky", 'sky_material = SubResource("Lucht_mat")')
sub("Environment", "Lucht_env", "\n".join([
    "background_mode = 2",
    'sky = SubResource("Lucht_sky")',
    "ambient_light_source = 3",
    "ambient_light_color = Color(0.56, 0.62, 0.8, 1)",
    "ambient_light_sky_contribution = 0.55",
    "ambient_light_energy = 0.6",
    "reflected_light_source = 2",
    "tonemap_mode = 2",
    "tonemap_exposure = 1.05",
    "tonemap_white = 6.0",
    "ssao_enabled = true",
    "ssao_radius = 1.4",
    "ssao_intensity = 1.6",
    "ssao_light_affect = 0.15",
    "glow_enabled = true",
    "glow_intensity = 0.7",
    "glow_strength = 1.0",
    "glow_bloom = 0.02",
    "glow_blend_mode = 1",
    "glow_hdr_threshold = 1.0",
    "fog_enabled = true",
    "fog_light_color = Color(0.86, 0.72, 0.58, 1)",
    "fog_light_energy = 0.9",
    "fog_sun_scatter = 0.25",
    "fog_density = 0.0022",
    "fog_aerial_perspective = 0.15",
    "fog_sky_affect = 0.12",
    "adjustment_enabled = true",
    "adjustment_saturation = 1.08",
    "adjustment_contrast = 1.04",
]))

node("Kaasmarkt", "Node3D", None, {"ruleset": '"kaasmarkt"'}, "baan")

# ---------------------------------------------------------------- light
L = group("Licht")
node("Lucht", "WorldEnvironment", L, {"environment": 'SubResource("Lucht_env")'})
# The low sun from the south-east (+x +z): shadows fall long toward the north-west.
node("Zon", "DirectionalLight3D", L, {
    "transform": xform(0, 30, 0, 45.0, 1.0, -17.0),
    "light_color": "Color(1, 0.74, 0.48, 1)",
    "light_energy": "1.9",
    "light_angular_distance": "1.0",
    "shadow_enabled": "true",
    "shadow_bias": "0.04",
    "shadow_blur": "1.2",
    "directional_shadow_max_distance": "140.0",
    "directional_shadow_split_1": "0.08",
    "directional_shadow_split_2": "0.22",
    "directional_shadow_split_3": "0.5",
})

# ---------------------------------------------------------------- the road
ROAD = [
    ((-38, -39.4), (0, 0), (0, 0)),
    ((-38, 8), (0, 0), (0, K * 5.5)),
    ((-32.5, 13.5), (-K * 5.5, 0), (K * 5.5, 0)),
    ((-27, 8), (0, K * 5.5), (0, 0)),
    ((-27, -22), (0, 0), (0, -K * 8)),
    ((-19, -30), (-K * 8, 0), (0, 0)),
    ((4, -30), (0, 0), (K * 8, 0)),
    ((12, -22), (0, -K * 8), (0, 0)),
    ((12, 2), (0, 0), (0, K * 8)),
    ((20, 10), (-K * 8, 0), (0, 0)),
    ((36, 10), (0, 0), (0, 0)),
]
curve("Weg_curve", ROAD)

def _road_samples():
    out = []
    for (p0, _, o0), (p1, i1, _) in zip(ROAD, ROAD[1:]):
        c0 = (p0[0] + o0[0], p0[1] + o0[1])
        c1 = (p1[0] + i1[0], p1[1] + i1[1])
        for k in range(40):
            t = k / 40
            a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
            out.append((a * p0[0] + b * c0[0] + c * c1[0] + d * p1[0], a * p0[1] + b * c0[1] + c * c1[1] + d * p1[1]))
    return out
ROAD_SAMPLES = _road_samples()

def yaw_to_road(x, z):
    """Yaw that turns a model's +Z toward the nearest point of the road."""
    nx, nz = min(ROAD_SAMPLES, key=lambda q: (q[0] - x) ** 2 + (q[1] - z) ** 2)
    return math.degrees(math.atan2(nx - x, nz - z))

W = group("Weg")
node("Pad", "Path3D", W, {"curve": 'SubResource("Weg_curve")', "width": "3.5"}, "pad")
node("Keien", "Node3D", W + "/Pad", {}, "straat")

# ---------------------------------------------------------------- ground and water
G = group("Grond")
STREAM = [
    ((27, -52), (0, 0), (-1, 6)),
    ((25, -22), (0, -6), (0, 6)),
    ((28, -2), (0, -5), (0, 4)),
    ((27, 10), (0, -3), (0, 3)),
    ((26, 20), (0, -4), (0, 4)),
    ((27, 34), (0, -4), (0, 0)),
]
curve("Beek_curve", STREAM)
curve("Haven_curve", [((-250, 47), (0, 0), (0, 0)), ((250, 47), (0, 0), (0, 0))])
node("Beek", "Path3D", G, {"curve": 'SubResource("Beek_curve")', "width": "3.6", "depth": "1.3", "bank": "1.4"}, "sloot")
node("Haven", "Path3D", G, {"curve": 'SubResource("Haven_curve")', "width": "30.0", "depth": "1.7", "bank": "3.5"}, "sloot")
node("Veld", "StaticBody3D", G, {"size": "Vector2i(140, 120)"}, "veld")
# Far ground beyond the walls: coarse, not solid, around the fine field.
node("Verte", "StaticBody3D", G, {"transform": xform(0, -0.06, 0), "size": "Vector2i(480, 480)", "cell": "4.0",
     "hole": v2(136, 116), "solid": "false", "wear_width": "0.0"}, "veld")
node("Water", "Node3D", G, {"transform": xform(0, -0.45, 0), "size": v2(600, 600), "deep": col("#245a78"), "shallow": col("#3a8a9a"), "light": col("#8cc6d6")}, "water")

# Unseen walls round the play space, tall enough for a blast jump.
sub("BoxShape3D", "Wand_ns", "size = Vector3(102, 60, 1)")
sub("BoxShape3D", "Wand_ow", "size = Vector3(1, 60, 82)")
R = group("Rand", G)
for nm, (x, z, shape) in {"Noord": (0, -40.5, "Wand_ns"), "Zuid": (0, 40.5, "Wand_ns"),
                          "West": (-50.5, 0, "Wand_ow"), "Oost": (50.5, 0, "Wand_ow")}.items():
    node(nm, "StaticBody3D", R, {"transform": xform(x, 29, z)})
    node("Vorm", "CollisionShape3D", R + "/" + nm, {"shape": 'SubResource("%s")' % shape})

# ---------------------------------------------------------------- the market
M = group("Markt")
node("Plein", "Node3D", M, {"transform": xform(39, 0, 11), "size": v2(19, 22), "cobble": v2(0.5, 0.375)}, "plein")
node("Bouwverbod", "Marker3D", M, {"transform": xform(38, 0, 11), "radius": "10.5"}, "bouwverbod")
prop(M, "waag", 46, 11, -90.0, name="Waag")
prop(M, "marktkraam", 35.5, 4.5, 0.0, name="KraamNoord")
prop(M, "marktkraam", 35.5, 17.5, 180.0, name="KraamZuid")
prop(M, "marktkraam", 41, 3.5, 5.0, name="KraamOost")
prop(M, "kaasberrie", 40, 8, 80.0, name="BerrieNoord")
prop(M, "kaasberrie", 40, 14.5, 100.0, name="BerrieZuid")
prop(M, "kar", 33, 20.5, 20.0, name="Kar")
for i, (x, z) in enumerate([(31.5, 3.0), (32.2, 2.6), (31.8, 19.8), (43.5, 19.5), (44.2, 19.0)]):
    prop(M, "ton", x, z, rng.uniform(0, 90))
for i, (x, z, y) in enumerate([(30.5, 18.8, 0), (30.6, 18.9, 0.8), (43.6, 3.2, 0), (44.4, 3.4, 0)]):
    prop(M, "kist", x, z, rng.uniform(-15, 15), y=y)
prop(M, "put", 44, 21.5, 0.0, name="Put")

# The cheeses: index 0 goes last. Stalls first, then barrows, then the pile.
node("Kaasmarkt", "Marker3D", M, {"transform": xform(37.5, 0, 11)}, "kaasmarkt")
node("Kazen", "Node3D", M + "/Kaasmarkt")
KAZEN = M + "/Kaasmarkt/Kazen"
cheese = []
# on the pile beside the marker: bottom ring of 7, then 5, then 3 (15)
pile = []
for i in range(7):
    a = i / 7 * math.tau
    pile.append((math.cos(a) * 0.68, 0.0, math.sin(a) * 0.68))
for i in range(5):
    a = i / 5 * math.tau + 0.3
    pile.append((math.cos(a) * 0.4, 0.22, math.sin(a) * 0.4))
for i in range(3):
    a = i / 3 * math.tau + 0.9
    pile.append((math.cos(a) * 0.18, 0.44, math.sin(a) * 0.18))
pile.append((0, 0.66, 0))
# a short stack of 4 beside the pile
side = [(1.2, 0.0, -0.9), (1.2, 0.22, -0.9), (-1.1, 0.0, 1.0), (-1.1, 0.22, 1.0)]
cheese = side + pile  # 20
assert len(cheese) == 20
for i, (x, y, z) in enumerate(cheese):
    prop(KAZEN, "kaas", x, z, rng.uniform(0, 360), solid=False, y=y, name="Kaas%d" % (i + 1))

# Six start spots at the square's mouth, facing up the road (west, -x).
S = group("Start", M)
for i, (x, z) in enumerate([(33, 6.2), (33, 13.8), (35, 5.6), (35, 14.4), (31, 6.8), (31, 13.2)]):
    node("Startplek%d" % (i + 1), "Marker3D", S, {"transform": xform(x, 0.3, z, 90.0)}, "startplek")

# ---------------------------------------------------------------- houses
H = group("Huizen")
def row(parent, items):
    for model, x, z, yaw in items:
        prop(parent, model, x + rng.uniform(-0.3, 0.3), z + rng.uniform(-0.3, 0.3), yaw + rng.uniform(-4, 4))

# Round the square: a crooked row on the north side facing south, one along
# the quay facing north, backs to the water.
HN = group("Noordrij", H)
row(HN, [("huis_trapgevel", 34.6, -4.2, 0), ("huis_scheef", 40.6, -3.0, 0), ("huis_trapgevel", 46.4, -4.0, 0),
         ("huis_klein", 34, -12, 10), ("huis_scheef", 44, -12, -5)])
HZ = group("Kade", H)
row(HZ, [("huis_scheef", 33.5, 26, 180), ("huis_trapgevel", 40, 26.5, 180), ("huis_scheef", 46.5, 26, 180)])
# The village beyond the stream to the north-east.
HD = group("Dorp", H)
row(HD, [("huis_trapgevel", 36, -24, 90), ("huis_klein", 44, -22, -90), ("huis_scheef", 37, -34, 180),
         ("huis_klein", 45, -33, 180)])
# Farms and cottages in the west and north.
HB = group("Boerderijen", H)
row(HB, [("huis_trapgevel", -45, -32, 90),  # by the gate: its roof looks down the first straight
         ("huis_klein", -45.5, -14, 90), ("huis_klein", -45, 22, 90), ("huis_scheef", -38, 24, 0),
         ("huis_klein", 14.5, -36, 180),   # its roof looks down the fourth straight
         ("huis_klein", -6, -36.5, 180), ("huis_scheef", 18, 24, 0)])

# ---------------------------------------------------------------- the gate, bridge, signs
P = group("Poort")
prop(P, "geestenpoort", -38, -37.5, 0.0, name="Geestenpoort")
node("Bouwverbod", "Marker3D", P, {"transform": xform(-38, 0, -36), "radius": "4.0"}, "bouwverbod")
prop(P, "wegwijzer", 9.2, 5.6, 45.0, name="Wegwijzer")
# The road crosses the stream on a dam (it must stay level); the arched
# bridge is a players' shortcut over the stream further north. Fences rail
# the dam.
prop(P, "brug", 26.1, -12.0, 90.0, name="Brug")
for i, (x, z) in enumerate([(26.0, 7.6), (28.0, 7.6), (26.0, 12.4), (28.0, 12.4)]):
    prop(P, "hek", x, z, 0.0, name="Damhek%d" % (i + 1))

# ---------------------------------------------------------------- lanterns
LA = group("Lantaarns")
LANTERNS = [(-35.4, -26, -90), (-40.6, -6, 90), (-32.5, 9.5, 0), (-29.6, -10, 90), (-26.5, -29.5, -45),
            (-8, -27.4, 180), (1, -27.4, 180), (14.6, -12, -90), (9.4, 0, 90), (18, 12.6, 180),
            (23.5, 7.4, 0), (30.5, 7.4, 0)]
for i, (x, z, yaw) in enumerate(LANTERNS):
    prop(LA, "lantaarn", x, z, yaw_to_road(x, z))
# A few real lights at the market, where the lanterns matter most.
for i, (x, z) in enumerate([(30.5, 7.4), (23.5, 7.4), (36, 7.0), (36, 15)]):
    node("Gloed%d" % (i + 1), "OmniLight3D", LA, {
        "transform": xform(x, 2.7, z), "light_color": col("#ffb84a"), "light_energy": "1.4",
        "omni_range": "7.0", "omni_attenuation": "1.4"})

# ---------------------------------------------------------------- green
GR = group("Groen")
BOMEN = group("Bomen", GR)
TREES = [
    # west edge, behind the first straight
    (-46.5, -22), (-47, -4), (-46, 6), (-47.5, 13),
    # north edge
    (-28, -37), (-16, -37.5), (2, -37), (24, -36),
    # in the fields
    (-14, -16), (-2, -6), (-19, 22), (2, 20), (20, -12), (19, -26),
    # village
    (40, -17), (48, -27), (33, -38),
    # backdrop beyond the walls
    (-56, -30), (-58, 0), (-55, 25), (-30, -46), (0, -47), (30, -47), (56, -20), (57, 5),
]
for x, z in TREES:
    prop(BOMEN, "boom", x, z, rng.uniform(0, 360), scale=rng.uniform(0.85, 1.2))
WILG = group("Knotwilgen", GR)
for i, x in enumerate([-44, -36, -29, -21, -12, -4, 4, 11, 20]):
    prop(WILG, "knotwilg", x + rng.uniform(-1, 1), 27.2 + rng.uniform(-0.6, 0.4), rng.uniform(0, 360), scale=rng.uniform(0.9, 1.15))
for z in (-30, -16, 0, 20):
    prop(WILG, "knotwilg", 23.5 + rng.uniform(-0.5, 0.5), z, rng.uniform(0, 360))
HEG = group("Hagen", GR)
# Hedges along the west and north edges, and round the farms.
hedge = [(-49, z) for z in range(-38, 30, 3)] + [(x, -39) for x in range(-48, 24, 3) if not -42 < x < -34]
for x, z in hedge:
    prop(HEG, "struik", x + rng.uniform(-0.4, 0.4), z + rng.uniform(-0.4, 0.4), rng.uniform(0, 360), solid=False, scale=rng.uniform(1.0, 1.5))
HK = group("Hekken", GR)
# Fences: a farm yard in the south-west and along the meadow.
for i in range(5):
    prop(HK, "hek", -42 + i * 2.0, 18.5, 0.0)
for i in range(4):
    prop(HK, "hek", -33 + 0.0, 19.5 + i * 2.0, 90.0)
for i in range(6):
    prop(HK, "hek", -12 + i * 2.0, 14, rng.uniform(-3, 3))

STR = group("Strooisel", GR)
strooi(STR, "GrasWest", "graspol", -44, -10, 10, 160, 1, roundness=0.5, yaw=90)
strooi(STR, "GrasMidden", "graspol", -8, -12, 15, 220, 2)
strooi(STR, "GrasZuid", "graspol", -14, 22, 14, 200, 3, roundness=0.5)
strooi(STR, "GrasOost", "graspol", 19, 18, 7, 70, 4)
strooi(STR, "GrasNoord", "graspol", -10, -35, 12, 90, 5, roundness=0.35)
strooi(STR, "GrasDorp", "graspol", 40, -20, 10, 90, 6, verbod=True)
strooi(STR, "BloemenWei", "bloemen", -16, 21, 12, 60, 7, roundness=0.5)
strooi(STR, "BloemenMidden", "bloemen", -6, -14, 10, 35, 8)
strooi(STR, "BloemenHoek", "bloemen", -44, 4, 5, 25, 9)
strooi(STR, "BloemenBeek", "bloemen", 20, -20, 6, 25, 10)
strooi(STR, "StruikenMidden", "struik", -8, -12, 13, 7, 11, 0.8, 1.3, falloff=0.0)
strooi(STR, "StruikenZuid", "struik", -10, 24, 18, 10, 12, 0.8, 1.4, roundness=0.25)
strooi(STR, "StruikenDorp", "struik", 41, -20, 9, 12, 13, 0.9, 1.4)
strooi(STR, "BloemenDorp", "bloemen", 40, -22, 9, 40, 14)
strooi(STR, "GrasKade", "graspol", 0, 26, 30, 120, 15, roundness=0.1)
strooi(STR, "GrasBeek", "graspol", 24, -10, 14, 80, 16, roundness=0.25, yaw=90)

# ---------------------------------------------------------------- things to hop on
D = group("Spullen")
# Parked carts and stacks beside the road: something to jump onto for a view.
prop(D, "kar", -42.2, -14.5, 75.0, name="KarWest")
prop(D, "kar", 16.5, -4.0, -100.0, name="KarBeek")
prop(D, "kar", 43.5, 6.0, 190.0, name="KarWaag")
for i, (x, z, y, yaw) in enumerate([
        (-33.2, 3.0, 0, 10), (-32.4, 3.3, 0, -20), (-32.8, 3.1, 0.8, 5),       # in the hairpin
        (-17.5, -33.6, 0, 0), (-16.7, -33.8, 0, 30),                           # north of the third straight
        (15.3, -16.5, 0, 15), (15.4, -15.7, 0, -5), (15.35, -16.1, 0.8, 40),  # beside the fourth straight
        (-43.2, -27.5, 0, 0), (-43.0, -28.3, 0, 20)]):                         # by the gate farm
    prop(D, "kist", x, z, yaw, y=y)
for i, (x, z) in enumerate([(-43.5, -36.5), (-42.8, -36.9), (-42.5, 23.5), (-41.8, 23.2), (17.0, 21.0),
                            (38.5, -8.6), (39.2, -8.3), (30.5, -0.5), (47.6, 21.8), (48.3, 22.4)]):
    prop(D, "ton", x, z, rng.uniform(0, 90))
# More lanterns round the square.
for i, (x, z, yaw) in enumerate([(30.2, 2.2, 0), (30.2, 19.8, 180), (46.5, 2.0, 0), (46.5, 20.2, 180)]):
    prop(LA, "lantaarn", x, z, yaw)

# ---------------------------------------------------------------- beyond the walls
VER = group("Verte")
for model, x, z, yaw in [("huis_scheef", 56, -8, -90), ("huis_klein", 57, 2, -90), ("huis_trapgevel", 58, -18, -90),
                         ("huis_klein", 56, -30, -90), ("huis_scheef", 40, -46, 0), ("huis_klein", 28, -45, 0),
                         ("huis_klein", -20, -46, 0), ("huis_scheef", -48, -46, 30), ("huis_klein", -57, -12, 90),
                         ("huis_scheef", -58, 14, 90)]:
    prop(VER, model, x, z, yaw + rng.uniform(-6, 6))
for x, z in [(-62, -40), (-64, -20), (-61, 8), (-66, 20), (-40, -52), (-10, -55), (10, -52), (20, -58), (50, -52),
             (62, -38), (64, -12), (62, 14), (66, 24)]:
    prop(VER, "boom", x, z, rng.uniform(0, 360), scale=rng.uniform(1.0, 1.4), solid=False)
for x, z in [(-60, -30), (-58, 24), (-30, -50), (36, -54), (60, -2), (58, 20)]:
    prop(VER, "knotwilg", x, z, rng.uniform(0, 360), solid=False)

# ---------------------------------------------------------------- write
out = ['[gd_scene format=3]\n']
for kind, path, i in ext:
    out.append('[ext_resource type="%s" path="%s" id="%s"]' % (kind, path, i))
out.append("")
out += subs
out += nodes
open(OUT, "w").write("\n".join(out))
missing = sorted(set(m for m in used if not have(m)))
print("written", OUT, "| stand-ins for:", ", ".join(missing))
