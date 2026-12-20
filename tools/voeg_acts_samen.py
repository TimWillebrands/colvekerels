#!/usr/bin/env python3
"""Joins exports of one model into a single .glb that holds every animation.

    tools/voeg_acts_samen.py OUTPUT.glb FIRST.glb [NEXT.glb ...]

Crocbrain bakes one Theatre act per export. All the files must come from the
same model, so they share their nodes; OUTPUT is FIRST with the animations of
the others added. tools/publish_model.sh calls this.
"""
import json
import struct
import sys

JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942


def read_glb(path):
    data = open(path, "rb").read()
    magic, version, _length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2:
        sys.exit(f"{path}: not a glTF 2 binary")
    at = 12
    doc, blob = None, b""
    while at < len(data):
        size, kind = struct.unpack_from("<II", data, at)
        chunk = data[at + 8:at + 8 + size]
        if kind == JSON_CHUNK:
            doc = json.loads(chunk)
        elif kind == BIN_CHUNK:
            blob = chunk
        at += 8 + size
    if doc is None:
        sys.exit(f"{path}: no JSON chunk")
    return doc, blob


def write_glb(path, doc, blob):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    total = 12 + 8 + len(text) + 8 + len(blob)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, total))
        out.write(struct.pack("<II", len(text), JSON_CHUNK))
        out.write(text)
        out.write(struct.pack("<II", len(blob), BIN_CHUNK))
        out.write(blob)


def add_animations(doc, blob, other, other_blob, path):
    names = [node.get("name") for node in doc["nodes"]]
    if names != [node.get("name") for node in other["nodes"]]:
        sys.exit(f"{path}: its nodes differ from the first file; not the same model")
    blob = bytearray(blob)
    moved = {}  # accessor in `other` -> accessor in `doc`

    def accessor(index):
        if index in moved:
            return moved[index]
        entry = dict(other["accessors"][index])
        view = dict(other["bufferViews"][entry["bufferView"]])
        start = view.get("byteOffset", 0)
        blob.extend(b"\0" * (-len(blob) % 4))
        view["byteOffset"] = len(blob)
        view["buffer"] = 0
        blob.extend(other_blob[start:start + view["byteLength"]])
        doc["bufferViews"].append(view)
        entry["bufferView"] = len(doc["bufferViews"]) - 1
        doc["accessors"].append(entry)
        moved[index] = len(doc["accessors"]) - 1
        return moved[index]

    for animation in other.get("animations", []):
        samplers = []
        for sampler in animation["samplers"]:
            sampler = dict(sampler)
            sampler["input"] = accessor(sampler["input"])
            sampler["output"] = accessor(sampler["output"])
            samplers.append(sampler)
        doc.setdefault("animations", []).append(
            {"name": animation.get("name", ""), "channels": animation["channels"], "samplers": samplers})
    return bytes(blob)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    doc, blob = read_glb(sys.argv[2])
    for path in sys.argv[3:]:
        other, other_blob = read_glb(path)
        blob = add_animations(doc, blob, other, other_blob, path)
    blob += b"\0" * (-len(blob) % 4)
    doc["buffers"][0]["byteLength"] = len(blob)
    write_glb(sys.argv[1], doc, blob)


if __name__ == "__main__":
    main()
