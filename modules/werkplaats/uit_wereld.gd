extends "res://core/match.gd"
## A match made from the document (docs/werkplaats.md): the modules of `rules` and the level
## of `place` of one file in wereld/. What somebody saves there in the editor is what is played.
##
## The host reads it. Every other peer gets the same with the welcome, so a friend plays the
## level of the host, also when it is newer than their own.

const Wereldboek = preload("res://modules/werkplaats/wereldboek.gd")

## The file in wereld/, such as `veldtochten/wiron/stroe`.
@export var file := ""

var _told := {}


func newcomer(_context: Context) -> Dictionary:
	_told = Wereldboek.read(file)
	return {"wereld": Wereldboek.packed(_told)} if not _told.is_empty() else {}


func welcomed(info: Dictionary) -> void:
	if info.get("wereld") is Dictionary:
		_told = Wereldboek.unpacked(info["wereld"])


func attach(context: Context, extras: Array = []) -> bool:
	if _told.is_empty():
		push_error("[wereld] there is nothing to play in '%s'" % file)
		return super(context, extras)
	var rules := Wereldboek.build(_told, "rules")
	var at := 0
	for module in rules.get_children():
		rules.remove_child(module)
		module.owner = null
		if module.name == &"arena":
			module.set(&"maker", Wereldboek.build.bind(_told, "place"))
			module.set(&"made", str(_told["file"]))
		add_child(module)
		move_child(module, at)
		at += 1
	rules.free()
	print("[wereld] %s: %d modules" % [_told["file"], at])
	return super(context, extras)
