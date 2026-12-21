@tool
class_name Water
extends Node3D
## A flat sheet of water, size x by z, its origin in the middle. Lay it a
## little below the ground: it shows only where a `Sloot` lowers the ground
## beneath it. Not solid; what lies under it is the bed. It looks like a mesh
## of flat triangles that rise and fall gently and mirror the scene.
##
## In group "water": a boggy `Veld` lays no mist where the sheet lies above
## its ground.

const SHADER := preload("res://bouwdoos/water.gdshader")
const GROUP := &"water"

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
## The thin line of light where the water meets the bank.
@export var light := Color("6fb0cf"):
	set(value):
		light = value
		_rebuild()
## How far light gets through the water before it looks fully deep, in metres.
@export_range(0.1, 10.0, 0.1) var clear_depth := 1.6:
	set(value):
		clear_depth = value
		_rebuild()
## The side of one triangle of the surface, in metres.
@export_range(0.2, 10.0, 0.05) var facet_size := 1.2:
	set(value):
		facet_size = value
		_rebuild()
## How far a corner of the triangles rises and falls, in metres.
@export_range(0.0, 0.5, 0.005) var wave_height := 0.08:
	set(value):
		wave_height = value
		_rebuild()
## Which way the swell runs and how fast, in metres per second.
@export var flow := Vector2(0.0, 0.15):
	set(value):
		flow = value
		_rebuild()

var _visual: MeshInstance3D
var _material: ShaderMaterial


func _enter_tree() -> void:
	add_to_group(GROUP)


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
	_material.set_shader_parameter(&"shore_light", light)
	_material.set_shader_parameter(&"clear_depth", clear_depth)
	_material.set_shader_parameter(&"facet_size", facet_size)
	_material.set_shader_parameter(&"wave_height", wave_height)
	_material.set_shader_parameter(&"flow", flow)
