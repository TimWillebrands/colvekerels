@tool
class_name Stadslicht
extends Node3D
## One light of the town: a lantern on a post, or a candle behind a window.
## Put it under the "Stukken" of a `Have`: it burns while it is kept and goes
## out when it is lost (`keep`). `windows` names the houses that go dark with
## it. Its origin is on the ground, or on the sill when it has no `post`.

const FLAME := preload("res://modellen/stadsvlam.glb")
const POST := preload("res://modellen/stadslicht.glb")
const Vuurlicht := preload("res://sfeer/vuurlicht.gd")

## On: a lantern on a post. Off: only the light, for in a window.
@export var post := true:
	set(value):
		post = value
		_rebuild()
@export var colour := Color("ffb84a"):
	set(value):
		colour = value
		_rebuild()
@export_range(0.0, 20.0, 0.1) var energy := 3.2:
	set(value):
		energy = value
		_rebuild()
## Metres it reaches.
@export_range(1.0, 30.0, 0.5) var reach := 8.0:
	set(value):
		reach = value
		_rebuild()
## On: it throws shadows. A few in a level, where people walk.
@export var shadows := false:
	set(value):
		shadows = value
		_rebuild()
## Seconds it takes to go out.
@export_range(0.0, 5.0, 0.1) var dies_in := 0.9
## Pieces whose lit panes go dark when this light does.
@export var windows: Array[NodePath] = []

## Lit material -> the same with its panes dark.
static var _dark := {}

var _light: OmniLight3D
var _flame: Node3D
var _burns := true


func _ready() -> void:
	_rebuild()


func burns() -> bool:
	return _burns


## Called by the `Have`: burn, or go out.
func keep(on: bool) -> void:
	if on == _burns:
		return
	_burns = on
	_show_windows(on)
	if _light == null:
		return
	if on:
		_rebuild()
		return
	_flame.visible = false
	_light.set_process(false)
	var fade := create_tween()
	fade.tween_property(_light, "light_energy", 0.0, dies_in)
	fade.tween_callback(func() -> void: _light.visible = false)


func _show_windows(on: bool) -> void:
	for path in windows:
		var house := get_node_or_null(path)
		if house == null:
			continue
		for part: Node in house.find_children("*", "Node3D", true, false):
			if part is Light3D:
				(part as Light3D).visible = on
			if part is MeshInstance3D:
				_darken(part as MeshInstance3D, on)
		for held in house.get_children(true):
			for part: Node in held.find_children("*", "MeshInstance3D", true, false) + [held]:
				if part is MeshInstance3D:
					_darken(part as MeshInstance3D, on)


func _darken(part: MeshInstance3D, on: bool) -> void:
	if part.mesh == null:
		return
	for surface in part.mesh.get_surface_count():
		if on:
			part.set_surface_override_material(surface, null)
			continue
		var lit := part.mesh.surface_get_material(surface) as ShaderMaterial
		if lit == null:
			continue
		if not _dark.has(lit):
			var made := lit.duplicate() as ShaderMaterial
			made.set_shader_parameter(&"lamp_glow", 0.02)
			_dark[lit] = made
		part.set_surface_override_material(surface, _dark[lit])


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(&"bouwsel"):
			remove_child(child)
			child.queue_free()
	var base := 0.0 if post else -1.62
	if post:
		var stand := POST.instantiate()
		stand.set_meta(&"bouwsel", true)
		add_child(stand, false, Node.INTERNAL_MODE_BACK)
	_flame = FLAME.instantiate() as Node3D
	_flame.position.y = base
	_flame.visible = _burns
	_flame.set_meta(&"bouwsel", true)
	add_child(_flame, false, Node.INTERNAL_MODE_BACK)
	_light = OmniLight3D.new()
	_light.light_color = colour
	_light.light_energy = energy
	_light.omni_range = reach
	_light.omni_attenuation = 1.4
	_light.light_volumetric_fog_energy = 2.0
	_light.light_specular = 0.6
	_light.shadow_enabled = shadows
	_light.shadow_bias = 0.06
	_light.distance_fade_shadow = 38.0
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 60.0
	_light.distance_fade_length = 20.0
	_light.position = Vector3(0.03, base + 1.95, 0.0)
	_light.visible = _burns
	if not Engine.is_editor_hint():
		_light.set_script(Vuurlicht)
		_light.set(&"sway", 0.03 if shadows else 0.0)
		if shadows and post:
			_light.set(&"housing", [NodePath("../" + str(get_child(0, true).name))] as Array[NodePath])
	_light.set_meta(&"bouwsel", true)
	add_child(_light, false, Node.INTERNAL_MODE_BACK)
