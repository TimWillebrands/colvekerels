extends "res://modules/bouwsels/bouwstuk.gd"
## A launcher: a deck with a sprung board. The kolver that comes with its feet
## into the `Veer` box is thrown up; the bouwsels module does the throwing and
## calls kick() on every peer so the board visibly gives. Change the numbers in
## springplank.tscn.

@export_group("Launch")
## Upward speed a launch gives, in metres per second, before the jumper's
## "springplank.kracht" (a fraction more). A downward speed is cancelled first.
## 14.7 throws a kolver about 6 m up.
@export_range(1.0, 40.0, 0.1) var launch_speed := 14.7
## Seconds before the same kolver can be launched again, by any launcher.
@export_range(0.05, 3.0, 0.05) var relaunch_seconds := 0.5

@export_group("Kick")
## How far the model squashes when it fires, as a share of its height.
@export_range(0.0, 0.6, 0.01) var kick_squash := 0.2
## Seconds the squash and spring back take.
@export_range(0.05, 1.5, 0.01) var kick_seconds := 0.35

var _kick: Tween


## Are these feet in `Veer`? Not the whole body: that touches the board before it
## has stepped on it, and thrown up there it would run into the edge.
func throws(feet: Vector3) -> bool:
	var part := get_node_or_null(^"Veer/Vorm") as CollisionShape3D
	if part == null or not part.shape is BoxShape3D:
		return false
	var size := (part.shape as BoxShape3D).size
	return AABB(size * -0.5, size).has_point(part.global_transform.affine_inverse() * feet)


## The board gives and springs back. Looks only.
func kick() -> void:
	var model := get_node_or_null(^"Model") as Node3D
	if model == null or kick_squash <= 0.0:
		return
	if _kick != null:
		_kick.kill()
	var wide := 1.0 + kick_squash * 0.3
	model.scale = Vector3(wide, 1.0 - kick_squash, wide)
	_kick = create_tween()
	_kick.tween_property(model, "scale", Vector3(1.0 - kick_squash * 0.15, 1.0 + kick_squash * 0.6, 1.0 - kick_squash * 0.15), kick_seconds * 0.35) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_kick.tween_property(model, "scale", Vector3.ONE, kick_seconds * 0.65) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
