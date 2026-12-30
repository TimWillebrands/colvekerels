extends "res://core/module.gd"
## The bench that picked the glijbaan's shape: surf ramp shapes as plain
## collision, chained n times, one body per piece. Not in tests/alles.slarp; run
## it by hand to compare a new shape:
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/toetsbank.tscn \
##     --with=surf:res://tests/surf_vormen_module.gd --surf-vorm=B5 --surf-n=3 --surf-in=deck --surf-beleid=veer
## --surf-in: deck (jump off a stack 1.5 m high), vlak (run off a stack level
## with the ridge), launch (run off a platform 4.5 m high).
## --surf-beleid: vast (hold strafe, look along the ramp), tik (feather it,
## look along the ramp), veer (feather it, look along the velocity); see
## tests/surf_module.gd. --surf-spoor=X traces start line X tick by tick and
## --surf-air=V tries another max_air_speed. B5 is the glijbaan that shipped;
## A is the one before it, chained by stepping 2 m down.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 500.0, 0.0)
## L length, rs/re ridge height at start/end, w half width of a face, drop
## its vertical height, step the offset from one piece to the next.
const VORMEN := {
	"A": {"L": 8.0, "rs": 3.5, "re": 1.5, "w": 1.0, "drop": 1.5, "step": Vector3(0, -2, 8)},
	"B1": {"L": 8.0, "rs": 3.0, "re": 3.0, "w": 2.0, "drop": 3.0, "step": Vector3(0, 0, 8)},
	"B2": {"L": 8.0, "rs": 2.5, "re": 2.5, "w": 1.667, "drop": 2.5, "step": Vector3(0, 0, 8)},
	"B3": {"L": 8.0, "rs": 3.0, "re": 3.0, "w": 2.344, "drop": 3.0, "step": Vector3(0, 0, 8)},
	"B4": {"L": 8.0, "rs": 3.5, "re": 3.5, "w": 2.333, "drop": 3.5, "step": Vector3(0, 0, 8)},
	"B5": {"L": 8.0, "rs": 2.5, "re": 2.5, "w": 2.0, "drop": 2.5, "step": Vector3(0, 0, 8)},
	"C": {"L": 8.0, "rs": 3.5, "re": 2.5, "w": 1.667, "drop": 2.5, "step": Vector3(0, -1, 8)},
}
const DECK_TOP := 1.5
const LAUNCH_TOP := 4.5
const RUNUP := 4.0
const JUMP_LEAD := 2.0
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
var _shape: Dictionary
var _n := 3
var _entry := "deck"
var _policy := "veer"
var _floor_y := 0.0


func _module_start() -> void:
	var naam := str(ctx.args.get("surf-vorm", "A"))
	_shape = VORMEN[naam]
	_n = int(str(ctx.args.get("surf-n", "3")))
	_entry = str(ctx.args.get("surf-in", "deck"))
	_policy = str(ctx.args.get("surf-beleid", "veer"))
	var step: Vector3 = _shape["step"]
	_floor_y = minf(0.0, (_n - 1) * step.y)
	_static(_box(Vector3(80, 1, 120)), BASE + Vector3(0, _floor_y - 0.5, 20))
	for k in _n:
		_static(_prism(), BASE + step * k)
	var top := _top()
	var start_z := -float(_shape["L"]) * 0.5
	_static(_box(Vector3(6, top, RUNUP)), BASE + Vector3(0, top * 0.5, start_z - RUNUP * 0.5))
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	if ctx.args.has("surf-air"):
		_me.config.max_air_speed = float(str(ctx.args["surf-air"]))
	var rows: Array[Dictionary] = []
	for step_index in 21:
		var line := 0.3 + step_index * 0.1
		var ride := await _surf(line)
		ride["line"] = line
		rows.append(ride)
		print("[vorm] %s n%d %s %s x %.1f: %s entry %.2f exit %.2f, %.2f s on face, %d gaps %s, min %.2f" % [
			naam, _n, _entry, _policy, line,
			"HELD" if ride["reached"] else "fell z %.1f" % ride["left_z"],
			ride["entry"], ride["exit"], ride["seconds"], ride["gaps"], ride["gapz"], ride["min"]])
	var held := rows.filter(func(r: Dictionary) -> bool: return r["reached"])
	var secs := held.map(func(r: Dictionary) -> float: return r["seconds"])
	var entries := held.map(func(r: Dictionary) -> float: return r["entry"])
	var exits := held.map(func(r: Dictionary) -> float: return r["exit"])
	var gaps := held.map(func(r: Dictionary) -> int: return r["gaps"])
	print("[samen] %s n%d %s %s: held %d/21, seconds %s, entry %s, exit %s, gaps %s" % [
		naam, _n, _entry, _policy, held.size(), _spread(secs), _spread(entries), _spread(exits), _spread(gaps)])
	get_tree().quit(0)


