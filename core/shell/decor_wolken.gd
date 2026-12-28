extends Node
## Drives the clouds of an hour past, behind the start menu. In a match the
## sky holds still on purpose (sfeer/lucht.gdshader): when it changes, its
## light is worked out anew. Here nothing else asks much of the machine.

const Uur = preload("res://sfeer/uur.gd")

@export var hour: Uur
## How far the clouds go in a second, in the measure of `cloud_place`.
@export var drift := Vector2(0.012, 0.002)

var _sky: ShaderMaterial
var _place := Vector2.ZERO


func _ready() -> void:
	# Its own copy: a level with this hour keeps the sky as it was painted.
	_sky = hour.sky.duplicate()
	hour.sky = _sky
	_place = _sky.get_shader_parameter(&"cloud_place")


func _process(delta: float) -> void:
	_place += drift * delta
	_sky.set_shader_parameter(&"cloud_place", _place)
