@tool
class_name Kegelveld
extends Marker3D
## A block of pins. Put it on the ground; the ranks run away from it along
## its -Z. In the editor it shows where the pins will stand; in the game the
## pins themselves are made by whichever module looks for this marker.

const Kit = preload("res://bouwdoos/kit.gd")
const GROUP := &"kegelveld"
const PREVIEW_SIZE := Vector3(0.4, 1.2, 0.4)
const PREVIEW_MARK := &"bouwsel"

## Pins side by side.
@export_range(1, 24) var files := 8:
	set(value):
		files = value
		_refresh()
## Pins behind each other.
@export_range(1, 24) var per_file := 7:
	set(value):
		per_file = value
		_refresh()
@export_range(0.5, 6.0, 0.05) var file_spacing := 1.1:
	set(value):
		file_spacing = value
		_refresh()
@export_range(0.5, 6.0, 0.05) var pin_spacing := 1.5:
	set(value):
		pin_spacing = value
		_refresh()
## Every other rank shifts half a file, so no ball rolls through untouched.
@export var stagger := true:
	set(value):
		stagger = value
		_refresh()


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


## Where the pins stand, in world space.
func positions() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for spot in _local_positions():
		spots.append(global_transform * spot)
	return spots


func _local_positions() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for file in files:
		var x := (file - (files - 1) * 0.5) * file_spacing
		for rank in per_file:
			var shift := file_spacing * 0.5 if stagger and rank % 2 == 1 else 0.0
			spots.append(Vector3(x + shift, 0.0, -rank * pin_spacing))
	return spots


func _refresh() -> void:
	if Kit.is_edited() and is_inside_tree():
		build_preview()


## Ghost pins, for the editor.
func build_preview() -> void:
	for child in get_children(true):
		if child.has_meta(PREVIEW_MARK):
			remove_child(child)
			child.queue_free()
	var spots := _local_positions()
	var box := BoxMesh.new()
	box.size = PREVIEW_SIZE
	var ghost := StandardMaterial3D.new()
	ghost.albedo_color = Color(0.31, 0.84, 0.78, 0.45)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = ghost
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = box
	many.instance_count = spots.size()
	for index in spots.size():
		many.set_instance_transform(index, Transform3D(Basis.IDENTITY, spots[index] + Vector3.UP * PREVIEW_SIZE.y * 0.5))
	var preview := MultiMeshInstance3D.new()
	preview.multimesh = many
	preview.set_meta(PREVIEW_MARK, true)
	add_child(preview, false, Node.INTERNAL_MODE_BACK)
