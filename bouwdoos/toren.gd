@tool
class_name Toren
extends StaticBody3D
## A hollow tower with a door on its +Z side: what the lane ends in. Its
## origin is the middle of its footprint, on the ground. A ball that goes
## through the door ends up inside.

const Kit = preload("res://bouwdoos/kit.gd")

@export_range(3.0, 30.0, 0.5) var width := 6.0:
	set(value):
		width = value
		_rebuild()
@export_range(3.0, 60.0, 0.5) var height := 10.0:
	set(value):
		height = value
		_rebuild()
@export_range(0.3, 3.0, 0.1) var wall := 1.0:
	set(value):
		wall = value
		_rebuild()
@export_group("Door")
@export_range(0.5, 10.0, 0.1) var door_width := 2.0:
	set(value):
		door_width = value
		_rebuild()
@export_range(0.5, 20.0, 0.1) var door_height := 2.5:
	set(value):
		door_height = value
		_rebuild()
@export_group("Colours")
@export var stone_color := Color("7d7f85"):
	set(value):
		stone_color = value
		_rebuild()
@export var roof_color := Color("26262b"):
	set(value):
		roof_color = value
		_rebuild()
@export var glow_color := Color("ffb84d"):
	set(value):
		glow_color = value
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	var door := minf(door_width, width - wall * 2.0)
	var opening := minf(door_height, height - 0.5)
	var edge := width * 0.5 - wall * 0.5
	var inside := width - wall * 2.0
	var cheek := (width - door) * 0.5

	_stone(Vector3(0, height * 0.5, -edge), Vector3(width, height, wall))    # back
	_stone(Vector3(-edge, height * 0.5, 0), Vector3(wall, height, inside))   # left
	_stone(Vector3(edge, height * 0.5, 0), Vector3(wall, height, inside))    # right
	_stone(Vector3(-(door + cheek) * 0.5, height * 0.5, edge), Vector3(cheek, height, wall))
	_stone(Vector3((door + cheek) * 0.5, height * 0.5, edge), Vector3(cheek, height, wall))
	_stone(Vector3(0, (opening + height) * 0.5, edge), Vector3(door, height - opening, wall))  # lintel

	var roof := Vector3(0, height + 0.5, 0)
	Kit.box(self, roof, Vector3(width + 1.0, 1.0, width + 1.0), roof_color)
	Kit.solid(self, roof, Vector3(width + 1.0, 1.0, width + 1.0))
	# The glow behind the door.
	Kit.box(self, Vector3(0, opening * 0.48, -inside * 0.5 + 0.1), Vector3(inside - 0.5, opening * 0.88, 0.1), glow_color, true)


func _stone(center: Vector3, box_size: Vector3) -> void:
	Kit.box(self, center, box_size, stone_color)
	Kit.solid(self, center, box_size)
