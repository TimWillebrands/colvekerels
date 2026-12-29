extends RefCounted
## What carries the local kolver: a rope, a ladder or a ball. A module makes one
## with a row that the core gave for the ride, and hands it to the "kolvers"
## service (carry_local). The rules are in slarp/kolver/ritten.slarp.

const Natuur = preload("res://core/natuur.gd")

## The kolver was let go: by a jump, at the end, or for want of speed.
var over := false

var _physics: Natuur
var _rule: StringName
var _numbers: PackedFloat64Array
var _ride: PackedFloat64Array


## The core moves it by `rule`, such as on_rope, with these numbers of the rope,
## ladder or ball.
func _init(physics: Natuur, rule: StringName, numbers: PackedFloat64Array, ride: PackedFloat64Array) -> void:
	_physics = physics
	_rule = rule
	_numbers = numbers
	_ride = ride


func carry(state: Dictionary, delta: float) -> Dictionary:
	var core: RefCounted = _physics.solid()
	var at: Vector3 = state["pos"]
	var move: Vector2 = state["move"]
	var told: PackedFloat64Array = core.call(_rule, _numbers, _ride, Kern.row({
		"x": at.x, "y": at.y, "z": at.z, "aside": move.x, "ahead": move.y, "jump": state["jump"],
		"crouch": state["crouch"], "yaw": state["yaw"], "dt": delta,
	}, core.rider_names()))
	over = told.is_empty() or told[6] > 0.0
	if told.is_empty():
		return {"done": true}
	_ride = told.slice(7)
	return {"pos": Vector3(told[0], told[1], told[2]), "vel": Vector3(told[3], told[4], told[5]), "done": over}
