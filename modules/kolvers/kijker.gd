extends Node3D
## The eyes of the local player: a Camera3D under this looks over the shoulder from
## `distance` behind the kolver, or out of its eyes when that is 0. The kolver
## places it every frame.
##
## zoom_to(times) brings the view nearer by narrowing it: 1 is the camera's own
## field of view, 2 shows half as much, twice as large. The kolvers module
## offers it as set_local_zoom().
##
## The camera never passes a wall. A ball of `camera_radius` is swept from the
## eyes to the shoulder and from there back to the camera, and the camera stops
## where the ball does. This happens every time the view is placed.

const Natuur = preload("res://core/natuur.gd")

## Sideways and up from the eyes, in metres.
@export var shoulder := Vector3(0.6, 0.3, 0.0)
## How fast the view reaches a new zoom: a higher number is quicker.
@export_range(1.0, 60.0, 0.5) var zoom_rate := 14.0
## Room kept free around the camera, in metres. Keep it under the radius of
## the kolver's body, or the eyes themselves do not fit beside a wall.
@export_range(0.1, 0.34, 0.01) var camera_radius := 0.2
## How fast the camera moves back out once a wall is gone: a higher number is
## quicker. Moving in is always at once.
@export_range(1.0, 60.0, 0.5) var return_rate := 8.0

## Where the walls are. Set it before the view is placed.
var physics: Natuur
## How far behind the shoulder the camera is, in metres.
var distance := 4.5
## Up and down, in radians.
var pitch := 0.0
## How many times nearer the view is now.
var zoom := 1.0
var _zoom_wanted := 1.0
var _own_fov := 0.0
## Share of the way to the shoulder, and metres behind it, the camera is now.
var _shoulder_share := 1.0
var _back := INF

@onready var camera: Camera3D = get_node("Camera")


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func place(eyes: Vector3, yaw: float) -> void:
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), eyes)
	camera.basis = Basis.IDENTITY
	if distance <= 0.0:
		camera.position = Vector3.ZERO
		return
	var aside := global_basis * shoulder
	_shoulder_share = _ease_out(_shoulder_share, physics.sweep(camera_radius, global_position, aside))
	global_position += aside * _shoulder_share
	var back := global_basis.z * distance
	_back = _ease_out(_back, distance * physics.sweep(camera_radius, global_position, back))
	camera.position = Vector3(0.0, 0.0, _back)


## This far (0 to 1) on the way from where place() put it to `there`.
func visit(there: Transform3D, share: float) -> void:
	camera.global_transform = there if share >= 1.0 else camera.global_transform.interpolate_with(there, share)


## In at once, out smoothly; never past `free`.
func _ease_out(now: float, free: float) -> float:
	if now >= free:
		return free
	return lerpf(now, free, 1.0 - exp(-return_rate * get_process_delta_time()))


func zoom_to(times: float) -> void:
	_zoom_wanted = maxf(times, 1.0)


func _process(delta: float) -> void:
	if is_equal_approx(zoom, _zoom_wanted):
		return
	if _own_fov <= 0.0:
		_own_fov = camera.fov
	zoom = lerpf(zoom, _zoom_wanted, 1.0 - exp(-zoom_rate * delta))
	if absf(zoom - _zoom_wanted) < 0.002:
		zoom = _zoom_wanted
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_own_fov) * 0.5) / zoom))
