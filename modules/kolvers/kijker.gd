extends SUCCCamera
## SUCC's camera, moved over the shoulder in third person. The distance behind
## the kolver is `third_person_distance` in the kolver's config.
##
## zoom_to(times) brings the view nearer by narrowing it: 1 is the camera's own
## field of view, 2 shows half as much, twice as large. The kolvers module
## offers it as set_local_zoom().

## Sideways and up from the eyes, in metres.
@export var shoulder := Vector3(0.6, 0.3, 0.0)
## How fast the view reaches a new zoom: a higher number is quicker.
@export_range(1.0, 60.0, 0.5) var zoom_rate := 14.0

## How many times nearer the view is now.
var zoom := 1.0
var _zoom_wanted := 1.0
var _own_fov := 0.0


func place(origin: Vector3, facing: float) -> void:
	super(origin, facing)
	if spring_length > 0.0:
		global_position += global_basis * shoulder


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
