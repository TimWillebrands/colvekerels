@tool
class_name Keienweg
extends Straat
## Cobbles along a road over hills: a `Straat` that lies on the ground its
## `Pad` was laid on, and that may cover only a part of the road, so a road can
## begin on a jetty and go on as a street.

## Where the cobbles begin and end, in metres along the road. 0 as the end:
## all the way.
@export var from_metres := 0.0:
	set(value):
		from_metres = value
		_queue_rebuild()
@export var to_metres := 0.0:
	set(value):
		to_metres = value
		_queue_rebuild()

const FIELD_GROUP := &"veld"


func _ready() -> void:
	super()
	for field in get_tree().get_nodes_in_group(FIELD_GROUP):
		if not field.is_connected(&"rebuilt", _queue_rebuild):
			field.connect(&"rebuilt", _queue_rebuild)


func _rebuild() -> void:
	super()
	if _visual == null or _visual.mesh == null or not _path.has_method(&"rise_at"):
		return
	var arrays := _visual.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var length := _path.curve.get_baked_length()
	var last := minf(to_metres, length) if to_metres > 0.0 else length
	var indices := PackedInt32Array()
	for index in vertices.size():
		vertices[index].y += _path.call(&"rise_at", uvs[index].y)
	for first in range(0, vertices.size() - 3, 2):
		if uvs[first].y >= from_metres - 0.01 and uvs[first + 2].y <= last + 0.01:
			indices.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2])
	if indices.is_empty():
		_visual.mesh = null
		return
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_TANGENT] = null
	var strip := ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	strip.surface_set_material(0, _material)
	_visual.mesh = strip
