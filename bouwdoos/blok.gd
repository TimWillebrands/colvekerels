@tool
class_name Blok
extends StaticBody3D
## One box of the world: ground, wall, dike, ramp, kerb. Move, turn and size
## it in the editor. Its origin is its middle.

const Kit = preload("res://bouwdoos/kit.gd")

@export var size := Vector3.ONE:
	set(value):
		size = Vector3(maxf(value.x, 0.01), maxf(value.y, 0.01), maxf(value.z, 0.01))
		_rebuild()
@export var color := Color("9a7b5a"):
	set(value):
		color = value
		_rebuild()
## Lit from within, like a window.
@export var glow := false:
	set(value):
		glow = value
		_rebuild()
## Off for paint and decoration: things that are seen but not bumped into.
@export var solid := true:
	set(value):
		solid = value
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	Kit.box(self, Vector3.ZERO, size, color, glow)
	Kit.solid(self, Vector3.ZERO, size, solid)
