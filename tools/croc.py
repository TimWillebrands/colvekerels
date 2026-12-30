#!/usr/bin/env python3
"""Builds a Crocotile model from a short Python script, through Crocbrain.

Crocbrain still makes the model (CLAUDE.md, "3D models: Crocotile first");
this only writes its operations for you, so that a wheel is round, a board
has square texels and a revision is one command. The .crocotile it saves is
the source of the model. The script that made it is scratch: keep it out of
the repository, and read the newest revision again before changing a model.

    import sys; sys.path.insert(0, "tools")
    from croc import Scene

    s = Scene()
    s.paint((0, 0), "#5e4330", lines=[("#3b2a1e", (0, 3), (15, 3))])   # a plank tile
    s.prefab("wiel")
    s.lathe((0, 0, 0), [(0.45, -0.04), (0.54, -0.04), (0.54, 0.04), (0.45, 0.04)], 12, (0, 0), prefab="wiel")
    s.place("wiel", "wiel_links", (0, 0.54, 0.7), rotation=(90, 0, 0))
    s.board((0, 0.3, 0), (1.6, 0.05, 0.9), (0, 0))
    s.save("kar-04.crocotile")          # art/kar-04.crocotile; never overwrites
    s.sheet("kar-04.crocotile", "/tmp/kar.jpg")   # four views, to look at

Rules it keeps for you (docs/design.md, "Models"):
  - a board, beam or wall is `board`: each face takes as many atlas pixels as
    it has sixteenths of a metre, so texels stay square and one size;
  - anything round is `lathe` (a ring of 8 to 16 sides), never pixels cut out
    and pushed in (`sprite_relief` makes stairs);
  - anything crooked is a `board` with a `rot`, or a `quad` between four
    points.
Any other operation of Crocbrain goes through `op`.
"""

import json
import math
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "art"
TILE = 16


def brush(cell, width=1.0, height=1.0, **more):
    """`width` x `height` metres out of the tile `cell`, at 16 pixels to the metre."""
    across = max(2, min(TILE, round(width * TILE)))
    down = max(2, min(TILE, round(height * TILE)))
    made = {"cell": list(cell), "rect": [cell[0] * TILE, cell[1] * TILE, across, down]}
    made.update(more)
    return made


