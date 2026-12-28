@tool
class_name Begroeiing
extends Strooisel
## A `Strooisel` for land with hills: every copy stands on the ground of the
## `Veld` under it, and keeps to the heights and slopes you choose: marram on
## the tops, reed in the wet, nothing on a side that people surf on. The copies
## are drawn in blocks, so what is behind the camera costs nothing.

const FIELD_GROUP := &"veld"

@export_group("Ground")
## Metres into the ground.
@export_range(-1.0, 2.0, 0.01) var sink := 0.03:
	set(value):
		sink = value
		_queue_rebuild()
## Nothing on ground steeper than this, in degrees.
@export_range(1.0, 90.0, 1.0) var steepest := 32.0:
	set(value):
		steepest = value
		_queue_rebuild()
## Only on ground from this height in the world to the next.
@export var from_height := -100.0:
	set(value):
		from_height = value
		_queue_rebuild()
@export var to_height := 100.0:
	set(value):
		to_height = value
		_queue_rebuild()
## The side of a block that is drawn or skipped as one, in metres.
@export_range(4.0, 200.0, 1.0) var block := 24.0:
	set(value):
		block = value
		_queue_rebuild()
## Beyond this many metres from the camera a block is not drawn. 0: always.
@export_range(0.0, 400.0, 5.0) var seen_from := 90.0:
	set(value):
		seen_from = value
		_queue_rebuild()
@export var throws_shadow := false:
	set(value):
		throws_shadow = value
		_queue_rebuild()


func _ready() -> void:
	for field in _fields():
		field.connect(&"rebuilt", _queue_rebuild)
	_queue_rebuild()


func _fields() -> Array:
	return _level_markers(FIELD_GROUP).filter(func(field: Node) -> bool: return bool(field.get(&"solid")))


func _spots() -> Array[Transform3D]:
	var fields := _fields()
	if fields.is_empty():
		return super()
	var field: Node = fields[0]
	var kept: Array[Transform3D] = []
	var gentle := cos(deg_to_rad(steepest))
	var back := global_transform.affine_inverse()
	for spot in super():
		var at := global_transform * spot.origin
		var y: float = field.ground_at(at)
		if y < from_height or y > to_height:
			continue
		var across: float = field.ground_at(at + Vector3.RIGHT * 0.5) - field.ground_at(at + Vector3.LEFT * 0.5)
		var down: float = field.ground_at(at + Vector3.BACK * 0.5) - field.ground_at(at + Vector3.FORWARD * 0.5)
		if Vector3(-across, 1.0, -down).normalized().y < gentle:
			continue
		at.y = y - sink * spot.basis.get_scale().y
		spot.origin = back * at
		kept.append(spot)
	return kept


## Cuts what was strewn into blocks.
func _rebuild() -> void:
	super()
	if not is_inside_tree():
		return
	for drawn in get_children(true):
		if not drawn is MultiMeshInstance3D or not drawn.has_meta(&"bouwsel"):
			continue
		var whole := (drawn as MultiMeshInstance3D).multimesh
		var blocks := {}
		for index in whole.instance_count:
			var xf := whole.get_instance_transform(index)
			var key := Vector2i((Vector2(xf.origin.x, xf.origin.z) / block).floor())
			if not blocks.has(key):
				blocks[key] = []
			blocks[key].append(xf)
		remove_child(drawn)
		drawn.queue_free()
		for key: Vector2i in blocks:
			var spots: Array = blocks[key]
			# Around its own middle, so the distance to the camera is right.
			var middle := Vector3((key.x + 0.5) * block, (spots[0] as Transform3D).origin.y, (key.y + 0.5) * block)
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = whole.mesh
			many.instance_count = spots.size()
			for index in spots.size():
				many.set_instance_transform(index, (spots[index] as Transform3D).translated(-middle))
			var part := MultiMeshInstance3D.new()
			part.multimesh = many
			part.position = middle
			part.set_instance_shader_parameter(&"variation", variation)
			if not throws_shadow:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if seen_from > 0.0:
				part.visibility_range_end = seen_from
				part.visibility_range_end_margin = 4.0
			part.set_meta(&"bouwsel", true)
			add_child(part, false, Node.INTERNAL_MODE_BACK)
