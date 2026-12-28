extends Node3D
## The crew around the fire behind the start menu. They hang about: now and
## then one crouches to warm its hands, or looks up or down for a while. The
## crew are the children of this node that are dolls (modules/kolvers/pop.gd);
## each stays where the scene puts it.

const Pop = preload("res://modules/kolvers/pop.gd")

## The least and the most seconds between two things a doll does.
@export var pause := Vector2(5.0, 14.0)
## The least and the most seconds it does one.
@export var lasts := Vector2(3.0, 7.0)
## The share of those things that is a crouch by the fire, not a look.
@export_range(0.0, 1.0, 0.05) var crouch_share := 0.35
## Degrees it turns aside at most, and looks up or down, for a look.
@export_range(0.0, 90.0, 1.0) var turn := 24.0
@export_range(0.0, 60.0, 1.0) var nod := 22.0
## How fast it turns: the share it covers in a second is 1 - e^-this.
@export_range(0.1, 20.0, 0.1) var turn_rate := 2.0


## One of the crew.
class Doll:
	var body: Pop
	var home_yaw := 0.0
	var side := 0.0
	var want_side := 0.0
	var pitch := 0.0
	var want_pitch := 0.0
	var crouched := false
	var busy := false
	var left := 0.0


var _dolls: Array[Doll] = []


func _ready() -> void:
	for child in get_children():
		if child is Pop:
			var doll := Doll.new()
			doll.body = child
			doll.home_yaw = doll.body.rotation.y
			doll.left = randf_range(0.5, pause.y)
			_dolls.append(doll)


func _process(delta: float) -> void:
	var share := 1.0 - exp(-turn_rate * delta)
	for doll in _dolls:
		doll.left -= delta
		if doll.left <= 0.0:
			_change(doll)
		doll.side = lerpf(doll.side, doll.want_side, share)
		doll.pitch = lerpf(doll.pitch, doll.want_pitch, share)
		doll.body.rotation.y = doll.home_yaw + doll.side
		doll.body.show_motion(Vector2.ZERO, true, doll.crouched, doll.pitch, 0.0, delta)


func _change(doll: Doll) -> void:
	doll.busy = not doll.busy
	doll.crouched = false
	doll.want_side = 0.0
	doll.want_pitch = 0.0
	if not doll.busy:
		doll.left = randf_range(pause.x, pause.y)
		return
	doll.left = randf_range(lasts.x, lasts.y)
	if randf() < crouch_share:
		doll.crouched = true
	else:
		doll.want_side = deg_to_rad(randf_range(-turn, turn))
		doll.want_pitch = deg_to_rad(randf_range(-nod, nod))
