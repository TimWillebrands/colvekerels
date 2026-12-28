@tool
class_name OpGrond
extends Node3D
## A group whose children stand on hills. After you changed the land, press the
## button and every child is put back on the ground below it, sunk by `sink`.
## Children of a child move along with it. Nothing happens by itself: what you
## placed by hand (a crate on a crate, a lamp on a wall) stays where it is
## until you ask, and undo brings it back.

const FIELD_GROUP := &"veld"

## Metres into the ground, so that nothing hangs over a slope.
@export_range(-2.0, 2.0, 0.01) var sink := 0.05
@export_tool_button("Op de grond zetten") var drop_button := drop


func drop() -> void:
	var root: Node = owner if owner != null else get_parent()
	for field in get_tree().get_nodes_in_group(FIELD_GROUP):
		if not bool(field.get(&"solid")) or not root.is_ancestor_of(field):
			continue
		var moved := []
		for child in get_children():
			if child is Node3D:
				moved.append([child, (child as Node3D).global_position])
		for pair: Array in moved:
			var at: Vector3 = pair[1]
			at.y = float(field.ground_at(at)) - sink
			_move(pair[0], at)
		return


func _move(child: Node3D, at: Vector3) -> void:
	if not Engine.is_editor_hint():
		child.global_position = at
		return
	# Looked up by name: a game without the editor does not know the class.
	var undo: Object = Engine.get_singleton(&"EditorInterface").call(&"get_editor_undo_redo")
	undo.call(&"create_action", "Op de grond zetten", 1)
	undo.call(&"add_do_property", child, &"global_position", at)
	undo.call(&"add_undo_property", child, &"global_position", child.global_position)
	undo.call(&"commit_action")