class Scene:
    def __init__(self, columns=8, rows=8):
        self.ops = []
        self.columns = columns
        self.rows = rows

    def op(self, kind, **arguments):
        """Any Crocbrain operation (operation_help lists them)."""
        self.ops.append({"op": kind, **arguments})

    def paint(self, cell, fill, lines=(), boxes=(), strokes=(), pixels=None, palette=None):
        """One 16-pixel tile: a fill, then lines and boxes as (colour, from, to),
        then any Crocbrain strokes, or rows of `pixels` with a `palette`."""
        made = [{"shape": "line", "color": colour, "points": [list(a), list(b)]} for colour, a, b in lines]
        made += [{"shape": "box", "color": colour, "points": [list(a), list(b)]} for colour, a, b in boxes]
        made += list(strokes)
        arguments = {"cell": list(cell), "fill": fill}
        if made:
            arguments["strokes"] = made
        if pixels:
            arguments["pixels"] = pixels
            arguments["palette"] = palette or {}
        self.op("paint", **arguments)

    def prefab(self, name, **more):
        self.op("prefab", name=name, **more)

    def place(self, prefab, name, position=(0, 0, 0), rotation=(0, 0, 0), scale=(1, 1, 1), parent=None, **more):
        arguments = {"prefab": prefab, "name": name,
                     "pose": {"position": list(position), "rotation": list(rotation), "scale": list(scale)}}
        if parent is not None:
            arguments["parent"] = parent
        self.op("place", **arguments, **more)

    def board(self, center, size, tile, rot=(0, 0, 0), ends=None, top=None, prefab=None, omit=()):
        """A box of `size` metres around `center`, turned `rot` degrees. `tile`
        dresses its long faces, `ends` its left and right, `top` its top and
        bottom. A face longer than a metre is laid in more tiles."""
        size_x, size_y, size_z = (abs(part) for part in size)
        parts = [max(1, math.ceil(part - 0.25)) for part in (size_x, size_y, size_z)]
        face_x, face_y, face_z = size_x / parts[0], size_y / parts[1], size_z / parts[2]
        ends = ends or tile
        top = top or tile
        sides = {
            "front": brush(tile, face_x, face_y), "back": brush(tile, face_x, face_y),
            "left": brush(ends, face_z, face_y), "right": brush(ends, face_z, face_y),
            "top": brush(top, face_x, face_z), "bottom": brush(top, face_x, face_z),
        }
        arguments = {"center": list(center), "size": list(size), "divisions": parts,
                     "rotation_deg": list(rot), "sides": sides, "omit": list(omit)}
        if prefab:
            arguments["prefab"] = prefab
        self.op("box", **arguments)

    def lathe(self, center, profile, segments, tile, bands=None, prefab=None):
        """A shape turned around Y: `profile` is (radius, y) going up, radius
        above 0 (0.012 closes an end). `bands` gives each ring of faces its
        own brush, from the bottom up; without it every face shows `tile`
        at the right size."""
        profile = [list(point) for point in profile]
        if bands is None:
            bands = []
            for low, high in zip(profile, profile[1:]):
                radius = max(low[0], high[0])
                bands.append(brush(tile, 2.0 * math.pi * radius / segments, math.dist(low, high)))
        arguments = {"center": list(center), "profile": profile, "segments": segments,
                     "brush": {"cell": list(tile)}, "bands": bands}
        if prefab:
            arguments["prefab"] = prefab
        self.op("lathe", **arguments)

    def quad(self, points, tile, width=1.0, height=1.0, prefab=None, **more):
        """A free face: bottom left, top left, top right, bottom right, seen
        from outside. `width` and `height` are its size in metres."""
        arguments = {"points": [list(point) for point in points], "brush": brush(tile, width, height), **more}
        if prefab:
            arguments["prefab"] = prefab
        self.op("quad", **arguments)

    def save(self, name, dry_run=False):
        """Writes art/NAME through Crocbrain and prints what it checked."""
        request = {"output": name, "ops": self.ops, "tile_size": TILE, "base_unit": TILE,
                   "columns": self.columns, "rows": self.rows, "fill": "#00000000", "dry_run": dry_run}
        made = _call(ART, "scene_create", request)
        if dry_run:
            print(f"{name}: {made['summary']['placed_tiles']} tiles (dry run)")
            return made
        check = _call(ART, "scene_check", {"source": name})
        print(f"art/{name}: {check['placed_triangles']} triangles, warnings {check['warnings'] or 'none'}")
        return check

    @staticmethod
    def sheet(name, picture, views=((35, 24), (0, 4), (90, 8), (215, 30)), size=512):
        """Four Crocbrain previews of art/NAME side by side in `picture`."""
        sheet(name, picture, views, size)


def sheet(name, picture, views=((35, 24), (0, 4), (90, 8), (215, 30)), size=512):
    with tempfile.TemporaryDirectory() as work:
        (Path(work) / "model.crocotile").write_bytes((ART / name).read_bytes())
        shots = []
        for at, (yaw, pitch) in enumerate(views):
            _call(Path(work), "render_export", {"source": "model.crocotile", "output": f"view{at}.png",
                                                 "yaw": yaw, "pitch": pitch, "size": size})
            shots.append(str(Path(work) / f"view{at}.png"))
        subprocess.run([os.environ.get("GODOT", "godot"), "--headless", "--path", str(ROOT),
                        "--script", "res://tools/plak_blad.gd", "--", f"--out={Path(picture).resolve()}",
                        f"--columns={len(shots)}", "--ground=111111", *shots],
                       check=True, stdout=subprocess.DEVNULL)
    print(f"-> {picture}")


def _call(workspace, tool, request):
    done = subprocess.run(["crocbrain", "--workspace", str(workspace), "--call", tool],
                          input=json.dumps(request), text=True, capture_output=True)
    if done.returncode != 0:
        raise SystemExit(f"crocbrain {tool}: {done.stderr.strip().splitlines()[-1] if done.stderr.strip() else 'failed'}")
    return json.loads(done.stdout)


if __name__ == "__main__":
    import sys
    if len(sys.argv) == 3:
        sheet(sys.argv[1], sys.argv[2])
    else:
        print("usage: tools/croc.py NAME-NN.crocotile PICTURE.jpg   (four previews of art/NAME-NN.crocotile)")
