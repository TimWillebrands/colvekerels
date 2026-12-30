extends "res://core/module.gd"
## Prints what a picture of a running match costs and quits: with the lantern also
## what telling it the changes took, and every pass on the card.
##
##   --with=meet:res://tests/lantaarn_meet_module.gd --beeld=lantaarn (or hoog)
##
## It draws without showing: a virtual screen holds every frame to its own rate. So
## this is the cost of the picture, not the frame rate of the game.
## Of the clock it gives the middle frame and the one that a tenth is faster than,
## for other work on the computer makes a mean worth nothing. It says how busy the
## computer was; the times on the card suffer less from that.

const WARM := 5.0
const FRAMES := 300


func _module_start() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().create_timer(WARM).timeout
	var lantern := get_tree().root.find_child("Toverlantaarn", true, false)
	var pictures: Array[float] = []
	var telling: Array[float] = []
	var drawing: Array[float] = []
	var card: Array[float] = []
	var passes := {}
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	if lantern != null:
		lantern.spent()   # from now on the card times every pass by itself
		lantern.most_time = 0.0   # as many lines as the setting has, however long it takes
	RenderingServer.render_loop_enabled = false
	for i in FRAMES:
		await get_tree().process_frame
		var began := Time.get_ticks_usec()
		RenderingServer.force_draw(false)
		var took := (Time.get_ticks_usec() - began) / 1000.0
		var on_card := RenderingServer.viewport_get_measured_render_time_gpu(view)
		if lantern != null:
			telling.append(lantern.telling)
			drawing.append(lantern.drawing)
			took += lantern.telling + lantern.drawing
			var spent: Dictionary = lantern.spent()
			for name: String in spent:
				passes[name] = passes.get(name, 0.0) + spent[name] / FRAMES
				on_card += spent[name]
		pictures.append(took)
		card.append(on_card)
	print("[meet] busy: ", FileAccess.open("/proc/loadavg", FileAccess.READ).get_line() if OS.get_name() == "Linux" else "?")
	print("[meet] a picture: %s; of that on the card %s" % [_middle(pictures), _middle(card)])
	if lantern != null:
		print("[meet] telling: %s; drawing: %s" % [_middle(telling), _middle(drawing)])
		for name: String in passes:
			print("[meet]   %-14s %.3f" % [name, passes[name]])
	get_tree().quit(0)


func _middle(row: Array[float]) -> String:
	row.sort()
	return "%.2f ms (a tenth under %.2f)" % [row[row.size() / 2], row[row.size() / 10]]
