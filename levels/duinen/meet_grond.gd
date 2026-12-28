extends SceneTree
## Tells a maak_baan.py how high the ground lies: opens a level, lets its `Veld`
## make the land and writes the heights of the solid field to a file.
##
##   godot --headless --path . --script res://levels/duinen/meet_grond.gd -- LEVEL.tscn OUT.json


func _initialize() -> void:
	_measure()


func _measure() -> void:
	var args := OS.get_cmdline_user_args()
	var level: Node = (load(args[0]) as PackedScene).instantiate()
	root.add_child(level)
	await process_frame
	await process_frame
	for field in get_nodes_in_group(&"veld"):
		if not bool(field.get(&"solid")) or bool(field.get(&"hole") != Vector2.ZERO):
			continue
		var out := FileAccess.open(args[1], FileAccess.WRITE)
		out.store_string(JSON.stringify({
			"nx": field._grid.x, "nz": field._grid.y, "cell": field.cell, "x": field.global_position.x - field.size.x * 0.5,
			"y": field.global_position.y, "z": field.global_position.z - field.size.y * 0.5, "heights": Array(field._ground)}))
		break
	quit()
