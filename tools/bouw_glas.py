#!/usr/bin/env python3
"""Builds the shaders of the renderer: slarp/toverlantaarn/glas/*.comp become
addons/toverlantaarn/bin/toverlantaarn.glas, one file that every system uses. Run it after a
change in glas/ or in blokken.slarp, and commit what it makes.

    tools/bouw_glas.py
    tools/bouw_glas.py --zo-nodig    only when something changed since the last build

Needs glslc (package shaderc).
"""
import hashlib
import re
import struct
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GLASS = ROOT / "slarp/toverlantaarn/glas"
BLOCKS = ROOT / "slarp/toverlantaarn/blokken.slarp"
PACK = ROOT / "addons/toverlantaarn/bin/toverlantaarn.glas"
FROM = PACK.with_suffix(".glas_van")


def sources() -> str:
    seen = hashlib.sha256()
    for path in [Path(__file__), BLOCKS, *sorted(GLASS.glob("*.comp")), *sorted(GLASS.glob("*.glsl")), *sorted(GLASS.glob("*.bin"))]:
        if path.name != "blokken.glsl":
            seen.update(path.name.encode() + path.read_bytes())
    return seen.hexdigest()


def blocks() -> str:
    """The blocks of blokken.slarp as GLSL structs, and a pointer type for each."""
    slarp = subprocess.run([ROOT / "tools/haal_slarp.sh"], check=True, capture_output=True, text=True).stdout.strip()
    names = re.findall(r"^\s*\(defblock (\w+)", BLOCKS.read_text(), re.M)
    asked = [f"(String.from-cstr (Blokken.{name}.fields))" for name in names]
    told = subprocess.run([slarp, "eval", BLOCKS, *asked], check=True, capture_output=True, text=True).stdout.splitlines()
    out = ["// Written by tools/bouw_glas.py from blokken.slarp. Do not edit."]
    for name, text in zip(names, told):
        fields = "".join(f"\t{kind} {field};\n" for kind, field in re.findall(r"\((\w+) (\w+)\)", text))
        out.append(f"struct {name} {{\n{fields}}};")
        step = 8 if "uint64_t" in text else 4
        out.append(f"layout(buffer_reference, scalar, buffer_reference_align = {step}) readonly buffer {name}s {{ {name} at[]; }};")
    return "\n".join(out) + "\n"


def compiled(path: Path, folder: Path) -> tuple[str, bytes | str]:
    made = folder / (path.stem + ".spv")
    run = subprocess.run(["glslc", "--target-env=vulkan1.3", "-O", "-I", GLASS, "-o", made, path], capture_output=True, text=True)
    return path.stem, made.read_bytes() if run.returncode == 0 else run.stderr


def main() -> int:
    now = sources()
    if "--zo-nodig" in sys.argv and PACK.exists() and FROM.exists() and FROM.read_text().strip() == now:
        return 0
    (GLASS / "blokken.glsl").write_text(blocks())
    with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor() as many:
        done = list(many.map(lambda p: compiled(p, Path(folder)), sorted(GLASS.glob("*.comp"))))
    wrong = [code for _, code in done if isinstance(code, str)]
    if wrong:
        print("\n".join(wrong), file=sys.stderr)
        return 1
    done += [(path.stem, path.read_bytes()) for path in sorted(GLASS.glob("*.bin"))]
    # How many, then for each its name in 32 bytes, where it begins and how long it is.
    table, body, at = b"", b"", 16 + 48 * len(done)
    for name, code in done:
        assert len(name) < 32, name
        table += name.encode().ljust(32, b"\0") + struct.pack("<qq", at + len(body), len(code))
        body += code + bytes(-len(code) % 16)
    PACK.write_bytes(struct.pack("<qq", len(done), 0) + table + body)
    FROM.write_text(now + "\n")
    print(f"bouw_glas: {len(done)} shaders, {PACK.stat().st_size // 1024} kB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
