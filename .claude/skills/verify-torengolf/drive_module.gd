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
##   point gilde ID               the same in the guild tree on the book's second leaf
##   point control NAME           move the pointer to the middle of the visible control with that node
##                                name, such as Hoed_theepot (a card on the hat rack) or AnderGezicht
##   mouse left|right down|up     hold or let go of a mouse button
##   wheel up|down                one wheel notch
##   pad BUTTON [down|up]         press and release a controller button, or hold or let go of it: A, B,
##                                X, Y, LB, RB, LT, RT, L3, R3, BACK, START, DUP, DDOWN, DLEFT, DRIGHT.
##                                LT and RT move the trigger's axis in steps, as a finger does
##   stick left|right X Y         put a stick at X, Y (-1 to 1, +Y down) and leave it there; 0 0 lets go
##   look DX DY                   move the mouse by DX, DY pixels (turns the camera when captured;
##                                0.0025 rad per pixel by default at every window size, so 1257 px
##                                is half a turn; +DY looks down)
##   face X Z                     one mouse motion that turns the kolver toward world point X, Z
##   aim X Y Z                    one mouse motion that puts the crosshair on world point X, Y, Z
##   aim mob                      the same, on the spirit nearest to the kolver
##   walkto X Z [SECONDS]         hold W and steer with the mouse, let go in time to stop there, and step
##                                again if it stopped short or went past; ends at rest, as a rule within
##                                0.3 m (it may then look back at X, Z: `face` next). Not at rest within
##                                0.8 m by the time limit (default 20 s) fails the run. Walls stop it:
##                                give waypoints.
##   surf KEY [SECONDS]           ride a glijbaan face the way a surfer does: KEY is the strafe key
##                                toward the ridge (A or D). Feathers it, and the other one when the
##                                line throws the kolver up, to hold the feet about 1 m below the
##                                ridge, and turns the view with the way the kolver moves so the
##                                strafe takes hold; ends when it has been off the faces for
##                                0.25 s, or after SECONDS (default 10). Step onto the face first.
##   shot NAME                    save NAME.png of the window
##   state NAME                   save NAME.json with what the services report (book_open, and
##                                book_choosing: the book offers the class starts; structures:
##                                pieces standing, structure_selected, structure_top_y: the highest
##                                piece's origin, structure_spots: kind@x,y,z of each, >x,y,z for a
##                                zipline's second pole, structure_stretched: how many pieces stand
##                                stretched to close a gap or drawn out, structure_spans:
##                                kind:LENGTH>x,y,z of each of those (the line between its two
##                                sockets, and where its far socket is), ghost_step (0: not
##                                building, 1, or 2: the second click is next), ghost_ok,
##                                ghost_reason, ghost_cost, ghost_length, ghost_joins, ghost_turn
##                                (degrees the far face of a drawn piece is turned: it heads off
##                                half as far) and ghost_end (x,y,z of its far socket): what the
##                                piece in hand shows now, riding: the
##                                zipline the kolver hangs from or -1, world_joins: how many sockets
##                                not on a piece (the level's spots, a tower's or a house's sides)
##                                have a piece joined flush to them, aim_hit: where the build aim
##                                from the eyes meets the world; build_group: the group of the kind
##                                taken up last, wheel_open, wheel_group and wheel_hover: the group and
##                                the kind the build wheel points at; view_yaw and view_pitch: where
##                                the kolver looks, in radians; stroke_charge: the wind-up, 0 to 1;
##                                strokes: how many strokes the local player has swung since the
##                                run began; blast_charges; kolver_speed: m/s; kolver_ground:
##                                floor, ramp (a face too steep to stand on: surfing) or air;
##                                on the proefbaan ruleset range_sources: the spirit sources
##                                run, range_top_speed, range_jump_height and range_jump_length:
##                                the meter, range_damage and range_hits: what the dummies'
##                                boards count together);
##                                stroke_cooldown: seconds until the next stroke, strokes_denied:
##                                tries that came too soon, view_zoom: 1 is the plain view,
##                                ball_heat and ball_rolled: of the hottest and the farthest ball
##                                in play, impacts: explosions of a stroke, direct_hits, last_hit,
##                                best_hit (damage), last_hit_flown, last_hit_rolled (metres);
##                                rack_open: the hat rack is open, hat: the id of the hat the local
##                                player wears or "", face: the number of their face, 0 for none);
##                                doll_taken: how many nodes of the web the local kolver's doll shows,
##                                doll_parts: its parts in sight that need not be, comma-separated)
##   expect NAME KEY OP VALUE     check a key of state NAME (OP: == != > < >= <=, or has: the text
##                                contains VALUE); a miss fails the run.
##                                VALUE "" is the empty string; OTHER.KEY compares with another snapshot.
##   until KEY OP VALUE [SECONDS] let the game run until a key of the snapshot holds, as in expect
##                                (default 20 s); not holding by then fails the run. Times a `state`
##                                to a moment in a ride: `until kolver_ground == ramp 5`.
##   (veldtocht: a campaign adds campaign_at: hub or the chapter's id, campaign_won: the chapters
##   won, campaign_to: where the countdown leads, "hub", a chapter or "", campaign_seconds,
##   campaign_gates: id=state of each, campaign_story: the story sheet is in sight; and ruleset)
##   (map_open: the map table's screen is in sight; towers_hungry and
##   towers_load: towers with nothing left, and the shots all of them hold;
##   guild_bought, guild_available and guild_closed: the ids of the guild's nodes that
##   are bought, can be bought now, and fell to another of their choice, comma-separated;
##   mind: what the player's mind is in ("Uittreding", "Vlieger") or "", mind_shots and
##   mind_left: what it may still throw and the seconds it has, mind_panel: its panel is in
##   sight; camera_y and camera_pitch (degrees; below 0 looks down): where the view is now;
##   ascent_taught and ascent_rest: whether the arc stroke takes the mind along, and the
##   seconds it still rests; plane_speed, plane_y, plane_crashes and plane_damage (by
##   crashes), sling_wait: the longest that a sling still winds back; pushed: how often a
##   hit pushed the local kolver, pushed_by: the source of the last push;
##   nests: how many still stand in an attack, heart_open; agenda: the id of
##   the point the agenda is at, "" when there is none, agenda_have)
##   quit                         exit 0 if every expect held, else 1
##
## A scenario goes on when the game travels to another ruleset (ctx.travel):
## the driver of the next match takes up where this one was. An `until` that
## was waiting then waits on there; any other step that was cut off is over.
##
## With --drive-tekent=foto (drive.slarp gives it with its fixed step) nothing is
## drawn until a shot is near, then now and then to let smoke, fog and light
## grow as they would, and as often as it takes for the shot itself. The game
## in between takes only the time it needs to compute, many times less than it
## lasts. --drive-tekent=alles draws and shows every frame.
##
## Prints "[drive] ready" when the match has started, "[drive] PASS" or
## "[drive] FAIL ..." at the end.

