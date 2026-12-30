@tool
class_name Bouwverbod
extends Marker3D
## A circle of ground where no tower may be built: the market square, a
## doorstep, the place where kolvers appear. Roads keep themselves clear and
## need none. Decks and other build pieces may go here, so players can build
## out of the square, unless `forbids_pieces` is on.
##
## Modules find it with arena.markers("bouwverbod") and ask contains(point);
## the building module also reads forbids_pieces.

const Kit = preload("res://bouwdoos/kit.gd")
const GROUP := &"bouwverbod"

const PREVIEW_MARK := &"bouwsel"

@export_range(0.5, 60.0, 0.1) var radius := 4.0:
	set(value):
		radius = value
		_refresh()
## On: build pieces (decks, ramps, ...) may not stand here either.
@export var forbids_pieces := false


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


## Seen from above: is this point in the world inside the circle?
func contains(point: Vector3) -> bool:
	var offset := point - global_position
	return Vector2(offset.x, offset.z).length() <= radius


## A red disc on the ground, in the editor only.
func _refresh() -> void:
	if not Kit.is_edited() or not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(PREVIEW_MARK):
			remove_child(child)
			child.queue_free()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.05
	var ghost := StandardMaterial3D.new()
	ghost.albedo_color = Color(0.85, 0.25, 0.2, 0.3)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = ghost
	var preview := MeshInstance3D.new()
	preview.mesh = disc
	preview.position = Vector3.UP * 0.05
	preview.set_meta(PREVIEW_MARK, true)
	add_child(preview, false, Node.INTERNAL_MODE_BACK)
