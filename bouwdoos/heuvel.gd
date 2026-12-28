@tool
class_name Heuvel
extends Landvorm
## A hill, a terp or, with a height below 0, a hollow. Its origin is its
## middle, on the ground. Turn the node to turn an oval one. It needs no curve.
## See `Landvorm` for how it meets the land around it.

## Metres from the middle to the foot.
@export_range(1.0, 120.0, 0.5) var radius := 12.0:
	set(value):
		radius = value
		_changed()
## The other way across: 1 round, less is an oval, long along its X axis.
@export_range(0.1, 1.0, 0.01) var roundness := 1.0:
	set(value):
		roundness = value
		_changed()
## Metres the top lies above the node. Below 0: a hollow.
@export_range(-12.0, 25.0, 0.1) var height := 4.0:
	set(value):
		height = value
		_changed()
## Metres from the middle that are level: the top of a terp.
@export_range(0.0, 100.0, 0.5) var top := 0.0:
	set(value):
		top = value
		_changed()
## 0: a straight slope from top to foot, good to surf on. 1: round over the top
## and at the foot; halfway it is half as steep again as a straight one.
@export_range(0.0, 1.0, 0.05) var rounding := 1.0:
	set(value):
		rounding = value
		_changed()


func shape_at(point: Vector3) -> Vector2:
	var local := global_transform.affine_inverse() * Vector3(point.x, global_position.y, point.z)
	var d := Vector2(local.x, local.z / roundness).length()
	if d >= radius:
		return Vector2.ZERO
	return Vector2(height, slope((radius - d) / maxf(radius - top, 0.01), rounding))


func bounds() -> Rect2:
	var middle := Vector2(global_position.x, global_position.z)
	return Rect2(middle - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
