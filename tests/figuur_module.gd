extends "res://core/module.gd"
## Checks that a kolver's figure moves with the kolver:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenspel.tscn --level=res://tests/oefenbaan.tscn \
##     --with=figuur:res://tests/figuur_module.gd
##
## It drives the local kolver with a scripted brain and reads what the figure
## shows and where its joints are. Prints FIGUUR PASS or FIGUUR FAIL and exits
## 0 or 1.

const CLIPS := ["sta", "ren", "hurk", "sluip", "lucht", "opwinden", "slag", "bouw"]
const LOOPS := ["sta", "ren", "hurk", "sluip", "lucht", "opwinden"]

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false
	var crouch := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": crouch, "sprint": false}


var _brain := ScriptedBrain.new()
var _me: Node3D
var _figure: Node3D
var _failed := false


func _module_start() -> void:
	var kolvers := ctx.service(&"kolvers")
	var classes := ctx.service(&"classes")
	var me := ctx.net.local_id()
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	_brain.yaw = _me.yaw
	kolvers.set_local_brain(_brain)

	for kind: String in ["hardrijder", "bouwkundige", "mepper"]:
		classes.request_class(kind)
		await _until(func() -> bool: return classes.class_of(me) == kind and _me.figure() != null, 3.0)
		_figure = _me.figure()
		_check(_figure != null, "%s: the kolver has a figure that moves" % kind)
		if _figure == null:
			return _finish()
		await get_tree().process_frame
		_clips(kind)
	await _wait(0.5)

	# Standing.
	var rest_hips := _joint("Kolver/Heup").position.y
	_check(_shown("move") < 0.05, "standing: no running shown (%.2f)" % _shown("move"))
	var swing := await _swing("Kolver/Heup/DijL", 0.6)
	_check(swing < 6.0, "standing: the legs stay about still (%.1f degrees)" % swing)

	# Running forwards.
	_brain.move = Vector2(0, 1)
	await _wait(0.6)
	_check(_shown("move") > 0.95, "running: shown (%.2f)" % _shown("move"))
	swing = await _swing("Kolver/Heup/DijL", 0.6)
	_check(swing > 35.0, "running: the legs swing (%.1f degrees)" % swing)
	_check(absf(_shown("turn")) < 0.1, "running forwards: the hips face forwards")

	# Sideways: the hips turn, the chest keeps facing where the kolver looks.
	_brain.move = Vector2(1, 0)
	await _wait(0.7)
	_check(_shown("turn") > 0.6, "sideways: the hips turn that way (%.2f rad)" % _shown("turn"))
	var chest: Vector3 = _joint("Kolver/Heup/Rug").global_basis.z
	var facing: Vector3 = -_me.global_basis.z
	var off := rad_to_deg(Vector2(chest.x, chest.z).angle_to(Vector2(facing.x, facing.z)))
	_check(absf(off) < 25.0, "sideways: the chest still faces forwards (%.0f degrees off)" % off)

	# Backwards.
	_brain.move = Vector2(0, -1)
	await _wait(0.6)
	_check(bool(_figure.state()["backward"]), "backwards: the stride runs in reverse")
	_brain.move = Vector2.ZERO
	await _wait(0.6)

	# In the air.
	_brain.jump = true
	var airborne := await _until(func() -> bool: return _shown("air") > 0.9, 1.0)
	_brain.jump = false
	_check(airborne, "jumping: the air pose shows")
	var landed := await _until(func() -> bool: return _shown("air") < 0.05, 2.5)
	_check(landed, "landing: the air pose goes")

	# Crouching.
	_brain.crouch = true
	await _wait(0.7)
	_check(_shown("crouch") > 0.95, "crouching: shown (%.2f)" % _shown("crouch"))
	var dropped: float = rest_hips - _joint("Kolver/Heup").position.y
	_check(dropped > 0.2, "crouching: the hips come down (%.2f m)" % dropped)
	_brain.crouch = false
	await _wait(0.6)

	# The wind-up and the stroke.
	var shoulder := _joint("Kolver/Heup/Rug/SchouderR")
	var relaxed := shoulder.quaternion
	ctx.bus.emit(&"stroke.windup", {"peer": me, "charge": 1.0})
	await _wait(0.4)
	_check(_shown("windup") > 0.95, "winding up: shown (%.2f)" % _shown("windup"))
	var raised := rad_to_deg(relaxed.angle_to(shoulder.quaternion))
	_check(raised > 60.0, "winding up: the arm goes back (%.0f degrees)" % raised)
	ctx.bus.emit(&"stroke.windup", {"peer": me, "charge": 0.0})
	var stroke := ctx.service(&"stroke")
	stroke.request_strike(stroke.current_kind(), 1.0)
	# The swing takes over from the wound pose: the arm never drops in between.
	var lowest := INF
	for frame in 3:
		await get_tree().process_frame
		lowest = minf(lowest, rad_to_deg(relaxed.angle_to(shoulder.quaternion)))
	_check(lowest > 60.0, "striking: the swing starts from the wind-up (%.0f degrees)" % lowest)
	var swung := await _until(func() -> bool: return _figure.is_gesturing(&"slag"), 0.3)
	_check(swung, "striking: the figure swings at once")
	var done := await _until(func() -> bool: return not _figure.is_gesturing(&"slag"), 2.0)
	_check(done, "striking: the swing ends")

	# Gestures by name.
	_check(kolvers.gesture(me, &"bouw"), "gesture: bouw plays")
	_check(not kolvers.gesture(me, &"bouw"), "gesture: not again while it only just started")
	_check(not kolvers.gesture(me, &"bestaat_niet"), "gesture: an unknown one is refused")
	_check(not kolvers.gesture(999, &"bouw"), "gesture: no kolver, no gesture")
	await _wait(1.2)

	# Looking up leans the chest, and stays put: nothing adds up frame on frame.
	var level := _lean()
	_brain.pitch = 0.7
	await _wait(0.3)
	var early := _lean()
	await _wait(1.0)
	var late := _lean()
	_check(early - level < -8.0, "looking up: the chest leans back (%.1f degrees)" % (early - level))
	_check(absf(late - early) < 3.0, "looking up: the lean holds (%.1f, then %.1f)" % [early, late])
	_finish()


