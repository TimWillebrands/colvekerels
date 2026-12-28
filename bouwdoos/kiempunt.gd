@tool
class_name Kiempunt
extends Marker3D
## A point of the race up the house. The one with the lowest `order` is the
## start: the clock runs from the moment a kolver leaves it. The one with the
## highest `order` is the finish. In between, points with the same `order` are
## the same step on different routes: whichever a kolver passes counts.
##
## Its origin is on the floor. Modules find it with arena.markers("kiempunt"),
## read `order` and `route` and ask covers(point). In the editor it shows as a
## pale drum with its order and route above it.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"kiempunt"
const PREVIEW_MARK := &"kiempunt"

## The step this is: 0 for the start, then up to the finish.
@export_range(0, 50) var order := 0:
	set(value):
		order = value
		_refresh()
## The route it lies on, such as "foet", "kerel" or "oudste". Empty: all.
@export var route := "":
	set(value):
		route = value
		_refresh()
@export_group("Reach")
## Metres around the point, seen from above.
@export_range(0.5, 30.0, 0.1) var radius := 2.5:
	set(value):
		radius = value
		_refresh()
## Metres above the point that still count. A little below it counts too.
@export_range(0.5, 30.0, 0.1) var height := 3.0:
	set(value):
		height = value
		_refresh()


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


## Does somebody whose feet are at `point`, in the world, pass here?
func covers(point: Vector3) -> bool:
	var offset := point - global_position
	return Vector2(offset.x, offset.z).length() <= radius and offset.y >= -0.6 and offset.y <= height


func _refresh() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(PREVIEW_MARK):
			remove_child(child)
			child.queue_free()
	var drum := CylinderMesh.new()
	drum.top_radius = radius
	drum.bottom_radius = radius
	drum.height = height
	var ghost := StandardMaterial3D.new()
	ghost.albedo_color = Color(1.0, 0.72, 0.29, 0.16)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drum.material = ghost
	var preview := MeshInstance3D.new()
	preview.mesh = drum
	preview.position = Vector3.UP * height * 0.5
	var label := Label3D.new()
	Opschrift.dress(label)
	label.text = "%d %s" % [order, route]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.01
	label.position = Vector3.UP * (height + 0.5)
	for part: Node3D in [preview, label]:
		part.set_meta(PREVIEW_MARK, true)
		add_child(part, false, Node.INTERNAL_MODE_BACK)
