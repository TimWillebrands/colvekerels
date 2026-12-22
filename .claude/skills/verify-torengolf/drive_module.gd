extends "res://core/module.gd"
## Verification driver for the verify-torengolf skill. Plays a scenario file
## through Godot's real input pipeline (Input.parse_input_event), the same
## path a keyboard and mouse take, and writes evidence: screenshots, state
## snapshots and a log. It only READS services, to record what the game did.
## Never call request_* or setters from here: that would skip the user path.
##
##   --drive=ABS_PATH_TO_SCENARIO   lines of steps, see below
##   --drive-out=ABS_DIR            evidence directory (created)
##
## Scenario steps, one per line, `#` starts a comment:
##   wait SECONDS                 let the game run
##   tap KEY                      press and release a key (W, G, 1, SPACE, TAB, ESC, F3, CTRL, SHIFT,
##                                LEFT, RIGHT, UP, DOWN, ENTER, ...)
##   down KEY / up KEY            hold or let go of a key
##   hold KEY SECONDS             down, wait, up
##   click left|right             press and release a mouse button, where the pointer is (the window
##                                centre until a `point` step moves it)
##   point X Y                    move the pointer to window pixel X, Y (hovers what is there)
##   point web ID                 move the pointer over node ID of the book's growth web, where it is
##                                drawn now (reads the map only to find that spot, like `aim`)
##   mouse left|right down|up     hold or let go of a mouse button
##   wheel up|down                one wheel notch
##   look DX DY                   move the mouse by DX, DY pixels (turns the camera when captured;
##                                0.0025 rad per pixel by default at every window size, so 1257 px
##                                is half a turn; +DY looks down)
##   face X Z                     one mouse motion that turns the kolver toward world point X, Z
##   aim X Y Z                    one mouse motion that puts the crosshair on world point X, Y, Z
##   walkto X Z [SECONDS]         hold W and steer with the mouse until within 0.8 m (default 20 s);
##                                not arriving within 1.5 m fails the run. Walls stop it: give waypoints.
##   shot NAME                    save NAME.png of the window
##   state NAME                   save NAME.json with what the services report (book_open, and
##                                book_choosing: the book offers the class starts; structures:
##                                pieces standing, structure_selected, structure_top_y: the highest
##                                piece's origin, structure_spots: kind@x,y,z of each, >x,y,z for a
##                                zipline's second pole, structure_stretched: how many pieces stand
##                                stretched to close a gap, riding: the
##                                zipline the kolver hangs from or -1, world_joins: how many sockets
##                                not on a piece (the level's spots, a tower's or a house's sides)
##                                have a piece joined flush to them, aim_hit: where the build aim
##                                from the eyes meets the world; build_group: the group the build
##                                bar shows, wheel_open, wheel_group and wheel_hover: the group and
##                                the kind the build wheel points at; view_yaw and view_pitch: where
##                                the kolver looks, in radians; stroke_charge: the wind-up, 0 to 1;
##                                strokes: how many strokes the local player has swung since the
##                                run began; blast_charges)
##   expect NAME KEY OP VALUE     check a key of state NAME (OP: == != > < >= <=, or has: the text
##                                contains VALUE); a miss fails the run.
##                                VALUE "" is the empty string; OTHER.KEY compares with another snapshot.
##   quit                         exit 0 if every expect held, else 1
##
## Prints "[drive] ready" when the match has started, "[drive] PASS" or
## "[drive] FAIL ..." at the end.

const Clock = preload("res://core/clock.gd")
const KEYS := {
	"SPACE": KEY_SPACE, "TAB": KEY_TAB, "ESC": KEY_ESCAPE, "ENTER": KEY_ENTER,
	"CTRL": KEY_CTRL, "SHIFT": KEY_SHIFT, "F3": KEY_F3,
	"LEFT": KEY_LEFT, "RIGHT": KEY_RIGHT, "UP": KEY_UP, "DOWN": KEY_DOWN,
}

var _out := ""
var _log: FileAccess
var _states := {}
var _failures: Array[String] = []
var _pointer: Variant = null  # window pixels; null is the window centre
var _strokes := 0  # strokes the local player has swung since the run began


func _module_setup() -> void:
	ctx.bus.on(&"stroke.swung", func(_data: Dictionary) -> void: _strokes += 1)


