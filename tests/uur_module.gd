extends "res://core/module.gd"
## Shows the level in another hour, to judge an hour before a level uses it.
## Added like any module; tools/toon_sfeer.slarp does this for UUR=NAME:
##
##   --with=uur:res://tests/uur_module.gd --uur=nacht    sfeer/nacht.tscn
##   --lens=uit                                          the bare picture


func _module_start() -> void:
	var hour := _hour()
	if hour == null:
		push_warning("[uur] this level has no hour from sfeer/")
		return
	if ctx.args.has("uur"):
		var path := "res://sfeer/%s.tscn" % str(ctx.args["uur"])
		if not ResourceLoader.exists(path):
			push_error("[uur] no such hour: %s" % path)
			return
		var parent := hour.get_parent()
		var hour_name := hour.name
		parent.remove_child(hour)
		hour.free()
		hour = (load(path) as PackedScene).instantiate()
		hour.name = hour_name
		parent.add_child(hour)
	if str(ctx.args.get("lens", "")) == "uit":
		hour.set(&"lens", false)


## The level's hour: the node that runs sfeer/uur.gd.
func _hour() -> Node:
	for node in get_tree().root.find_children("*", "Node3D", true, false):
		var script := node.get_script() as Script
		if script != null and script.resource_path == "res://sfeer/uur.gd":
			return node
	return null