signal _before_draw

const Clock = preload("res://core/clock.gd")
const Pad = preload("res://core/pad.gd")
const KEYS := {
	"SPACE": KEY_SPACE, "TAB": KEY_TAB, "ESC": KEY_ESCAPE, "ENTER": KEY_ENTER,
	"CTRL": KEY_CTRL, "SHIFT": KEY_SHIFT, "F3": KEY_F3,
	"LEFT": KEY_LEFT, "RIGHT": KEY_RIGHT, "UP": KEY_UP, "DOWN": KEY_DOWN,
}
const PAD := {
	"A": JOY_BUTTON_A, "B": JOY_BUTTON_B, "X": JOY_BUTTON_X, "Y": JOY_BUTTON_Y,
	"LB": JOY_BUTTON_LEFT_SHOULDER, "RB": JOY_BUTTON_RIGHT_SHOULDER,
	"L3": JOY_BUTTON_LEFT_STICK, "R3": JOY_BUTTON_RIGHT_STICK,
	"BACK": JOY_BUTTON_BACK, "START": JOY_BUTTON_START,
	"DUP": JOY_BUTTON_DPAD_UP, "DDOWN": JOY_BUTTON_DPAD_DOWN,
	"DLEFT": JOY_BUTTON_DPAD_LEFT, "DRIGHT": JOY_BUTTON_DPAD_RIGHT,
}
## The particles take a step once in this many seconds, which is the step they have themselves.
const PUFF_STEP := 1.0 / 30.0
## A shot is drawn this many times over: the fog, the bounced light and the shadows of one picture
## are made of several.
const DRAW_SHOT := 32
## `walkto` stops this many metres from its target, or nearer.
const WALK_GOAL := 0.3
## `walkto` has arrived when something stops the kolver within this many metres of the target.
const WALK_WITHIN := 0.8
## After this many tries at WALK_GOAL, `walkto` settles for WALK_WITHIN.
const WALK_STEPS := 5
## `walkto` steers up to this many metres from the target; from there it walks straight on.
const WALK_STEER := 1.5
## Metres per second under which the kolver is at rest.
const WALK_REST := 0.05
## `surf` holds the feet this many metres below the ridge (a face is 2.5 m high).
const SURF_DEPTH := 1.0
## `surf` steers away from the ridge once the feet are about to be less than this many metres below it.
const SURF_SHALLOW := 0.5
## `surf` turns the view this many radians further toward the key it holds than square to the strafe:
## the strafe then brakes a little and always takes hold, even with the view a tick behind.
const SURF_TURN_IN := 0.15
## `surf` acts on the depth this many seconds ahead, at the rate it changes now.
const SURF_LEAD := 0.25
## `surf` presses a key once the depth is SURF_BAND past its limit, and lets go SURF_BAND within it.
const SURF_BAND := 0.1
## `surf` keeps the key down or up at least this many ticks: a key press takes a frame to arrive.
const SURF_HOLD_TICKS := 3

