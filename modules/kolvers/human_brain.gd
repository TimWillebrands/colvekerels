extends RefCounted
## Turns keyboard and mouse into movement intent. A brain is anything with
## `yaw`, `pitch`, `look(turn)` and `sample()`; bots supply their own.

var yaw := 0.0
var pitch := -0.15


## `turn` is in radians: x to the right, y down.
func look(turn: Vector2) -> void:
	yaw = wrapf(yaw - turn.x, -PI, PI)
	pitch = clampf(pitch - turn.y, -1.45, 1.45)


func sample() -> Dictionary:
	return {
		"move": Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward"),
		"jump": Input.is_action_pressed(&"jump"),
		"crouch": Input.is_action_pressed(&"crouch"),
		"sprint": Input.is_action_pressed(&"sprint"),
	}
