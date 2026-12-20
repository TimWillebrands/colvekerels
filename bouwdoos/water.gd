@tool
class_name Water
extends Node3D
## A flat sheet of water, size x by z, its origin in the middle. Lay it a
## little below the ground: it shows only where a `Sloot` lowers the ground
## beneath it. Not solid; what lies under it is the bed.

const SHADER := preload("res://bouwdoos/water.gdshader")

@export var size := Vector2(200, 200):
	set(value):
		size = Vector2(maxf(value.x, 1.0), maxf(value.y, 1.0))
		_rebuild()
@export var deep := Color("2c5f86"):
	set(value):
		deep = value
		_rebuild()
@export var shallow := Color("3f7fa6"):
	set(value):
		shallow = value
		_rebuild()
## The light on the ripples and the foam along the banks.
@export var light := Color("6fb0cf"):
	set(value):
		light = value
		_rebuild()
## A tint over the mirrored sky at a low angle; the sky itself comes from
## the environment's reflections.
@export var sky_tint := Color(0.95, 0.76, 0.6):
	set(value):
		sky_tint = value
		_rebuild()
@export_range(0.0, 1.0, 0.01) var sky_tint_strength := 0.12:
	set(value):
		sky_tint_strength = value
		_rebuild()
## How much light reaches the water's own colour.
@export_range(0.0, 2.0, 0.05) var diffuse := 0.7:
	set(value):
		diffuse = value
		_rebuild()
## Lamps and the sun caught on the ripples: how bright, how narrow (higher is
## smaller) and where the highlight is cut into hard pixels.
@export_range(0.0, 20.0, 0.1) var glint_strength := 6.0:
	set(value):
		glint_strength = value
		_rebuild()
@export_range(1.0, 512.0, 1.0) var glint_power := 40.0:
	set(value):
		glint_power = value
		_rebuild()
@export_range(0.0, 1.0, 0.01) var glint_cut := 0.3:
	set(value):
		glint_cut = value
		_rebuild()
## The part of the ripple pixels that can sparkle.
@export_range(0.0, 1.0, 0.01) var sparkle := 0.3:
	set(value):
		sparkle = value
		_rebuild()
## How far below the surface the water looks fully deep, in metres.
@export_range(0.1, 10.0, 0.1) var clear_depth := 1.0:
	set(value):
		clear_depth = value
		_rebuild()
## Which way the water runs and how fast, in metres per second.
@export var flow := Vector2(0.0, 0.15):
	set(value):
		flow = value
		_rebuild()

var _visual: MeshInstance3D
var _material: ShaderMaterial


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _visual == null:
		_visual = MeshInstance3D.new()
		_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_visual, false, Node.INTERNAL_MODE_BACK)
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	var plane := PlaneMesh.new()
	plane.size = size
	plane.material = _material
	_visual.mesh = plane
	_material.set_shader_parameter(&"deep", deep)
	_material.set_shader_parameter(&"shallow", shallow)
	_material.set_shader_parameter(&"ripple_light", light)
	_material.set_shader_parameter(&"clear_depth", clear_depth)
	_material.set_shader_parameter(&"sky_tint", sky_tint)
	_material.set_shader_parameter(&"sky_tint_strength", sky_tint_strength)
	_material.set_shader_parameter(&"diffuse", diffuse)
	_material.set_shader_parameter(&"glint_strength", glint_strength)
	_material.set_shader_parameter(&"glint_power", glint_power)
	_material.set_shader_parameter(&"glint_cut", glint_cut)
	_material.set_shader_parameter(&"sparkle", sparkle)
	_material.set_shader_parameter(&"flow", flow)