var _out := ""
var _log: FileAccess
var _states := {}
var _failures: Array[String] = []
var _pointer: Variant = null  # window pixels; null is the window centre
var _strokes := 0  # strokes the local player has swung since the run began
var _skips := false  # draws only for the shots
var _clouds := {}  # instance id of every GPUParticles3D -> true
var _puffed_at := 0.0  # the time of the game at which the particles took their last step
var _saving := {}  # path of a picture -> the thread that writes it
var _moved_frame := -1  # the last frame in which all nodes have moved

# WAPENS: direct hits of struck balls, impacts and refused strokes since the run began
var _denied := 0
var _impacts := 0
var _direct_hits := 0
var _best_hit := 0.0
var _crashes := 0
var _plane_damage := 0.0
var _pushed := 0
var _pushed_by := ""
var _last_hit := 0.0
var _last_flown := 0.0
var _last_rolled := 0.0


func _module_setup() -> void:
	ctx.bus.on(&"stroke.swung", func(_data: Dictionary) -> void: _strokes += 1)
	# WAPENS
	ctx.bus.on(&"stroke.denied", func(_data: Dictionary) -> void: _denied += 1)
	ctx.bus.on(&"mob.impact", func(_data: Dictionary) -> void: _impacts += 1)
	ctx.bus.on(&"mob.struck", _on_direct_hit)
	ctx.bus.on(&"plane.crashed", func(_data: Dictionary) -> void: _crashes += 1)
	ctx.bus.on(&"mob.hit", func(data: Dictionary) -> void:
		if str(data.get("source", "")) == "vlieger":
			_plane_damage += float(data["amount"]))
	ctx.bus.on(&"kolver.pushed", func(data: Dictionary) -> void:
		if data["peer"] == ctx.net.local_id():
			_pushed += 1
			_pushed_by = str(data["source"]))


func _on_direct_hit(data: Dictionary) -> void:
	_direct_hits += 1
	_last_hit = data["amount"]
	_best_hit = maxf(_best_hit, _last_hit)
	_last_flown = data["flown"]
	_last_rolled = data["rolled"]


func _module_start() -> void:
	var scenario := str(ctx.args.get("drive", ""))
	_out = str(ctx.args.get("drive-out", ""))
	if scenario == "" or _out == "":
		push_error("[drive] needs --drive=SCENARIO and --drive-out=DIR")
		get_tree().quit(4)
		return
	if ctx.headless:
		push_error("[drive] needs a window (run it with drive.slarp, not --headless)")
		get_tree().quit(4)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	var before: Dictionary = ctx.session.get_or_add("drive", {})
	var log_path := _out.path_join("log.txt")
	_log = FileAccess.open(log_path, FileAccess.WRITE if before.is_empty() else FileAccess.READ_WRITE)
	_log.seek_end()
	var file := FileAccess.open(scenario, FileAccess.READ)
	if file == null:
		push_error("[drive] cannot read %s" % scenario)
		get_tree().quit(4)
		return
	var lines := file.get_as_text().split("\n")
	var first := 0
	_skips = str(ctx.args.get("drive-tekent", "")) == "foto"
	RenderingServer.render_loop_enabled = not _skips
	RenderingServer.viewport_set_active(get_window().get_viewport_rid(), not _skips)
	if _skips:
		get_tree().node_added.connect(_know_cloud)
		for cloud in get_tree().root.find_children("*", "GPUParticles3D", true, false):
			_know_cloud(cloud)
	process_priority = 20000  # after all that moves, and so after the camera
	if before.is_empty():
		_note("ready: scenario %s, out %s" % [scenario, _out])
		print("[drive] ready")
		await get_tree().create_timer(0.5).timeout
	else:
		_states = before["states"]
		_failures = before["failures"]
		first = int(before["at"])
		if not lines[first].strip_edges().begins_with("until"):
			first += 1
		_note("travelled to %s" % ctx.ruleset)
	before.merge({"states": _states, "failures": _failures}, true)
	for index in range(first, lines.size()):
		before["at"] = index
		var line := lines[index].split("#")[0].strip_edges()
		if line == "":
			continue
		await _step(line)


func _process(_delta: float) -> void:
	var now := Clock.now()
	if _skips and now - _puffed_at >= PUFF_STEP - 0.001:
		_puff(now - _puffed_at)
		_puffed_at = now
	_moved_frame = Engine.get_process_frames()


func _know_cloud(node: Node) -> void:
	if node is GPUParticles3D:
		_clouds[node.get_instance_id()] = true


## Lets smoke, sparks and mist go on for `seconds` without a picture.
func _puff(seconds: float) -> void:
	for id: int in _clouds.keys():
		var cloud := instance_from_id(id) as GPUParticles3D
		if cloud == null:
			_clouds.erase(id)
		elif cloud.is_visible_in_tree():
			RenderingServer.particles_request_process(cloud.get_base())
	RenderingServer.force_draw(false, seconds)


## Waits for the place in this frame where Godot would draw it, so a shot takes no time: nodes,
## then timers and tweens, then what was put off until they were done.
func _until_draw() -> void:
	if _moved_frame != Engine.get_process_frames():
		await get_tree().create_timer(0.0).timeout
	_before_draw.emit.call_deferred()
	await _before_draw


