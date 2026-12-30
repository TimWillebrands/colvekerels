extends RefCounted
## The shape of a stroke of the brush over the ground: what the brush covered, as an edge
## and triangles in the world. It grows with each point, so that painting stays quick.
##
##   var shape := Streek.new(ground)      ground(point) -> float or null
##   shape.add(Vector4(x, y, z, radius))

const SIDES := 18
const LIFT := 0.06

var points: Array[Vector4] = []
var edges: Array[PackedVector3Array] = []
## Three places for each triangle.
var faces := PackedVector3Array()

var _ground: Callable
var _above := PackedFloat64Array()     # how high each point is over the ground
var _parts: Array[PackedVector2Array] = []
var _stale := false


func _init(ground: Callable, from: Array = []) -> void:
	_ground = ground
	for point: Vector4 in from:
		add(point)


func add(point: Vector4) -> void:
	var corners := _around(point)
	if not points.is_empty():
		corners.append_array(_around(points[-1]))
	points.append(point)
	var piece := Geometry2D.convex_hull(corners)
	piece.remove_at(piece.size() - 1)     # it closes itself
	var apart: Array[PackedVector2Array] = []
	for part in _parts:
		var merged := Geometry2D.merge_polygons(part, piece)
		# A hole is told as a polygon that goes round the other way: it stays open to the
		# eye, as the edge around it is not drawn.
		var whole := merged.filter(func(one: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(one))
		if whole.size() == 1:
			piece = whole[0]
		else:
			apart.append(part)
	apart.append(piece)
	_parts = apart
	_stale = true


## The ground under it was made again.
func lay_again() -> void:
	_stale = true


## The edges and triangles as they are now.
func settle() -> void:
	if not _stale:
		return
	_stale = false
	_above.clear()
	for point in points:
		_above.append(maxf(point.y - _height(Vector3(point.x, 0.0, point.z)), 0.0))
	edges.clear()
	faces.clear()
	for part in _parts:
		var laid := PackedVector3Array()
		for corner in part:
			laid.append(_laid(corner))
		for index in Geometry2D.triangulate_polygon(part):
			faces.append(laid[index])
		laid.append(laid[0])
		edges.append(laid)


static func _around(point: Vector4) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for side in SIDES:
		var angle := TAU * side / SIDES
		ring.append(Vector2(point.x + cos(angle) * point.w, point.z + sin(angle) * point.w))
	return ring


## As high over the ground as the points around it are: a stroke that goes over a roof or a
## cow goes up and down there without a tear.
func _laid(corner: Vector2) -> Vector3:
	var all := 0.0
	var weight := 0.0
	for index in points.size():
		var near := 1.0 / (corner.distance_squared_to(Vector2(points[index].x, points[index].z)) + 0.05 * points[index].w * points[index].w)
		near *= near
		all += near * _above[index]
		weight += near
	return Vector3(corner.x, _height(Vector3(corner.x, 0.0, corner.y)) + all / weight + LIFT, corner.y)


func _height(at: Vector3) -> float:
	var ground: Variant = _ground.call(at)
	return float(ground) if ground != null else 0.0
