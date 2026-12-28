extends "res://modules/torens/toren.gd"
## The golf mill: a mill with a club for a sail. It catches balls of any stof
## and strikes them on to who is hungry (the aanvoer module decides; its role
## and numbers are the exports "Part in the supply"). The barn (role "schuur")
## uses this script too. It eats nothing: a mill has the wind.
##
## Nodes, besides Vorm and Basis:
##   Draai           Node3D that turns to where it strikes
##   Draai/Kolf      Node3D at the hub: the club, swinging around its X axis
##   Voorraad        Node3D whose children are the balls it holds: as many
##                   show as it has, at most all

@export_group("Swing")
## Degrees the club is drawn back at rest.
@export_range(0.0, 180.0, 1.0) var drawn_back := 75.0
## Degrees it swings through past the ball.
@export_range(0.0, 180.0, 1.0) var follow_through := 95.0
## Seconds it takes to swing, and to draw back again.
@export_range(0.02, 2.0, 0.01) var swing_seconds := 0.16
@export_range(0.05, 5.0, 0.05) var draw_seconds := 0.9
@export_range(0.5, 30.0, 0.5) var turn_speed := 7.0

var _aim := Vector3.ZERO
var _swing: Tween

@onready var _turning: Node3D = get_node_or_null(^"Draai")
@onready var _club: Node3D = get_node_or_null(^"Draai/Kolf")
@onready var _store: Node3D = get_node_or_null(^"Voorraad")


func _on_finished() -> void:
	if _club != null:
		_club.rotation.x = deg_to_rad(drawn_back)
	_show_held(0)


func _work(delta: float) -> void:
	if _turning != null and _aim != Vector3.ZERO and not headless():
		turn_toward(_turning, _aim, turn_speed, delta)


func show_relay(to: Vector3, held: int, struck: bool) -> void:
	if headless():
		return
	_show_held(held)
	if not struck:
		return
	_aim = to
	if _turning != null:
		turn_toward(_turning, to, 1000.0, 1.0)
	if _club == null:
		return
	if _swing != null:
		_swing.kill()
	_swing = create_tween()
	_club.rotation.x = 0.0
	_swing.tween_property(_club, "rotation:x", -deg_to_rad(follow_through), swing_seconds).set_ease(Tween.EASE_OUT)
	_swing.tween_property(_club, "rotation:x", deg_to_rad(drawn_back), draw_seconds).set_trans(Tween.TRANS_SINE)


func _show_held(count: int) -> void:
	if _store == null:
		return
	for index in _store.get_child_count():
		(_store.get_child(index) as Node3D).visible = index < count
