@tool
class_name Kaarttafel
extends StaticBody3D
## The map table: a heavy table with the map of the Gouwen on it, where the
## Oudste picks a campaign. In a level that has one the map screen opens here.
## The reader stands on its +Z side, north lies away from them. Its origin is
## the middle of its footprint, on the ground.
##
## Modules find it with arena.markers("kaarttafel") and ask covers(point). In
## the editor a yellow disc shows the reach.

const Kit = preload("res://bouwdoos/kit.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"kaarttafel"

@export var model: PackedScene = preload("res://modellen/korps_kaarttafel.glb"):
	set(value):
		model = value
		_refresh()

@export_group("Map")
## The drawing on the table: docs/wereld/gouwen.jpg, aged by
## levels/korpshuis/maak_kaart.slarp.
@export var map: Texture2D = preload("res://levels/korpshuis/kaart.png"):
	set(value):
		map = value
		_refresh()
## Its size in metres and its middle, in the table's own space.
@export var map_size := Vector2(2.05, 2.05):
	set(value):
		map_size = value
		_refresh()
@export var map_at := Vector3(0.0, 0.995, 0.02):
	set(value):
		map_at = value
		_refresh()
## Degrees it lies askew.
@export_range(-45.0, 45.0, 0.5) var map_turn := -2.5:
	set(value):
		map_turn = value
		_refresh()

@export_group("Reach")
## Metres from the middle of the table, seen from above, within which a kolver
## stands at it.
@export_range(1.0, 15.0, 0.1) var reach := 3.4:
	set(value):
		reach = value
		_refresh()
## Metres above or below the table's foot within which it still counts.
@export_range(0.5, 10.0, 0.1) var reach_height := 1.5

@export_group("Sign")
## What hangs in the air over it. Empty: nothing.
@export var sign_text := "Kaarttafel":
	set(value):
		sign_text = value
		_refresh()
@export_range(0.5, 10.0, 0.1) var sign_height := 2.9:
	set(value):
		sign_height = value
		_refresh()
@export_range(0.001, 0.05, 0.001) var sign_pixel := 0.008:
	set(value):
		sign_pixel = value
		_refresh()

@export_group("Candles")
@export var light_colour := Color("#ffb84a"):
	set(value):
		light_colour = value
		_refresh()
## 0 puts them out.
@export_range(0.0, 16.0, 0.1) var light_energy := 1.6:
	set(value):
		light_energy = value
		_refresh()
@export_range(0.5, 20.0, 0.5) var light_range := 5.0:
	set(value):
		light_range = value
		_refresh()
@export var light_at := Vector3(0.5, 2.1, -0.3):
	set(value):
		light_at = value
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
	Kit.solid(self, Vector3(0.0, 0.49, 0.0), Vector3(3.3, 0.98, 2.2))
	if map != null:
		var paper := StandardMaterial3D.new()
		paper.albedo_texture = map
		paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		paper.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		paper.roughness = 0.95
		paper.metallic_specular = 0.2
		var sheet := PlaneMesh.new()
		sheet.size = map_size
		sheet.material = paper
		var shown := MeshInstance3D.new()
		shown.mesh = sheet
		shown.position = map_at
		shown.rotation_degrees.y = map_turn
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(shown)
	if light_energy > 0.0:
		var light := OmniLight3D.new()
		light.light_color = light_colour
		light.light_energy = light_energy
		light.omni_range = light_range
		light.position = light_at
		_add(light)
	if sign_text != "":
		var label := Label3D.new()
		label.text = sign_text
		label.font_size = 48
		Opschrift.dress(label, Opschrift.HEADING)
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
