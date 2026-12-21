extends RefCounted
## One ride on a zipline by the local kolver: a carrier for the "kolvers"
## service's carry_local(). The bouwsels module makes one when its kolver
## catches a rope and drops it when the ride ends.
##
## The ride is a point on the rope `along` metres from `a`, moving at `speed`
## (signed, metres per second from a toward b). Gravity along the rope and a
## little drag change the speed; with the hook (`hook` above 0), forward and
## back drive it at the hook's speed, uphill too. The rider hangs `hang` below
## that point and `side_offset` beside it, and is drawn there from wherever it
## caught the rope. Jump lets go with a hop, crouch drops, a pole ends the
## ride and the rider flies on. When the rope is removed, the module gives
## the kolver back (release_local) and it falls with its speed.

const Tokkelbaan = preload("res://modules/bouwsels/tokkelbaan.gd")

var id := -1
var a := Vector3.ZERO
var b := Vector3.ZERO
var along := 0.0
var speed := 0.0
## Hook speed in metres per second; 0 without the hook.
var hook := 0.0
## The line's numbers.
var tuning: Tokkelbaan

var _dir := Vector3.FORWARD
var _length := 0.0
var _beside := Vector3.ZERO  # the horizontal offset from the rope to the body
var _offset := Vector3.ZERO  # what is left of drawing the body to its hanging place
var _jump_armed := false
var _crouch_armed := false


## A ride on the rope a→b for a kolver whose feet are at `feet`, moving `vel`.
func _init(line_id: int, from: Vector3, to: Vector3, feet: Vector3, vel: Vector3, line: Tokkelbaan, hook_speed: float) -> void:
	id = line_id
	a = from
	b = to
	tuning = line
	hook = hook_speed
	_length = a.distance_to(b)
	_dir = (b - a) / maxf(_length, 0.001)
	along = clampf((feet - a).dot(_dir), 0.0, _length)
	speed = vel.dot(_dir)
	var side := _dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	# Hang on the side of the rope the kolver came from.
	_beside = side * tuning.side_offset * (1.0 if (feet - a).dot(side) >= 0.0 else -1.0)
	_offset = feet - _hang_point()


## Where the feet hang for the point on the rope `along` metres from a.
func _hang_point() -> Vector3:
	return a + _dir * along + Vector3.DOWN * tuning.hang + _beside


## Where the hands hold on: the rope point above the rider.
func grip() -> Vector3:
	return a + _dir * along


func carry(state: Dictionary, delta: float) -> Dictionary:
	var feet: Vector3 = state["pos"]
	# A jump or crouch already held when the rope was caught does not count.
	var jump: bool = state.get("jump", false)
	var crouch: bool = state.get("crouch", false)
	_jump_armed = _jump_armed or not jump
	_crouch_armed = _crouch_armed or not crouch
	if jump and _jump_armed:
		return {"pos": feet, "vel": _dir * speed + Vector3.UP * tuning.release_hop, "done": true}
	if crouch and _crouch_armed:
		return {"pos": feet, "vel": _dir * speed, "done": true}

	var drive := 0.0
	var move: Vector2 = state.get("move", Vector2.ZERO)
	if hook > 0.0 and absf(move.y) > 0.1:
		var yaw := float(state.get("yaw", 0.0))
		var looking := Vector3(-sin(yaw), 0.0, -cos(yaw))
		drive = signf(move.y) * (1.0 if looking.dot(_dir) >= 0.0 else -1.0)
	if drive != 0.0 and drive * speed <= hook:
		speed = move_toward(speed, drive * hook, tuning.hook_accel * delta)
	else:
		speed += (-tuning.slide_gravity * _dir.y - tuning.drag * speed) * delta
	along += speed * delta
	_offset = _offset.move_toward(Vector3.ZERO, tuning.pull_speed * delta)
	var vel := _dir * speed
	var end := tuning.end_margin
	if along >= _length - end or along <= end:
		along = clampf(along, end, _length - end)
		return {"pos": _hang_point() + _offset, "vel": vel, "done": true}
	return {"pos": _hang_point() + _offset, "vel": vel, "done": false}
