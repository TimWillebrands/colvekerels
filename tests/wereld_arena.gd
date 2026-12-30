extends "res://modules/arena/arena.gd"
## The arena with a level that bouwer.gd makes; see wereld_spel.gd.

const Bouwer = preload("res://modules/werkplaats/bouwer.gd")

var place: Dictionary
var kinds: Array


func _module_start() -> void:
	if ctx.net.is_host():
		open("wereld")


func _on_spawn(_id: int, data: Dictionary) -> void:
	_level = Bouwer.new(kinds).build(place) as Node
	add_child(_level)
	print("[wereld] the level stands: %d nodes" % _level.find_children("*", "", true, false).size())
	ctx.bus.emit(&"arena.loaded", {"path": str(data["path"])})
