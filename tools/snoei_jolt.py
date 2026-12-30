#!/usr/bin/env python3
"""Writes build/jolt.slarp: of the bindings of Jolt only what slarp/ uses.

    tools/snoei_jolt.py

The bindings in Slarp know all of Jolt, 1351 functions, and take an eighth of the
room that the compiler has (see "The room of the compiler" in docs/kern.md). The
core uses some tens of them. tools/haal_slarp.sh runs this every time, so a new
Jolt.Something in slarp/ is there at the next build.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FROM = ROOT / "build/slarp/jolt"
TO = ROOT / "build/jolt.slarp"

TOKEN = re.compile(r'"(?:\\.|[^"\\])*"|\\.|;[^\n]*|[()\[\]]|[^\s()\[\]";]+')
NAME = re.compile(r"[A-Za-z_][\w.?!-]*")


def forms(text):
    """The top-level forms of a file, as text."""
    depth, start = 0, 0
    for found in TOKEN.finditer(text):
        if found[0] in "([":
            if depth == 0:
                start = found.start()
            depth += 1
        elif found[0] in ")]":
            depth -= 1
            if depth == 0:
                yield text[start : found.end()]


def inside(module):
    """The forms in a defmodule."""
    return forms(module[module.index("Jolt") + 4 : -1])


def head(form):
    """What a form is, and the name that it defines."""
    kind, name = re.match(r"\((\S+)\s+\(?([^\s()]+)", form).groups()
    return kind, name


def words(form):
    for found in TOKEN.finditer(form):
        if found[0][0] not in '";\\([)]':
            yield from NAME.findall(found[0])


def main():
    everything = []
    for file in ("jolt.slarp", "jolt-values.slarp"):
        for form in forms((FROM / file).read_text(encoding="utf-8")):
            if form.startswith("(defmodule Jolt"):
                everything += inside(form)

    by_name = {}  # a name -> the numbers of the forms that define it
    for number, form in enumerate(everything):
        kind, name = head(form)
        if kind != "private":
            by_name.setdefault(name, []).append(number)

    def meant(word):
        """The definition that a word means: Jolt.Vec3.x is of Vec3."""
        name = word.removeprefix("Jolt.")
        while name not in by_name and "." in name:
            name = name.rpartition(".")[0]
        return name if name in by_name else None

    todo = {"load"}
    for path in (ROOT / "slarp").rglob("*.slarp"):
        for word in words(path.read_text(encoding="utf-8")):
            if word.startswith("Jolt."):
                todo.add(meant(word) or sys.exit(f"snoei_jolt: {path.relative_to(ROOT)}: Jolt has no {word}"))
    kept = set()
    while todo:
        name = todo.pop()
        kept.add(name)
        for number in by_name[name]:
            form = everything[number]
            own = {"init", "zero"} if head(form)[0] == "deftype" else set()
            todo |= {found for word in words(form) if (found := meant(word)) and found not in kept}
            todo |= {f"{name}.{more}" for more in own if f"{name}.{more}" in by_name} - kept

    # The library is asked for these functions only, so their numbers change.
    chosen = [form for form in everything if head(form)[0] == "private" or head(form)[1] in kept]
    slots = {}
    text = re.compile(r'\(at \d+ "(\w+)"\)')
    chosen = [text.sub(lambda m: f'(at {slots.setdefault(m[1], len(slots))} "{m[1]}")', form) for form in chosen]
    out = ["; Made by tools/snoei_jolt.py from jolt/jolt.slarp of Slarp.", '(include "slarp/modules/native.slarp")', "(defmodule Jolt"]
    for form in chosen:
        kind, name = head(form)
        if kind == "private":
            names = [n for n in form[1:-1].split()[1:] if n in kept]
            form = f"(private {' '.join(names)})" if names else ""
        elif name == "symbols":
            form = f"(def symbols (static Int {len(slots)}))"
        elif name == "load":
            form = re.sub(r'"\n[^"]*"', '"\n' + " ".join(slots) + '"', form)
        if form:
            out.append("  " + form)
    TO.write_text("\n".join(out) + ")\n", encoding="utf-8")


main()
