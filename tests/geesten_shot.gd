extends "res://core/module.gd"
## Pictures of a mixed wave of spirits on the road, close and from afar, to
## check by eye. Needs a window (use xvfb-run):
##
##   godot --path . --resolution 1600x900 -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##     --level=res://tests/kaasmarkt_baan.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=shot:res://tests/geesten_shot.gd --geesten-shot=/tmp/geesten
##
## Saves PREFIX_close.png, PREFIX_side.png, PREFIX_far.png, PREFIX_hit.png and PREFIX_leak.png.
## --geesten-count=N spawns N spirits instead of 16 (and reports frame times).

var _camera: Camera3D


func _module_start() -> void:
	var prefix := str(ctx.args.get("geesten-shot", ""))
	if prefix == "" or ctx.headless:
		push_warning("[geesten_shot] needs --geesten-shot=PREFIX and a window")
		return
	var mobs := ctx.service(&"mobs")
	var arena := ctx.service(&"arena")
	while arena.markers(&"pad").is_empty():
		await get_tree().physics_frame
	var pad: Node = arena.markers(&"pad")[0]
	var count := int(str(ctx.args.get("geesten-count", 16)))
	var kinds := ["kaasdief", "kaasdief", "kaasdief", "dwaallicht", "kaasdief", "bullebak", "dwaallicht", "kaasdief"]
	var ids: Array[int] = []
	for i in count:
		var id: int = mobs.spawn(kinds[i % kinds.size()])
		ids.append(id)
		# Spread them along the road at once: a negative push pulls forward.
		mobs.push(id, -(60.0 - i * (50.0 / maxf(count, 1.0))))
	await get_tree().create_timer(1.5).timeout
	_camera = Camera3D.new()
	_camera.fov = 60.0
	add_child(_camera)
	_camera.make_current()

	mobs.damage(ids[0], 12.0)
	mobs.damage(ids[5 % count], 120.0)
	mobs.slow(ids[2 % count], 0.5, 30.0)

	var leader_d: float = mobs.progress_of(ids[0])
	var mid_d := leader_d - 10.0
	var mid: Vector3 = pad.point_at(mid_d)
	var forward: Vector3 = pad.forward_at(mid_d)
	var side: Vector3 = pad.side_at(mid_d)
	await _shot(mid + forward * 9.0 + side * 4.5 + Vector3.UP * 2.2, mid + Vector3.UP * 0.9, prefix + "_close.png")
	await _shot(mid + side * 6.0 + Vector3.UP * 2.0, mid + Vector3.UP * 0.8, prefix + "_side.png")
	await _shot(mid + side * 22.0 + forward * 6.0 + Vector3.UP * 14.0, mid, prefix + "_far.png")
	# A hit and a death in progress, close up.
	var near: Vector3 = mobs.position_of(ids[1])
	var near_d: float = mobs.progress_of(ids[1])
	_camera.global_position = near + pad.forward_at(near_d) * 3.5 + pad.side_at(near_d) * 1.5 + Vector3.UP * 0.6
	mobs.damage(ids[1], 6.0)
	mobs.damage(ids[3 % count], 100.0)
	await get_tree().create_timer(0.04).timeout
	near = mobs.position_of(ids[1])
	await _shot(near + pad.forward_at(near_d) * 3.5 + pad.side_at(near_d) * 1.5 + Vector3.UP * 0.6, near, prefix + "_hit.png")
	# Leaving with a cheese, at the market.
	var leaked: Array[Vector3] = []
	ctx.bus.on(&"mob.leaked", func(data: Dictionary) -> void: leaked.append(data["pos"]))
	mobs.push(ids[0], -500.0)
	while leaked.is_empty():
		await get_tree().process_frame
	var end: Vector3 = leaked[0]
	_camera.global_position = end + Vector3(-5.0, 2.0, 3.0)
	_camera.look_at(end + Vector3.UP * 1.5)
	await get_tree().create_timer(0.3).timeout
	await _shot(_camera.global_position, end + Vector3.UP * 2.5, prefix + "_leak.png")
	if count > 16:
		var frames := 0
		var start := Time.get_ticks_usec()
		while frames < 120:
			await RenderingServer.frame_post_draw
			frames += 1
		print("[geesten_shot] %d spirits: %.2f ms per frame" % [mobs.alive_count(), (Time.get_ticks_usec() - start) / 1000.0 / frames])
	get_tree().quit(0)


func _shot(from: Vector3, at: Vector3, path: String) -> void:
	_camera.global_position = from
	_camera.look_at(at)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	print("[geesten_shot] saved %s: %s" % [path, error_string(image.save_png(path))])
