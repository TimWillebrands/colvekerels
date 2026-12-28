extends RefCounted
## One ride on a struck ball: the carrier the kunsten module hands to the
## "kolvers" service (carry_local). It moves the local kolver the way a heavy
## ball would go: it falls, rolls along the ground and slowly loses speed, and
## a sideways key bends its way a little. A fresh press of the jump key jumps
## off with all of its speed.
##
## `tuning` is the kunsten module, whose "Balrijden" exports are read live.

const Layers = preload("res://core/layers.gd")

## The kolver was let go: by a jump, for want of speed, or in time.
var over := false

var _tuning: Node3D
var _vel: Vector3
var _time := 0.0
var _rolling := false
## The jump key was up since the ride began, so a press is a new one.
var _jump_ready := false


func _init(tuning: Node3D, velocity: Vector3) -> void:
	_tuning = tuning
	_vel = velocity


func carry(state: Dictionary, delta: float) -> Dictionary:
	_time += delta
	var at: Vector3 = state["pos"]
	if not bool(state["jump"]):
		_jump_ready = true
	elif _jump_ready:
		over = true
		return {"pos": at, "vel": Vector3(_vel.x, maxf(_vel.y, 0.0) + float(_tuning.ride_jump), _vel.z), "done": true}

	_vel = _vel.rotated(Vector3.UP, -float((state["move"] as Vector2).x) * deg_to_rad(_tuning.ride_steer) * delta)
	_vel.y -= float(_tuning.ride_gravity) * delta
	var next := at + _vel * delta

	# The ball keeps the feet `ride_height` above the ground, and follows the
	# ground down for as long as it rolls.
	var height := float(_tuning.ride_height)
	var stick := 0.2 if _rolling else 0.0
	var query := PhysicsRayQueryParameters3D.create(next + Vector3.UP * 0.8, next + Vector3.DOWN * (height + stick), Layers.WORLD)
	var hit := _tuning.get_world_3d().direct_space_state.intersect_ray(query)
	_rolling = not hit.is_empty() and (hit["normal"] as Vector3).y > 0.5
	if _rolling:
		next.y = (hit["position"] as Vector3).y + height
		var normal: Vector3 = hit["normal"]
		var into := _vel.dot(normal)
		if into < 0.0 or stick > 0.0:
			_vel -= normal * into
		_vel *= maxf(1.0 - float(_tuning.ride_drag) * delta, 0.0)
	var slow := _rolling and _vel.length() < float(_tuning.ride_slowest)
	over = slow or _time > float(_tuning.ride_seconds)
	return {"pos": next, "vel": _vel, "done": over}
