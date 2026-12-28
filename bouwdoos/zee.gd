@tool
class_name Zee
extends Water
## The sea at night: a `Water` with a rough swell and zeevonk, the cold light
## of the sea, in the tops of its waves.

const SEA := preload("res://bouwdoos/zee.gdshader")

@export_group("Zeevonk")
@export var zeevonk := Color("4fd6c8"):
	set(value):
		zeevonk = value
		_rebuild()
@export_range(0.0, 8.0, 0.05) var zeevonk_strength := 0.9:
	set(value):
		zeevonk_strength = value
		_rebuild()
## The share of the waves that carries it.
@export_range(0.0, 1.0, 0.01) var zeevonk_share := 0.35:
	set(value):
		zeevonk_share = value
		_rebuild()


func _rebuild() -> void:
	super()
	if _material == null:
		return
	_material.shader = SEA
	_material.set_shader_parameter(&"zeevonk", zeevonk)
	_material.set_shader_parameter(&"zeevonk_strength", zeevonk_strength)
	_material.set_shader_parameter(&"zeevonk_share", zeevonk_share)
