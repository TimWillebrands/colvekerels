"""What levels/duinen/maak_baan.py and levels/stroe/maak_baan.py share: it writes
a level scene node by node, and sets things on the hills.

    k = Kist("Duinen", "duinen")
    ... the land first: heuvel(), dijk(), golving(), pad(), sloot(), veld()
    k.measure()              # Godot makes the land once and tells its heights
    ... then everything that stands on it: prop(), strew(), marker()
    k.write()

`measure` needs the Godot of the project: GODOT (default "godot").
"""
import json, math, os, random, re, subprocess, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCENES = {f[:-5] for f in os.listdir(os.path.join(ROOT, "sfeer")) if f.endswith(".tscn")}


def f(x):
    s = ("%.4f" % x).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def xform(x, y, z, yaw=0.0, scale=1.0, tip=(0.0, 0.0)):
    """Turned `yaw` degrees around Y after leaning `tip` degrees around X and Z."""
    cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    cx, sx = math.cos(math.radians(tip[0])), math.sin(math.radians(tip[0]))
    cz, sz = math.cos(math.radians(tip[1])), math.sin(math.radians(tip[1]))
    mul = lambda a, b: [[sum(a[i][n] * b[n][j] for n in range(3)) for j in range(3)] for i in range(3)]
    m = mul(mul([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]], [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]), [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return "Transform3D(%s)" % ", ".join(f(v) for v in [m[i][j] * scale for i in range(3) for j in range(3)] + [x, y, z])


def v2(x, y):
    return "Vector2(%s, %s)" % (f(x), f(y))


def col(h):
    return "Color(%s, 1)" % ", ".join(f(int(h[i:i + 2], 16) / 255) for i in (1, 3, 5))


class Kist:
    def __init__(self, root, name, seed=1038):
        self.name, self.out = name, os.path.join(ROOT, "levels", name + ".tscn")
        self.rng = random.Random(seed)
        self.ext, self.subs, self.nodes, self.used, self.problems = [], [], [], {}, []
        self.lanes, self.waters, self.bans, self.stood, self.ground = [], [], [], [], None
        self.node(root, "Node3D", None, {"ruleset": '"%s"' % name}, "baan")

    # ------------------------------------------------------------- the scene
    def res(self, kind, path):
        for _, p, i in self.ext:
            if p == path:
                return 'ExtResource("%s")' % i
        i = "%d_%s" % (len(self.ext) + 1, os.path.basename(path).split(".")[0])
        self.ext.append((kind, path, i))
        return 'ExtResource("%s")' % i

    def sub(self, kind, sid, body):
        self.subs.append('[sub_resource type="%s" id="%s"]\n%s\n' % (kind, sid, body))
        return 'SubResource("%s")' % sid

    def node(self, name, kind, parent, props=None, piece=None, instance=None):
        if parent is None:
            head = '[node name="%s" type="%s"]' % (name, kind)
        elif instance:
            head = '[node name="%s" parent="%s" instance=%s]' % (name, parent, self.res("PackedScene", instance))
        else:
            head = '[node name="%s" type="%s" parent="%s"]' % (name, kind, parent)
        lines = [head]
        if piece:
            lines.append("script = " + self.res("Script", "res://bouwdoos/%s.gd" % piece))
        lines += ["%s = %s" % kv for kv in (props or {}).items()]
        self.nodes.append("\n".join(lines) + "\n")

    def group(self, name, parent=".", on_ground=False):
        """A folder. `on_ground`: an OpGrond, with a button that puts its children back on the land."""
        self.node(name, "Node3D", parent, None, "op_grond" if on_ground else None)
        return name if parent == "." else parent + "/" + name

    def curve(self, sid, points, bend=1.0):
        """A smooth line through (x, z) or (x, y, z)."""
        pts = [(p[0], 0.0, p[1]) if len(p) == 2 else tuple(p) for p in points]
        data, handles = [], []
        for i, p in enumerate(pts):
            a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
            way = [b[n] - a[n] for n in range(3)]
            size = math.sqrt(sum(v * v for v in way)) or 1.0
            back, on = math.dist(a, p) / 3 * bend, math.dist(p, b) / 3 * bend
            inn, out = [-v / size * back for v in way], [v / size * on for v in way]
            data += inn + out + list(p)
            handles.append((p, inn, out))
        ref = self.sub("Curve3D", sid, '_data = {\n"points": PackedVector3Array(%s),\n"tilts": PackedFloat32Array(%s)\n}\npoint_count = %d'
                       % (", ".join(f(v) for v in data), ", ".join("0" for _ in pts), len(pts)))
        line = []
        for (p0, _, o0), (p1, i1, _) in zip(handles, handles[1:]):
            for k in range(24):
                t = k / 24
                w = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
                line.append(tuple(w[0] * p0[n] + w[1] * (p0[n] + o0[n]) + w[2] * (p1[n] + i1[n]) + w[3] * p1[n] for n in (0, 2)))
        return ref, line + [(pts[-1][0], pts[-1][2])]

    # ------------------------------------------------------------- the land
    def heuvel(self, parent, name, x, z, radius, height, yaw=0.0, y=0.0, **more):
        self.node(name, "Path3D", parent, {"transform": xform(x, y, z, yaw), "radius": f(radius), "height": f(height), **more}, "heuvel")

    def dijk(self, parent, name, points, **more):
        ref, line = self.curve(name + "_curve", points)
        self.node(name, "Path3D", parent, {"curve": ref, "height": "0.0", **more}, "dijk")
        return line

    def pad(self, parent, name, points, lane, width=3.2, **more):
        ref, line = self.curve(name + "_curve", points)
        self.node(name, "Path3D", parent, {"curve": ref, "width": f(width), "lane": lane, **more}, "pad")
        self.lanes.append((line, width))
        return line

    def sloot(self, parent, name, points, width, depth, bank, **more):
        ref, line = self.curve(name + "_curve", points)
        self.node(name, "Path3D", parent, {"curve": ref, "width": f(width), "depth": f(depth), "bank": f(bank), **more}, "sloot")
        self.waters.append((line, width / 2 + bank))
        return line

    def measure(self):
        with tempfile.TemporaryDirectory() as work:
            land, told = os.path.join(work, "land.tscn"), os.path.join(work, "land.json")
            self._save(land)
            done = subprocess.run([os.environ.get("GODOT", "godot"), "--headless", "--path", ROOT, "--script",
                                   "res://levels/duinen/meet_grond.gd", "--", land, told], capture_output=True, text=True)
            if not os.path.exists(told):
                raise SystemExit("Godot did not measure the land:\n" + done.stdout[-2000:] + done.stderr[-2000:])
            self.ground = json.load(open(told))

    def height(self, x, z):
        g = self.ground
        u = min(max((x - g["x"]) / g["cell"], 0), g["nx"] - 1.001)
        v = min(max((z - g["z"]) / g["cell"], 0), g["nz"] - 1.001)
        i, j = int(u), int(v)
        h = lambda a, b: g["heights"][b * g["nx"] + a]
        top = h(i, j) * (1 - u + i) + h(i + 1, j) * (u - i)
        low = h(i, j + 1) * (1 - u + i) + h(i + 1, j + 1) * (u - i)
        return g["y"] + top * (1 - v + j) + low * (v - j)

    def lowest(self, x, z, foot):
        ring = [(math.cos(a) * foot, math.sin(a) * foot) for a in (math.tau * n / 8 for n in range(8))] if foot else []
        return min(self.height(x + dx, z + dz) for dx, dz in [(0, 0)] + ring)

    def slope(self, x, z):
        return math.degrees(math.atan(math.hypot(self.height(x + .5, z) - self.height(x - .5, z), self.height(x, z + .5) - self.height(x, z - .5))))

    # ------------------------------------------------------------- distances
    def off_lane(self, x, z):
        return min((min(math.hypot(q[0] - x, q[1] - z) for q in line) - width / 2 for line, width in self.lanes), default=99.0)

    def off_water(self, x, z):
        return min((min(math.hypot(q[0] - x, q[1] - z) for q in line) - reach for line, reach in self.waters), default=99.0)

    def to_lane(self, x, z):
        q = min((q for line, _ in self.lanes for q in line), key=lambda q: math.hypot(q[0] - x, q[1] - z))
        return math.degrees(math.atan2(q[0] - x, q[1] - z))

    # ------------------------------------------------------------- what stands on it
    def prop(self, parent, model, x, z, yaw=0.0, solid=True, y=0.0, name=None, scale=1.0, clear=0.4, foot=0.0, tip=(0, 0), at=None, **more):
        """A Model piece, `y` metres above the ground (the lowest ground within `foot`).
        `clear`: metres its middle must stay off a road. `at`: a fixed height instead."""
        self.used[model] = self.used.get(model, 0) + 1
        name = name or "%s%d" % ("".join(p.capitalize() for p in model.split("_")), self.used[model])
        if clear is not None and self.off_lane(x, z) < clear:
            self.problems.append("%s stands on a road (%.1f, %.1f)" % (name, x, z))
        path = ("res://sfeer/%s.tscn" if model in SCENES else "res://modellen/%s.glb") % model
        height = at if at is not None else self.lowest(x, z, foot) + y
        props = {"transform": xform(x, height, z, yaw, scale, tip), "model": self.res("PackedScene", path)}
        if not solid:
            props["solid"] = "false"
        props.update(more)
        self.node(name, "StaticBody3D", parent, props, "model")
        self.stood.append((x, z))

    def strew(self, parent, name, model, x, z, radius, count, seed, smin=0.8, smax=1.2, **more):
        self.node(name, "Node3D", parent, {
            "transform": xform(x, 0, z), "model": self.res("PackedScene", "res://modellen/%s.glb" % model), "count": count,
            "radius": f(radius), "random_seed": seed, "scale_min": smin, "scale_max": smax, **more}, "begroeiing")

    def rij(self, parent, name, model, spacing, **more):
        self.node(name, "Node3D", parent, {"model": self.res("PackedScene", "res://modellen/%s.glb" % model), "spacing": f(spacing), **more}, "rij")

    def marker(self, parent, name, piece, x, z, y=0.0, yaw=0.0, kind="Marker3D", **more):
        self.node(name, kind, parent, {"transform": xform(x, self.height(x, z) + y, z, yaw), **more}, piece)

    def words(self, parent, name, text, x, z, y=2.6, **more):
        self.node(name, "Node3D", parent, {"transform": xform(x, self.height(x, z) + y, z), "text": json.dumps(text, ensure_ascii=False), **more}, "bordje")

    def scatter(self, parent, model, spots, clear=1.2, steepest=40, foot=0.3, **more):
        """One of `model` (or of a list) on every spot that is free: off roads, water and what stands there."""
        for x, z in spots:
            if self.off_lane(x, z) < clear or self.off_water(x, z) < 0.3 or self.slope(x, z) > steepest:
                continue
            if any(math.hypot(x - a, z - b) < r + 0.8 for a, b, r in self.bans) or any(math.hypot(x - a, z - b) < 2.2 for a, b in self.stood):
                continue
            pick = model if isinstance(model, str) else self.rng.choice(model)
            self.prop(parent, pick, x, z, self.rng.uniform(0, 360), scale=self.rng.uniform(0.85, 1.2), foot=foot, clear=clear, **more)

    def spots(self, x, z, rx, rz, count):
        return [(x + math.cos(a) * r * rx, z + math.sin(a) * r * rz) for a, r in
                ((self.rng.uniform(0, math.tau), math.sqrt(self.rng.random())) for _ in range(count))]

    # ------------------------------------------------------------- the end
    def walls(self, parent, hx, hz):
        """Unseen walls round the level, tall enough for a blast jump."""
        for name, x, z, size in [("Noord", 0, -hz, (hx * 2, 1)), ("Zuid", 0, hz, (hx * 2, 1)), ("West", -hx, 0, (1, hz * 2)), ("Oost", hx, 0, (1, hz * 2))]:
            self.node(name, "StaticBody3D", parent, {"transform": xform(x, 35, z)})
            shape = self.sub("BoxShape3D", "Wand_" + name, "size = Vector3(%s, 80, %s)" % (f(size[0]), f(size[1])))
            self.node("Vorm", "CollisionShape3D", parent + "/" + name, {"shape": shape})

    def _save(self, path):
        out = ["[gd_scene format=3]\n"] + ['[ext_resource type="%s" path="%s" id="%s"]' % e for e in self.ext]
        open(path, "w").write("\n".join(out + [""] + self.subs + self.nodes))

    def write(self):
        if self.problems:
            raise SystemExit("not written:\n  " + "\n  ".join(self.problems))
        self._save(self.out)
        lengths = ["%.0f" % sum(math.dist(a, b) for a, b in zip(line, line[1:])) for line, _ in self.lanes]
        print("written %s: %d nodes, lanes %s m" % (self.out, len(self.nodes), ", ".join(lengths)))


# ------------------------------------------------------------------ the rules
def ruleset(name, root, description, track, waves=None, start=""):
    """rulesets/NAME.tscn, after rulesets/stroe.tscn: the same modules, this
    level, these waves. Without waves it has no wave director."""
    text = open(os.path.join(ROOT, "rulesets/stroe.tscn")).read()
    head = text.split("[sub_resource ", 1)[0]
    nodes = "[node name=" + text.split("[node name=", 1)[1]
    head = head.replace("res://levels/stroe.tscn", "res://levels/%s.tscn" % name)
    nodes = nodes.replace('name="Stroe"', 'name="%s"' % root, 1)
    before, after = nodes.split('description = "', 1)
    nodes = before + "description = " + json.dumps(description) + "\n" + after.split('"\n', 1)[1]
    nodes = re.sub(r'track = &"\w+"', 'track = &"%s"' % track, nodes)
    made, refs = [], []
    for n, (label, hp, groups) in enumerate(waves or [], 1):
        ids = []
        for g, (kind, count, interval, delay, lane) in enumerate(groups, 1):
            ids.append('SubResource("Groep_%d_%d")' % (n, g))
            made.append('[sub_resource type="Resource" id="Groep_%d_%d"]\nscript = ExtResource("21_groep")\nkind = "%s"\ncount = %d\ninterval = %s\ndelay = %s\nlane = %d\n' % (n, g, kind, count, interval, delay, lane))
        made.append('[sub_resource type="Resource" id="Golf_%d"]\nscript = ExtResource("20_golf")\nlabel = %s\ngroups = Array[ExtResource("21_groep")]([%s])\nhp_scale = %s\n' % (n, json.dumps(label, ensure_ascii=False), ", ".join(ids), hp))
        refs.append('SubResource("Golf_%d")' % n)
    start_of, end_of = nodes.index('[node name="golven"'), nodes.index('[node name="torens"')
    if waves:
        nodes = nodes[:start_of] + '[node name="golven" parent="." instance=ExtResource("13_golven")]\nwave_bonus_base = 50\neb_seconds = 45.0\nwaves = Array[ExtResource("20_golf")]([%s])\n\n' % ", ".join(refs) + nodes[end_of:]
    else:
        nodes = nodes[:start_of] + nodes[end_of:]
        head = "\n".join(l for l in head.split("\n") if "/golven/" not in l)
    open(os.path.join(ROOT, "rulesets/%s.tscn" % name), "w").write(head + "\n".join(made) + ("\n" if made else "") + nodes)
