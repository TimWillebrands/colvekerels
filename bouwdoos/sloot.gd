@tool
class_name Sloot
extends Path3D
## Water that cuts into the ground: a stream, a ditch, or (drawn wide along an
## edge) a harbour or the sea. Draw it like a road. A `Veld` lowers its ground
## along it; a `Water` plane at the right height fills it.
##
## Found through the group "sloot". Distances are seen from above.

const GROUP := &"sloot"

## Width of the flat bed, in metres.
@export_range(0.5, 200.0, 0.1) var width := 4.0:
	set(value):
		width = value
		_changed()
## How far the bed lies below the ground.
@export_range(0.1, 10.0, 0.05) var depth := 1.2:
	set(value):
		depth = value
		_changed()
## Width of the sloping bank on each side, in metres.
@export_range(0.0, 20.0, 0.1) var bank := 1.6:
	set(value):
		bank = value
		_changed()


func _enter_tree() -> void:
	add_to_group(GROUP)


## How far a point in the world is from the middle line, seen from above.
func distance_to(point: Vector3) -> float:
	if curve == null or curve.point_count == 0:
		return INF
	var local := global_transform.affine_inverse() * point
	var nearest := global_transform * curve.get_closest_point(local)
	return Vector2(point.x - nearest.x, point.z - nearest.z).length()


## True when the point lies in the water or on its bank, plus `margin`.
func covers(point: Vector3, margin: float = 0.0) -> bool:
	return distance_to(point) <= width * 0.5 + bank + margin


## How far the ground is lowered at a distance `d` from the middle line.
func lowering(d: float) -> float:
	var half := width * 0.5
	if d <= half:
		return depth
	if bank <= 0.0 or d >= half + bank:
		return 0.0
	var t := 1.0 - (d - half) / bank
	return depth * t * t * (3.0 - 2.0 * t)


func _changed() -> void:
	if is_inside_tree():
		curve_changed.emit()
