extends "res://core/module.gd"
## Measures surfing the glijbaan: an A-frame with the sizes of the piece (8 m
## long, ridge from 3.5 m down to 1.5 m, faces 1.5 m deep at 56 degrees), with
## a 2 x 2 deck at its high end, built far above the level:
##
##   godot --headless --path . -- --solo --ruleset=speelgoed --with=surf:res://tests/surf_module.gd
##
## A scripted kolver runs off the deck onto one face, then holds the strafe
## key into the face and looks along the ramp. For start lines from 0.5 m to
## 1.3 m beside the ridge it reports the speed on entry and at the low end,
## how long it rode the face and whether it fell off. Every line from
## GOOD_FROM out must reach the low end with KEEP of the speed its drop
## allows. `--surf-air=V` tries another max_air_speed without editing
## kolver_loop.tres.
##
## Holding strafe climbs the face at about max_air_speed: gravity takes some
## speed up the slope each tick and the strafe gives it back up to that cap.
## The faces are 1 m wide and the ridge is an edge a kolver stands on, so the
## climb decides which lines make it. The speed at the low end is set by the
## drop, not the tuning.
##
## Prints SURF PASS or SURF FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 500.0, 0.0)
## The glijbaan, in its own frame: origin on the ground, front +Z.
const LENGTH := 8.0
const HALF_WIDTH := 1.0
const RIDGE_HIGH := 3.5
const RIDGE_LOW := 1.5
const FACE_DEPTH := 1.5
## The deck at the high end: 2 x 2, its top level with the ridge.
const DECK_SIZE := Vector3(2.0, 0.15, 2.0)
## The start lines tried, metres to the side of the ridge.
const FIRST_LINE := 0.5
const LINE_STEP := 0.05
## From this line out every ride must reach the low end. Closer in, the
## kolver lands on the ridge or climbs into it: it is 0.7 m wide, and the
## ridge is an edge it can stand on.
const GOOD_FROM := 0.8
## Share of the speed the drop allows that a ride must keep.
const KEEP := 0.85
## Ticks off the face that count as fallen off.
const OFF_TICKS := 6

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
var _failed := false


func _module_start() -> void:
	_floor()
	_glijbaan()
	_deck()
	_run()


func _run() -> void:
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	if ctx.args.has("surf-air"):
		_me.config.max_air_speed = float(str(ctx.args["surf-air"]))
	var config := _me.config
	print("[surf] max_air_speed %.3f, air_acceleration %.1f" % [config.max_air_speed, config.air_acceleration])
	var first_good := INF
	for step in 17:
		var line := FIRST_LINE + step * LINE_STEP
		var ride := await _surf(line)
		# What the drop from the deck allows: a run at full speed, plus the
		# height down to where the ride ended.
		var allowed := sqrt(config.max_speed * config.max_speed + 2.0 * config.gravity * (RIDGE_HIGH - float(ride["end_y"])))
		var kept := float(ride["end"]) / allowed
		print("[surf] line x %.2f: entry %.2f m/s, %s, %.2f s on the face%s" % [
			line, ride["entry"],
			"low end %.2f m/s (%d%% of the %.2f the drop allows)" % [ride["end"], roundi(kept * 100.0), allowed]
				if ride["reached"] else "fell off at z %.2f" % ride["left_z"],
			ride["seconds"], "" if ride["entry"] >= 0.0 else ", never on the face"])
		if line >= GOOD_FROM - 0.001:
			_expect("line x %.2f rides to the low end" % line, ride["reached"] and kept >= KEEP, "%.2f m/s" % ride["end"])
		if ride["reached"] and kept >= KEEP:
			first_good = minf(first_good, line)
		elif line > first_good:
			first_good = INF
	print("[surf] lines from x %.2f to %.2f ride to the low end" % [first_good, FIRST_LINE + 16 * LINE_STEP])
	print("SURF FAIL" if _failed else "SURF PASS")
	get_tree().quit(1 if _failed else 0)


## One ride: start on the deck `line` metres to the +X side of the ridge,
## run off it along +Z, then hold the strafe key into the +X face.
func _surf(line: float) -> Dictionary:
	_brain.yaw = PI
	_brain.move = Vector2.ZERO
	_me.velocity = Vector3.ZERO
	var deck_z := -LENGTH * 0.5 - DECK_SIZE.z * 0.5
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(line, RIDGE_HIGH + 0.05, deck_z - 0.6)))
	await _ticks(20)
	_brain.yaw = PI
	_brain.move = Vector2(0, 1)
	var ride := {"entry": -1.0, "end": 0.0, "end_y": RIDGE_HIGH, "reached": false, "seconds": 0.0, "left_z": 0.0}
	var on_face := 0
	var off_face := 0
	for tick in 300:
		await _ticks(1)
		var at := _me.global_position - BASE
		if at.z > -LENGTH * 0.5 and _me.floor_type != SUCC.FloorType.FLOOR:
			# Off the deck. Looking along +Z, the face rises to the right.
			_brain.move = Vector2(1, 0)
		var riding := _me.floor_type == SUCC.FloorType.RAMP
		var started: bool = ride["entry"] >= 0.0
		if riding:
			if not started:
				ride["entry"] = _me.velocity.length()
			on_face += 1
			off_face = 0
			ride["left_z"] = at.z
		elif started:
			off_face += 1
		# Off the face for a tenth of a second, or down on the ground: fallen.
		if (started and off_face >= OFF_TICKS) or at.y < 0.1:
			break
		if riding and at.z >= LENGTH * 0.5 - 0.5:
			ride["reached"] = true
			ride["end"] = _me.velocity.length()
			ride["end_y"] = at.y
			break
	ride["seconds"] = on_face / float(Engine.physics_ticks_per_second)
	return ride


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[surf] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


## Test-only geometry standing in for the glijbaan's collision.
func _glijbaan() -> void:
	var half := LENGTH * 0.5
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(0, RIDGE_HIGH, -half), Vector3(0, RIDGE_LOW, half),
		Vector3(-HALF_WIDTH, RIDGE_HIGH - FACE_DEPTH, -half), Vector3(HALF_WIDTH, RIDGE_HIGH - FACE_DEPTH, -half),
		Vector3(-HALF_WIDTH, RIDGE_LOW - FACE_DEPTH, half), Vector3(HALF_WIDTH, RIDGE_LOW - FACE_DEPTH, half),
	])
	_static(shape, BASE)


func _deck() -> void:
	var shape := BoxShape3D.new()
	shape.size = DECK_SIZE
	_static(shape, BASE + Vector3(0, RIDGE_HIGH - DECK_SIZE.y * 0.5, -LENGTH * 0.5 - DECK_SIZE.z * 0.5))


func _floor() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(60, 1, 60)
	_static(shape, BASE + Vector3(0, -0.5, 0))


func _static(shape: Shape3D, at: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = at
	body.add_child(collision)
	add_child(body)
