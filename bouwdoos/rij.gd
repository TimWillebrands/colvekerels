@tool
class_name Rij
extends Node3D
## A row of one model along the path it hangs under (a `Pad`, a `Dijk`, a
## `Sloot` or any Path3D): the planks of a way over the bog, posts along a
## dike, footprints. It follows the path and the hills when they change. The
## copies are drawn in one go and are not solid: the ground carries the feet.
##
## On: `firm`, and the strip under the row is firm ground on a boggy `Veld`
## (group "vaste_grond", covers(point)).

signal ground_changed

const FIELD_GROUP := &"veld"
const FIRM_GROUP := &"vaste_grond"

@export var model: PackedScene:
	set(value):
		model = value
		_queue_rebuild()
## Metres from one copy to the next.
@export_range(0.1, 40.0, 0.05) var spacing := 1.0:
	set(value):
		spacing = value
		_queue_rebuild()
## Metres to the right of the path; below 0 to the left.
@export_range(-40.0, 40.0, 0.05) var aside := 0.0:
	set(value):
		aside = value
		_queue_rebuild()
## Where the row begins and ends, in metres along the path. 0 as the end: all
## the way.
@export var from_metres := 0.0:
	set(value):
		from_metres = value
		_queue_rebuild()
@export var to_metres := 0.0:
	set(value):
		to_metres = value
		_queue_rebuild()
## Degrees each copy is turned from the way the path runs.
@export_range(-180.0, 180.0, 1.0) var turn := 0.0:
	set(value):
		turn = value
		_queue_rebuild()
@export var size := Vector3.ONE:
	set(value):
		size = value
		_queue_rebuild()
## Metres above the ground.
@export_range(-2.0, 2.0, 0.01) var lift := 0.0:
	set(value):
		lift = value
		_queue_rebuild()
## On: a copy leans along with the slope.
@export var follows_slope := true:
	set(value):
		follows_slope = value
		_queue_rebuild()
## How far copies stray: metres out of place, degrees out of line.
@export_range(0.0, 2.0, 0.01) var stray := 0.0:
	set(value):
		stray = value
		_queue_rebuild()
@export_range(0.0, 45.0, 0.5) var stray_turn := 0.0:
	set(value):
		stray_turn = value
		_queue_rebuild()
## This share of the copies is missing.
@export_range(0.0, 1.0, 0.01) var gaps := 0.0:
	set(value):
		gaps = value
		_queue_rebuild()
@export var random_seed := 1:
	set(value):
		random_seed = value
		_queue_rebuild()
@export_group("Ground")
@export var firm := false:
	set(value):
		firm = value
		ground_changed.emit()
## Width of the firm strip, in metres.
@export_range(0.5, 20.0, 0.1) var firm_width := 3.0

var _pending := false


func _enter_tree() -> void:
	add_to_group(FIRM_GROUP)


func _ready() -> void:
	var path := get_parent() as Path3D
	if path != null:
		path.curve_changed.connect(_queue_rebuild)
	var field := _field()
	if field != null:
		field.connect(&"rebuilt", _queue_rebuild)
	_queue_rebuild()


func covers(point: Vector3, slack: float = 0.0) -> bool:
	var path := get_parent() as Path3D
	if not firm or path == null or path.curve == null or path.curve.point_count < 2:
		return false
	var local := path.global_transform.affine_inverse() * Vector3(point.x, path.global_position.y, point.z)
	var at := path.curve.get_closest_offset(local)
	if at < from_metres or (to_metres > 0.0 and at > to_metres):
		return false
	var nearest := path.global_transform * path.curve.sample_baked(at, true)
	return Vector2(point.x - nearest.x, point.z - nearest.z).length() <= firm_width * 0.5 + slack


func _field() -> Node:
	var root: Node = owner if owner != null else get_parent()
	for field in get_tree().get_nodes_in_group(FIELD_GROUP):
		if bool(field.get(&"solid")) and root != null and root.is_ancestor_of(field):
			return field
	return null


func _queue_rebuild() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(&"bouwsel"):
			remove_child(child)
			child.queue_free()
	var path := get_parent() as Path3D
	if model == null or path == null or path.curve == null or path.curve.point_count < 2:
		return
	var spots := _spots(path)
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
		drawn.set_meta(&"bouwsel", true)
		drawn.top_level = true
		add_child(drawn, false, Node.INTERNAL_MODE_BACK)
		drawn.global_transform = Transform3D.IDENTITY
	ground_changed.emit()


## Where the copies go, in the world.
func _spots(path: Path3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var field := _field()
	var ends := path.curve.get_baked_length()
	if to_metres > 0.0:
		ends = minf(ends, to_metres)
	var d := from_metres
	while d <= ends:
		var missing := rng.randf() < gaps
		var off := Vector2(rng.randf_range(-stray, stray), rng.randf_range(-stray, stray))
		var askew := deg_to_rad(turn + rng.randf_range(-stray_turn, stray_turn))
		var here := _on_path(path, field, d + off.y)
		var ahead := _on_path(path, field, minf(d + off.y + 0.5, path.curve.get_baked_length())) \
				- _on_path(path, field, maxf(d + off.y - 0.5, 0.0))
		d += spacing
		if missing or ahead.length_squared() < 0.0001:
			continue
		if not follows_slope:
			ahead.y = 0.0
		var basis_ := Basis.looking_at(-ahead.normalized(), Vector3.UP)
		here += Vector3(ahead.x, 0.0, ahead.z).normalized().cross(Vector3.UP) * (aside + off.x)
		if absf(aside) > 0.01 and field != null:
			here.y = field.ground_at(here)
		out.append(Transform3D(basis_ * Basis(Vector3.UP, askew) * Basis.from_scale(size), here + Vector3.UP * lift))
	return out


func _on_path(path: Path3D, field: Node, d: float) -> Vector3:
	if path.has_method(&"point_at"):
		return path.call(&"point_at", d)
	var at := path.global_transform * path.curve.sample_baked(d, true)
	if field != null:
		at.y = field.ground_at(at)
	return at


func _collect(node: Node, space: Transform3D, parts: Array[Array]) -> void:
	if node is Node3D:
		space = space * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		parts.append([(node as MeshInstance3D).mesh, space])
	for child in node.get_children():
		_collect(child, space, parts)
