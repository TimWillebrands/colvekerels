extends Camera3D
## The camera behind the start menu. It breathes, and it leans a little after
## the mouse, so that near and far slide along each other. Its place in the
## scene is the middle of all that.

## Metres it wanders by itself, across and up, and how fast.
@export var breath := Vector2(0.12, 0.05)
@export_range(0.0, 3.0, 0.01) var breath_speed := 0.28
## Metres it moves with the mouse at the edge of the window.
@export var follows := Vector2(0.45, 0.18)
## How fast it follows: the share it covers in a second is 1 - e^-this.
@export_range(0.1, 20.0, 0.1) var follow_rate := 2.2
## Metres ahead of what stays in its place in the picture.
@export_range(1.0, 200.0, 0.5) var turns_around := 14.0

var _rest := Transform3D.IDENTITY
var _lean := Vector2.ZERO
var _time := 0.0


func _ready() -> void:
	_rest = transform


func _process(delta: float) -> void:
	_time += delta
	# The mouse of the window: the view is a picture of its own without one.
	var window := get_tree().root
	var size := window.get_visible_rect().size
	var mouse := window.get_mouse_position() / size.max(Vector2.ONE) * 2.0 - Vector2.ONE
	mouse = mouse.clamp(-Vector2.ONE, Vector2.ONE)
	_lean = _lean.lerp(mouse, 1.0 - exp(-follow_rate * delta))
	var beat := _time * breath_speed * TAU
	var off := Vector3(
			_lean.x * follows.x + sin(beat * 0.43) * breath.x,
			-_lean.y * follows.y + sin(beat * 0.61 + 1.0) * breath.y,
			0.0)
	var at := _rest * off
	var ahead := _rest * Vector3(0.0, 0.0, -turns_around)
	transform = Transform3D(Basis.looking_at(ahead - at, _rest.basis.y), at)
