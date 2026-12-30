#!/usr/bin/env python3
"""Checks the rules of docs/design.md that a program can check.

    tools/keur_stijl.py

Prints one line per failure and exits 1 if there is any. It reads the files
only; it does not start Godot. The rest of the look is checked by eye with
tools/toon_sfeer.slarp.

What it checks (the rule of docs/design.md in brackets):

  blokjes  no model is built of voxels: at most CRUMBS axis-aligned faces a
           pixel wide and a few pixels long, the stairs that a cut-out pushed
           into thickness or a curve of little boxes leaves (2)
  uur      a level instances exactly one hour from sfeer/ and brings no sky or
           sun of its own; no other scene does either (5)
  licht    every lamp is barnsteen or zeevonk (4)
  letters  font files live in sfeer/papier/letters/ and nothing loads a font
           from anywhere else; a sign in a scene is cut out, so that the lens
           does not blur it against the sky, unless it shows through what
           stands before it (no_depth_test): then it is not, or its outline
           is drawn over its letters (7)
  palet    sfeer/palet.gd and the palette tables of docs/design.md agree
  model    every model has its Crocotile source and is imported with the
           model material (CLAUDE.md)
"""

import colorsys
import json
import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Folders that are not the game: caches, other checkouts, evidence.
SKIP = (".godot", ".claude", ".verify", ".git", "addons", "build")

# Scenes that may bring their own sky and sun: they are not levels, they show
# one thing on a bare stage.
OWN_LIGHT = (
    "sfeer/uur_basis.tscn",  # the nodes of every hour
    "tests/",
    "modules/kolvers/figuren/pop_proef.tscn",
)

# A lamp whose colour a script sets, so its scene holds none.
SCRIPTED_LAMPS = (
    "modules/ballen/gloed.tscn",  # the ball's glow: gloed.gd, glow_from/glow_to
)

# Degrees of hue a lamp may have. Barnsteen runs from candle to warm white,
# zeevonk is one cold cyan.
AMBER = (18.0, 52.0)
ZEEVONK = (160.0, 195.0)

# One atlas pixel in metres, and the longest a stair face is: a face that is
# a pixel wide but longer than this is the edge of a board, not a stair.
PIXEL = 1.0 / 16.0
CRUMB = 3.2 * PIXEL
# Stair faces (triangles) a model may have: a rivet, a latch, a real step.
CRUMBS = 40
# Models that keep their stairs until they are made again, with the count
# they may not pass. Take a model out of this list when you remake it.
OLD_BLOCKS: dict[str, int] = {
    # The box doll from before kolver_pop. Nothing shows it any more.
    "kolver_hardrijder": 116,
}

HOUR_SCRIPT = "res://sfeer/uur.gd"
FONT_HOME = "sfeer/papier/letters/"
MODEL_IMPORT = "res://sfeer/model_import.gd"

failures: list[str] = []


def fail(check: str, where: str, what: str) -> None:
    failures.append(f"{check:8} {where}: {what}")


def files(*suffixes: str) -> list[Path]:
    found = []
    for path in sorted(ROOT.rglob("*")):
        relative = path.relative_to(ROOT)
        if relative.parts[0] in SKIP or not path.is_file():
            continue
        if path.suffix in suffixes:
            found.append(path)
    return found


def name(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def blocks(text: str) -> list[str]:
    """The [sections] of a .tscn or .tres, each with its properties."""
    return re.split(r"\n(?=\[)", text)


def triangles(path: Path):
    """The triangles of a .glb, each three points, in the space of its mesh."""
    data = path.read_bytes()
    document, binary = None, b""
    at = 12
    while at < len(data):
        length, kind = struct.unpack_from("<II", data, at)
        chunk = data[at + 8: at + 8 + length]
        if kind == 0x4E4F534A:
            document = json.loads(chunk)
        elif kind == 0x004E4942:
            binary = chunk
        at += 8 + length
    if document is None:
        return
    formats = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}

    def read(index: int, width: int) -> list:
        accessor = document["accessors"][index]
        view = document["bufferViews"][accessor["bufferView"]]
        kind = formats[accessor["componentType"]]
        size = struct.calcsize(kind) * width
        first = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        step = view.get("byteStride", 0) or size
        return [struct.unpack_from("<" + kind * width, binary, first + n * step) for n in range(accessor["count"])]

    for mesh in document.get("meshes", []):
        for part in mesh["primitives"]:
            if part.get("mode", 4) != 4:
                continue
            points = read(part["attributes"]["POSITION"], 3)
            order = [n[0] for n in read(part["indices"], 1)] if "indices" in part else list(range(len(points)))
            for first in range(0, len(order) - 2, 3):
                yield points[order[first]], points[order[first + 1]], points[order[first + 2]]