func _top() -> float:
	match _entry:
		"deck": return DECK_TOP
		"vlak": return float(_shape["rs"])
	return LAUNCH_TOP


func _spread(values: Array) -> String:
	if values.is_empty():
		return "-"
	var sorted := values.duplicate()
	sorted.sort()
	return "%.2f..%.2f (med %.2f)" % [sorted[0], sorted[-1], sorted[sorted.size() / 2]]


func _ridge_y(z: float) -> float:
	var length: float = _shape["L"]
	var step: Vector3 = _shape["step"]
	var s := z + length * 0.5
	var k := clampi(floori(s / length), 0, _n - 1)
	var t := clampf((s - k * length) / length, 0.0, 1.0)
	return step.y * k + lerpf(_shape["rs"], _shape["re"], t)


func _surf(line: float) -> Dictionary:
	var length: float = _shape["L"]
	var start_z := -length * 0.5
	var end_z := start_z + _n * length
	var top := _top()
	_brain.yaw = PI
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(line, top + 0.05, start_z - RUNUP + 0.4)))
	await _ticks(20)
	_brain.move = Vector2(0, 1)
	var ride := {"entry": -1.0, "exit": 0.0, "reached": false, "seconds": 0.0, "left_z": 0.0, "gaps": 0, "min": INF, "gapz": []}
	var jumped := false
	var on_face := 0
	var off_face := 0
	var touch_z := 0.0
	var touch_depth := 0.0
	for tick in 900:
		await _ticks(1)
		var at := _me.global_position - BASE
		if _entry == "deck" and not jumped and at.z >= start_z - JUMP_LEAD:
			_brain.jump = true
			jumped = true
		elif jumped and _me.floor_type != Kolver.FloorType.FLOOR:
			_brain.jump = false
		var riding := _me.floor_type == Kolver.FloorType.RAMP
		var started: bool = ride["entry"] >= 0.0
		if riding and not started:
			ride["entry"] = _me.velocity.length()
			touch_z = at.z
			touch_depth = _ridge_y(at.z) - at.y
			started = true
		if at.z > start_z - 0.3 and _me.floor_type != Kolver.FloorType.FLOOR:
			var strafe := true
			if started and _policy == "veer" and Vector2(_me.velocity.x, _me.velocity.z).length() > 1.0:
				_brain.yaw = atan2(-_me.velocity.x, -_me.velocity.z)
			if started and _policy != "vast":
				var want := lerpf(touch_depth, float(_shape["drop"]) - 0.6, clampf((at.z - touch_z) / maxf(end_z - touch_z, 1.0), 0.0, 1.0))
				strafe = _ridge_y(at.z) - at.y - want - 0.25 * _me.velocity.y > 0.0
			_brain.move = Vector2(1, 0) if strafe else Vector2.ZERO
		if ctx.args.has("surf-spoor") and absf(line - float(str(ctx.args["surf-spoor"]))) < 0.01 and tick % 3 == 0:
			print("[spoor] t%d z %.2f x %.2f y %.2f v %s |v| %.2f type %d move %s depth %.2f" % [tick, at.z, at.x, at.y, _me.velocity, _me.velocity.length(), _me.floor_type, _brain.move, _ridge_y(at.z) - at.y])
		if riding:
			on_face += 1
			if off_face > 0:
				ride["gaps"] += 1
				ride["gapz"].append(snappedf(at.z, 0.1))
			off_face = 0
			ride["left_z"] = at.z
			ride["min"] = minf(ride["min"], _me.velocity.length())
		elif started:
			off_face += 1
		if (started and off_face >= OFF_TICKS) or at.y < _floor_y + 0.1:
			break
		if riding and at.z >= end_z - 0.5:
			ride["reached"] = true
			ride["exit"] = _me.velocity.length()
			break
	ride["seconds"] = on_face / float(Engine.physics_ticks_per_second)
	return ride


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _prism() -> ConvexPolygonShape3D:
	var half: float = float(_shape["L"]) * 0.5
	var rs: float = _shape["rs"]
	var re: float = _shape["re"]
	var w: float = _shape["w"]
	var drop: float = _shape["drop"]
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(0, rs, -half), Vector3(0, re, half),
		Vector3(-w, rs - drop, -half), Vector3(w, rs - drop, -half),
		Vector3(-w, re - drop, half), Vector3(w, re - drop, half),
	])
	return shape


func _box(size: Vector3) -> BoxShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return shape


func _static(shape: Shape3D, at: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = at
	body.add_child(collision)
	add_child(body)
