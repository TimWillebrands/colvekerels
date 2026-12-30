#!/usr/bin/env python3
"""Builds the shaders of the renderer: slarp/toverlantaarn/glas/*.comp become two files in
addons/toverlantaarn/bin/. toverlantaarn.glas has them for Vulkan, on Linux and Windows, and
toverlantaarn.metaal has them for a Mac, as text that macOS compiles. Run it after a change in
glas/ or in blokken.slarp, and commit what it makes. Any system can make both.

    tools/bouw_glas.py
    tools/bouw_glas.py --zo-nodig    only when something changed since the last build

tools/haal_glas.sh gets what it needs: glslc and spirv-cross.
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
PACK_METAL = PACK.with_suffix(".metaal")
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


def run(*words) -> str:
    """Runs a program. Gives what it complains of, or nothing when it went well."""
    done = subprocess.run(words, capture_output=True, text=True)
    return "" if done.returncode == 0 else done.stderr or f"{words[0]} fails"


def kept(text: str) -> str:
    """Tells Metal that what a shader only reads stays as it is while the shader runs. It then
    looks up once what it would look up again after every write: some 3% of a frame."""
    text = re.sub(r"device (?:const )?void\* (spvDescriptorSet|spvBufferAliasSet)", r"constant void* \1", text)
    return text.replace("const device ", "constant ")


def compiled(path: Path, folder: Path, tools: Path) -> tuple[str, bytes, bytes, str]:
    """A shader for Vulkan and one for Metal, and what is wrong with it."""
    made, plain, text = (folder / (path.stem + end) for end in (".spv", ".plain", ".metal"))
    to_spirv = [tools / "glslc", "--target-env=vulkan1.3", "-I", GLASS]
    wrong = run(*to_spirv, "-O", "-o", made, path) or run(*to_spirv, "-DMETAL", "-o", plain, path)
    # The pictures are buffers 0 and 1, the samplers begin at 2 and the world is buffer 3, as
    # in the table of gemeen.glsl. What a program is told about itself is buffer 4.
    wrong = wrong or run(tools / "spirv-cross", "--msl", "--msl-version", "30100", "--msl-argument-buffer-tier", "1", "--msl-decoration-binding",
                         "--msl-resource-binding", "4294967295", "0", "4", "0", "0", plain, "--output", text)
    if wrong:
        return path.stem, b"", b"", wrong
    # Metal does not read from a shader how large its groups are: three numbers in front say so.
    size = [int((re.search(rf"local_size_{axis} = (\d+)", path.read_text()) or [0, 1])[1]) for axis in "xyz"]
    return path.stem, made.read_bytes(), struct.pack("<qqqq", *size, 0) + kept(text.read_text()).encode(), ""


def packed(rows: list[tuple[str, bytes]]) -> bytes:
    """How many, then for each its name in 32 bytes, where it begins and how long it is."""
    table, body, at = b"", b"", 16 + 48 * len(rows)
    for name, code in rows:
        assert len(name) < 32, name
        table += name.encode().ljust(32, b"\0") + struct.pack("<qq", at + len(body), len(code))
        body += code + bytes(-len(code) % 16)
    return struct.pack("<qq", len(rows), 0) + table + body


def main() -> int:
    now = sources()
    if "--zo-nodig" in sys.argv and PACK.exists() and PACK_METAL.exists() and FROM.exists() and FROM.read_text().strip() == now:
        return 0
    tools = Path(subprocess.run([ROOT / "tools/haal_glas.sh"], check=True, stdout=subprocess.PIPE, text=True).stdout.strip())
    (GLASS / "blokken.glsl").write_text(blocks())
    with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor() as many:
        done = list(many.map(lambda p: compiled(p, Path(folder), tools), sorted(GLASS.glob("*.comp"))))
    wrong = [text for *_, text in done if text]
    if wrong:
        print("\n".join(wrong), file=sys.stderr)
        return 1
    data = [(path.stem, path.read_bytes()) for path in sorted(GLASS.glob("*.bin"))]
    PACK.write_bytes(packed([(name, vulkan) for name, vulkan, _, _ in done] + data))
    PACK_METAL.write_bytes(packed([(name, metal) for name, _, metal, _ in done] + data))
    FROM.write_text(now + "\n")
    print(f"bouw_glas: {len(done) + len(data)} shaders, {PACK.stat().st_size // 1024} kB and {PACK_METAL.stat().st_size // 1024} kB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
