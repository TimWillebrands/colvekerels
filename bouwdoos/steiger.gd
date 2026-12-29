@tool
class_name Steiger
extends Path3D
## A wooden way on posts: a jetty over water or a bridge over a street. Draw
## it as a line; its points carry the deck, so a point 3 m up is a deck 3 m up.
## The model is one length of it, its top at y 0, laid end to end along the
## line. It is solid as one smooth strip.
##
## In group "dek" while `carries_road`: a `Pad` drawn over it takes the height of the deck
## (`tops`), and the ground under it is left alone.

const GROUP := &"dek"
const MARK := &"bouwsel"
## Metres between two looks at the line.
const STEP := 0.5

@export var model: PackedScene:
	set(value):
		model = value
		_queue_rebuild()
## Metres one model covers along the line.
@export_range(0.25, 20.0, 0.05) var piece_length := 2.5:
	set(value):
		piece_length = value
		_queue_rebuild()
## Width of the deck that carries feet and balls.
@export_range(0.5, 20.0, 0.1) var width := 4.0:
	set(value):
		width = value
		_queue_rebuild()
## Width of the deck of the model: it is drawn wider or narrower to fit `width`.
@export_range(0.5, 20.0, 0.1) var model_width := 4.0:
	set(value):
		model_width = value
		_queue_rebuild()
## On: a `Pad` that runs over it takes its height. Off for stairs, and for
## planks from roof to roof high above a road, which must not lift that road.
@export var carries_road := true:
	set(value):
		carries_road = value
		if is_inside_tree():
			if value:
				add_to_group(GROUP)
			else:
				remove_from_group(GROUP)
			curve_changed.emit()
## The one road it carries, by its lane, where another road passes under it.
## -1: every road drawn over it.
@export_range(-1, 20) var only_lane := -1:
	set(value):
		only_lane = value
		if is_inside_tree():
			curve_changed.emit()
@export_range(0.05, 2.0, 0.01) var thickness := 0.2:
	set(value):
		thickness = value
		_queue_rebuild()

var _pending := false
var _line := PackedVector3Array()


func _enter_tree() -> void:
	if carries_road:
		add_to_group(GROUP)


func _ready() -> void:
	curve_changed.connect(_queue_rebuild)
	_rebuild()


func carries(lane: int) -> bool:
	return carries_road and (only_lane < 0 or lane == only_lane)


## The height of the deck in the world above or under each of these points. NAN: not
## there.
func tops(points: PackedVector3Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(points.size())
	out.fill(NAN)
	var line := _world_line()
	if line.is_empty():
		return out
	var here := Rect2(line[0].x, line[0].z, 0.0, 0.0)
	for point in line:
		here = here.expand(Vector2(point.x, point.z))
	here = here.grow(width * 0.5 + STEP)
	for index in points.size():
		var at := Vector2(points[index].x, points[index].z)
		if here.has_point(at):
			out[index] = _top_at(line, at)
	return out


func _top_at(line: PackedVector3Array, at: Vector2) -> float:
	var best := width * 0.5 + 0.05
	var top := NAN
	for index in line.size() - 1:
		var a := Vector2(line[index].x, line[index].z)
		var b := Vector2(line[index + 1].x, line[index + 1].z)
		var run := b - a
		if run.length_squared() < 0.000001:
			continue
		var t := (at - a).dot(run) / run.length_squared()
		if t < -0.01 or t > 1.01:
			continue
		var away := at.distance_to(a + run * t)
		if away <= best:
			best = away
			top = lerpf(line[index].y, line[index + 1].y, clampf(t, 0.0, 1.0))
	return top


func _world_line() -> PackedVector3Array:
	if curve == null or curve.point_count < 2:
		return PackedVector3Array()
	var out := PackedVector3Array()
	var steps := maxi(int(ceil(curve.get_baked_length() / STEP)), 1)
	for index in steps + 1:
		out.append(global_transform * curve.sample_baked(curve.get_baked_length() * index / steps, true))
	return out


func _queue_rebuild() -> void:
	if not _pending and is_inside_tree():
		_pending = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(MARK):
			remove_child(child)
			child.queue_free()
	var line := _world_line()
	if line.size() < 2:
		return
	_draw_pieces()
	_make_solid(line)


func _draw_pieces() -> void:
	if model == null:
		return
	var total := curve.get_baked_length()
	var count := maxi(int(round(total / piece_length)), 1)
	var each := total / count
	var spots: Array[Transform3D] = []
	for index in count:
		var from := curve.sample_baked(index * each, true)
		var to := curve.sample_baked((index + 1) * each, true)
		var way := (to - from).normalized()
		spots.append(Transform3D(Basis.looking_at(-way, Vector3.UP), (from + to) * 0.5)
				.scaled_local(Vector3(width / model_width, 1.0, from.distance_to(to) / piece_length)))
	var sample := model.instantiate()
	var parts: Array[Array] = []
	_collect(sample, Transform3D.IDENTITY, parts)
	sample.free()
	for part in parts:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = part[0]
		many.instance_count = spots.size()
		for index in spots.size():
			many.set_instance_transform(index, spots[index] * (part[1] as Transform3D))
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = many
		drawn.set_meta(MARK, true)
		add_child(drawn, false, Node.INTERNAL_MODE_BACK)


## One strip: top, bottom and both sides, without a seam between the pieces.
func _make_solid(line: PackedVector3Array) -> void:
	var inverse := global_transform.affine_inverse()
	var rings: Array[PackedVector3Array] = []
	for index in line.size():
		var way := line[mini(index + 1, line.size() - 1)] - line[maxi(index - 1, 0)]
		way.y = 0.0
		var side := way.normalized().cross(Vector3.UP) * width * 0.5
		var at := line[index]
		var low := Vector3.DOWN * thickness
		rings.append(PackedVector3Array([inverse * (at - side), inverse * (at + side), inverse * (at + side + low), inverse * (at - side + low)]))
	var faces := PackedVector3Array()
	for index in rings.size() - 1:
		for n in 4:
			var m := (n + 1) % 4
			faces.append_array([rings[index][n], rings[index][m], rings[index + 1][m], rings[index][n], rings[index + 1][m], rings[index + 1][n]])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.set_meta(MARK, true)
	add_child(body, false, Node.INTERNAL_MODE_BACK)


func _collect(node: Node, space: Transform3D, parts: Array[Array]) -> void:
	if node is Node3D:
		space = space * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		parts.append([(node as MeshInstance3D).mesh, space])
	for child in node.get_children():
		_collect(child, space, parts)
