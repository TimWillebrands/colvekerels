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

## The line in the world, a place every `_step` metres (about half a metre),
## and the box around it.
var _line := PackedVector3Array()
var _step := 0.5
var _box := Rect2()
var _from := Transform3D()


func shape_at(point: Vector3) -> Vector2:
	_read()
	if _line.size() < 2:
		return Vector2.ZERO
	var at := Vector2(point.x, point.z)
	var best := INF
	var found := 0
	var share := 0.0
	# Every fourth piece first, then the ones around the nearest.
	var index := 0
	while index < _line.size():
		var d := at.distance_squared_to(Vector2(_line[index].x, _line[index].z))
		if d < best:
			best = d
			found = index
		index += 4
	best = INF
	var nearest := Vector2.ZERO
	for piece in range(maxi(found - 4, 0), mini(found + 4, _line.size() - 1)):
		var a := Vector2(_line[piece].x, _line[piece].z)
		var b := Vector2(_line[piece + 1].x, _line[piece + 1].z)
		var way := b - a
		var t := clampf((at - a).dot(way) / maxf(way.length_squared(), 0.000001), 0.0, 1.0)
		var d := at.distance_squared_to(a + way * t)
		if d < best:
			best = d
			nearest = a + way * t
			found = piece
			share = t
	var d := sqrt(best)
	var ahead := Vector2(_line[found + 1].x - _line[found].x, _line[found + 1].z - _line[found].z)
	var top := height + lerpf(_line[found].y, _line[found + 1].y, share) - global_position.y
	if ends > 0.0:
		var along := (found + share) * _step
		var left := (_line.size() - 1) * _step - along
		top *= smoothstep(0.0, ends, minf(along, left))
	var angle := angle_right if ahead.cross(at - nearest) > 0.0 else angle_left
	var foot := absf(top) / tan(deg_to_rad(angle))
	var off := maxf(d - crest * 0.5, 0.0)
	if off >= foot:
		return Vector2.ZERO
	return Vector2(top, slope(1.0 - off / foot, rounding))


func bounds() -> Rect2:
	_read()
	return _box


func _read() -> void:
	if not _line.is_empty() and _from == global_transform:
		return
	_from = global_transform
	_line = PackedVector3Array()
	_box = Rect2()
	if curve == null or curve.point_count < 2:
		return
	var length := curve.get_baked_length()
	var pieces := maxi(int(round(length * 2.0)), 1)
	_step = length / pieces
	for index in pieces + 1:
		_line.append(global_transform * curve.sample_baked(length * index / pieces, true))
	_box = Rect2(_line[0].x, _line[0].z, 0.0, 0.0)
	var highest := 0.0
	for point in _line:
		_box = _box.expand(Vector2(point.x, point.z))
		highest = maxf(highest, absf(height + point.y - global_position.y))
	_box = _box.grow(crest * 0.5 + highest / tan(deg_to_rad(minf(angle_left, angle_right))))


func _changed() -> void:
	_line = PackedVector3Array()
	super()