func _clips(kind: String) -> void:
	var have: PackedStringArray = _figure.clips()
	for clip: String in CLIPS:
		_check(have.has(clip), "%s: has the clip '%s'" % [kind, clip])
	var player := _figure.get_node_or_null("AnimationPlayer") as AnimationPlayer
	_check(player != null, "%s: has an AnimationPlayer" % kind)
	if player == null:
		return
	for clip: String in CLIPS:
		if not player.has_animation(clip):
			continue
		var loops := player.get_animation(clip).loop_mode != Animation.LOOP_NONE
		_check(loops == LOOPS.has(clip), "%s: '%s' %s" % [kind, clip, "loops" if LOOPS.has(clip) else "plays once"])


func _joint(path: String) -> Node3D:
	return _figure.get_node(path) as Node3D


func _shown(key: String) -> float:
	return float(_figure.state()[key])


## Degrees the chest leans forward (+) of upright.
func _lean() -> float:
	var up: Vector3 = _joint("Kolver/Heup/Rug").global_basis.y
	var forward: Vector3 = -_me.global_basis.z
	return rad_to_deg(asin(clampf(up.dot(forward), -1.0, 1.0)))


## How far a joint turns to and fro in `seconds`, in degrees.
func _swing(path: String, seconds: float) -> float:
	var joint := _joint(path)
	var low := INF
	var high := -INF
	var left := seconds
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
		var angle := rad_to_deg(joint.rotation.x)
		low = minf(low, angle)
		high = maxf(high, angle)
	return high - low


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(condition: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		if condition.call():
			return true
		await get_tree().process_frame
		left -= get_process_delta_time()
	return condition.call()


func _check(ok: bool, what: String) -> void:
	print("[figuur] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed = true


func _finish() -> void:
	print("FIGUUR FAIL" if _failed else "FIGUUR PASS")
	get_tree().quit(1 if _failed else 0)
