extends "res://core/module.gd"
## Prints what a frame of a running match costs and quits: with the lantern also the CPU time
## of syncing the scene, and the GPU time of every pass.
##
##   --with=meet:res://tests/lantaarn_meet_module.gd --beeld=lantaarn (or hoog)
##
## It renders without presenting: a virtual screen holds every frame to its own rate. So
## this is the cost of a frame, not the frame rate of the game.
## Of the CPU times it gives the median and the 10th percentile, because other work on the
## computer makes a mean worthless. It says how busy the computer was; the GPU times suffer
## less from that.

const WARM := 5.0
const FRAMES := 300


func _module_start() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().create_timer(WARM).timeout
	var lantern := get_tree().root.find_child("Toverlantaarn", true, false)
	var frames: Array[float] = []
	var sync_times: Array[float] = []
	var draw_times: Array[float] = []
	var gpu_times: Array[float] = []
	var passes := {}
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	if lantern != null:
		lantern.gpu_times()   # from now on every pass is timed
		lantern.most_time = 0.0   # no dynamic resolution: the lines of the setting, however long it takes
	RenderingServer.render_loop_enabled = false
	for i in FRAMES:
		await get_tree().process_frame
		var began := Time.get_ticks_usec()
		RenderingServer.force_draw(false)
		var took := (Time.get_ticks_usec() - began) / 1000.0
		var gpu_time := RenderingServer.viewport_get_measured_render_time_gpu(view)
		if lantern != null:
			sync_times.append(lantern.sync_time)
			draw_times.append(lantern.draw_time)
			took += lantern.sync_time + lantern.draw_time
			var pass_times: Dictionary = lantern.gpu_times()
			for name: String in pass_times:
				passes[name] = passes.get(name, 0.0) + pass_times[name] / FRAMES
				gpu_time += pass_times[name]
		frames.append(took)
		gpu_times.append(gpu_time)
	print("[meet] busy: ", FileAccess.open("/proc/loadavg", FileAccess.READ).get_line() if OS.get_name() == "Linux" else "?")
	print("[meet] frame: %s; GPU: %s" % [_median(frames), _median(gpu_times)])
	if lantern != null:
		print("[meet] sync: %s; draw: %s" % [_median(sync_times), _median(draw_times)])
		for name: String in passes:
			print("[meet]   %-18s %.3f" % [name, passes[name]])
	get_tree().quit(0)


func _median(times: Array[float]) -> String:
	times.sort()
	return "%.2f ms (10%% under %.2f)" % [times[times.size() / 2], times[times.size() / 10]]