## Draws the window for a shot. The rest of the time it sleeps: Godot keeps drawing while anything
## waits to be loaded, render loop or not.
func _draw_window() -> void:
	var window := get_window().get_viewport_rid()
	RenderingServer.viewport_set_active(window, true)
	for i in DRAW_SHOT:
		RenderingServer.force_draw(false, 0.0)
	RenderingServer.viewport_set_active(window, false)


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
		"pad":
			if w.size() < 3 or w[2] == "down":
				await _pad(w[1], true)
			if w.size() < 3 or w[2] == "up":
				await _pad(w[1], false)
		"stick":
			var left := w[1] == "left"
			_axis(JOY_AXIS_LEFT_X if left else JOY_AXIS_RIGHT_X, float(w[2]))
			_axis(JOY_AXIS_LEFT_Y if left else JOY_AXIS_RIGHT_Y, float(w[3]))
			await _frames(3)
		"point":
			var spot: Variant
			match w[1]:
				"web": spot = _web_spot(w[2])
				"gilde": spot = _web_spot(w[2], "Boom")
				"control": spot = _control_spot(w[2])
				_: spot = Vector2(float(w[1]), float(w[2]))
			if spot == null:
				_failures.append("point: no %s '%s' on screen" % [w[1], w[2]])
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
			if w[1] == "mob":
				await _aim_at(_nearest_mob())
			else:
				await _aim_at(Vector3(float(w[1]), float(w[2]), float(w[3])))
		"walkto":
			await _walk_to(Vector2(float(w[1]), float(w[2])), float(w[3]) if w.size() > 3 else 20.0)
		"surf":
			await _surf(w[1], float(w[2]) if w.size() > 2 else 10.0)
		"shot":
			if _skips:
				await _until_draw()
				_draw_window()
			else:
				await RenderingServer.frame_post_draw
			var path := _out.path_join(w[1] + ".png")
			var picture := get_viewport().get_texture().get_image()
			# Packing a picture takes as long as playing seven seconds.
			var saving := Thread.new()
			# A lambda keeps the picture; picture.save_png.bind() would not.
			saving.start(func() -> Error: return picture.save_png(path))
			_saving[path] = saving
			_note("  saved " + path)
		"state":
			var state := _snapshot()
			_states[w[1]] = state
			var file := FileAccess.open(_out.path_join(w[1] + ".json"), FileAccess.WRITE)
			file.store_string(JSON.stringify(state, "  "))
			file.close()
			_note("  " + JSON.stringify(state))
		"expect":
			_expect(w)
		"until":
			var limit := Clock.now() + (float(w[4]) if w.size() > 4 else 20.0)
			var held := false
			while not held and Clock.now() < limit:
				await get_tree().physics_frame
				held = _holds(_snapshot().get(w[1]), w[2], w[3])
			if held:
				_note("  held")
			else:
				_failures.append("until %s never held" % " ".join(w.slice(1)))
				_note("  FAIL never held")
		"quit":
			_wait_for_pictures()
			var passed := _failures.is_empty()
			_note("PASS" if passed else "FAIL " + "; ".join(_failures))
			print("[drive] PASS" if passed else "[drive] FAIL " + "; ".join(_failures))
			_log.close()
			get_tree().quit(0 if passed else 1)
		_:
			_failures.append("unknown step '%s'" % line)
			_note("  unknown step")


func _exit_tree() -> void:
	_wait_for_pictures()


func _wait_for_pictures() -> void:
	for path: String in _saving:
		var error: Error = (_saving[path] as Thread).wait_to_finish()
		if error != OK:
			_failures.append("%s: %s" % [path, error_string(error)])
	_saving.clear()


func _key(name: String, pressed: bool) -> void:
	var e := InputEventKey.new()
	var upper := name.to_upper()
	e.physical_keycode = KEYS.get(upper, OS.find_keycode_from_string(upper)) as Key
	e.keycode = e.physical_keycode
	e.pressed = pressed
	Input.parse_input_event(e)


func _pad(name: String, pressed: bool) -> void:
	var upper := name.to_upper()
	if upper in ["LT", "RT"]:
		for part: float in [0.3, 0.6, 0.8, 1.0]:
			_axis(JOY_AXIS_TRIGGER_LEFT if upper == "LT" else JOY_AXIS_TRIGGER_RIGHT, part if pressed else 1.0 - part)
			await _frames(1)
	else:
		var e := InputEventJoypadButton.new()
		e.button_index = PAD[upper]
		e.pressed = pressed
		Input.parse_input_event(e)
	await _frames(3)


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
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