def stair_faces(path: Path) -> int:
    """Triangles that lie square to an axis, a pixel wide and a few long."""
    found = 0
    for a, b, c in triangles(path):
        u = [b[n] - a[n] for n in range(3)]
        v = [c[n] - a[n] for n in range(3)]
        normal = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]]
        length = sum(part * part for part in normal) ** 0.5
        if length < 1e-9:
            continue
        axis = max(range(3), key=lambda n: abs(normal[n]))
        if abs(normal[axis]) / length < 0.999:
            continue
        spans = [max(a[n], b[n], c[n]) - min(a[n], b[n], c[n]) for n in range(3) if n != axis]
        if min(spans) <= PIXEL * 1.02 and max(spans) <= CRUMB:
            found += 1
    return found


def check_blocks() -> None:
    for path in sorted((ROOT / "modellen").glob("*.glb")):
        allowed = OLD_BLOCKS.get(path.stem, CRUMBS)
        found = stair_faces(path)
        if found > allowed:
            fail("blokjes", name(path), f"{found} stair faces a pixel wide (at most {allowed}): turn what is round "
                 "(lathe), slant what slopes (quad, a turned board), and use no sprite_relief")
        elif path.stem in OLD_BLOCKS and found <= CRUMBS:
            fail("blokjes", "tools/keur_stijl.py", f"{path.stem} has no stairs any more ({found}); take it out of OLD_BLOCKS")


def hour_scenes() -> set[str]:
    """res:// paths of the scenes whose root runs sfeer/uur.gd."""
    hours = set()
    for path in sorted((ROOT / "sfeer").glob("*.tscn")):
        text = path.read_text(encoding="utf-8")
        script = re.search(r'\[ext_resource type="Script"[^\]]*path="%s"[^\]]*id="([^"]+)"' % re.escape(HOUR_SCRIPT), text)
        if script is None:
            continue
        root = next((b for b in blocks(text) if b.startswith("[node ") and "parent=" not in b.split("\n", 1)[0]), "")
        if f'script = ExtResource("{script.group(1)}")' in root:
            hours.add("res://" + name(path))
    return hours


def check_hours() -> None:
    hours = hour_scenes()
    if not hours:
        fail("uur", "sfeer/", f"no scene runs {HOUR_SCRIPT}")
    for path in files(".tscn"):
        where = name(path)
        text = path.read_text(encoding="utf-8")
        if not where.startswith(OWN_LIGHT):
            for block in blocks(text):
                head = block.split("\n", 1)[0]
                kind = re.search(r'type="(WorldEnvironment|DirectionalLight3D)"', head)
                if head.startswith("[node ") and kind:
                    fail("uur", where, f"has its own {kind.group(1)}; instance an hour from sfeer/ instead")
        if where.startswith("levels/"):
            ids = {m.group(2) for m in re.finditer(r'\[ext_resource type="PackedScene"[^\]]*path="([^"]+)"[^\]]*id="([^"]+)"', text)
                   if m.group(1) in hours}
            used = sum(1 for block in blocks(text)
                       if block.startswith("[node ") and any(f'instance=ExtResource("{i}")' in block.split("\n", 1)[0] for i in ids))
            if used != 1:
                fail("uur", where, f"instances {used} hours; a level has exactly one ({', '.join(sorted(h[6:] for h in hours))})")


def check_lamps() -> None:
    for path in files(".tscn"):
        where = name(path)
        if where.startswith("tests/"):
            continue
        for block in blocks(path.read_text(encoding="utf-8")):
            head = block.split("\n", 1)[0]
            if not (head.startswith("[node ") and re.search(r'type="(OmniLight3D|SpotLight3D)"', head)):
                continue
            lamp = re.search(r'name="([^"]+)"', head).group(1)
            colour = re.search(r"light_color = Color\(([^)]+)\)", block)
            if colour is None:
                if where not in SCRIPTED_LAMPS:
                    fail("licht", where, f"lamp {lamp} is white; make it barnsteen or zeevonk (sfeer/palet.gd)")
                continue
            red, green, blue = (float(part) for part in colour.group(1).split(",")[:3])
            hue, saturation, _ = colorsys.rgb_to_hsv(red, green, blue)
            hue *= 360.0
            if not (AMBER[0] <= hue <= AMBER[1] or ZEEVONK[0] <= hue <= ZEEVONK[1]) or saturation < 0.1:
                fail("licht", where, f"lamp {lamp} has hue {hue:.0f} and saturation {saturation:.2f}; "
                     "a lamp is barnsteen or zeevonk (sfeer/palet.gd)")


