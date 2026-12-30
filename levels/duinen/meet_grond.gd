extends SceneTree
## Tells a maak_baan.slarp how high the ground lies: opens a level, lets its `Veld`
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
		var corner: Vector3 = field.global_position - Vector3(field.size.x, 0.0, field.size.y) * 0.5
		var nx := int(round(field.size.x / field.cell)) + 1
		var nz := int(round(field.size.y / field.cell)) + 1
		var heights := []
		for z in nz:
			for x in nx:
				heights.append(field.ground_at(corner + Vector3(x, 0.0, z) * field.cell) - corner.y)
		var out := FileAccess.open(args[1], FileAccess.WRITE)
		out.store_string(JSON.stringify({
			"nx": nx, "nz": nz, "cell": field.cell, "x": corner.x, "y": corner.y, "z": corner.z, "heights": heights}))
		break
	quit()