func _module_start() -> void:
	var scenario := str(ctx.args.get("drive", ""))
	_out = str(ctx.args.get("drive-out", ""))
	if scenario == "" or _out == "":
		push_error("[drive] needs --drive=SCENARIO and --drive-out=DIR")
		get_tree().quit(4)
		return
	if ctx.headless:
		push_error("[drive] needs a window (run under xvfb-run, not --headless)")
		get_tree().quit(4)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_log = FileAccess.open(_out.path_join("log.txt"), FileAccess.WRITE)
	var file := FileAccess.open(scenario, FileAccess.READ)
	if file == null:
		push_error("[drive] cannot read %s" % scenario)
		get_tree().quit(4)
		return
	var lines := file.get_as_text().split("\n")
	_note("ready: scenario %s, out %s" % [scenario, _out])
	print("[drive] ready")
	await get_tree().create_timer(0.5).timeout
	for raw in lines:
		var line := raw.split("#")[0].strip_edges()
		if line == "":
			continue
		await _step(line)


func _step(line: String) -> void:
	var w := line.split(" ", false)
	_note("> " + line)
	match w[0]:
		"wait":
			await get_tree().create_timer(float(w[1])).timeout
		"tap":
			_key(w[1], true)
			await _frames(3)
			_key(w[1], false)
			await _frames(3)
		"down":
			_key(w[1], true)
			await _frames(2)
		"up":
			_key(w[1], false)
			await _frames(2)
		"hold":
			_key(w[1], true)
			await get_tree().create_timer(float(w[2])).timeout
			_key(w[1], false)
			await _frames(2)
		"click":
			_button(w[1], true)
			await _frames(3)
			_button(w[1], false)
			await _frames(3)
		"mouse":
			_button(w[1], w[2] == "down")
			await _frames(2)
		"wheel":
			var index := MOUSE_BUTTON_WHEEL_UP if w[1] == "up" else MOUSE_BUTTON_WHEEL_DOWN
			for pressed in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = index
				e.pressed = pressed
				Input.parse_input_event(e)
			await _frames(3)
		"point":
			var spot: Variant = _web_spot(w[2]) if w[1] == "web" else Vector2(float(w[1]), float(w[2]))
			if spot == null:
				_failures.append("point: no web node '%s' on screen" % w[2])
				_note("  FAIL no such node on screen")
			else:
				_pointer = spot
				var motion := InputEventMouseMotion.new()
				motion.position = spot
				motion.global_position = spot
				Input.parse_input_event(motion)
				_note("  pointer at %s" % [spot])
				await _frames(3)
		"look":
			var motion := InputEventMouseMotion.new()
			motion.relative = Vector2(float(w[1]), float(w[2]))
			motion.screen_relative = motion.relative
			Input.parse_input_event(motion)
			await _frames(3)
		"face":
			await _face(Vector2(float(w[1]), float(w[2])))
		"aim":
			await _aim_at(Vector3(float(w[1]), float(w[2]), float(w[3])))
		"walkto":
			var target := Vector2(float(w[1]), float(w[2]))
			var limit := Clock.now() + (float(w[3]) if w.size() > 3 else 20.0)
			_key("W", true)
			while Clock.now() < limit:
				var here: Variant = _kolver_xz()
				if here == null or here.distance_to(target) < 0.8:
					break
				await _face(target)
				await get_tree().create_timer(0.1).timeout
			_key("W", false)
			await _frames(5)
			var at: Variant = _kolver_xz()
			if at == null or at.distance_to(target) >= 1.5:
				_failures.append("walkto %s stopped at %s" % [target, at])
				_note("  FAIL stuck at %s" % [at])
			else:
				_note("  arrived at %s" % [at])
		"shot":
			await RenderingServer.frame_post_draw
			var path := _out.path_join(w[1] + ".png")
			var error := get_viewport().get_texture().get_image().save_png(path)
			_note("  saved %s: %s" % [path, error_string(error)])
		"state":
			var state := _snapshot()
			_states[w[1]] = state
			var file := FileAccess.open(_out.path_join(w[1] + ".json"), FileAccess.WRITE)
			file.store_string(JSON.stringify(state, "  "))
			file.close()
			_note("  " + JSON.stringify(state))
		"expect":
			_expect(w)
		"quit":
			var passed := _failures.is_empty()
			_note("PASS" if passed else "FAIL " + "; ".join(_failures))
			print("[drive] PASS" if passed else "[drive] FAIL " + "; ".join(_failures))
			_log.close()
			get_tree().quit(0 if passed else 1)
		_:
			_failures.append("unknown step '%s'" % line)
			_note("  unknown step")


