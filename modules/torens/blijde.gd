extends "res://modules/torens/schiettoren.gd"
## The trebuchet: a shooting tower whose arm throws. The stone
## leaves near the top of the swing; then the arm is wound back slowly, until
## the next one.
##
## Nodes, besides those of schiettoren.gd:
##   Kop/Arm         Node3D at the axle, its long end toward -Z
##   Kop/Arm/Steen   optional: the stone in the sling, gone while it flies

@export_group("Arm")
## Degrees the long end hangs down at rest, and how far it is up when the
## stone leaves and when it comes to a stop.
@export_range(-90.0, 0.0, 1.0) var rest_degrees := -50.0
@export_range(0.0, 180.0, 1.0) var release_degrees := 85.0
@export_range(0.0, 180.0, 1.0) var end_degrees := 108.0
## Seconds before the stone leaves in which the arm swings.
@export_range(0.05, 1.0, 0.01) var swing_seconds := 0.32
## Seconds it takes to wind it back.
@export_range(0.1, 20.0, 0.1) var wind_seconds := 3.4

var _swing: Tween

@onready var _arm: Node3D = get_node_or_null(^"Kop/Arm")
@onready var _stone: Node3D = get_node_or_null(^"Kop/Arm/Steen")


func _ready() -> void:
	super()
	if _arm != null:
		_arm.rotation.x = deg_to_rad(rest_degrees)


func play_act(target: int, target_pos: Vector3, delay: float) -> void:
	super(target, target_pos, delay)
	if _arm == null or headless():
		return
	if _swing != null:
		_swing.kill()
	_arm.rotation.x = deg_to_rad(rest_degrees)
	var seconds := minf(swing_seconds, maxf(delay, 0.05))
	_swing = create_tween()
	_swing.tween_interval(maxf(delay - seconds, 0.0))
	_swing.tween_property(_arm, "rotation:x", deg_to_rad(release_degrees), seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_swing.tween_callback(_show_stone.bind(false))
	_swing.tween_property(_arm, "rotation:x", deg_to_rad(end_degrees), 0.18).set_ease(Tween.EASE_OUT)
	_swing.tween_property(_arm, "rotation:x", deg_to_rad(end_degrees - 14.0), 0.3).set_trans(Tween.TRANS_SINE)
	_swing.tween_property(_arm, "rotation:x", deg_to_rad(rest_degrees), wind_seconds).set_trans(Tween.TRANS_SINE)
	_swing.tween_callback(_show_stone.bind(true))


func _show_stone(on: bool) -> void:
	if _stone != null:
		_stone.visible = on
