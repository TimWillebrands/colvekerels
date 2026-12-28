extends RefCounted
## Turns keyboard and mouse, or a controller, into movement intent. A brain is anything with
## `yaw`, `pitch`, `look(turn)` and `sample()`; bots supply their own.

const Pad = preload("res://core/pad.gd")

## A stick that is let go of this far ends the sprint.
const SPRINT_ENDS := 0.3

var yaw := 0.0
var pitch := -0.15

## On a controller sprint is a click of the stick, not a hold.
var _sprinting := false


## `turn` is in radians: x to the right, y down.
func look(turn: Vector2) -> void:
	yaw = wrapf(yaw - turn.x, -PI, PI)
	pitch = clampf(pitch - turn.y, -1.45, 1.45)


func sample() -> Dictionary:
	if Pad.active:
		return _sample_pad()
	_sprinting = false
	return {
		"move": Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward"),
		"jump": Input.is_action_pressed(&"jump"),
		"crouch": Input.is_action_pressed(&"crouch"),
		"sprint": Input.is_action_pressed(&"sprint"),
	}


## The stick and A also work the menus, so while a screen is open (the pointer
## is free then) they do not move the kolver.
func _sample_pad() -> Dictionary:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_sprinting = false
		return {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false}
	var move := Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")
	if Input.is_action_just_pressed(&"sprint"):
		_sprinting = not _sprinting
	if move.length() < SPRINT_ENDS:
		_sprinting = false
	return {
		"move": move,
		"jump": Input.is_action_pressed(&"jump"),
		"crouch": Input.is_action_pressed(&"crouch"),
		"sprint": _sprinting,
	}