def check_fonts() -> None:
    for path in files(".ttf", ".otf", ".woff", ".woff2"):
        if not name(path).startswith(FONT_HOME):
            fail("letters", name(path), f"a font outside {FONT_HOME}")
    for path in files(".tscn", ".tres"):
        where = name(path)
        text = path.read_text(encoding="utf-8")
        for match in re.finditer(r'\[ext_resource type="(FontFile|FontVariation|SystemFont)"[^\]]*path="res://([^"]+)"', text):
            if not match.group(2).startswith(FONT_HOME):
                fail("letters", where, f"loads the font {match.group(2)}; fonts come from {FONT_HOME}")
        if not where.startswith(FONT_HOME) and re.search(r'\[sub_resource type="(SystemFont|FontFile)"', text):
            fail("letters", where, "makes its own font; take one from the theme (sfeer/papier/thema.tres)")
        if where.startswith("tests/"):
            continue
        for block in blocks(text):
            head = block.split("\n", 1)[0]
            if not (head.startswith("[node ") and 'type="Label3D"' in head):
                continue
            sign = re.search(r'name="([^"]+)"', head).group(1)
            cut_out = "alpha_cut = 1" in block
            if "no_depth_test = true" in block:
                if cut_out:
                    fail("letters", where, f"sign {sign} shows through what stands before it and is cut out: "
                         "its outline is drawn over its letters; leave Alpha Cut off")
            elif not cut_out:
                fail("letters", where, f"sign {sign} is not cut out; set Alpha Cut to Discard (alpha_cut = 1), "
                     "or the far blur of the lens smears it")


def check_palette() -> None:
    document = (ROOT / "docs/design.md").read_text(encoding="utf-8")
    section = document.split("## Palette", 1)[-1].split("\n## ", 1)[0]
    written = {}
    for line in section.splitlines():
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        for at, cell in enumerate(cells):
            hexed = re.fullmatch(r"`#([0-9a-fA-F]{6})`", cell)
            if hexed and at > 0:
                written[cells[at - 1].upper().replace(" ", "_")] = hexed.group(1).lower()
    code = (ROOT / "sfeer/palet.gd").read_text(encoding="utf-8")
    coded = {m.group(1): m.group(2).lower() for m in re.finditer(r'^const (\w+) := Color\("#?([0-9a-fA-F]{6})"\)', code, re.M)}
    for tone in sorted(set(written) | set(coded)):
        if tone not in coded:
            fail("palet", "sfeer/palet.gd", f"{tone} is in docs/design.md but not here")
        elif tone not in written:
            fail("palet", "docs/design.md", f"{tone} is in sfeer/palet.gd but not in the palette tables")
        elif written[tone] != coded[tone]:
            fail("palet", "sfeer/palet.gd", f"{tone} is #{coded[tone]} here and #{written[tone]} in docs/design.md")


def check_models() -> None:
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    by_default = f'"import_script/path": "{MODEL_IMPORT}"' in project
    for path in sorted((ROOT / "modellen").glob("*.glb")):
        if not list((ROOT / "art").glob(f"{path.stem}-[0-9][0-9].crocotile")):
            fail("model", name(path), f"no source art/{path.stem}-NN.crocotile; models are made in Crocotile and published")
        settings = path.with_name(path.name + ".import")
        if not settings.exists():
            continue  # not imported yet; it gets the project's default
        script = re.search(r'import_script/path="([^"]*)"', settings.read_text(encoding="utf-8"))
        chosen = script.group(1) if script else ""
        if chosen != MODEL_IMPORT and not (chosen == "" and by_default):
            fail("model", name(settings), f"is imported with '{chosen}', not {MODEL_IMPORT}")


def main() -> int:
    check_blocks()
    check_hours()
    check_lamps()
    check_fonts()
    check_palette()
    check_models()
    for line in failures:
        print(line)
    print(f"--- {len(failures)} failure{'' if len(failures) == 1 else 's'}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
