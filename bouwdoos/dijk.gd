@tool
class_name Dijk
extends Landvorm
## A long rise along a line you draw: a dike, a ridge of dunes, the bank of a
## harbour; with a height below 0, a gully. Seen along the line, `angle_left`
## and `angle_right` are its two sides, so a dune gets one long side to climb
## and one steep side to surf. Lift or lower a point of the line and the crest
## goes with it; the sides keep their angle and grow narrower. See `Landvorm` for how it meets the land around it.

## Metres the crest lies above the line.
@export_range(-12.0, 25.0, 0.1) var height := 2.5:
	set(value):
		height = value
		_changed()
## Metres across the crest that are level.
@export_range(0.0, 60.0, 0.25) var crest := 3.0:
	set(value):
		crest = value
		_changed()
## How steep its side is on the left of the line, in degrees. Up to 40 a kolver
## walks up; 48 to 55 is good to surf on.
@export_range(5.0, 75.0, 1.0) var angle_left := 30.0:
	set(value):
		angle_left = value
		_changed()
## The same on the right.
@export_range(5.0, 75.0, 1.0) var angle_right := 30.0:
	set(value):
		angle_right = value
		_changed()
## Metres over which it comes up out of the land at each end.
@export_range(0.0, 60.0, 0.5) var ends := 6.0:
	set(value):
		ends = value
		_changed()
## 0: straight slopes, good to surf on. 1: rounded off.
@export_range(0.0, 1.0, 0.05) var rounding := 0.3:
	set(value):
		rounding = value
		_changed()


func _kind() -> Kind:
	return Kind.DIKE


## A point about every half metre.
func _line() -> PackedVector3Array:
	var points := PackedVector3Array()
	if curve == null or curve.point_count < 2:
		return points
	var length := curve.get_baked_length()
	var pieces := maxi(int(round(length * 2.0)), 1)
	for index in pieces + 1:
		points.append(global_transform * curve.sample_baked(length * index / pieces, true))
	return points
