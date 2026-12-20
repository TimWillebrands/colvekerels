extends "res://core/module.gd"
## Opens a level scene on every peer and answers questions about it. The
## level itself is made in the editor; see bouwdoos/ and levels/.
##
## Service "arena":
##   spawn_point(index) -> Vector3
##   spawn_yaw(index) -> float                  the way that start spot faces
##   markers(group) -> Array of nodes in the level that are in that group
##   open(path)                                 (host) change level for all
## Bus: emits "arena.loaded" {path} on every peer when a level is in place.

const ReplicatedSet = preload("res://core/net/replicated_set.gd")

const SPAWN_GROUP := &"startplek"

## The level a host opens. `--level=NAME` overrides it.
@export var level: PackedScene

var _set: ReplicatedSet
var _level: Node
var _open_id := -1


func _module_setup() -> void:
	_set = ctx.net.create_set(&"arena", _on_spawn, _on_despawn)
	ctx.provide(&"arena", self)


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	var asked := str(ctx.args.get("level", ""))
	if asked != "":
		open(asked if asked.begins_with("res://") else "res://levels/%s.tscn" % asked)
	elif level != null:
		open(level.resource_path)
	else:
		push_warning("[arena] no level set")


# --- service ---------------------------------------------------------------

func open(path: String) -> void:
	if not ctx.net.is_host():
		return
	if _open_id >= 0:
		_set.despawn(_open_id)
	_open_id = _set.spawn({"path": path})


func spawn_point(index: int) -> Vector3:
	var spots := markers(SPAWN_GROUP)
	if spots.is_empty():
		return Vector3(0, 2.5, 0)
	var spot: Node3D = spots[index % spots.size()]
	return spot.global_position


## Radians around Y. A start spot looks along its own -Z, like a kolver.
func spawn_yaw(index: int) -> float:
	var spots := markers(SPAWN_GROUP)
	if spots.is_empty():
		return 0.0
	var spot: Node3D = spots[index % spots.size()]
	return spot.global_rotation.y


func markers(group: StringName) -> Array:
	var found: Array = []
	if _level == null:
		return found
	for node in get_tree().get_nodes_in_group(group):
		if _level.is_ancestor_of(node):
			found.append(node)
	return found


# --- every peer ------------------------------------------------------------

func _on_spawn(_id: int, data: Dictionary) -> void:
	var path := str(data.get("path", ""))
	var scene: PackedScene = null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		scene = load(path) as PackedScene
	if scene == null:
		push_error("[arena] cannot open level '%s'" % path)
		return
	_level = scene.instantiate()
	add_child(_level)
	ctx.bus.emit(&"arena.loaded", {"path": path})


func _on_despawn(_id: int) -> void:
	if _level != null:
		remove_child(_level)
		_level.queue_free()
		_level = null
