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
## How high each shape is at a place is in the core: slarp/land/vorm.slarp. A new
## shape gets a kind and a row of numbers there. Here it is a script with an
## export for each of those numbers, `_kind()` and, if it needs one, `_line()`.
##
##   numbers()       everything the core has to know of it, for the `Veld`
##   changed_shape   sent when it should be read again
##
## A `firm` shape is in group "vaste_grond": on a boggy field it is an island.

const Kit = preload("res://bouwdoos/kit.gd")

signal changed_shape
## For a boggy `Veld`: lay the mist again.
signal ground_changed

const GROUP := &"landvorm"
const FIRM_GROUP := &"vaste_grond"

## The kinds of the core, in its order.
enum Kind { HILL, DIKE, ROLL }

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

var _form := Kern.make(&"SlarpForm")
## Where the node was when the core last heard its numbers.
var _told_at := Transform3D()
var _told := false


func _enter_tree() -> void:
	add_to_group(GROUP)
	set_notify_transform(Kit.is_edited())
	if not curve_changed.is_connected(_changed):
		curve_changed.connect(_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_changed()


func _kind() -> Kind:
	return Kind.HILL


## The line it follows in the world, in even steps. Empty for a shape without.
func _line() -> PackedVector3Array:
	return PackedVector3Array()


## The arguments of `lay` of SlarpLand and `shape` of SlarpForm.
func numbers() -> Array:
	var back := global_basis.inverse()
	var place := {
		"x": global_position.x, "y": global_position.y, "z": global_position.z,
		"xx": back.x.x, "xz": back.z.x, "zx": back.x.z, "zz": back.z.z,
		"meets": meets, "sand": sand, "worn": worn,
	}
	var line := _line()
	var step := curve.get_baked_length() / (line.size() - 1) if line.size() > 1 else 0.0
	return [_kind(), Kern.row(place, _form.place_names()),
			Kern.row(self, _form.form_names(_kind())), line.to_byte_array(), step]


## True when it is firm and the point lies on it, seen from above.
func covers(point: Vector3, _slack: float = 0.0) -> bool:
	if not firm:
		return false
	if not _told or _told_at != global_transform:
		_form.callv(&"shape", numbers())
		_told_at = global_transform
		_told = true
	return _form.stands(point, firm_from)


func _changed() -> void:
	_told = false
	if is_inside_tree():
		changed_shape.emit()
