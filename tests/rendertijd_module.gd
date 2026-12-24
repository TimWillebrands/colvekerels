extends "res://core/module.gd"
## Measures what a frame of the level costs to draw and quits. It reads the
## time the graphics card and the processor spend on the main viewport, so the
## number does not depend on the screen: under xvfb-run every frame is also
## copied back from the card, which makes the frame rate there meaningless.
## Added like any module, in a window (xvfb-run):
##
##   --with=rendertijd:res://tests/rendertijd_module.gd
##   --render-cam=x,y,z:tx,ty,tz  measure from there to there (default: the
##                                player's own camera)
##   --render-after=SECONDS       wait before measuring (default 4)
##   --render-frames=N            frames to average over (default 120)
##   --render-zonder=ssr,ssil,ssao,sdfgi,mist,gloed,schaduw
##                                switch parts of the light off first, to see
##                                what each costs
##
## Prints one line: `[rendertijd] gpu 4.21 ms  cpu 1.30 ms  (120 frames, 1920x1080)`.
##
## Read it with care on a virtual screen: the card has so little to do there
## that it drops to a low clock, and the same run then reads anything from
## half to double (7 to 15 ms was measured for one scene). Run it a few times
## and compare the lowest numbers, or run it on the real screen without
## xvfb-run.


func _module_start() -> void:
	if ctx.headless:
		push_warning("[rendertijd] needs a window")
		return
	await get_tree().create_timer(float(str(ctx.args.get("render-after", 4.0)))).timeout
	var viewport := get_viewport()
	if ctx.args.has("render-cam"):
		var parts := str(ctx.args["render-cam"]).split(":")
		var eye := parts[0].split_floats(",")
		var target := parts[1].split_floats(",")
		var camera := Camera3D.new()
		camera.far = 600.0
		camera.fov = 70.0
		add_child(camera)
		camera.look_at_from_position(Vector3(eye[0], eye[1], eye[2]), Vector3(target[0], target[1], target[2]))
		camera.make_current()
	var without := str(ctx.args.get("render-zonder", "")).split(",", false)
	if not without.is_empty():
		_switch_off(without)
	var rid := viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	# The first frames compile shaders and fill the shadow atlas.
	for i in 30:
		await RenderingServer.frame_post_draw
	var frames := int(str(ctx.args.get("render-frames", 120)))
	var gpu := 0.0
	var cpu := 0.0
	for i in frames:
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
	var size := viewport.get_visible_rect().size
	print("[rendertijd] gpu %.2f ms  cpu %.2f ms  (%d frames, %dx%d)%s" % [
		gpu / frames, cpu / frames, frames, int(size.x), int(size.y),
		"" if without.is_empty() else "  zonder " + ",".join(without),
	])
	get_tree().quit(0)


func _switch_off(parts: PackedStringArray) -> void:
	var env: Environment = null
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		env = (node as WorldEnvironment).environment
	if env != null:
		if "ssr" in parts:
			env.ssr_enabled = false
		if "ssil" in parts:
			env.ssil_enabled = false
		if "ssao" in parts:
			env.ssao_enabled = false
		if "sdfgi" in parts:
			env.sdfgi_enabled = false
		if "mist" in parts:
			env.volumetric_fog_enabled = false
		if "gloed" in parts:
			env.glow_enabled = false
	if "schaduw" in parts:
		for node in get_tree().root.find_children("*", "Light3D", true, false):
			if not node is DirectionalLight3D:
				(node as Light3D).shadow_enabled = false
