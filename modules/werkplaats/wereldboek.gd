extends RefCounted
## Reads the document (docs/werkplaats.md) for a match, without the editor: what a level is
## made of, and its nodes. Static.
##
## What was read ("told") is {"file", "kinds", "level"}: the name of the file, and the answers
## of the document as bytes. It is what a host sends to who joins, so that everybody plays the
## level of the host.

const Bouwer = preload("res://modules/werkplaats/bouwer.gd")

const SHIPPED := "res://wereld"
## Of a game that was installed: it cannot write in its own pack, so whoever opens the editor there
## gets a copy, and matches are played from that from then on.
const OWN := "user://wereld"
## In a copy: path -> the sum of what the game put there last.
const GIVEN := ".gegeven.json"


## Where the document of this game is. `edits`: somebody is going to change it.
static func folder(edits := false) -> String:
	if not OS.has_feature("template") or not (edits or DirAccess.dir_exists_absolute(OWN)):
		return SHIPPED
	hand_out(SHIPPED, OWN)
	return OWN


## Puts what the game brings into the folder of the person, also after an update of the game. A
## file that the person changed, made or took away stays as they left it.
static func hand_out(from: String, to: String) -> void:
	var record := to.path_join(GIVEN)
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(record)) if FileAccess.file_exists(record) else {}
	var given: Dictionary = read if read is Dictionary else {}
	var brought := {}
	for path in files_in(from):
		brought[path] = FileAccess.get_md5(from.path_join(path + ".slarp"))
	if brought == given:
		return
	for path: String in brought:
		var file := to.path_join(path + ".slarp")
		var untouched: bool = FileAccess.get_md5(file) == given[path] if given.has(path) else not FileAccess.file_exists(file)
		if given.get(path) == brought[path] or not untouched:
			continue
		DirAccess.make_dir_recursive_absolute(file.get_base_dir())
		# Beside it first: half a file would look like one that the person changed.
		var out := FileAccess.open(file + ".nieuw", FileAccess.WRITE)
		if out == null or not out.store_buffer(FileAccess.get_file_as_bytes(from.path_join(path + ".slarp"))):
			push_error("[wereldboek] cannot write %s: %s" % [file, error_string(FileAccess.get_open_error())])
			return
		out.close()
		DirAccess.rename_absolute(file + ".nieuw", file)
	for path: String in given:
		if not brought.has(path) and FileAccess.get_md5(to.path_join(path + ".slarp")) == given[path]:
			DirAccess.remove_absolute(to.path_join(path + ".slarp"))
	var out := FileAccess.open(record, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(brought))


## The paths in the document, as `veldtochten/wiron/stroe`.
static func files_in(from: String, under := "") -> PackedStringArray:
	var found := PackedStringArray()
	var here := from.path_join(under)
	for name in DirAccess.get_files_at(here):
		if name.ends_with(".slarp"):
			found.append(under.path_join(name.trim_suffix(".slarp")))
	for name in DirAccess.get_directories_at(here):
		if not name.begins_with("."):
			found.append_array(files_in(from, under.path_join(name)))
	return found


## What a match needs of this file, or {} when it cannot be read. `file` is a path in the
## document, or only the last word of one. A level that the person broke is that of the game again.
static func read(file: String) -> Dictionary:
	var here := folder()
	var told := _read(here, file)
	return _read(SHIPPED, file) if told.is_empty() and here != SHIPPED else told


static func _read(here: String, file: String) -> Dictionary:
	var core := Kern.make(&"SlarpWorkshop")
	if core == null:
		return {}
	var path := ""
	for one in files_in(here):
		var why := str(core.load(one.to_utf8_buffer(), FileAccess.get_file_as_bytes(here.path_join(one + ".slarp"))))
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
