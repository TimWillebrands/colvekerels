extends "res://modules/streken/streek.gd"
## The veil of the wit wief. Every spirit near her, and she herself, takes only
## a share of what towers do. A ball does not care about a veil: she asks for
## somebody with a club. A wall of mist on the ground shows how far it reaches,
## and who is under it shines faintly.

## The veil reaches this many metres around her, seen from above.
@export var reach := 6.5
## Share of a tower's damage that comes through.
@export_range(0.0, 1.0, 0.05) var factor := 0.5
## She is under her own veil too.
@export var veils_herself := true
## The veil lingers this long on who walks out of it, or when she is gone.
@export var linger_seconds := 0.8
## Height of the wall of mist, in metres, and how thick it looks.
@export var mist_height := 1.1
@export_range(0.0, 1.0, 0.01) var mist_alpha := 0.2

const EVERY := 0.25

var _walls: Dictionary = {}  # spirit id -> MeshInstance3D


func fresh() -> Dictionary:
	return {"left": 0.0}


func host_step(spirit: int, mine: Dictionary, mobs: Object, delta: float) -> void:
	mine["left"] = float(mine["left"]) - delta
	var at: Variant = mobs.position_of(spirit)
	if float(mine["left"]) > 0.0 or at == null:
		return
	mine["left"] = EVERY
	for near: int in mobs.in_range(at, reach):
		if near != spirit or veils_herself:
			mobs.ward(near, factor, linger_seconds)


func draw(spirits: Array[int], delta: float) -> void:
	for spirit: int in _walls.keys():
		if not spirits.has(spirit):
			(_walls[spirit] as Node).queue_free()
			_walls.erase(spirit)
	var mobs := streken.mobs()
	for spirit in spirits:
		var at: Variant = mobs.road_position_of(spirit)
		if at == null:
			continue
		if not _walls.has(spirit):
			_walls[spirit] = _wall()
		var wall: MeshInstance3D = _walls[spirit]
		wall.global_position = (at as Vector3) + Vector3.UP * mist_height * 0.5
		wall.rotate_y(0.25 * delta)


func _wall() -> MeshInstance3D:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 1))
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.fill_from = Vector2(0, 0)
	picture.fill_to = Vector2(0, 0.5)  # the lower half of a cylinder's texture is its caps
	picture.width = 4
	var material := streken.glow_material(mist_alpha)
	material.albedo_texture = picture
	material.no_depth_test = false
	var mesh := CylinderMesh.new()
	mesh.top_radius = reach * 0.97
	mesh.bottom_radius = reach
	mesh.height = mist_height
	mesh.radial_segments = 28
	mesh.rings = 0
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.material = material
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	streken.add_child(made)
	return made
