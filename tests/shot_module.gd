extends "res://core/module.gd"
## Takes one screenshot and quits, to check by eye what a ruleset looks like.
## Added like any module:
##
##   godot --path . -- --solo --with=shot:res://tests/shot_module.gd --shot=/tmp/shot.png
##
##   --shot=PATH            where to save the PNG
##   --shot-after=SECONDS   when to take it (default 3)
##   --shot-yaw=DEG --shot-pitch=DEG   where the kolver looks
##   --shot-strike=KIND:POWER          strike once, one second in
##   --shot-blast                      set off a blast just before the shot

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := -0.15

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


func _module_start() -> void:
	var path := str(ctx.args.get("shot", ""))
	if path == "" or ctx.headless:
		push_warning("[shot] needs --shot=PATH and a window")
		return
	var after := float(str(ctx.args.get("shot-after", 3.0)))
	var brain := StillBrain.new()
	brain.yaw = deg_to_rad(float(str(ctx.args.get("shot-yaw", 0.0))))
	brain.pitch = deg_to_rad(float(str(ctx.args.get("shot-pitch", -8.0))))
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.set_local_brain(brain)

	await get_tree().create_timer(1.0).timeout
	var stroke := ctx.service(&"stroke")
	if ctx.args.has("shot-strike") and stroke != null:
		var parts := str(ctx.args["shot-strike"]).split(":")
		var power := float(parts[1]) if parts.size() > 1 else 0.6
		stroke.request_strike(parts[0], power)

	await get_tree().create_timer(maxf(after - 1.12, 0.0)).timeout
	var blast := ctx.service(&"blast")
	if ctx.args.has("shot-blast") and blast != null:
		blast.request_blast()
	await get_tree().create_timer(0.12).timeout

	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(path)
	print("[shot] saved %s: %s" % [path, error_string(error)])
	get_tree().quit(0 if error == OK else 1)
