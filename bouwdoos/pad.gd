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
##
## On land with hills (`Landvorm`) the road follows the ground: draw it flat,
## and the `Veld` tells it how high the land lies along it (`lay_on`) and makes
## the ground level across its width. Distances stay as seen from above.

## The height of the land under the road or its width changed. When its course
## changes, Path3D emits `curve_changed`.
signal laid

const GROUP := &"pad"

## How wide the road is, in metres. Walkers spread over it and nothing is
## built on it, though build pieces may cross high above it.
@export_range(0.5, 12.0, 0.1) var width := 3.0:
	set(value):
		width = value
		laid.emit()
## Which road this is when a level has more than one. Lowest first.
@export var lane := 0
## On: the road lies on the hills of its level. Off: it keeps the height it is
## drawn at, as over a bridge.
@export var follows_ground := true:
	set(value):
		follows_ground = value
		if is_inside_tree():
			curve_changed.emit()
## On: where the road runs through a `Sloot` it goes down to the bed, as for
## who wades ashore over a beach. Off: it runs level across, as over a dam or a
## jetty.
@export var wades := false:
	set(value):
		wades = value
		if is_inside_tree():
			curve_changed.emit()
## Metres of road over which bumps in the land are evened out.
@export_range(0.0, 40.0, 0.5) var even_out := 8.0:
	set(value):
		even_out = value
		if is_inside_tree():
			curve_changed.emit()
## Metres beside the road over which its level ground runs into the land.
@export_range(0.5, 20.0, 0.25) var shoulder := 3.0:
	set(value):
		shoulder = value
		if is_inside_tree():
			curve_changed.emit()

## How high the land lies along the road, a value every `_rise_step` metres
## from its start. Empty on a level without hills.
var _rise := PackedFloat32Array()
var _rise_step := 1.0


func _enter_tree() -> void:
	add_to_group(GROUP)


func length() -> float:
	return curve.get_baked_length() if curve != null else 0.0


## The middle of the road at this distance, in world space.
func point_at(distance: float) -> Vector3:
	if curve == null or curve.point_count == 0:
		return global_position
	var at := clampf(distance, 0.0, length())
	return global_transform * curve.sample_baked(at, true) + Vector3.UP * rise_at(at)


## A `Veld` tells how high the land lies along the road: metres above the
## drawn line, one value every `step` metres. Empty: flat land.
func lay_on(rise: PackedFloat32Array, step: float) -> void:
	_rise = rise
	_rise_step = maxf(step, 0.01)
	laid.emit()


## True when the land lifts the road off its drawn line.
func on_hills() -> bool:
	return not _rise.is_empty()


## Metres the land lifts the road above its drawn line at this distance.
func rise_at(distance: float) -> float:
	if _rise.is_empty():
		return 0.0
	var at := clampf(distance / _rise_step, 0.0, _rise.size() - 1.0)
	var index := mini(int(at), _rise.size() - 1)
	return lerpf(_rise[index], _rise[mini(index + 1, _rise.size() - 1)], at - index)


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
	if not _rise.is_empty():
		# The drawn line lies flat: how high the point is says nothing.
		point.y = global_position.y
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
	if not _rise.is_empty():
		var so_far := 0.0
		var last := middle[0]
		for index in middle.size():
			so_far += last.distance_to(middle[index])
			last = middle[index]
			middle[index].y += rise_at(so_far)
	var at := Vector2(point.x, point.z)
	for index in middle.size() - 1:
		var from := Vector2(middle[index].x, middle[index].z)
		var to := Vector2(middle[index + 1].x, middle[index + 1].z)
		if at.distance_to(from) <= radius + from.distance_to(to):
			out.append(middle[index])
			out.append(middle[index + 1])
	return out