## Walks to `target` with W and the mouse and stops there. Lets go of W when
## the way the kolver still slides (_stopping_way) covers what is left, waits
## until it is at rest, and steps again when that was not near enough: a slow
## frame lands the key late. Reads place and speed only to time the key.
func _walk_to(target: Vector2, seconds: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	var kolver: Object = kolvers.local_kolver() if kolvers != null else null
	if kolver == null:
		_failures.append("walkto %s: no kolver" % target)
		return
	var limit := Clock.now() + seconds
	var walking := false
	var blocked := false  # near the target, and something stands in the way
	var steps := 0
	var gap := INF
	var nearest := INF
	var nearer_at := Clock.now()  # when it last came nearer
	while true:
		gap = (_kolver_xz() as Vector2).distance_to(target)
		var speed := (kolver.velocity as Vector3).length()
		if gap < nearest - 0.02:
			nearest = gap
			nearer_at = Clock.now()
		var late := Clock.now() >= limit
		if walking and gap < WALK_WITHIN and Clock.now() - nearer_at > 0.5:
			blocked = true
		if walking and (late or blocked or gap <= _stopping_way(kolver, speed)):
			_key("W", false)
			walking = false
			await _frames(2)
		elif not walking and speed < WALK_REST:
			if gap <= WALK_GOAL or late or blocked or (gap < WALK_WITHIN and steps >= WALK_STEPS):
				break
			steps += 1
			await _face(target)
			_key("W", true)
			walking = true
			nearest = gap
			nearer_at = Clock.now()
		elif not walking and Clock.now() >= limit + 2.0:
			break
		if walking and gap > WALK_STEER:
			await _face(target)
		else:
			await get_tree().physics_frame
	if gap > WALK_WITHIN:
		_failures.append("walkto %s stopped at %s" % [target, _kolver_xz()])
		_note("  FAIL stuck at %s" % [_kolver_xz()])
	else:
		_note("  arrived at %s" % [_kolver_xz()])


## Metres a kolver at `speed` still goes once W is let go: a frame for the key
## to land, then the ground's friction, which bites at stop_speed at least.
func _stopping_way(kolver: Object, speed: float) -> float:
	var friction: float = kolver.config.friction
	var slow := minf(speed, kolver.config.stop_speed)
	var way := speed * get_process_delta_time() + (speed - slow) / friction
	return way + slow * slow / (2.0 * friction * maxf(kolver.config.stop_speed, 0.01))


## Puts the crosshair on a world point with one real mouse motion. Reads the
## aim only to compute how far to move the mouse.
## The middle of the spirit nearest to the kolver; straight ahead when none lives.
func _nearest_mob() -> Vector3:
	var mobs := ctx.service(&"mobs")
	var kolvers := ctx.service(&"kolvers")
	var from: Vector3 = kolvers.position_of(ctx.net.local_id())
	var best := from + Vector3.FORWARD * 10.0
	var near := INF
	for id: int in mobs.ids():
		var at: Variant = mobs.position_of(id)
		if at is Vector3 and from.distance_to(at) < near:
			near = from.distance_to(at)
			best = at
	return best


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


## Feathers the strafe keys the way a surfer holds a line on a face: `key`,
## toward the ridge, while the feet are, or are about to be, more than
## SURF_DEPTH below it, and the other one while they are about to be less than
## SURF_SHALLOW below it: a joint that levels out or bends throws the kolver up
## the face. Turns the view with one mouse motion a tick so the strafe, slid
## onto the face, points along it across the way the kolver moves (and
## SURF_TURN_IN further): air strafing only takes hold square to the motion. Ends when the kolver has been off the faces for a quarter second.
## Reads the velocity, the face's normal, the yaw and the height of the faces
## beside the kolver only to decide the key and how far to move the mouse.
func _surf(key: String, seconds: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	var kolver: Object = kolvers.local_kolver() if kolvers != null else null
	if kolver == null:
		return
	var left := key.to_upper() == "A"
	var sensitivity := float(kolvers.get(&"mouse_sensitivity"))
	var limit := Clock.now() + seconds
	var off := 0
	var on_ticks := 0
	var fastest := 0.0
	var other := "D" if left else "A"
	var steer := 0  # 1: toward the ridge, -1: away from it, 0: neither key
	var held := 0
	var last_depth := NAN
	var sinking := 0.0  # metres a second the feet go down from the ridge, smoothed
	# The view as the mouse motions sent so far leave it: a motion takes a
	# frame to arrive, and a tick may come before it.
	var yaw := float(kolver.brain.yaw)
	while Clock.now() < limit:
		await get_tree().physics_frame
		var ramp: bool = kolver.floor_type == kolver.FloorType.RAMP
		off = 0 if ramp else off + 1
		if on_ticks > 0 and off > Engine.physics_ticks_per_second / 4:
			break
		var velocity: Vector3 = kolver.velocity
		if not ramp or Vector2(velocity.x, velocity.z).length() < 1.0:
			last_depth = NAN
			continue
		on_ticks += 1
		fastest = maxf(fastest, velocity.length())
		var normal: Vector3 = kolver.ground_normal
		var depth := _below_ridge(kolver.global_position, -Vector3(normal.x, 0.0, normal.z).normalized())
		if not is_nan(last_depth):
			sinking = lerpf(sinking, (depth - last_depth) * Engine.physics_ticks_per_second, 0.5)
		last_depth = depth
		var coming := depth + sinking * SURF_LEAD
		held += 1
		var want := 0
		if coming > SURF_DEPTH + (-SURF_BAND if steer == 1 else SURF_BAND):
			want = 1
		elif coming < SURF_SHALLOW + (SURF_BAND if steer == -1 else -SURF_BAND):
			want = -1
		if want != steer and held >= SURF_HOLD_TICKS:
			if steer != 0:
				_key(key if steer == 1 else other, false)
			if want != 0:
				_key(key if want == 1 else other, true)
			steer = want
			held = 0
		var uphill := normal.cross(velocity).normalized()
		if uphill.y < 0.0:
			uphill = -uphill
		var strafe := uphill - normal * (uphill.y / normal.y)  # level, slides onto the face as `uphill`
		var ahead := Vector3(-strafe.z, 0.0, strafe.x) if left else Vector3(strafe.z, 0.0, -strafe.x)
		var turn := wrapf(atan2(-ahead.x, -ahead.z) + (SURF_TURN_IN if left != (steer == -1) else -SURF_TURN_IN) - yaw, -PI, PI)
		yaw += turn
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(-turn / sensitivity, 0.0)
		motion.screen_relative = motion.relative
		Input.parse_input_event(motion)
	if steer != 0:
		_key(key if steer == 1 else other, false)
	_note("  left the faces at %s after %.2f s on them, at most %.2f m/s" % [
		_kolver_xz(), float(on_ticks) / Engine.physics_ticks_per_second, fastest])
	await _frames(2)


## How far `feet` lie below the top of the face they are on: the highest
## point of the faces found going `uphill` (level, toward the ridge) from them.
func _below_ridge(feet: Vector3, uphill: Vector3) -> float:
	var top := -INF
	var top_at := 0.0
	for step in 40:
		var y := _face_height(feet + uphill * 0.1 * step)
		if is_nan(y) or y < top - 0.05:
			break
		if y > top:
			top = y
			top_at = 0.1 * step
	for step in range(-5, 6):
		var y := _face_height(feet + uphill * (top_at + 0.02 * step))
		if not is_nan(y):
			top = maxf(top, y)
	return top - feet.y


## The height of the world under `at`, NAN for nothing within 4 m.
func _face_height(at: Vector3) -> float:
	var hit := ctx.physics.ray(at + Vector3.UP * 4.0, at + Vector3.DOWN * 4.0)
	return (hit["position"] as Vector3).y if not hit.is_empty() else NAN


## Where node ID of the visible growth web is drawn, in window pixels.
func _web_spot(id: String, chart := "Web") -> Variant:
	for map: Node in get_tree().root.find_children(chart, "Control", true, false):
		var control := map as Control
		if control.is_visible_in_tree() and control.has_method("screen_position"):
			var canvas: Vector2 = control.get_global_transform_with_canvas() * control.screen_position(id)
			return get_viewport().get_final_transform() * canvas
	return null


## The middle of the visible control named `node_name`, in window pixels.
func _control_spot(node_name: String) -> Variant:
	for node: Node in get_tree().root.find_children(node_name, "Control", true, false):
		var control := node as Control
		if control.is_visible_in_tree():
			var canvas: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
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
	for rack: Node in get_tree().root.find_children("Kapstok", "Control", true, false):
		s["rack_open"] = (rack as Control).is_visible_in_tree()
	var hats := ctx.service(&"hats")
	s["hat"] = hats.hat_of(me) if hats != null else ""
	s["face"] = hats.face_of(me) if hats != null else 0
	s["pad_active"] = Pad.active  # the signs of the keys are a controller's
	# --- veldtocht: the campaign ---
	s["ruleset"] = ctx.ruleset.get_file().get_basename()
	var campaign := ctx.service(&"campaign")
	if campaign != null:
		var going: Dictionary = campaign.countdown()
		s["campaign_at"] = "hub" if campaign.in_hub() else str(campaign.current().get("id", ""))
		s["campaign_to"] = "" if going.is_empty() else ("hub" if going["to"] == "" else str(going["to"]))
		s["campaign_seconds"] = snappedf(going.get("seconds", 0.0), 0.1)
		var gates: Array = campaign.chapters().map(func(c: Dictionary) -> String: return "%s=%s" % [c["id"], c["state"]])
		s["campaign_gates"] = " ".join(gates)
		s["campaign_won"] = " ".join(campaign.chapters().filter(func(c: Dictionary) -> bool: return c["state"] == "won").map(func(c: Dictionary) -> String: return c["id"]))
		for sheet: Node in get_tree().root.find_children("Verhaal", "Control", true, false):
			s["campaign_story"] = (sheet as Control).is_visible_in_tree() and (sheet as Control).modulate.a > 0.5
	# --- end of veldtocht ---
	var waves := ctx.service(&"waves")
	if waves != null:
		s["phase"] = str(waves.phase())
		s["wave"] = waves.wave()
		s["lives"] = waves.lives()
	var treasury := ctx.service(&"treasury")
	if treasury != null:
		s["coins"] = treasury.coins()
	var towers := ctx.service(&"towers")
	if towers != null:
		s["towers"] = towers.count()
		s["tower_selected"] = towers.selected()
		if towers.has_method("hungry"):
			s["towers_hungry"] = towers.hungry().size()
			var full := 0.0
			for id: int in towers.ids():
				full += float(towers.info(id).get("load", 0.0))
			s["towers_load"] = snappedf(full, 0.1)
	if waves != null and waves.has_method("targets"):
		s["nests"] = waves.targets().filter(func(nest: Dictionary) -> bool: return not nest["down"] and not nest["heart"]).size()
		s["heart_open"] = waves.targets().any(func(nest: Dictionary) -> bool: return nest["heart"] and nest["open"])
	var agenda := ctx.service(&"agenda")
	if agenda != null:
		s["agenda"] = str(agenda.now().get("id", ""))
		s["agenda_have"] = int(agenda.now().get("have", 0))
	for map: Node in get_tree().root.find_children("Kaartscherm", "Control", true, false):
		s["map_open"] = (map as Control).is_visible_in_tree()
	var structures := ctx.service(&"structures")
	if structures != null:
		s["structures"] = structures.count()
		s["structure_selected"] = structures.selected()
		var top := 0.0
		var spots: Array[String] = []
		var stretched := 0
		var spans: Array[String] = []
		for id: int in structures.ids():
			var rek: Variant = structures.info(id).get("rek")
			if rek != null:
				stretched += 1
				var own: Array = structures.sockets().filter(func(socket: Dictionary) -> bool: return socket["piece"] == id)
				if own.size() > maxi(rek["a"], rek["b"]):
					var from: Vector3 = (own[rek["a"]]["xf"] as Transform3D).origin
					var to: Vector3 = ((own[rek["b"]]["xf"] as Transform3D).origin).snappedf(0.1) + Vector3.ZERO
					spans.append("%s:%.1f>%.1f,%.1f,%.1f" % [structures.info(id)["kind"], from.distance_to(to), to.x, to.y, to.z])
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
		s["structure_spans"] = " ".join(spans)
		var ghost: Dictionary = structures.placing() if structures.has_method("placing") else {}
		s["ghost_step"] = int(ghost.get("step", 0))
		s["ghost_ok"] = bool(ghost.get("ok", false))
		s["ghost_reason"] = str(ghost.get("reason", ""))
		s["ghost_cost"] = int(ghost.get("cost", 0))
		s["ghost_length"] = snappedf(float(ghost.get("length", 0.0)), 0.01)
		s["ghost_joins"] = int(ghost.get("joins", 0))
		s["ghost_turn"] = snappedf(float(ghost.get("turn", 0.0)), 0.01) + 0.0
		var ghost_end: Variant = ghost.get("end")
		s["ghost_end"] = "%.1f,%.1f,%.1f" % [ghost_end.x, ghost_end.y, ghost_end.z] if ghost_end is Vector3 else ""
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
		if progress.has_method("team_nodes"):
			var guild: Array = progress.team_nodes()
			for key: String in ["bought", "available", "closed"]:
				s["guild_" + key] = ",".join(guild.filter(func(n: Dictionary) -> bool: return n[key]).map(func(n: Dictionary) -> String: return n["id"]))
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
	# WAPENS: the strokes' cooldown, the view's zoom, the balls and what they did.
	if stroke != null and stroke.has_method("cooldown"):
		s["stroke_cooldown"] = snappedf(stroke.cooldown()["left"], 0.01)
	s["strokes_denied"] = _denied
	s["impacts"] = _impacts
	s["best_hit"] = snappedf(_best_hit, 0.1)
	s["last_hit"] = snappedf(_last_hit, 0.1)
	s["last_hit_flown"] = snappedf(_last_flown, 0.1)
	s["last_hit_rolled"] = snappedf(_last_rolled, 0.1)
	s["direct_hits"] = _direct_hits
	if balls != null and balls.has_method("ball_heat"):
		var hottest := 0.0
		var rolled := 0.0
		for id: int in balls.ball_ids():
			hottest = maxf(hottest, balls.ball_heat(id))
			rolled = maxf(rolled, balls.ball_rolled(id))
		s["ball_heat"] = snappedf(hottest, 0.01)
		s["ball_rolled"] = snappedf(rolled, 0.1)
	var watcher := ctx.service(&"kolvers")
	if watcher != null and watcher.has_method("local_zoom"):
		s["view_zoom"] = snappedf(watcher.local_zoom(), 0.01)
	# end WAPENS
	# A mind out of its body (modules/uittreding, modules/vlieger), and pushes (modules/stoot).
	if watcher != null and watcher.has_method("mind_board"):
		var board: Dictionary = watcher.mind_board()
		s["mind"] = str(board.get("title", ""))
		s["mind_shots"] = int(board.get("shots", 0))
		s["mind_left"] = snappedf(float(board.get("left", 0.0)), 0.1)
	for panel: Node in get_tree().root.find_children("Geestblad", "Control", true, false):
		s["mind_panel"] = (panel as Control).is_visible_in_tree()
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		s["camera_y"] = snappedf(camera.global_position.y, 0.1)
		s["camera_pitch"] = snappedf(rad_to_deg(camera.global_rotation.x), 0.1)
	var ascent := ctx.service(&"ascent")
	if ascent != null:
		s["ascent_taught"] = ascent.state()["taught"]
		s["ascent_rest"] = snappedf(ascent.state()["left"], 0.1)
	var planes := ctx.service(&"planes")
	if planes != null:
		var plane: Dictionary = planes.state()
		s["plane_speed"] = snappedf(float(plane.get("speed", 0.0)), 0.1)
		s["plane_y"] = snappedf((plane["pos"] as Vector3).y, 0.1) if not plane.is_empty() else 0.0
		s["plane_damage"] = snappedf(_plane_damage, 0.1)
		s["plane_crashes"] = _crashes
		s["sling_wait"] = 0.0
		for id: int in (towers.ids() if towers != null else []):
			s["sling_wait"] = maxf(s["sling_wait"], snappedf(planes.wait(id), 0.1))
	s["pushed"] = _pushed
	s["pushed_by"] = _pushed_by
	var blast := ctx.service(&"blast")
	if blast != null:
		s["blast_charges"] = snappedf(blast.charges(), 0.01)
	var keeper := ctx.service(&"range")
	if keeper != null:
		s["range_sources"] = keeper.sources_running()
		var meter: Dictionary = keeper.meter()
		s["range_top_speed"] = snappedf(meter["top"], 0.01)
		s["range_jump_height"] = snappedf(meter["jump_height"], 0.01)
		s["range_jump_length"] = snappedf(meter["jump_length"], 0.01)
		var damage := 0.0
		var hits := 0
		for post: Dictionary in keeper.posts():
			damage += float(post["total"])
			hits += int(post["hits"])
		s["range_damage"] = snappedf(damage, 0.01)
		s["range_hits"] = hits
	var kolvers := ctx.service(&"kolvers")
	var body := (kolvers.local_kolver() as Node3D) if kolvers != null else null
	var doll := body.get_node_or_null(^"Rig/Lijf/Figuur") if body != null else null
	if doll != null and doll.has_method(&"look"):
		var look: Dictionary = doll.call(&"look")
		s["doll_taken"] = int(look["taken"])
		s["doll_parts"] = ",".join(look["parts"])
	if kolvers != null:
		var pos: Variant = kolvers.position_of(me)
		if pos is Vector3:
			s["kolver_x"] = snappedf(pos.x, 0.01)
			s["kolver_y"] = snappedf(pos.y, 0.01)
			s["kolver_z"] = snappedf(pos.z, 0.01)
		var kolver: Object = kolvers.local_kolver()
		if kolver != null:
			s["kolver_speed"] = snappedf((kolver.velocity as Vector3).length(), 0.01)
			s["kolver_ground"] = ["air", "floor", "ramp"][int(kolver.floor_type)]
		var aim: Dictionary = kolvers.local_aim()
		if not aim.is_empty():
			s["view_yaw"] = snappedf(aim["yaw"], 0.001)
			s["view_pitch"] = snappedf(aim["pitch"], 0.001)
			var from: Vector3 = aim["origin"]
			var hit := ctx.physics.ray(from, from + (aim["dir"] as Vector3) * 80.0)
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
	var want := _value(w[4])
	var ok := _holds(got, w[3], w[4])
	_note("  %s %s.%s = %s %s %s" % ["ok" if ok else "FAIL", w[1], w[2], got, w[3], want])
	if not ok:
		_failures.append("%s.%s = %s, wanted %s %s" % [w[1], w[2], got, w[3], want])


## VALUE of an expect or until: "" is the empty string, OTHER.KEY another
## snapshot's key (start.coins), anything else itself.
func _value(word: String) -> String:
	if word == "\"\"":
		return ""
	if "." in word and _states.has(word.split(".")[0]):
		var other: Dictionary = _states[word.split(".")[0]]
		return str(other.get(word.split(".")[1], ""))
	return word


## Whether a snapshot value `got` stands in relation `op` to VALUE `word`.
func _holds(got: Variant, op: String, word: String) -> bool:
	if got == null:
		return false
	var want := _value(word)
	if got is String or got is bool:
		var a := str(got).to_lower()
		match op:
			"==": return a == want.to_lower()
			"!=": return a != want.to_lower()
			"has": return a.contains(want.to_lower())
		return false
	var a := float(got)
	var b := float(want)
	match op:
		"==": return is_equal_approx(a, b)
		"!=": return not is_equal_approx(a, b)
		">": return a > b
		"<": return a < b
		">=": return a >= b
		"<=": return a <= b
	return false


func _note(text: String) -> void:
	var line := "[%7.2f] %s" % [Clock.now(), text]
	if _log != null:
		_log.store_line(line)
		_log.flush()
	print("[drive] " + line)
