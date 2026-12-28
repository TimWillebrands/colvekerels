extends "res://core/module.gd"
## Takes pictures of a level from places of your choice, in one short run with
## a window, to check it by eye.
##
##   godot --path . -- --solo --ruleset=korpshuis --with=beeld:res://tests/korpshuis_beeld.gd \
##       --beeld-map=/tmp/map --beeld="hal:0,1.7,-10:0,3,20;goot:11,11.7,18:11,11,-8"
##
##   --beeld-map=DIR  where the PNGs go
##   --beeld=LIST     name:eye:target, separated by ";". A name with "speler"
##                    in it is taken through the player's own eyes, from there.
##   --beeld-scherm   leave the game's own display in the picture
## It prints what each picture costs the graphics card.

func _module_start() -> void:
	if ctx.headless:
		return
	var camera := Camera3D.new()
	camera.fov = 85.0
	add_child(camera)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	await get_tree().create_timer(2.5).timeout
	if not ctx.args.has("beeld-scherm"):
		for layer in get_parent().find_children("*", "CanvasLayer", true, false):
			if ["scherm", "hud", "parcours", "slag", "knal", "bouwmenu", "proef"].has(str(layer.get_parent().name)):
				(layer as CanvasLayer).visible = false
	for shot in str(ctx.args.get("beeld", "")).split(";", false):
		var parts := shot.split(":")
		camera.global_position = _point(parts[1])
		camera.look_at(_point(parts[2]))
		var body: Node3D = ctx.service(&"kolvers").local_kolver()
		body.visible = parts[0].contains("speler")
		if parts[0].contains("speler"):
			body.global_position = _point(parts[1]) + Vector3.DOWN * 1.5
			camera.current = false
		else:
			camera.current = true
			# Lights and mist near the player follow the player.
			body.global_position = _point(parts[1]) + Vector3.UP * 0.5
		var cost := 0.0
		for frame in 50:
			if not parts[0].contains("speler"):
				body.set("velocity", Vector3.ZERO)
			await RenderingServer.frame_post_draw
			if frame >= 30:
				cost += RenderingServer.viewport_get_measured_render_time_gpu(view) / 20.0
		var image := get_viewport().get_texture().get_image()
		image.save_png(str(ctx.args.get("beeld-map", "/tmp")).path_join(parts[0] + ".png"))
		print("[beeld] %s %.1f ms, %d draws, %d objects" % [parts[0], cost,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	get_tree().quit()


func _point(text: String) -> Vector3:
	var numbers := text.split_floats(",")
	return Vector3(numbers[0], numbers[1], numbers[2])
