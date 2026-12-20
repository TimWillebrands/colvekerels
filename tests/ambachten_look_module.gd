extends "res://core/module.gd"
## Puts a model on the local kolver through kolvers.set_look, to look at with
## tests/shot_module.gd before the class models exist:
##
##   --with=look:res://tests/ambachten_look_module.gd --look=res://modellen/ton.glb


func _module_start() -> void:
	var kolvers := ctx.service(&"kolvers")
	var path := str(ctx.args.get("look", ""))
	if kolvers == null or path == "" or not ResourceLoader.exists(path):
		push_warning("[look] needs the kolvers service and --look=PATH")
		return
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	kolvers.set_look(ctx.net.local_id(), load(path) as PackedScene)
