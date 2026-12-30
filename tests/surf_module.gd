extends "res://core/module.gd"
## Measures surfing a line of three glijbanen built through the real
## "structures" service, far above the level:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/toetsbank.tscn \
##     --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=surf:res://tests/surf_module.gd
##
## (--fixed-fps runs the physics as fast as the machine allows; without it the
## sweep takes minutes.)
##
## It builds a deck stack two decks wide and three high, then three glijbanen,
## each by aiming at the free socket the way a player aims: the first at the
## stack's edge, the next two at the end of the one before. A glijbaan is a
## level ridge 2.5 m up and 8 m long, so the line stays on flat ground.
##
## Then a scripted kolver rides the line from start lines 0.3 m to 2.3 m beside
## the ridge, first running off the top of the stack, then, with the top decks
## removed, jumping off a stack two high. It tries three ways to hold the
## strafe key into the face:
##   vast  hold it, look along the ramp. Holding climbs the face at
##         max_air_speed, so on a level ridge it reaches the ridge in about a
##         second and stops there. Printed, not checked.
##   tik   feather it, look along the ramp: keeps the speed it came with.
##         Printed, not checked.
##   veer  feather it, look along the velocity: the strafe turns the speed
##         instead of cancelling it, so the height given up on the face comes
##         back as speed. This is how a surfer rides, and it is checked.
## Feathering here means: strafe while deeper below the ridge than a line that
## falls from where the kolver landed to 0.6 m above the foot of the face at
## the end of the line, eased by how fast it already climbs.
##
## For veer, every start line from GOOD_FROM out must reach the end of the line,
## stay on the faces at least MIN_SECONDS and leave faster than it landed.
## `--surf-air=V` tries another max_air_speed without editing kolver_loop.tres.
##
## Prints SURF PASS or SURF FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 500.0, 0.0)
## The glijbaan, from glijbaan.tscn: ridge height, length, face height.
const RIDGE := 2.5
const LENGTH := 8.0
const RAMPS := 3
## The stack's decks stand on this grid cell, the line runs along +Z from it.
const STACK_Z := -6.0
const STACK_HIGH := 3
## Start lines, metres to the +X side of the ridge.
const FIRST_LINE := 0.3
const LINE_STEP := 0.1
const LINES := 21
## From this line out every veer ride must reach the end. Closer in, the
## kolver lands on the ridge: it is 0.7 m wide.
const GOOD_FROM := 0.7
const MIN_SECONDS := 1.5
## Off the faces this many ticks in a row counts as fallen off.
const OFF_TICKS := 6
## Jumping off the low stack: jump this far before its edge.
const JUMP_LEAD := 1.0

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false
	var crouch := false
	var sprint := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": crouch, "sprint": sprint}


var _brain := ScriptedBrain.new()
var _me: Kolver
var _structures: Object
var _built: Array[int] = []
var _denied: Array[String] = []
var _failed := false


func _module_start() -> void:
	ctx.bus.on(&"structure.built", func(data: Dictionary) -> void: _built.append(int(data["id"])))
	ctx.bus.on(&"structure.denied", func(data: Dictionary) -> void: _denied.append(str(data["reason"])))
	_floor()
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	_structures = ctx.service(&"structures")
	if _structures == null:
		_expect("the structures service is there", false, "add --with=bouwsels:res://modules/bouwsels/bouwsels.tscn")
		_finish()
		return
	if ctx.args.has("surf-air"):
		_me.config.max_air_speed = float(str(ctx.args["surf-air"]))
	print("[surf] max_air_speed %.3f, air_acceleration %.1f" % [_me.config.max_air_speed, _me.config.air_acceleration])
	var tops := await _build_course()
	if _failed:
		_finish()
		return
	var line_end := STACK_Z + 1.0 + RAMPS * LENGTH
	await _sweep("stapel van drie", RIDGE, false, line_end)
	var before: int = _structures.count()
	_stand(Vector3(5.0, 0.0, STACK_Z))
	await _ticks(3)
	for id in tops:
		_structures.request_remove(id)
	await _ticks(3)
	_expect("the top decks come off", _structures.count() == before - tops.size(), _denied)
	await _sweep("sprong van twee", RIDGE - 1.0, true, line_end)
	_finish()


# --- the course ----------------------------------------------------------------

## Builds the stack and the line of glijbanen; returns the ids of the top decks.
func _build_course() -> Array[int]:
	var tops: Array[int] = []
	for column in 2:
		var x := column * 2.0
		var deck := await _place("vlonder", Vector3(x, 3.0, STACK_Z), Vector3.DOWN)
		for level in range(1, STACK_HIGH):
			deck = await _place("vlonder", Vector3(x, level + 3.0, STACK_Z), Vector3.DOWN)
		tops.append(deck)
	# Aim straight at the edge of the top deck, then at the end of each ramp.
	var edge_z := STACK_Z + 1.0
	for index in RAMPS:
		var end_z := edge_z + index * LENGTH
		var id := await _place("glijbaan", Vector3(0.0, RIDGE - 0.1, end_z + 4.0), Vector3.FORWARD)
		if id < 0:
			return tops
		var origin: Vector3 = (_structures.info(id)["xf"] as Transform3D).origin - BASE
		var wanted := Vector3(0.0, 0.0, end_z + LENGTH * 0.5)
		_expect("glijbaan %d joins end to end on the ground" % (index + 1), origin.distance_to(wanted) < 0.01, origin)
	return tops


