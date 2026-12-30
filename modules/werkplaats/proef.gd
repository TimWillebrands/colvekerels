extends "res://core/match.gd"
## A match made from the document: the modules of `rules` and the level of `place` of the
## file that somebody tries. The workshop goes on beside it, so an agent can go on
## working; what changes now is there when you try again.
##
## The host makes it from what modules/werkplaats/werkplaats.gd put in the session.
## Every other peer gets the same with the welcome, so also who comes in halfway.

const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Fouten = preload("res://modules/werkplaats/agent_fouten.gd")

## In `ctx.session`: {"file", "kinds", "level"}, the answers of the document as bytes.
const TRIED := "werkplaats_proef"
## And who listens for errors from here on (modules/werkplaats/agent_werk.gd tells them).
const ERRORS := "werkplaats_fouten"

var _told := {}
var _errors: Fouten


func newcomer(context: Context) -> Dictionary:
	_told = context.session.get(TRIED, {})
	return {"proef": {"file": _told["file"], "level": _packed(_told["level"]), "kinds": _packed(_told["kinds"])}} if not _told.is_empty() else {}


func welcomed(info: Dictionary) -> void:
	var told: Variant = info.get("proef")
	if told is Dictionary:
		_told = {"file": told["file"], "level": _unpacked(told["level"]), "kinds": _unpacked(told["kinds"])}


func attach(context: Context, extras: Array = []) -> bool:
	if context.net.is_host():
		_errors = Fouten.new()
		context.session[ERRORS] = _errors
		OS.add_logger(_errors)
	if _told.is_empty():
		push_error("[proef] nobody said what to try")
		return super(context, extras)
	var kinds: Array = JSON.parse_string(_told["kinds"].get_string_from_utf8())["kinds"]
	var level: Dictionary = JSON.parse_string(_told["level"].get_string_from_utf8())["thing"]
	# A try keeps nothing of the campaign, and brings nobody to the next chapter.
	context.args["veldtocht-terug"] = "0"
	context.args["veldtocht-bestand"] = "geen"
	var rules := Bouwer.new(kinds).build(_part(level, "rules")) as Node
	var at := 0
	for module in rules.get_children():
		rules.remove_child(module)
		module.owner = null
		if module.name == &"arena":
			module.set(&"maker", func() -> Node: return Bouwer.new(kinds).build(_part(level, "place")) as Node)
		add_child(module)
		move_child(module, at)
		at += 1
	rules.free()
	print("[proef] %s: %d modules" % [_told["file"], at])
	return super(context, extras)


func stop() -> void:
	super()
	if _errors != null:
		OS.remove_logger(_errors)
		_errors = null


static func _part(level: Dictionary, kind: String) -> Dictionary:
	for part: Dictionary in level["parts"]:
		if part["kind"] == kind:
			return part
	return {"id": -1, "kind": "map", "name": kind, "keys": {}, "parts": []}


static func _packed(bytes: PackedByteArray) -> Array:
	return [bytes.size(), bytes.compress(FileAccess.COMPRESSION_ZSTD)]


static func _unpacked(told: Array) -> PackedByteArray:
	return (told[1] as PackedByteArray).decompress(int(told[0]), FileAccess.COMPRESSION_ZSTD)
