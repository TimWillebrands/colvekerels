#!/usr/bin/env python3
"""Writes levels/korpshuis.tscn: the house of the Grafelijk Korps. The house is
measured here, in metres (Y up, +X east to the Almere, +Z south to the great
door), because its walls, stairs and roofs have to meet to the centimetre.
Once somebody edits the scene in the editor, stop running this: it writes the
scene anew.

    python3 levels/korpshuis/maak_baan.py --overwrite
"""
import math, os, sys

if "--overwrite" not in sys.argv:
    sys.exit("this overwrites the edits in levels/korpshuis.tscn; add --overwrite if you mean it")

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ext, subs, nodes, names = [], [], [], {}

def ext_id(kind, path):
    for t, p, i in ext:
        if p == path: return i
    i = "%d_%s" % (len(ext) + 1, os.path.basename(path).split(".")[0][:14])
    ext.append((kind, path, i))
    return i
def script(n): return 'ExtResource("%s")' % ext_id("Script", "res://bouwdoos/%s.gd" % n)
def scene(p): return 'ExtResource("%s")' % ext_id("PackedScene", "res://" + p)
def glb(n): return scene("modellen/%s.glb" % n)
def f(x):
    s = ("%.4f" % x).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s
def v3(*a): return "Vector3(%s)" % ", ".join(f(v) for v in a)
def col(h):
    h = h.lstrip("#")
    return "Color(%s, 1)" % ", ".join(f(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4))
def text(s): return '"%s"' % s.replace('"', '\\"')
def rects(rs): return "Array[Rect2]([%s])" % ", ".join("Rect2(%s)" % ", ".join(f(v) for v in r) for r in rs)