func _key(name: String, pressed: bool) -> void:
	var e := InputEventKey.new()
	var upper := name.to_upper()
	e.physical_keycode = KEYS.get(upper, OS.find_keycode_from_string(upper)) as Key
	e.keycode = e.physical_keycode
	e.pressed = pressed
	Input.parse_input_event(e)


func _button(which: String, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT if which == "right" else MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = _pointer if _pointer != null else Vector2(get_window().size) / 2.0
	e.global_position = e.position
	Input.parse_input_event(e)


## Turns toward a ground point with one real mouse motion. Reads the camera's
## yaw only to compute how far to move the mouse.
func _face(target: Vector2) -> void:
	var kolvers := ctx.service(&"kolvers")
	var here: Variant = _kolver_xz()
	if kolvers == null or here == null:
		return
	var kolver: Object = kolvers.local_kolver()
	var yaw: float = kolver.brain.yaw
	var d: Vector2 = target - here
	var wanted := atan2(-d.x, -d.y)
	var delta := wrapf(wanted - yaw, -PI, PI)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(-delta / float(kolvers.get(&"mouse_sensitivity")), 0.0)
	motion.screen_relative = motion.relative
	Input.parse_input_event(motion)
	await _frames(2)


## Puts the crosshair on a world point with one real mouse motion. Reads the
## aim only to compute how far to move the mouse.
func _aim_at(target: Vector3) -> void:
	var kolvers := ctx.service(&"kolvers")
	var aim: Dictionary = kolvers.local_aim() if kolvers != null else {}
	if aim.is_empty():
		return
	var d: Vector3 = target - (aim["origin"] as Vector3)
	var wanted_yaw := atan2(-d.x, -d.z)
	var wanted_pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var sensitivity := float(kolvers.get(&"mouse_sensitivity"))
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(-wrapf(wanted_yaw - float(aim["yaw"]), -PI, PI), -(wanted_pitch - float(aim["pitch"]))) / sensitivity
	motion.screen_relative = motion.relative
	Input.parse_input_event(motion)
	await _frames(2)


## Where node ID of the visible growth web is drawn, in window pixels.
func _web_spot(id: String) -> Variant:
	for map: Node in get_tree().root.find_children("Web", "Control", true, false):
		var control := map as Control
		if control.is_visible_in_tree() and control.has_method("screen_position"):
			var canvas: Vector2 = control.get_global_transform_with_canvas() * control.screen_position(id)
			return get_viewport().get_final_transform() * canvas
	return null


func _kolver_xz() -> Variant:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return null
	var pos: Variant = kolvers.position_of(ctx.net.local_id())
	return Vector2(pos.x, pos.z) if pos is Vector3 else null


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## What the game reports, read-only. A missing service leaves its keys out.
func _snapshot() -> Dictionary:
	var me := ctx.net.local_id()
	var s := {"mouse_captured": Input.mouse_mode == Input.MOUSE_MODE_CAPTURED}
	for book: Node in get_tree().root.find_children("Boek", "Control", true, false):
		s["book_open"] = (book as Control).is_visible_in_tree()
		s["book_choosing"] = s["book_open"] and book.has_method("is_choosing") and book.is_choosing()
	var waves := ctx.service(&"waves")
	if waves != null:
		s["phase"] = str(waves.phase())
		s["wave"] = waves.wave()
		s["cheeses"] = waves.cheeses()
	var treasury := ctx.service(&"treasury")
	if treasury != null:
		s["coins"] = treasury.coins()
	var towers := ctx.service(&"towers")
	if towers != null:
		s["towers"] = towers.count()
		s["tower_selected"] = towers.selected()
	var structures := ctx.service(&"structures")
	if structures != null:
		s["structures"] = structures.count()
		s["structure_selected"] = structures.selected()
		var top := 0.0
		var spots: Array[String] = []
		var stretched := 0
		for id: int in structures.ids():
			if structures.info(id).get("rek") != null:
				stretched += 1
			var at: Vector3 = (structures.info(id)["xf"] as Transform3D).origin
			top = maxf(top, at.y)
			at = at.snappedf(0.1) + Vector3.ZERO  # no "-0.0"
			var spot := "%s@%.1f,%.1f,%.1f" % [structures.info(id)["kind"], at.x, at.y, at.z]
			var far: Variant = structures.info(id).get("xf2")
			if far is Transform3D:
				spot += ">%.1f,%.1f,%.1f" % [far.origin.x, far.origin.y, far.origin.z]
			spots.append(spot)
		s["structure_top_y"] = snappedf(top, 0.01)
		s["structure_spots"] = " ".join(spots)
		s["structure_stretched"] = stretched
		if structures.has_method("riding"):
			s["riding"] = structures.riding()
		if structures.has_method("sockets"):
			var joins := 0
			for socket: Dictionary in structures.sockets():
				if int(socket["piece"]) < 0 and bool(socket["taken"]):
					joins += 1
			s["world_joins"] = joins
	var menu := ctx.service(&"buildmenu")
	if menu != null:
		var wheel: Dictionary = menu.state()
		s["build_group"] = wheel["group"]
		s["wheel_open"] = wheel["open"]
		s["wheel_group"] = wheel["hover_group"]
		s["wheel_hover"] = wheel["hover"]
	var classes := ctx.service(&"classes")
	if classes != null:
		s["class"] = classes.class_of(me)
	var progress := ctx.service(&"progress")
	if progress != null:
		s["level"] = progress.level(me)
		s["points"] = progress.points(me)
		s["team_points"] = progress.team_points()
		if progress.has_method("web_nodes"):
			s["web_held"] = progress.web_nodes(me).filter(func(n: Dictionary) -> bool: return n["taken"]).size()
	var mobs := ctx.service(&"mobs")
	if mobs != null:
		s["mobs"] = mobs.alive_count()
	var balls := ctx.service(&"balls")
	if balls != null:
		s["balls"] = balls.ball_count()
	var pins := ctx.service(&"pins")
	if pins != null:
		s["pins_standing"] = pins.standing_count()
	var stroke := ctx.service(&"stroke")
	if stroke != null:
		s["stroke"] = str(stroke.current_kind())
		s["stroke_charge"] = snappedf(stroke.charge(), 0.01)
		s["strokes"] = _strokes
	var blast := ctx.service(&"blast")
	if blast != null:
		s["blast_charges"] = snappedf(blast.charges(), 0.01)
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		var pos: Variant = kolvers.position_of(me)
		if pos is Vector3:
			s["kolver_x"] = snappedf(pos.x, 0.01)
			s["kolver_y"] = snappedf(pos.y, 0.01)
			s["kolver_z"] = snappedf(pos.z, 0.01)
		var aim: Dictionary = kolvers.local_aim()
		if not aim.is_empty():
			s["view_yaw"] = snappedf(aim["yaw"], 0.001)
			s["view_pitch"] = snappedf(aim["pitch"], 0.001)
			var from: Vector3 = aim["origin"]
			var hit := get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(from, from + (aim["dir"] as Vector3) * 80.0, 1))
			if not hit.is_empty():
				var at: Vector3 = hit["position"]
				s["aim_hit"] = "%.2f,%.2f,%.2f" % [at.x, at.y, at.z]
	return s


