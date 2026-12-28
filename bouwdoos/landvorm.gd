@tool
class_name Landvorm
extends Path3D
## What all shapes of the land have in common (`Heuvel`, `Dijk`, `Golving`).
## A `Veld` in the same level reads every one of them and raises or lowers its
## ground, in the order of the scene tree. Without one a field is flat.
##
## Steepness decides how a slope plays (modules/kolvers): up to 45 degrees a
## kolver walks and a tower wants less than 10; from 45 degrees on nobody
## stands and everybody surfs. Height divided by the width of the slope is the
## tangent: 1 is 45 degrees, 1.2 is 50.
##
## For whoever adds a shape:
##   shape_at(point) -> Vector2   x: its height there in metres, y: how much of
##                                it counts, 0 to 1. `point` is in the world,
##                                seen from above.
##   bounds() -> Rect2            outside it shape_at() counts for nothing
##   changed_shape                sent when it should be read again
##
## A `firm` shape is in group "vaste_grond": on a boggy field it is an island.

signal changed_shape
## For a boggy `Veld`: lay the mist again.
signal ground_changed

const GROUP := &"landvorm"
const FIRM_GROUP := &"vaste_grond"

## How the shape meets what lies there already.
enum Meets {
	## On top of it (or, with a height below 0, out of it).
	ADD,
	## The highest of the two: dunes that run into each other.
	HIGHEST,
	## In its place: the top is level at the node's own height, whatever lies
	## under it. For a terp, a yard, a tower's place.
	LEVEL,
}

@export var meets := Meets.HIGHEST:
	set(value):
		meets = value
		_changed()
## How much sand lies on it instead of grass.
@export_range(0.0, 1.0, 0.05) var sand := 0.0:
	set(value):
		sand = value
		_changed()
## How trodden its ground is: a yard, the crown of a dike.
@export_range(0.0, 1.0, 0.05) var worn := 0.0:
	set(value):
		worn = value
		_changed()
## On: firm ground, even on a boggy field.
@export var firm := false:
	set(value):
		firm = value
		if firm:
			add_to_group(FIRM_GROUP)
		elif is_in_group(FIRM_GROUP):
			remove_from_group(FIRM_GROUP)
		ground_changed.emit()
## It is firm where at least this share of it stands.
@export_range(0.0, 1.0, 0.01) var firm_from := 0.25


func _enter_tree() -> void:
	add_to_group(GROUP)
	set_notify_transform(Engine.is_editor_hint())
	if not curve_changed.is_connected(_changed):
		curve_changed.connect(_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_changed()


func shape_at(_point: Vector3) -> Vector2:
	return Vector2.ZERO


func bounds() -> Rect2:
	return Rect2()


## True when it is firm and the point lies on it, seen from above.
func covers(point: Vector3, _slack: float = 0.0) -> bool:
	return firm and bounds().has_point(Vector2(point.x, point.z)) and shape_at(point).y >= firm_from


## The ground `height` with this shape laid over it.
func lay(height: float, shape: Vector2) -> float:
	match meets:
		Meets.ADD:
			return height + shape.x * shape.y
		Meets.HIGHEST:
			return maxf(height, global_position.y + shape.x * shape.y)
	return lerpf(height, global_position.y + shape.x, shape.y)


## A slope from 0 at its foot to 1 at its top: straight, or rounded off.
static func slope(t: float, rounding: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return lerpf(t, t * t * (3.0 - 2.0 * t), rounding)


func _changed() -> void:
	if is_inside_tree():
		changed_shape.emit()
