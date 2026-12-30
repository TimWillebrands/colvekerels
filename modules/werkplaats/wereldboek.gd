extends RefCounted
## Reads the document (docs/werkplaats.md) for a match, without the editor: what a level is
## made of, and its nodes. Static; nothing here changes a file.
##
## What was read ("told") is {"file", "kinds", "level"}: the name of the file, and the answers
## of the document as bytes. It is what a host sends to who joins, so that everybody plays the
## level of the host.

const Bouwer = preload("res://modules/werkplaats/bouwer.gd")

const FOLDER := "res://wereld"


## The paths in the document, as `veldtochten/wiron/stroe`.
static func files_in(folder: String, under := "") -> PackedStringArray:
	var found := PackedStringArray()
	var here := folder.path_join(under)
	for name in DirAccess.get_files_at(here):
		if name.ends_with(".slarp"):
			found.append(under.path_join(name.trim_suffix(".slarp")))
	for name in DirAccess.get_directories_at(here):
		if not name.begins_with("."):
			found.append_array(files_in(folder, under.path_join(name)))
	return found


## What a match needs of this file, or {} when it cannot be read. `file` is a path in the
## document, or only the last word of one.
static func read(file: String) -> Dictionary:
	var core := Kern.make(&"SlarpWorkshop")
	if core == null:
		return {}
	var path := ""
	for one in files_in(FOLDER):
		var why := str(core.load(one.to_utf8_buffer(), FileAccess.get_file_as_bytes(FOLDER.path_join(one + ".slarp"))))
		if why != "":
			push_error("[wereldboek] %s cannot be read: %s" % [one, why])
		if one == file or (path == "" and one.get_file() == file):
			path = one
	var level := str(core.answer("game".to_utf8_buffer(), JSON.stringify({"do": "made", "at": path}).to_utf8_buffer()))
	var read_back: Dictionary = JSON.parse_string(level)
	if not read_back["ok"]:
		push_error("[wereldboek] there is no level '%s': %s" % [file, read_back["why"]])
		return {}
	return {"file": path, "level": level.to_utf8_buffer(),
			"kinds": str(core.answer("game".to_utf8_buffer(), JSON.stringify({"do": "kinds"}).to_utf8_buffer())).to_utf8_buffer()}


## The nodes of one part of the level: `rules`, with the modules of the match below it, or
## `place`, the level itself.
static func build(told: Dictionary, part: String) -> Node:
	var kinds: Array = JSON.parse_string(told["kinds"].get_string_from_utf8())["kinds"]
	var level: Dictionary = JSON.parse_string(told["level"].get_string_from_utf8())["thing"]
	for one: Dictionary in level["parts"]:
		if one["kind"] == part:
			return Bouwer.new(kinds).build(one) as Node
	return Bouwer.new(kinds).build({"id": -1, "kind": "map", "name": part, "keys": {}, "parts": []}) as Node


static func packed(told: Dictionary) -> Dictionary:
	return {"file": told["file"], "level": _pack(told["level"]), "kinds": _pack(told["kinds"])}


static func unpacked(sent: Dictionary) -> Dictionary:
	return {"file": sent["file"], "level": _unpack(sent["level"]), "kinds": _unpack(sent["kinds"])}


static func _pack(bytes: PackedByteArray) -> Array:
	return [bytes.size(), bytes.compress(FileAccess.COMPRESSION_ZSTD)]


static func _unpack(sent: Array) -> PackedByteArray:
	return (sent[1] as PackedByteArray).decompress(int(sent[0]), FileAccess.COMPRESSION_ZSTD)