func _expect(w: PackedStringArray) -> void:
	if w.size() < 5:
		_failures.append("bad expect '%s'" % " ".join(w))
		return
	var state: Dictionary = _states.get(w[1], {})
	if not state.has(w[2]):
		_failures.append("%s.%s missing" % [w[1], w[2]])
		_note("  FAIL missing")
		return
	var got: Variant = state[w[2]]
	var want: String = w[4]
	if want == "\"\"":
		want = ""
	elif "." in want and _states.has(want.split(".")[0]):
		# VALUE may name another snapshot's key: start.coins
		var other: Dictionary = _states[want.split(".")[0]]
		want = str(other.get(want.split(".")[1], ""))
	var ok := false
	if got is String or got is bool:
		var a := str(got).to_lower()
		match w[3]:
			"==": ok = a == want.to_lower()
			"!=": ok = a != want.to_lower()
			"has": ok = a.contains(want.to_lower())
	else:
		var a := float(got)
		var b := float(want)
		match w[3]:
			"==": ok = is_equal_approx(a, b)
			"!=": ok = not is_equal_approx(a, b)
			">": ok = a > b
			"<": ok = a < b
			">=": ok = a >= b
			"<=": ok = a <= b
	_note("  %s %s.%s = %s %s %s" % ["ok" if ok else "FAIL", w[1], w[2], got, w[3], want])
	if not ok:
		_failures.append("%s.%s = %s, wanted %s %s" % [w[1], w[2], got, w[3], want])


func _note(text: String) -> void:
	var line := "[%7.2f] %s" % [Time.get_ticks_msec() / 1000.0, text]
	if _log != null:
		_log.store_line(line)
		_log.flush()
	print("[drive] " + line)
