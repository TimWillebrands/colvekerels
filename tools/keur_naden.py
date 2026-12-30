#!/usr/bin/env python3
"""Checks the seams of docs/kern.md ("What a new feature may touch").

    tools/keur_naden.py

Prints one line per failure and exits 1 if there is any. It reads the files
only; it does not start Godot. tests/alles.sh runs it as the test `naden`.

What it checks:

  modules   a module loads no file of another module: it asks a service of
            `ctx`, or hears the bus. So a folder in modules/ can be deleted or
            replaced
  onder     core/, sfeer/ and bouwdoos/ load nothing from modules/: they lie
            below it
  ctx       what `ctx` does in one call is not done by hand: bonuses, the
            purse, the markers of the level, who joins and leaves
  kern      the rules of a part of the core include no door, and no two parts
            need each other

An exception stands in a list below, with its reason.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# (who, what it loads): why it may.
MAY_LOAD = {
    ("modules/bestorming", "modules/golven"): "the two directors share a shell, and what a wave is",
    ("modules/muziekkamer", "modules/muziek"): "the music room is a bench for that module",
    ("modules/ambachten", "modules/kolvers/figuren"): "a class names its doll",
    ("modules/kolvers/figuren", "modules/aanwas/groeiweb.tres"): "the bench for the dolls shows how they grow",
    ("core/shell", "modules/kolvers/pop.gd"): "the view behind the menu is a picture of the game",
    ("core/shell", "modules/kolvers/figuren"): "the same",
    ("core/shell", "modules/effecten/vonken"): "the same",
    ("sfeer/toverlantaarn", "modules/effecten/vonken"): "the lantern draws itself, so it has to know every shader by name",
}

# The files that make a library of the parts; they include doors, as slarp/spel.slarp does.
LIBRARIES = {"slarp/toverlantaarn/lantaarn_godot.slarp"}

# What not to write in a module, and what to write.
BY_HAND = {
    r'service\(&"mods"\)': "ctx.bonus, ctx.bonuses or ctx.grant",
    r'service\(&"treasury"\)': "ctx.coins, ctx.pay or ctx.earn",
    r'service\(&"arena"\)\.markers': "ctx.markers",
    r"\bpeer_(joined|left)\.connect": "ctx.net.on_joined or ctx.net.on_left",
}

failures = []


def fail(path, line, what):
    failures.append(f"{path.relative_to(ROOT)}:{line}: {what}")


def files(folder, *kinds):
    return sorted(p for kind in kinds for p in (ROOT / folder).rglob("*" + kind) if ".godot" not in p.parts)


def code(path):
    """The lines of a file that are no comment, with their numbers."""
    mark = {".gd": "#", ".slarp": ";"}.get(path.suffix)
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if mark is None or not line.lstrip().startswith(mark):
            yield number, line


def may_load(path, target):
    who = path.relative_to(ROOT).as_posix()
    return any(who.startswith(a + "/") and (target == b or target.startswith(b + "/")) for a, b in MAY_LOAD)


def check_loads():
    for folder in ("modules", "core", "sfeer", "bouwdoos"):
        for path in files(folder, ".gd", ".tscn", ".tres"):
            parts = path.relative_to(ROOT).parts
            for number, line in code(path):
                for target in re.findall(r"res://(modules/[\w./]+)", line):
                    own = folder == "modules" and target.split("/")[1] == parts[1]
                    if not own and not may_load(path, target):
                        fail(path, number, f"loads {target}: ask a service, or put the file below both")


def check_by_hand():
    for path in files("modules", ".gd"):
        for number, line in code(path):
            for pattern, better in BY_HAND.items():
                if re.search(pattern, line):
                    fail(path, number, f"use {better}")


def check_core():
    needs = {}  # part -> {part it needs: (file, line)}
    for path in files("slarp", ".slarp"):
        if path.name.endswith("_test.slarp") or path.parent == ROOT / "slarp":
            continue
        if path.relative_to(ROOT).as_posix() in LIBRARIES:
            continue
        for number, line in code(path):
            found = re.match(r'\s*\(include "([^"]+)"\)', line)
            if not found or path.name == "deur.slarp":
                continue
            target = (path.parent / found[1]).resolve()
            if target.name == "deur.slarp":
                fail(path, number, "rules include a door: include the rules behind it")
            part = target.parent.name
            if part != path.parent.name and target.parent != ROOT / "slarp":
                needs.setdefault(path.parent.name, {})[part] = (path, number)

    def reaches(start, goal, seen):
        return start == goal or any(
            reaches(n, goal, seen | {start}) for n in needs.get(start, {}) if n not in seen
        )

    for part, others in needs.items():
        for other, (path, number) in others.items():
            if reaches(other, part, {part}):
                fail(path, number, f"{part} and {other} need each other: put what they share in a part below both")


check_loads()
check_by_hand()
check_core()
for line in failures:
    print(line)
print(f"--- {len(failures)} failures")
sys.exit(1 if failures else 0)
