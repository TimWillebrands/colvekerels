extends SceneTree
## Prints the bounds of every model in modellen/, for placing them in a level.
##   godot --headless --path . --script res://tests/baan_maten.gd


func _initialize() -> void:
	for file in DirAccess.get_files_at("res://modellen"):
		if not file.ends_with(".glb"):
			continue
		var scene: PackedScene = load("res://modellen/" + file)
		if scene == null:
			continue
		var node := scene.instantiate()
		var box := _bounds(node, Transform3D.IDENTITY)
		print("%-22s pos %s size %s" % [file.get_basename(), box.position.snappedf(0.01), box.size.snappedf(0.01)])
		node.free()
	quit()


func _bounds(node: Node, space: Transform3D) -> AABB:
	var here := space
	if node is Node3D:
		here = space * (node as Node3D).transform
	var box := AABB()
	var first := true
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		box = here * (node as MeshInstance3D).mesh.get_aabb()
		first = false
	for child in node.get_children():
		var inner := _bounds(child, here)
		if inner.size == Vector3.ZERO and inner.position == Vector3.ZERO:
			continue
		box = inner if first else box.merge(inner)
		first = false
	return box