## Aims from `from` (relative to BASE) along `dir`, snaps a piece there and
## builds it. Returns its id, or -1.
func _place(kind: String, from: Vector3, dir: Vector3) -> int:
	_stand(Vector3(6.0, 0.0, from.z))
	await _ticks(3)
	var verdict: Dictionary = _structures.snap(kind, {"origin": BASE + from, "dir": dir})
	if not verdict["ok"]:
		_expect("%s can stand where it snaps" % kind, false, verdict)
		return -1
	var before := _built.size()
	_structures.request_build(kind, verdict["xf"])
	await _ticks(2)
	if _built.size() == before:
		_expect("%s is built" % kind, false, verdict)
		return -1
	return _built.back()


# --- riding --------------------------------------------------------------------

func _sweep(entry: String, top: float, jump: bool, line_end: float) -> void:
	for policy in ["vast", "tik", "veer"]:
		var held: Array[Dictionary] = []
		for step in LINES:
			var line := FIRST_LINE + step * LINE_STEP
			var ride := await _surf(line, top, jump, policy, line_end)
			print("[surf] %s %s x %.1f: %s, landed %.2f m/s, %.2f s on the faces, slowest %.2f" % [
				entry, policy, line,
				"end %.2f m/s" % ride["exit"] if ride["reached"] else "fell off at z %.1f" % ride["left_z"],
				ride["entry"], ride["seconds"], ride["slowest"]])
			if ride["reached"]:
				held.append(ride)
			if policy == "veer" and line >= GOOD_FROM - 0.001:
				var good: bool = ride["reached"] and ride["seconds"] >= MIN_SECONDS and ride["exit"] > ride["entry"]
				_expect("%s veer x %.1f rides the line for %.1f s and leaves faster" % [entry, line, MIN_SECONDS], good,
					"%s, %.2f s, %.2f -> %.2f m/s" % ["end" if ride["reached"] else "fell", ride["seconds"], ride["entry"], ride["exit"]])
		print("[surf] %s %s: %d of %d lines ride to the end, %s s, landed %s m/s, end %s m/s" % [
			entry, policy, held.size(), LINES, _spread(held, "seconds"), _spread(held, "entry"), _spread(held, "exit")])


## One ride: start on the stack `line` metres to the +X side of the ridge, run
## off it along +Z (jumping before the edge when `jump`), then strafe into the
## +X face. Looking along +Z, the face rises to the right.
func _surf(line: float, top: float, jump: bool, policy: String, line_end: float) -> Dictionary:
	var edge_z := STACK_Z + 1.0
	_brain.yaw = PI
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(line, top + 0.05, STACK_Z - 0.65)))
	await _ticks(20)
	_brain.move = Vector2(0, 1)
	var ride := {"entry": -1.0, "exit": 0.0, "reached": false, "seconds": 0.0, "left_z": 0.0, "slowest": INF}
	var jumped := false
	var on_face := 0
	var off_face := 0
	var touch_z := 0.0
	var touch_depth := 0.0
	for tick in 900:
		await _ticks(1)
		var at := _me.global_position - BASE
		if jump and not jumped and at.z >= edge_z - JUMP_LEAD:
			_brain.jump = true
			jumped = true
		elif jumped and _me.floor_type != Kolver.FloorType.FLOOR:
			_brain.jump = false
		var riding := _me.floor_type == Kolver.FloorType.RAMP
		var started: bool = ride["entry"] >= 0.0
		if riding and not started:
			ride["entry"] = _me.velocity.length()
			touch_z = at.z
			touch_depth = RIDGE - at.y
			started = true
		if at.z > edge_z - 0.3 and _me.floor_type != Kolver.FloorType.FLOOR:
			var strafe := true
			if started and policy != "vast":
				var along := clampf((at.z - touch_z) / maxf(line_end - touch_z, 1.0), 0.0, 1.0)
				var want := lerpf(touch_depth, RIDGE - 0.6, along)
				strafe = RIDGE - at.y - want - 0.25 * _me.velocity.y > 0.0
			if started and policy == "veer" and Vector2(_me.velocity.x, _me.velocity.z).length() > 1.0:
				_brain.yaw = atan2(-_me.velocity.x, -_me.velocity.z)
			_brain.move = Vector2(1, 0) if strafe else Vector2.ZERO
		if riding:
			on_face += 1
			off_face = 0
			ride["left_z"] = at.z
			ride["slowest"] = minf(ride["slowest"], _me.velocity.length())
		elif started:
			off_face += 1
		if (started and off_face >= OFF_TICKS) or at.y < 0.1:
			break
		if riding and at.z >= line_end - 0.5:
			ride["reached"] = true
			ride["exit"] = _me.velocity.length()
			break
	ride["seconds"] = on_face / float(Engine.physics_ticks_per_second)
	return ride


# --- helpers ---------------------------------------------------------------------

func _spread(rides: Array[Dictionary], key: String) -> String:
	if rides.is_empty():
		return "-"
	var values: Array = rides.map(func(ride: Dictionary) -> float: return ride[key])
	values.sort()
	return "%.2f..%.2f (median %.2f)" % [values[0], values[-1], values[values.size() / 2]]


func _stand(at: Vector3) -> void:
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + at + Vector3(0, 0.1, 0)))


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[surf] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("SURF FAIL" if _failed else "SURF PASS")
	get_tree().quit(1 if _failed else 0)


func _floor() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(60, 1, 80)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = BASE + Vector3(0, -0.5, 10)
	body.add_child(collision)
	add_child(body)
