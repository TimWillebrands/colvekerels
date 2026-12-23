@tool
class_name Gildetafel
extends StaticBody3D
## The guild table: the heavy table with the guild's open book on it, a
## lantern and a banner. Put one near where the kolvers appear. In a level that
## has one the book, where points are spent and a class is chosen, opens here
## and nowhere else: before the first wave, and between two waves. The reader
## stands on its +Z side. Its origin is the middle of its footprint, on the
## ground. More tables in one level all hold the same book.
##
## Modules find it with arena.markers("gildetafel") and ask covers(point). In
## the editor a yellow disc shows the reach.

const Kit = preload("res://bouwdoos/kit.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"gildetafel"

@export var model: PackedScene = preload("res://modellen/gildetafel.glb"):
	set(value):
		model = value
		_refresh()

@export_group("Reach")
## Metres from the middle of the table, seen from above, within which a kolver
## stands at it.
@export_range(1.0, 15.0, 0.1) var reach := 3.2:
	set(value):
		reach = value
		_refresh()
## Metres above or below the table's foot within which it still counts: a
## kolver on a deck or a roof over the table is not at it.
@export_range(0.5, 10.0, 0.1) var reach_height := 1.5

@export_group("Sign")
## What hangs in the air over the banner. Empty: nothing.
@export var sign_text := "Gildetafel":
	set(value):
		sign_text = value
		_refresh()
## Metres above the ground.
@export_range(0.5, 10.0, 0.1) var sign_height := 3.6:
	set(value):
		sign_height = value
		_refresh()
## The size of a letter's pixel, in metres.
@export_range(0.001, 0.05, 0.001) var sign_pixel := 0.008:
	set(value):
		sign_pixel = value
		_refresh()
## Another font for the sign. Empty: the small caps of the paper look.
@export var sign_font: Font:
	set(value):
		sign_font = value
		_refresh()

@export_group("Lantern")
@export var lantern_colour := Color("#ffb84a"):
	set(value):
		lantern_colour = value
		_refresh()
## 0 puts it out.
@export_range(0.0, 16.0, 0.1) var lantern_energy := 2.0:
	set(value):
		lantern_energy = value
		_refresh()
@export_range(0.5, 20.0, 0.5) var lantern_range := 6.0:
	set(value):
		lantern_range = value
		_refresh()
## Where the light is, in the table's own space: the lantern of the model.
@export var lantern_at := Vector3(0.98, 1.3, 0.1):
	set(value):
		lantern_at = value
		_refresh()


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


## Does somebody whose feet are at `point`, in the world, stand at this table?
func covers(point: Vector3) -> bool:
	var offset := point - global_position
	return Vector2(offset.x, offset.z).length() <= reach and absf(offset.y) <= reach_height


func _refresh() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	if model != null:
		_add(model.instantiate())
	# The table with what lies on it, and the two posts of the banner.
	Kit.solid(self, Vector3(0.0, 0.5, 0.0), Vector3(2.6, 1.0, 1.15))
	for x: float in [-0.98, 0.98]:
		Kit.solid(self, Vector3(x, 1.6, -0.64), Vector3(0.14, 3.2, 0.14))
	if lantern_energy > 0.0:
		var light := OmniLight3D.new()
		light.light_color = lantern_colour
		light.light_energy = lantern_energy
		light.omni_range = lantern_range
		light.position = lantern_at
		_add(light)
	if sign_text != "":
		var label := Label3D.new()
		label.text = sign_text
		label.font_size = 48
		Opschrift.dress(label, Opschrift.HEADING)
		if sign_font != null:
			label.font = sign_font
		label.pixel_size = sign_pixel
		label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		label.position = Vector3.UP * sign_height
		_add(label)
	if Engine.is_editor_hint():
		var disc := CylinderMesh.new()
		disc.top_radius = reach
		disc.bottom_radius = reach
		disc.height = 0.05
		var ghost := StandardMaterial3D.new()
		ghost.albedo_color = Color(1.0, 0.72, 0.29, 0.25)
		ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disc.material = ghost
		var preview := MeshInstance3D.new()
		preview.mesh = disc
		preview.position = Vector3.UP * 0.04
		_add(preview)


func _add(part: Node) -> void:
	part.set_meta(Kit.MARK, true)
	add_child(part, false, Node.INTERNAL_MODE_BACK)
