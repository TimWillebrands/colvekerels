extends SUCCCamera
## SUCC's camera, moved over the shoulder in third person. The distance behind
## the kolver is `third_person_distance` in the kolver's config.
##
## zoom_to(times) brings the view nearer by narrowing it: 1 is the camera's own
## field of view, 2 shows half as much, twice as large. The kolvers module
## offers it as set_local_zoom().
##
## The camera never passes a wall. A ball of `camera_radius` is swept from the
## eyes to the shoulder and from there back to the camera, and the camera stops
## where the ball does. This happens every time the view is placed: the
## SpringArm3D's own probe is off, because it runs once per tick, behind a view
## that turns every frame, and starts at the shoulder, which may already be
## inside a wall.

const Layers = preload("res://core/layers.gd")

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

## How many times nearer the view is now.
var zoom := 1.0
var _zoom_wanted := 1.0
var _own_fov := 0.0
## Share of the way to the shoulder, and metres behind it, the camera is now.
var _shoulder_share := 1.0
var _distance := INF
var _probe := SphereShape3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()


func _enter_tree() -> void:
	set_physics_process_internal(false)
	_sweep.shape = _probe
	_sweep.collision_mask = Layers.WORLD


func place(origin: Vector3, facing: float) -> void:
	super(origin, facing)
	if camera == null:
		return
	if spring_length <= 0.0:
		camera.position = Vector3.ZERO
		return
	_probe.radius = camera_radius
	var aside := global_basis * shoulder
	_shoulder_share = _ease_out(_shoulder_share, _free_share(global_position, aside))
	global_position += aside * _shoulder_share
	var back := global_basis.z * spring_length
	_distance = _ease_out(_distance, spring_length * _free_share(global_position, back))
	camera.position = Vector3(0.0, 0.0, _distance)


## The share of `motion` the ball can go from `from` before it meets the world.
func _free_share(from: Vector3, motion: Vector3) -> float:
	_sweep.transform = Transform3D(Basis.IDENTITY, from)
	_sweep.motion = motion
	return get_world_3d().direct_space_state.cast_motion(_sweep)[0]


## In at once, out smoothly; never past `free`.
func _ease_out(now: float, free: float) -> float:
	if now >= free:
		return free
	return lerpf(now, free, 1.0 - exp(-return_rate * get_process_delta_time()))


func zoom_to(times: float) -> void:
	_zoom_wanted = maxf(times, 1.0)


func _process(delta: float) -> void:
	if camera == null or is_equal_approx(zoom, _zoom_wanted):
		return
	if _own_fov <= 0.0:
		_own_fov = camera.fov
	zoom = lerpf(zoom, _zoom_wanted, 1.0 - exp(-zoom_rate * delta))
	if absf(zoom - _zoom_wanted) < 0.002:
		zoom = _zoom_wanted
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(_own_fov) * 0.5) / zoom))
