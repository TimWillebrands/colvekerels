extends RefCounted
## Turns keyboard and mouse into movement intent. A brain is anything with
## `yaw`, `pitch`, `look(relative)` and `sample()`; bots supply their own.

var yaw := 0.0
var pitch := -0.15
var sensitivity := 0.0025


func look(relative: Vector2) -> void:
	yaw = wrapf(yaw - relative.x * sensitivity, -PI, PI)
	pitch = clampf(pitch - relative.y * sensitivity, -1.45, 1.45)


func sample() -> Dictionary:
	return {
		"move": Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward"),
		"jump": Input.is_action_pressed(&"jump"),
	}
