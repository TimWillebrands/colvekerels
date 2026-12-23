@tool
class_name Pad
extends Path3D
## The road the enemy takes: a Path3D drawn in the editor, from where they
## appear to the thing they are after. Draw it on the ground; whoever walks
## it decides how high above it they float.
##
## Modules find it with arena.markers("pad") and ask it where the road is.
## Distances are metres along the road, from 0 at its start to length().
## covers() says whether a point is on the road, seen from above and at any
## height; runs_near() gives the short straight runs of its middle around a
## point, for who must know how high something hangs above it.

const GROUP := &"pad"

## How wide the road is, in metres. Walkers spread over it and nothing is
## built on it, though build pieces may cross high above it.
@export_range(0.5, 12.0, 0.1) var width := 3.0
## Which road this is when a level has more than one. Lowest first.
@export var lane := 0


func _enter_tree() -> void:
	add_to_group(GROUP)


func length() -> float:
	return curve.get_baked_length() if curve != null else 0.0


## The middle of the road at this distance, in world space.
func point_at(distance: float) -> Vector3:
	if curve == null or curve.point_count == 0:
		return global_position
	return global_transform * curve.sample_baked(clampf(distance, 0.0, length()), true)


## The way the road runs at this distance: flat, one metre long.
func forward_at(distance: float) -> Vector3:
	var total := length()
	if total < 0.2:
		return Vector3.FORWARD
	var from := clampf(distance - 0.1, 0.0, total - 0.2)
	var along := point_at(from + 0.2) - point_at(from)
	along.y = 0.0
	return along.normalized() if along.length_squared() > 0.000001 else Vector3.FORWARD


## To the right of someone walking the road at this distance.
func side_at(distance: float) -> Vector3:
	return forward_at(distance).cross(Vector3.UP).normalized()


## The distance along the road that is nearest to a point in the world.
func nearest_offset(point: Vector3) -> float:
	if curve == null or curve.point_count == 0:
		return 0.0
	return curve.get_closest_offset(global_transform.affine_inverse() * point)


## How far a point in the world is from the middle of the road, seen from above.
func distance_to(point: Vector3) -> float:
	var nearest := point_at(nearest_offset(point))
	return Vector2(point.x - nearest.x, point.z - nearest.z).length()


## True when the point is on the road or within `margin` of its edge.
func covers(point: Vector3, margin: float = 0.0) -> bool:
	return distance_to(point) <= width * 0.5 + margin


## The straight runs the road's middle is made of that come within `radius`
## metres of a point, seen from above: their ends in the world, two by two.
func runs_near(point: Vector3, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	if curve == null:
		return out
	var middle := global_transform * curve.get_baked_points()
	var at := Vector2(point.x, point.z)
	for index in middle.size() - 1:
		var from := Vector2(middle[index].x, middle[index].z)
		var to := Vector2(middle[index + 1].x, middle[index + 1].z)
		if at.distance_to(from) <= radius + from.distance_to(to):
			out.append(middle[index])
			out.append(middle[index + 1])
	return out