def xform(x, y, z, yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
    """Turned about Y, then its own X, then its own Z."""
    c, s = (lambda a: math.cos(math.radians(a))), (lambda a: math.sin(math.radians(a)))
    ry = [[c(yaw), 0, s(yaw)], [0, 1, 0], [-s(yaw), 0, c(yaw)]]
    rx = [[1, 0, 0], [0, c(pitch), -s(pitch)], [0, s(pitch), c(pitch)]]
    rz = [[c(roll), -s(roll), 0], [s(roll), c(roll), 0], [0, 0, 1]]
    mul = lambda a, b: [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    m = mul(mul(ry, rx), rz)
    return "Transform3D(%s)" % ", ".join(f(v) for v in [m[i][j] * scale for i in range(3) for j in range(3)] + [x, y, z])

def node(parent, name, kind, props=None, piece=None, instance=None):
    """Adds a node and gives its path; a second one of a name gets a number."""
    n = names[(parent, name)] = names.get((parent, name), 0) + 1
    if n > 1: name = "%s%d" % (name, n)
    head = '[node name="%s"' % name
    if not instance: head += ' type="%s"' % kind
    if parent is not None: head += ' parent="%s"' % parent
    if instance: head += " instance=%s" % instance
    lines = [head + "]"]
    if piece: lines.append("script = " + script(piece))
    lines += ["%s = %s" % kv for kv in (props or {}).items()]
    nodes.append("\n".join(lines) + "\n")
    return name if parent in (None, ".") else parent + "/" + name
def group(name, parent=".", at=None):
    return node(parent, name, "Node3D", {"transform": at} if at else None)

# ------------------------------------------------------------------- masonry
def muur(parent, name, at, size, front, back, edge, doors=(), arches=(), windows=(), gable=0, **more):
    props = {"transform": at, "size": v3(*size)}
    if gable: props["gable"] = f(gable)
    for key, holes in (("doors", doors), ("arches", arches), ("windows", windows)):
        if holes: props[key] = rects(holes)
    for key, paint, default in (("front", front, "baksteen"), ("back", back, "baksteen"), ("edge", edge, "natuursteen")):
        if paint != default: props[key] = text(paint)
    props.update(more)
    return node(parent, name, "StaticBody3D", props, "muur")

def wall_x(parent, name, x0, x1, y0, y1, z, face=1, t=1.0, out="baksteen", inside="pleister", edge="natuursteen", doors=(), arches=(), windows=(), **more):
    """A wall along X; its outside looks to +Z (face 1) or -Z. Holes in the
    world: (x, y, wide, high) from their low corner."""
    c = (x0 + x1) / 2
    local = lambda hs: [((h[0] - c) if face > 0 else (c - h[0] - h[2]), h[1] - y0, h[2], h[3]) for h in hs]
    return muur(parent, name, xform(c, y0, z, 0 if face > 0 else 180), (x1 - x0, y1 - y0, t), out, inside, edge,
                local(doors), local(arches), local(windows), **more)
def wall_z(parent, name, z0, z1, y0, y1, x, face=1, t=1.0, out="baksteen", inside="pleister", edge="natuursteen", doors=(), arches=(), windows=(), **more):
    """A wall along Z; its outside looks to +X (face 1) or -X. Holes: (z, y, wide, high)."""
    c = (z0 + z1) / 2
    local = lambda hs: [((c - h[0] - h[2]) if face > 0 else (h[0] - c), h[1] - y0, h[2], h[3]) for h in hs]
    return muur(parent, name, xform(x, y0, c, 90 if face > 0 else -90), (z1 - z0, y1 - y0, t), out, inside, edge,
                local(doors), local(arches), local(windows), **more)
def floor(parent, name, x0, x1, z0, z1, top, t=0.4, paint="planken", under=None, edge="balk", holes=(), **more):
    """A floor whose top is at `top`. Holes: (x0, x1, z0, z1)."""
    c = (x0 + x1) / 2
    return muur(parent, name, xform(c, top - t / 2, z1, 0, -90), (x1 - x0, z1 - z0, t), paint, under or paint, edge,
                [(h[0] - c, z1 - h[3], h[1] - h[0], h[3] - h[2]) for h in holes], **more)
SURF = 53.0  # degrees: steep enough to surf (docs: glijbaan)
def slope(parent, name, x, y, z, yaw, wide, long, t=0.4, paint="leien", back="planken", steep=SURF, **more):
    """A side of a roof from its foot, the way `yaw` says it looks."""
    return muur(parent, name, xform(x, y, z, yaw, steep - 90), (wide, long, t), paint, back, "balk", **more)
def stairs(parent, name, x, y, z, way, rise, run, wide=2.0, tread="planken", side="balk"):
    yaw = {"n": 0, "w": 90, "s": 180, "e": -90}[way]
    return node(parent, name, "StaticBody3D", {"transform": xform(x, y, z, yaw), "width": f(wide), "rise": f(rise), "run": f(run),
                "tread": text(tread), "side": text(side)}, "steektrap")
def spire(parent, name, x, y, z, half, high, roll=0.0):
    top = group(name, parent, xform(x, y, z, 0, roll * .6, roll))
    long, lean = math.hypot(half, high), math.degrees(math.atan2(half, high))
    for i, yaw in enumerate((0, 90, 180, 270)):
        s, c = math.sin(math.radians(yaw)), math.cos(math.radians(yaw))
        muur(top, "Zijde", xform(s * half, 0, c * half, yaw, -lean), (half * 2, .1, .25), "leien", "planken", "lood", gable=long - .1, occludes="false")

# ------------------------------------------------------------------- things
def model(parent, m, x, y, z, yaw=0.0, solid=True, scale=1.0, pitch=0.0, roll=0.0, piece="model", **more):
    props = {"transform": xform(x, y, z, yaw, pitch, roll, scale), "model": glb(m)}
    if not solid: props["solid"] = "false"
    props.update(more)
    return node(parent, m.replace("korps_", "").capitalize(), "StaticBody3D", props, piece)
def shape(parent, name, kind, props, at=None):
    """A body with one plain shape: to fill what nobody can get into."""
    body = node(parent, name, "StaticBody3D", {"transform": at} if at else None)
    key = "%s%d" % (name, len(subs))
    subs.append('[sub_resource type="%s" id="%s"]\n%s\n' % (kind, key, props))
    node(body, "Vorm", "CollisionShape3D", {"shape": 'SubResource("%s")' % key})
def hull(rings, n=8):
    return "points = PackedVector3Array(%s)" % ", ".join("%s, %s, %s" % (f(x + math.sin(i * math.tau / n) * r), f(y), f(z + math.cos(i * math.tau / n) * r)) for x, y, z, r in rings for i in range(n))
def stage(parent, name, x, y, z, wide, deep, high, yaw, pitch, roll, paint, edge="natuursteen", windows=(0, 0, 0, 0), t=.5, **more):
    """One generation's storey: four walls and a floor on top, set as crooked as
    they left it. `windows`: how many in each side (south, east, north, west)."""
    top = group(name, parent, xform(x, y, z, yaw, pitch, roll))
    for i, (w, d) in enumerate(((wide, deep), (deep, wide), (wide, deep), (deep, wide))):
        s, c = math.sin(math.radians(90 * i)), math.cos(math.radians(90 * i))
        holes = [(-w / 2 + w * (k + 1) / (windows[i] + 1) - .6, high * .3, 1.2, high * .45) for k in range(windows[i])]
        muur(top, "Zijde", xform(s * (d - t) / 2, 0, c * (d - t) / 2, 90 * i), (w, high, t), paint, "planken", edge, windows=holes, solid="false", **more)
    shape(top, "Vulling", "BoxShape3D", "size = " + v3(wide, high, deep), xform(0, high / 2, 0))
    floor(top, "Deksel", -wide / 2 - .3, wide / 2 + .3, -deep / 2 - .3, deep / 2 + .3, high + .3, .35, "lood", "planken", "natuursteen", occludes="false")
    return top
def ridge(parent, name, x, y, z, long, pitch, half=3.4, yaw=0.0):
    """A roof on its own, going down along its ridge from (x, y, z): surf either side."""
    top = group(name, parent, xform(x, y, z, yaw, pitch))
    for side in (-1, 1): slope(top, "Vlak", side * half, -half * RISE, long / 2, 90 * side, long, half / math.cos(math.radians(SURF)) + .08, .25, "leien", occludes="false")
    return top
def works(parent, kind, x, y, z, yaw=0.0, far=None):
    props = {"transform": xform(x, y, z, yaw), "kind": text(kind), "fixed": "true"}
    if far: props["far"] = v3(*far)
    return node(parent, kind.capitalize(), "Marker3D", props, "bouwwerk")
def launcher(parent, x, y, z):
    """A launcher on a floor at y, with a crate under it for its long legs."""
    floor(parent, "Kist", x - 1.05, x + 1.05, z - 1.05, z + 1.05, y - .02, 1.75, "planken", "planken", "balk", occludes="false")
    works(parent, "springplank", x, y, z)
def fire(parent, x, y, z, energy, reach, shadow=False, far=45.0):
    props = {"transform": xform(x, y, z), "light_color": col("#ffb84a"), "light_energy": f(energy), "light_volumetric_fog_energy": "2.0",
             "light_size": "0.12", "distance_fade_enabled": "true", "distance_fade_begin": f(far), "distance_fade_length": "15.0",
             "omni_range": f(reach), "omni_attenuation": "1.3",
             "script": 'ExtResource("%s")' % ext_id("Script", "res://sfeer/vuurlicht.gd")}
    if shadow: props.update({"shadow_enabled": "true", "shadow_bias": "0.06", "shadow_blur": "1.6", "distance_fade_shadow": "38.0"})
    return node(parent, "Vuur", "OmniLight3D", props)
def chandelier(parent, x, y, z, scale=1.0, energy=4.0, reach=13.0, shadow=False):
    model(parent, "korps_luchter", x, y, z, x * 7 + z * 3, False, scale)
    fire(parent, x, y + .75 * scale + .3, z, energy, reach, shadow)
def lantern(parent, x, y, z, yaw=0.0):
    node(parent, "Lantaarn", "Node3D", {"transform": xform(x, y, z, yaw)}, instance=scene("sfeer/lantaarn.tscn"))
def sign(x, y, z, yaw, title, words):
    node("Bordjes", "Lesbord", "StaticBody3D", {"transform": xform(x, y, z, yaw), "model": glb("korps_bordje"), "solid": "false",
         "title": text(title), "text": text(words)}, "lesbord")
def point(name, x, y, z, order, route, radius, height):
    node("Parcours", name, "Marker3D", {"transform": xform(x, y, z), "order": str(order), "route": text(route),
         "radius": f(radius), "height": f(height)}, "kiempunt")

# ==================================================================== level
node(None, "Korpshuis", "Node3D", {"ruleset": text("korpshuis")}, "baan")
node(".", "Licht", "Node3D", {"sun_direction": "72.0", "sun_height": "31.0", "haze_colour": "Color(0.03, 0.05, 0.1, 1)", "haze_begin": "14.0", "haze_end": "230.0", "ground_mist": "0.05", "ground_mist_height": "-4.5", "ambient": "1.05", "mist": "0.004"}, instance=scene("sfeer/nacht.tscn"))
node(".", "Doorzicht", "Node", None, "doorzicht")
node(".", "Samen", "Node", None, "samen")

G = -.15   # the yard lies a doorstep below the floors
X0, X1, Z0, Z1 = -36, 50, -32, 34
STAIR = (1.5, 8.5, 17.1, 19.3)   # the hole down to the well tunnel
WELL = (16.2, 18, 17.1, 19.3)
PIT = (-18, -15, 2, 12)
GULLY = (-13.5, -7.5, 26.5, 33.6)   # to vault over
RISE = math.tan(math.radians(SURF))

# ------------------------------------------------------------------- ground
grond = group("Grond")
floor(grond, "Erf", X0, X1, Z0, Z1, G, .5, "kasseien", "natuursteen", "natuursteen", (STAIR, WELL, PIT, GULLY), warp="0.0", occludes="false")
wall_x(grond, "MuurNoord", X0, X1, -7, 4.5, Z0 - .4, -1, .8, inside="baksteen")
wall_x(grond, "MuurZuid", X0, X1, -7, 4.5, Z1 + .4, 1, .8, inside="baksteen")
wall_z(grond, "MuurWest", Z0, Z1, -7, 4.5, X0 - .4, -1, .8, inside="baksteen")
wall_z(grond, "Borstwering", Z0, Z1, -.6, .75, X1 + .3, 1, .6, "natuursteen", "natuursteen", occludes="false")
slope(grond, "Dijk", X1 + 5.2, -7, 1, 90, Z1 - Z0 + 40, 8.4, .6, "kasseien", "kasseien", 55, occludes="false")
node(grond, "Polder", "StaticBody3D", {"transform": xform(-90, -7, 1), "size": "Vector2i(290, 300)", "cell": "2.0"}, "veld")
node(grond, "Almere", "Node3D", {"transform": xform(652, -4.2, 0), "size": "Vector2(1200, 1600)", "deep": col("#0c1826"), "shallow": col("#16293a"), "light": col("#4f7f96"), "clear_depth": "0.8"}, "water")
for name, x, z, sx, sz in (("RandNoord", 7, Z0 - .5, 90, 1), ("RandZuid", 7, Z1 + .5, 90, 1), ("RandWest", X0 - .5, 1, 1, 70), ("RandOost", X1 + .5, 1, 1, 70)):
    rand = node(grond, name, "StaticBody3D", {"transform": xform(x, 44, z)})
    subs.append('[sub_resource type="BoxShape3D" id="%s"]\nsize = %s\n' % (name, v3(sx, 100, sz)))
    node(rand, "Vorm", "CollisionShape3D", {"shape": 'SubResource("%s")' % name})
verte = group("Verte")   # Medemblik and its willows, down behind the wall
for x, z, yaw, s in ((-62, -30, 80, "huis_scheef"), (-70, -16, 95, "huis_klein"), (-58, 2, 60, "huis_trapgevel"), (-74, 14, 110, "huis_scheef"), (-64, 30, 120, "huis_klein"), (-92, -4, 90, "waag"),
                    (-40, 62, 170, "huis_trapgevel"), (-14, 70, 190, "huis_klein"), (18, 66, 200, "huis_scheef"), (-20, -64, 10, "huis_scheef"), (22, -70, -10, "huis_klein")):
    node(verte, "Huis", "StaticBody3D", {"transform": xform(x, -7, z, yaw), "model": scene("sfeer/%s.tscn" % s), "solid": "false"}, "model")
for i in range(26):
    a = 1.75 + i * 2.6 / 25 * 1.06 + math.sin(i * 7.7) * .05; r = 74 + math.sin(i * 3.1) * 22
    model(verte, "knotwilg" if i % 3 else "boom", -4 + r * math.cos(a) * 1.1, -7, r * math.sin(a) * (1 if i % 2 else -1), i * 77, False, 1.2 + .3 * math.sin(i))
node(grond, "Wad", "Node3D", {"transform": xform(-440, -7.5, 0), "size": "Vector2(1000, 1600)", "deep": col("#0c1826"), "shallow": col("#16293a"), "light": col("#2a4454"), "clear_depth": "0.3"}, "water")
haven = group("Haven")
model(haven, "korps_schip", 78, -5, 14, 24, False)
model(haven, "korps_schip", 104, -5.2, -30, -40, False, 1.2)
model(haven, "korps_schip", 70, -7.2, -22, 100, False, 1.0, 9, 24)
model(haven, "korps_schip", 122, -5, 48, 70, False, 1.3)
floor(haven, "Steiger", 50.6, 64, -6, -3.4, -2.6, .25, occludes="false")
for x in (54, 58, 62):
    for z in (-6.1, -3.3): wall_x(haven, "Paal", x - .15, x + .15, -7, -1.8, z, 1, .3, "balk", "balk", "balk", occludes="false")

# --------------------------------------------------------------------- hall
hal = group("Hal")
TOP = 14.0
ridge_top = TOP + .3 + 9.5 * RISE
floor(hal, "Vloer", -10, 10, -21, 21, 0, .15, "plavuizen", "natuursteen", "natuursteen", (STAIR,), warp="0.0", occludes="false")
wall_x(hal, "Noordgevel", -9, 9, -.3, TOP, -20.5, -1, gable=ridge_top - TOP - .4 - 0.5 * RISE)
wall_x(hal, "Zuidgevel", -10, 10, -.3, TOP, 20.5, 1, gable=10 * RISE - .4, doors=[(-2.55, 0, 5.1, 6.6)], damp="true")
wall_z(hal, "Westmuur", -9, 20, -.3, TOP, -9.5, -1, arches=[(5, 0, 4, 4.4)], windows=[(-6, 6.4, 2.2, 5.4), (14.2, 6.4, 2.2, 5.4)])
wall_z(hal, "Oostmuur", -11, 20, -.3, TOP, 9.5, 1, arches=[(-9.9, 0, 2.6, 4), (9.2, 0, 2.6, 4), (16.2, 10, 2, 3.7)],
       windows=[(-6.2, 3.2, 2.4, 6.2), (5.4, 3.2, 2.4, 6.2), (13.4, 3.2, 2.4, 6.2)], damp="true")
def roof(name, side, z0, z1, foot):
    slope(hal, name, side * foot, TOP + .3 + (9.5 - foot) * RISE, (z0 + z1) / 2, 90 * side, z1 - z0, foot / math.cos(math.radians(SURF)) + .12)
roof("DakWest", -1, -9, 21.4, 10.6)
roof("DakWestAchter", -1, -21.4, -9, 9)
roof("DakOost", 1, -11, 21.4, 10.6)
roof("DakOostAchter", 1, -21.4, -11, 9)
for z in (-9, -3, 3, 9, 14.8): model(hal, "korps_spant", 0, TOP, z, 0, False)

floor(hal, "Galerij", -9, -6, -9, 20, 5, .4)
for z in (-8.6, -2.6, 3.4, 10.2): model(hal, "korps_pijler", -6.7, 0, z, 0, True, 1.0)
for i, z in enumerate((-8.6, -5.6, -2.6, .4, 3.4)):   # the kerels' way up to the gallery
    h = 1.0 + i * .8
    wall_x(hal, "Stomp", -5.35, -3.85, -.1, h, z, 1, 1.5, "natuursteen", "natuursteen", occludes="false")
launcher(hal, -7.5, 5, 13.6)
launcher(hal, -7.5, 5, -7.4)   # the short way: up to the west side of the loft
floor(hal, "Trekbalk", -5, 10, 16.3, 18.1, 10, .5, "planken", "balk")
floor(hal, "Vang", -9, -5, 16.3, 20, 10, .5, "planken", "balk")   # whoever comes too fast meets the wall and lands

zolder = group("Zolder", hal)   # the vault nobody finished
floor(zolder, "Oost", 3.5, 9.6, -20, -12, 10, .5)
floor(zolder, "Midden", -1.5, 1.3, -19, -13, 10, .5)
floor(zolder, "West", -9.6, -3.8, -20, -12, 10, .5)
for z in (-12.5, -19.4):
    for x in (-4.5, 4.5): model(zolder, "korps_rib", x, 3.1, z, 0, False)
model(zolder, "korps_pijler", 0, 0, -12.5); model(zolder, "korps_pijler", 0, 0, -19.3)
slope(zolder, "Glijgoot", 5.6, 0, -12 + 10 / RISE, 0, 2.6, 10 / math.sin(math.radians(SURF)), .3, "planken", occludes="false")
for x in (4.2, 7.0): slope(zolder, "Wang", x, .2, -12 + 10 / RISE, 0, .16, 10 / math.sin(math.radians(SURF)), .9, "balk", "balk", occludes="false")

inboedel = group("Inboedel", hal)
model(inboedel, "korps_haard", 8.1, 0, .6, -90)
for z in (-5.6, -1.6, 2.4): model(inboedel, "korps_langetafel", -.9, 0, z, 90)
model(inboedel, "korps_vat", -.9, 0, 5.6, 180, piece="praatvat", remarks='PackedStringArray("Raak. Het vat betaalt.", "De tafel is vrij. Volgende.", "Genoteerd: een kerel met gevoel.", "Dit vat had familie.")')
for z in (6.6,): model(inboedel, "korps_tafel", 1.6, 0, z, 78)
model(inboedel, "korps_bar", -6.9, 0, 15.6, 90)
for z, yaw, voice in ((12.3, 92, "buurvrouw"), (18.9, 88, "oudste")): model(inboedel, "korps_vat", -7.9, 0, z, yaw, piece="praatvat", voice='&"%s"' % voice)
for x, z in ((-3.6, 19.3), (-2.8, 19.1), (8.3, -3.4), (8.2, 8.6)): model(inboedel, "ton", x, 0, z, x * 40)
model(inboedel, "korps_boot", 2.6, 9.2, 6.5, 6, False, 1.0, 3, 5)
for x in (-6.2, 0, 6.2): model(inboedel, "korps_banier", x, 21 - abs(x) * .6, -19.9, 0, False, 1.25)
for x in (-5.6, 5.6): model(inboedel, "korps_banier", x, 10.6, 19.9, 180, False, 1.15)
model(inboedel, "korps_banier", 8.9, 9.2, 12.55, -90, False)
model(inboedel, "korps_banier", 8.9, 9.2, 4.45, -90, False, .8)
kinds = ("korps_portret_een", "korps_portret_twee", "korps_portret_drie")
for i, z in enumerate((-7.6, -2.6, -.4, 1.8, 4.0, 6.2, 8.4, 10.6, 12.6)): model(inboedel, kinds[i * 2 % 3], -8.93, 7.0 + (i % 2) * .5, z, 90, False, 1.25)
for i, z in enumerate((3.4, 10.0)): model(inboedel, kinds[i], -8.93, 1.7, z, 90, False, 1.1)
for x, y, s in ((-2.6, 7.6, 1.3), (0, 7.9, 1.8), (2.6, 7.6, 1.3)): model(inboedel, "korps_trofee", x, y, 19.93, 180, False, s)
model(inboedel, "korps_kapstok", -5.2, 0, -19.95, 0, False)
model(inboedel, "korps_spiegel", -8.2, 0, -19.3, 20, False); model(inboedel, "korps_spiegel", -2.2, 0, -19.4, -14, False)
chandelier(inboedel, 0, 8.4, -5, 1.0, 11, 20, True)
chandelier(inboedel, 0, 8.4, 12.6, 1.0, 8, 17, True)
fire(inboedel, 6.9, 1.5, .6, 9, 17, True)
fire(inboedel, -6.4, 2.6, 15.6, 2.6, 7)
chandelier(inboedel, 1.6, 16.2, -15.8, .8, 6, 16)
fire(inboedel, 0, 4.6, -16.5, 8, 13)
chandelier(inboedel, 0, 5.4, -16.5, .5, 0.01, 1)

node(hal, "Kaarttafel", "StaticBody3D", {"transform": xform(0, 0, 13, 180), "sign_height": "2.2", "sign_pixel": "0.006"}, "kaarttafel")
node(hal, "Gildetafel", "StaticBody3D", {"transform": xform(5.6, 0, 13.6, 215)}, "gildetafel")
node(hal, "Tijdenbord", "StaticBody3D", {"transform": xform(-8.75, 0, -10.8, 90), "model": glb("kroniek")}, "tijdenbord")
node(hal, "Poort", "StaticBody3D", {"transform": xform(0, 0, 20.4, 180), "model": glb("tochtpoort"), "chapter": text("duinen")}, "tochtpoort")
portaal = group("Portaal", hal)
wall_z(portaal, "West", 21, 25, -.3, 7, -3.5, -1); wall_z(portaal, "Oost", 21, 25, -.3, 7, 3.5, 1)
wall_x(portaal, "Zuid", -4, 4, -.3, 7, 25.5, 1)
floor(portaal, "Dak", -4.3, 4.3, 21, 26.3, 7.4, .4, "leien", "planken")

# ----------------------------------------------------------------- voorhuis
voor = group("Voorhuis")
floor(voor, "Vloer", -26, -10, 1, 13, 0, .15, "plavuizen", "natuursteen", "natuursteen", (PIT,), warp="0.0", occludes="false")
wall_x(voor, "Noord", -26, -10, -.3, 5.5, 1.5, -1, windows=[(-22.6, 1.6, 1.6, 3)], damp="true")
wall_x(voor, "Zuid", -26, -10, -.3, 5.5, 12.5, 1, windows=[(-22.6, 1.6, 1.6, 3), (-13.6, 1.6, 1.6, 3)], damp="true")
wall_z(voor, "West", 2, 12, -.3, 5.5, -25.5, -1, gable=5 * RISE, windows=[(6, 1.8, 2, 3.4)], damp="true")
for side in (-1, 1): slope(voor, "Dak", -17.9, 5.8 - .7 * RISE, 7 + side * 6.2, 0 if side > 0 else 180, 16.6, 6.2 / math.cos(math.radians(SURF)) + .1)
floor(voor, "Kuil", -18.3, -14.7, 1.8, 12.2, -1.2, .3, "natuursteen")
for x, face in ((-18.15, -1), (-14.85, 1)): wall_z(voor, "Kuilwand", 1.8, 12.2, -1.3, -.02, x, face, .3, "natuursteen", "natuursteen", occludes="false")
for z, face in ((1.85, -1), (12.15, 1)): wall_x(voor, "Kuilwand", -18.3, -14.7, -1.3, -.02, z, face, .3, "natuursteen", "natuursteen", occludes="false")
stairs(voor, "KuilTrap", -18, -1.2, 2.8, "e", 1.2, 3, 1.4, "natuursteen", "natuursteen")
wall_z(voor, "Drempel", 4.2, 9.8, 0, .95, -12.6, 1, .9, "natuursteen", "natuursteen", occludes="false")
for x, z in ((-24.2, 11.2), (-23.4, 11.4), (-24.3, 2.9)): model(voor, "ton", x, 0, z, z * 50)
model(voor, "korps_banier", -24.95, 5.0, 4.2, 90, False, .8); model(voor, "korps_banier", -24.95, 5.0, 9.8, 90, False, .8)
chandelier(voor, -21, 4.4, 7, .7, 9.0, 14, True)
fire(voor, -12.6, 4.2, 7, 5, 10)
spots = group("Startplekken", voor)
for x in (-22.2, -24):
    for z in (4.4, 7, 9.6): node(spots, "Startplek", "Marker3D", {"transform": xform(x, .05, z, -90)}, "startplek")

# --------------------------------------------------------- Oude Toren (west)
A = group("OudeToren")
AT = 48.0
wall_x(A, "Noord", -21, -9, -.3, AT, -20.5, -1, inside="natuursteen", arches=[(-18.6, 43, 2.6, 4), (-14.2, 43, 2.6, 4)], windows=[(-15.8, 17, 1.6, 3.4), (-15.8, 34, 1.6, 3.4)])
wall_x(A, "Zuid", -21, -9, -.3, AT, -9.5, 1, inside="natuursteen", arches=[(-18.6, 43, 2.6, 4), (-14.2, 43, 2.6, 4)], windows=[(-15.8, 5.8, 1.6, 3.4), (-15.8, 21, 1.6, 3.4)])
wall_z(A, "West", -20, -10, -.3, AT, -20.5, -1, inside="natuursteen", arches=[(-19.9, 22.5, 1.8, 3.8), (-18.4, 43, 2.6, 4), (-14.2, 43, 2.6, 4)], windows=[(-15.8, 9, 1.6, 3.4)])
wall_z(A, "Oost", -20, -10, -.3, AT, -9.5, 1, inside="natuursteen", arches=[(-16.2, 0, 3, 4.4), (-19.9, 10, 1.8, 3.8), (-19.9, 30, 1.8, 3.8), (-19.9, 42, 1.8, 3.6), (-14.4, 43, 2.6, 4)])
floor(A, "Vloer", -21, -9, -21, -9, 0.004, .15, "natuursteen", warp="0.0", occludes="false")
y = 10.0
for flight in range(12):
    way, x, z = (("w", -12, -19), ("s", -19, -18), ("e", -18, -11), ("n", -11, -12))[flight % 4]
    lx, lz = ((-12, -20), (-20, -20), (-20, -12), (-12, -12))[flight % 4]
    floor(A, "Bordes", lx, lx + 2, lz, lz + 2, y, .35)
    rise = 2.5 if flight < 8 else 3.0
    stairs(A, "Trap", x, y, z, way, rise, 6)
    y += rise
floor(A, "Bordes", -12, -10, -20, -18, y, .35)
for yy in (10, 20, 30): launcher(A, -13.1, yy, -17.0)   # over the shaft, two flights at a time
floor(A, "Richel", -17.5, -12.5, -11.8, -10, 5, .5, "natuursteen")
floor(A, "Klokvloer", -20, -12, -20, -18, y, .35); floor(A, "Klokvloer", -20, -18, -18, -12, y, .35); floor(A, "Klokvloer", -20, -10, -12, -10, y, .35)
floor(A, "Klokbalk", -20, -10, -15.25, -14.75, y + 4.6, .5, "balk", occludes="false")
floor(A, "Kroon", -21.5, -8.5, -21.5, -8.5, AT + .4, .5, "lood", "natuursteen", "natuursteen", occludes="false")
stage(A, "Drom", -14.6, AT + .3, -15.4, 8.6, 8.6, 6.5, 13, 1, 4, "natuursteen", windows=(1, 2, 1, 1), occludes="false")
stage(A, "Zoldering", -15.1, AT + 6.9, -15.3, 10.2, 9.6, 5, -7, -2, -3, "pleister", "balk", (3, 2, 2, 3), occludes="false")
model(A, "korps_spits", -14.9, AT + 12, -15.2, 25, False, scale=1.3, roll=-2)
for low in ([(0, 0, 0, 6.76), (.13, .78, 0, 5.9), (.65, 4.7, .13, 3.9)], [(.65, 4.7, .13, 3.9), (1.6, 10.6, .4, 2.7), (.13, 22.6, -.4, .65), (-.4, 26.3, -.5, .1)]):
    shape(A, "SpitsVorm", "ConvexPolygonShape3D", hull(low), xform(-14.9, AT + 12, -15.2, 25, 0, -2))
model(A, "korps_traptoren", -21.3, 27, -8.8, 200, scale=1.25, roll=2)
model(A, "korps_erker", -15.2, 36.2, -9, 0); model(A, "korps_erker", -21, 31.6, -14.6, -90)
for x, yy, z, yaw in ((-21, 12, -12.4, -90), (-21, 18.6, -12.8, -90), (-12.2, 33, -21, 180), (-17.4, 15.5, -21, 180), (-11.4, 28.4, -9, 0)): model(A, "korps_heimelijk", x, yy, z, yaw)
for yy, x, z in ((3.6, -18.5, -18.5), (14, -17.4, -17.4), (25, -12.8, -12.8), (37, -17.4, -12.8)): chandelier(A, x, yy, z, .5, 8, 14)
chandelier(A, -17.6, y + 3.2, -17.6, .6, 7, 15)
for z in (-18.2, -11.8): model(A, "korps_steunbeer", -21, G, z, -90)
model(A, "korps_steunbeer", -15, G, -21, 180)

# ------------------------------------------------------ Scheve Toren (east)
B = group("ScheveToren")
BT = 35.0
wall_x(B, "Noord", 9, 19, -.3, BT, -20.5, -1, inside="natuursteen", windows=[(13.2, 5, 1.6, 3.4), (13.2, 21, 1.6, 3.4)])
wall_x(B, "Zuid", 9, 19, -.3, BT, -11.5, 1, inside="natuursteen", arches=[(14.3, 10, 2, 3.8)], windows=[(12.2, 16.4, 1.6, 3.4)])
wall_z(B, "West", -20, -12, -.3, BT, 9.5, -1, inside="natuursteen", arches=[(-17.2, 0, 2.4, 3.8), (-19.6, 10, 2, 3.8), (-14.3, 30, 2, 3.8)])
wall_z(B, "Oost", -20, -12, -.3, BT, 18.5, 1, inside="natuursteen", arches=[(-15.6, 30, 2.2, 3.8)], windows=[(-16.8, 4, 1.6, 3.4), (-16.8, 16, 1.6, 3.4)])
floor(B, "Vloer", 9, 19, -21, -11, 0.004, .15, "natuursteen", warp="0.0", occludes="false")
node(B, "Wenteltrap", "StaticBody3D", {"transform": xform(14, 0, -16), "radius": "3.95", "post": "1.75", "height": "10.0", "turns": "1.0", "post_over": "0.0"}, "wenteltrap")
floor(B, "Tien", 10, 18, -20, -12, 10, .35, holes=[(10, 14, -16, -12)], occludes="false")
# The kerels hop up along the walls: ledges, each 0.87 m higher.
ring = [(17.2, -12.8), (17.2, -16), (17.2, -19.2), (14, -19.2), (10.8, -19.2), (10.8, -16), (10.8, -12.8), (14, -12.8)]
for n in range(1, 23):
    x, z = ring[(n - 1) % 8]
    floor(B, "Richel", x - .8, x + .8, z - .8, z + .8, 10 + n * 20 / 23, .4, "planken" if n % 5 else "natuursteen", occludes="false")
floor(B, "Dertig", 10, 18, -14.7, -12, 30, .35)
floor(B, "Balkon", 18, 20.2, -16, -13, 30, .35)
for z in (-15.6, -13.4): muur(B, "Schoor", xform(18.9, 27.4, z, 90, 40), (.25, 3.2, .25), "balk", "balk", "balk", occludes="false")
floor(B, "Paalkist", 19.4, 20.2, -15.55, -14.85, 31, 1, "planken", "planken", occludes="false")
works(B, "tokkelbaan", 19.8, 31, -15.2, 0, (23.2, -31.15, 0))
floor(B, "Kroon", 8.6, 19.4, -21.4, -10.6, BT + .4, .5, "lood", "natuursteen", "natuursteen", occludes="false")
stage(B, "Derde", 14.4, BT + .2, -16.2, 7.8, 7.8, 9, -10, 1, -7, "baksteen", windows=(1, 2, 1, 1), occludes="false")
stage(B, "Vierde", 15.9, BT + 9.3, -16.1, 8.6, 7.2, 5.2, 9, -2, 5, "pleister", "balk", (2, 2, 2, 2), occludes="false")
model(B, "korps_kraan", 14.4, BT + 14.7, -17, -24, roll=1)
model(B, "korps_stelling", 16.6, BT + 14.6, -14.3, 12, scale=.8, roll=-1.5)
model(B, "korps_stelling", 14.6, BT + .4, -11.7, 0, roll=1); model(B, "korps_traptoren", 19.3, 17.5, -21.2, 60, roll=-3)
model(B, "korps_erker", 14.2, 23.4, -11, 0)
for x, yy, z, yaw in ((19, 24.4, -18.4, 90), (11.6, 14, -21, 180), (16.6, 27.6, -21, 180)): model(B, "korps_heimelijk", x, yy, z, yaw)
for yy, x, z in ((12.6, 12, -14), (22.4, 12, -14), (32.4, 12, -17.5)): chandelier(B, x, yy, z, .5, 5.5, 12)
fire(B, 11, 2.6, -13, 5, 9); fire(B, 17, 3.6, -13.4, 6, 9); fire(B, 17, 7.4, -18.6, 6, 9); fire(B, 11, 9.2, -19, 4, 8)
model(B, "korps_steunbeer", 14, G, -21, 180); model(B, "korps_steunbeer", 19, G, -16, 90)

# ------------------------------------------------------------- crooked bridge
brug = group("KrommeBrug")
sag = [(9.3, 30.0, -13.2), (6.4, 29.55, -13.6), (3.2, 29.2, -15.0), (0, 29.05, -16.2), (-3.2, 29.2, -16.8), (-6.4, 29.55, -18.2), (-9.3, 30.0, -19.0)]
for i, (p, q) in enumerate(zip(sag, sag[1:])):   # each deck runs from p to q
    dx, dy, dz = (q[n] - p[n] for n in range(3))
    flat, long = math.hypot(dx, dz), math.dist(p, q)
    yaw, pitch = math.degrees(math.atan2(-dx, -dz)), math.degrees(math.atan2(dy, flat))
    muur(brug, "Dek", xform(p[0], p[1] - .12, p[2], yaw, pitch - 90), (1.9, long + .25, .24), "planken", "planken", "balk", occludes="false")
    if i in (1, 3, 5): wall_x(brug, "Stut", p[0] - .15, p[0] + .15, 26.0 - abs(p[0]) * RISE + .6, p[1] - .2, p[2], 1, .3, "balk", "balk", "balk", occludes="false")

# --------------------------------------------------------------------- goot
goot = group("Goot")
floor(goot, "Loop", 10, 12.6, -8, 18.6, 10, .4, "lood", "natuursteen", "natuursteen")
floor(goot, "Bordes", 10, 17.4, -11, -8, 10, .4, "lood", "natuursteen", "natuursteen")
for z in (-6.85, 3.6, 12.75, 18.2): wall_x(goot, "Luchtboog", 10, 12.6, -.3, 9.62, z, 1, .8, "natuursteen", "natuursteen", arches=[(10.45, G, 1.4, 3)], occludes="false", damp="true")
wall_x(goot, "Luchtboog", 16.4, 17.4, -.3, 9.62, -8.5, 1, .9, "natuursteen", "natuursteen", occludes="false", damp="true")

# ------------------------------------------- what five generations added on
aanbouw = group("Aanbouw")
def on_roof(m, side, x, z, scale=1.0, roll=0.0, sunk=0.0):
    model(aanbouw, m, side * x, TOP + .4 + (9.5 - x) * RISE - sunk, z, 90 * side if "dak" in m else side * 12, scale=scale, roll=roll)
for x, z, k in ((6.6, 18.2, 1.2), (6.9, 12.4, 1.35), (6.4, 6.6, 1.1), (3.4, 15.2, 1.0)): on_roof("korps_dakkapel", 1, x, z, k)
for x, z, k in ((6.3, 15.8, 1.3), (3.2, -4.6, 1.1)): on_roof("korps_dakkapel", -1, x, z, k)
on_roof("korps_schoorsteen", 1, 7.4, .6, 1.7, -2, 1.4); on_roof("korps_schoorsteen", -1, 4.6, 9.4, 1.5, 4, 1.2); on_roof("korps_schoorsteen", -1, 2.2, 11.6, 1.2, -5, 1.0); on_roof("korps_schoorsteen", 1, 1.8, 19.4, 1.1, 3, 1.0)
model(aanbouw, "korps_schoorsteen", -23.4, 10.4, 6.4, 30, scale=1.4, roll=5)
model(aanbouw, "korps_traptoren", .1, ridge_top + .2, 3.2, 20, scale=.62, roll=-7)   # rides on the ridge
model(aanbouw, "korps_traptoren", 10.6, 11.2, 21.3, 40, scale=.95, roll=-4)
model(aanbouw, "korps_luchtboog", 21.6, G, 12, -90)   # holds nothing
model(aanbouw, "korps_luchtboog", -24.6, G, 17.6, 150, scale=.8, roll=3)
# The chapel stands on one buttress. Porch at 9.6 m; ledges a pole apart.
kapel = group("Kapel")
for y0, y1, half in ((-.3, 4.4, 1.7), (4.4, 7.4, 1.4)):
    for z, face in ((20.2 + half - .3, 1), (20.2 - half + .3, -1)): wall_x(kapel, "Beer", -14.6 - half, -14.6 + half, y0, y1, z, face, .6, "natuursteen", "natuursteen", occludes="false")
    for x, face in ((-14.6 + half - .3, 1), (-14.6 - half + .3, -1)): wall_z(kapel, "Beer", 20.2 - half + .6, 20.2 + half - .6, y0, y1, x, face, .6, "natuursteen", "natuursteen", occludes="false")
    shape(kapel, "Vulling", "BoxShape3D", "size = " + v3(half * 2 - .2, y1 - y0, half * 2 - .2), xform(-14.6, (y0 + y1) / 2, 20.2))
for h, y1 in ((2.0, 4.7), (2.1, 7.8), (2.7, 8.5), (3.2, 9.2)): floor(kapel, "Kraag", -14.6 - h, -14.6 + h, 20.2 - h, 20.2 + h, y1, .5 if h < 2.05 else .75, "natuursteen", occludes="false")
floor(kapel, "Vloer", -18.6, -10.1, 16.4, 24.2, 9.6, .4, "plavuizen", "natuursteen", "natuursteen", occludes="false")
huisje = group("Huisje", kapel, xform(-14.8, 9.6, 20.4, 9, 0, 2))
for z, face in ((2.4, 1), (-2.4, -1)): wall_x(huisje, "Lang", -2.9, 2.9, 0, 4.2, z, face, .4, "natuursteen", "pleister", windows=[(-1.9, 1.3, 1.1, 2.2), (.8, 1.3, 1.1, 2.2)], occludes="false")
for x, face in ((2.7, 1), (-2.7, -1)): wall_z(huisje, "Kort", -2.2, 2.2, 0, 4.2, x, face, .4, "natuursteen", "pleister", gable=3.6, arches=[(-.95, 0, 1.9, 3.8)], occludes="false")
for side in (-1, 1): slope(huisje, "Dak", 0, 4.0, side * 2.75, 0 if side > 0 else 180, 6.6, 5.0, .25, steep=59, occludes="false")
model(aanbouw, "korps_traptoren", -14.8, 15.0, 20.4, 0, scale=.42, roll=6)
model(kapel, "korps_trofee", -14.6, 11.6, 18.35, 9, False, .9); fire(kapel, -14.8, 12.2, 20.4, 6, 10)
floor(kapel, "Trede", -20.4, -17.2, 24.2, 26.6, 6.5, .45, "natuursteen", occludes="false")
for x in (-19.9, -17.7): wall_x(kapel, "Poot", x - .2, x + .2, G, 6.1, 25.4, 1, .4, "balk", "balk", "balk", occludes="false")

# ------------------------------------------------- the pole: gully and wall
stok = group("Stokbaan")
floor(stok, "Bodem", -13.9, -7.1, 26.1, 34, -2.5, .4, "natuursteen")
for x, face in ((-13.7, 1), (-7.3, -1)): wall_z(stok, "Wand", 26.3, 33.8, -2.7, G - .01, x, face, .4, "natuursteen", "natuursteen", occludes="false")
for z, face in ((26.3, 1), (33.8, -1)): wall_x(stok, "Wand", -13.9, -7.1, -2.7, G - .01, z, face, .4, "natuursteen", "natuursteen", occludes="false")
stairs(stok, "Trap", -13.5, -2.5, 32.9, "e", 2.34, 5.6, 1.3, "natuursteen", "natuursteen")
wall_z(stok, "Muur", 26.6, 33.9, G, 3.2, -19, 1, 1.4, "baksteen", "baksteen")

# ------------------------------------------------ the long surf, west side
pannen = group("Pannengang")
floor(pannen, "Loopplank", -34, -20.9, -20.4, -17.4, 22.5, .4)
for x, z in ((-33.6, -20), (-33.6, -17.8), (-27, -20), (-27, -17.8)): wall_x(pannen, "Paal", x - .2, x + .2, G, 22.1, z, 1, .4, "balk", "balk", "balk", occludes="false")
goot_ = group("Geul", pannen, xform(-31, 21.0, -17.2, 0, 18))
for side in (-1, 1): slope(goot_, "Vlak", side * .05, 0, 5, -90 * side, 10, 3.6, .25, "leien", occludes="false")
SURFS = [(-32.5, 18.3, -5.6, 11, 17), (-29.0, 13.0, 7.4, 11, 17)]
for x, yy, z, long, pitch in SURFS:
    ridge(pannen, "Dakje", x, yy, z, long, pitch)
    for k in (.18, .85):
        d = long * k
        wall_x(pannen, "Pijler", x - .5, x + .5, G, yy - d * math.sin(math.radians(pitch)) - .8, z + d * math.cos(math.radians(pitch)), 1, 1, "natuursteen", "natuursteen", occludes="false")
for x, yy, z in ((-29.4, 13.0, 5.6), (-31.4, 8.4, 19.6)): fire(pannen, x, yy + 2.2, z, 12, 18)
for x, yaw in ((-33.6, 20), (-28.2, -20)): lantern(pannen, x, 22.5, -17.9, yaw)   # on the plank, by the start
for x, z, yaw, wide, long in ((-35.0, 21.8, 112, 9, 8.5), (-31.6, 29.2, 146, 9.4, 8.5)): slope(pannen, "Kom", x, G - .1, z, yaw, wide, long, .4, "leien", steep=52, occludes="false")

# ------------------------------------------------------------- well, tunnel
put = group("Put")
floor(put, "Bodem", 1.4, 18.4, 16.7, 19.7, -5, .4, "natuursteen")
wall_x(put, "Noord", 1.4, 18.4, -5.2, -.16, 16.9, -1, .4, "natuursteen", "natuursteen"); wall_x(put, "Zuid", 1.4, 18.4, -5.2, -.16, 19.5, 1, .4, "natuursteen", "natuursteen")
wall_z(put, "Oost", 17.1, 19.3, -5.2, -.16, 18.2, 1, .4, "natuursteen", "natuursteen")
floor(put, "Gewelf", 8.5, 16.2, 17.1, 19.3, -2.2, .4, "natuursteen")
wall_z(put, "Lip", 17.1, 19.3, -2.4, -.16, 16.0, 1, .4, "natuursteen", "natuursteen", occludes="false"); wall_z(put, "Lip", 17.1, 19.3, -2.4, -.16, 8.7, -1, .4, "natuursteen", "natuursteen", occludes="false")
stairs(put, "Trap", 8.5, -5, 18.2, "w", 5, 7, 2.2, "natuursteen", "natuursteen")
for i in range(5): works(put, "ladder", 17.3, -5 + i, 17.4)
for x, z, sx, sz in ((17.1, 16.9, 2.6, .4), (17.1, 19.5, 2.6, .4), (16.0, 18.2, .4, 2.2), (18.2, 18.2, .4, 2.2)):
    wall_x(put, "Rand", x - sx / 2, x + sx / 2, G - .1, .7, z, 1, sz, "natuursteen", "natuursteen", occludes="false")
for z in (16.9, 19.5): wall_x(put, "Stijl", 17.0, 17.2, .7, 3.0, z, 1, .2, "balk", "balk", "balk", occludes="false")
for side in (-1, 1): slope(put, "Kap", 17.1 + side * 1.4, 2.7, 18.2, 90 * side, 3.4, 1.9, .12, steep=43, occludes="false")
fire(put, 13, -3.4, 18.2, 4, 8); fire(put, 5, -2.6, 18.2, 4, 8)
for x in (12.6, 6.4): model(put, "ton", x, -5, 17.6, x * 50); model(put, "korps_trofee", x + .5, -3.9, 17.12, 0, False, .8)

# --------------------------------------------------------------------- yard
erf = group("Erf")
model(erf, "korps_hooi", 14.8, G, -2, 0); model(erf, "korps_hooi", 26, G, 2.2, 80, scale=.8)
for x, z, yaw in ((14.6, 8.2, 90), (24, -8, 0), (30, 10.4, 180), (40.5, -24, -90), (33, 27, 0), (-30, -6, 90), (-6, 29, 0), (41, 5, 200)): lantern(erf, x, G, z, yaw)
for x, z in ((25.5, -11), (26.4, -10.6), (26, -9.6), (13.5, 21.5), (14.4, 22), (48.4, 31), (47.4, 31.6)): model(erf, "ton", x, G, z, x * 31)
for x, z, yaw in ((27, -11.6, 20), (12.2, 23, 50), (46, 32, 10)): model(erf, "kist", x, G, z, yaw)
model(erf, "kar", 25.5, G, 21.5, 200)
model(erf, "vaandel", 13.2, G, 12.6, 90); model(erf, "vaandel", 13.2, G, -11.2 + 2, 90)
for x in (-6.5, 6.5): model(erf, "korps_steunbeer", x, G, 21, 0)
for x in (-5, 4): model(erf, "korps_steunbeer", x, G, -21, 180)
works(erf, "springplank", 21.5, G, -5)
# The launcher throws you onto this scaffold, the next one onto the gutter.
floor(erf, "Bok", 17.4, 23, -1.2, 5, 5.2, .35)
wall_x(erf, "Vangplank", 17.4, 23, 5, 6.6, 5.1, 1, .2, "planken", "planken", "balk", occludes="false")
for x in (17.7, 22.7):
    for z in (-.9, 4.6): wall_x(erf, "Poot", x - .16, x + .16, G, 4.9, z, 1, .32, "balk", "balk", "balk", occludes="false")
launcher(erf, 18.7, 5.2, 2.4)
surf = group("Surfbaan", erf)
stairs(surf, "Trap", 30, G, -9, "n", 10, 18, 2)
floor(surf, "Aanloop", 28.9, 37.5, -30.5, -27, 10 + G, .4)
for x in (29.4, 37): wall_x(surf, "Poot", x - .25, x + .25, G, 9.5, -30, 1, .5, "balk", "balk", "balk", occludes="false")
lane = group("Helling", surf, xform(35, 10, -27, 0, 16))
for side in (-1, 1):
    slope(lane, "Geul", side * .05, -3.3, 4.8, -90 * side, 9.6, 4.1, .25, "planken", occludes="false")
    slope(lane, "Nok", side * 2.4, -3.4 - 2.4 * RISE, 17, 90 * side, 12.6, 2.4 / math.cos(math.radians(SURF)) + .1, .25, "leien", occludes="false")
model(surf, "korps_hooi", 35, G, 1.4, 40)
hop = group("Hopbaan", erf)
for i in range(7): wall_x(hop, "Blok", 44.9, 47.1, G - .1, .55 + (i % 3) * .12, -27.5 + i * 4.7, 1, 2.0, "natuursteen", "natuursteen", occludes="false")

# ------------------------------------------------------------------- range
bereik = group("Schietbaan", erf)
subs.append('[sub_resource type="Curve3D" id="Schietbaan_curve"]\n_data = {\n"points": PackedVector3Array(0, 0, 0, 0, 0, 0, 40, %s, 31, 0, 0, 0, 0, 0, 0, 40, %s, 9),\n"tilts": PackedFloat32Array(0, 0)\n}\npoint_count = 2\n' % (f(G), f(G)))
node(bereik, "Pad", "Path3D", {"curve": 'SubResource("Schietbaan_curve")', "width": "8.0"}, "pad")
for name, kind, x, z, hp in (("TaaieNekker", "nekker", 38, 17, 50), ("Dwaallicht", "dwaallicht", 42, 17, 1), ("Nekker", "nekker", 40, 21, 1), ("Bullebak", "bullebak", 38, 26, 1), ("Nekker", "nekker", 42, 25, 1)):
    node(bereik, name, "Marker3D", {"transform": xform(x, G, z), "kind": text(kind), "hp_scale": f(hp), "board": "true" if hp > 1 else "false", "board_offset": v3(0, 2.8, 0)}, "oefenpop")
node(bereik, "Bron", "Marker3D", {"transform": xform(40, G, 30.5), "kind": text("nekker"), "interval": "4.0"}, "geestenbron")
node(bereik, "Kegels", "Marker3D", {"transform": xform(28, G, 27), "files": "5", "per_file": "3"}, "kegelveld")

voer = group("Voerhoek", erf)
for name, stof, bank, x, z, ox, oz, yaw in (("IJzer", "ijzer", "ijzerbank", 29.6, 14.6, -1.2, -2.2, 10), ("Turf", "turf", "turfbank", 32.2, 24.6, -2.6, 1.6, 60)):
    node(voer, name, "Marker3D", {"transform": xform(x, G, z), "stof": text(stof)}, "ader")
    model(voer, bank, x + ox, G - .1, z + oz, yaw)
    node(voer, name + "Vrij", "Marker3D", {"transform": xform(x, 0, z), "radius": "1.8"}, "bouwverbod")
node(erf, "Etensbel", "StaticBody3D", {"transform": xform(13.7, 8.6, 15.6, 90, scale=.62), "model": glb("korps_klok"), "solid": "false"}, "etensbel")
wall_x(erf, "Belbalk", 12.4, 14.6, 8.55, 8.8, 15.6, 1, .25, "balk", "balk", "balk", occludes="false")
node(brug, "Kegels", "Marker3D", {"transform": xform(2.2, 29.2, -15.4, 69.5), "files": "2", "per_file": "2", "file_spacing": "0.7", "pin_spacing": "1.2", "stagger": "false"}, "kegelveld")
for x, z, yaw in ((-23, 25, 0), (24, -20, 0)): lantern(erf, x, G, z, yaw)

# ---------------------------------------------------------------- the race
fire(hal, -6.6, 3.6, -11, 4, 6)
group("Parcours")
point("Start", 0, 0, -16, 0, "", 3.2, 3.5)
point("FoetEen", 11.5, 10, -18.6, 1, "foet", 2.2, 3)
point("FoetTwee", -19, 15, -11, 2, "foet", 1.8, 3)
point("KerelEen", -7.5, 5, -3, 1, "kerel", 2.4, 3)
point("KerelTwee", -7.5, 10, -14.5, 2, "kerel", 2.0, 4)
point("OudsteEen", -15, 6.5, -15, 1, "oudste", 3.0, 7)
point("OudsteTwee", -15, 17, -15, 2, "oudste", 3.0, 8)
point("Boven", -11, 30, -19, 3, "", 2.2, 3)
point("OudsteDrie", -15, 29, -15, 3, "oudste", 3.0, 8)
node("Parcours", "Klok", "Marker3D", {"transform": xform(-15, 42, -15), "order": "4", "radius": "4.3", "height": "4.5", "hangs_at": "4.5"}, "korpsklok")
for x, z, r in ((-4, -2, 26),): node(".", "Bouwverbod", "Marker3D", {"transform": xform(x, 0, z), "radius": f(r)}, "bouwverbod")

# ------------------------------------------------------------------- signs
group("Bordjes")
sign(-20, 0, 9.9, -78, "Springen", "Spatie is springen. Val je in de kuil, neem dan de trap.")
sign(-10.9, 0, 10.4, -70, "Rennen", "Houd Shift vast.")
sign(-3.4, 0, -11.2, 0, "De klim", "De tijd loopt vanaf hier. Boven hangt een klok: raak hem aan en de tijd stopt.")
sign(8.2, 0, -13.2, -60, "Foet", "Trap op, twee sprongen, trap op. De makkelijkste weg.")
sign(-3.2, 0, -9.4, 14, "Kerel", "Spring zodra je landt, dan houd je vaart. Stompen, galerij, springplank, zolder.")
sign(-10.6, 0, -12.2, 65, "Oudste", "E voor de polsstok, dan drie keer de rechtermuisknop, onder je voeten gericht.")
sign(33.2, 0 + G, -7.2, 0, "Surfen", "Leun tegen de helling: laat W los en houd de zijtoets naar het dak toe vast.")
sign(43.2, G, -30, 0, "Hoppen", "Druk op Spatie bij elke landing om vaart te houden.")
sign(19.4, G, -6.4, 0, "Springplank", "Ga erop staan.")
sign(36, G, 8, 180, "Schietbaan", "Houd de linkermuisknop vast, richt en laat los. G laat geesten komen, H stuurt ze weg.")
sign(14.9, G, 20.6, 0, "De put", "Hier viel in 1031 een feut in. Er loopt een gang naar de bar.")
sign(-1.0, 0, -18.6, 0, "Hoeden", "K opent de kapstok.")
sign(16.9, 30, -12.7, 200, "Tokkelbaan", "Spring naar het touw. Met Spatie spring je er weer af.")
sign(-5.6, G, 27.2, 90, "Polsstok", "E zet de stok neer. Neem een aanloop voor de greppel. Bij de muur kan het ook vanuit stand.")
sign(33.4, G, 13.4, 150, "Voeren", "Bouw een pijltoren (Q) en sla er ijzer in. Van meer dan dertig meter ver telt een bal dubbel.")
sign(-21.6, 22.5, -20.0, 90, "Pannengang", "Leun eerst tegen het linkerdak, dan tegen het rechter. Spring beneden met de polsstok over de muur.")
sign(2.6, 0, 10.6, 180, "De kaart", "Hier kies je de veldtocht.")

out = ["[gd_scene format=3]\n"]
out += ['[ext_resource type="%s" path="%s" id="%s"]' % e for e in ext]
out += [""] + subs + nodes
open(os.path.join(ROOT, "levels/korpshuis.tscn"), "w").write("\n".join(out))
print("levels/korpshuis.tscn: %d nodes" % len(nodes))
