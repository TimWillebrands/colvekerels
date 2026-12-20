@tool
class_name Huis
extends StaticBody3D
## A house of boxes: walls, a stepped gable roof and lit windows on its front,
## which is its +X side. Its origin is the middle of its footprint, on the
## ground. Turn it in the editor to face the street.

const Kit = preload("res://bouwdoos/kit.gd")

@export var size := Vector3(8, 5, 6):
	set(value):
		size = Vector3(maxf(value.x, 1.0), maxf(value.y, 1.0), maxf(value.z, 1.0))
		_rebuild()
@export var wall_color := Color("8c4a3a"):
	set(value):
		wall_color = value
		_rebuild()
@export var roof_color := Color("26262b"):
	set(value):
		roof_color = value
		_rebuild()
@export_group("Roof")
## Height of one step of the gable.
@export_range(0.3, 3.0, 0.1) var roof_step := 0.9:
	set(value):
		roof_step = value
		_rebuild()
## How far the roof sticks out past the walls.
@export_range(0.0, 2.0, 0.1) var overhang := 0.3:
	set(value):
		overhang = value
		_rebuild()
@export_group("Windows")
@export_range(0, 6) var floors := 2:
	set(value):
		floors = value
		_rebuild()
@export_range(0, 8) var windows_per_floor := 2:
	set(value):
		windows_per_floor = value
		_rebuild()
@export var window_color := Color("ffb84d"):
	set(value):
		window_color = value
		_rebuild()
## Dark windows: nobody home.
@export var lit := true:
	set(value):
		lit = value
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	var walls := Vector3(0, size.y * 0.5, 0)
	Kit.box(self, walls, size, wall_color)
	Kit.solid(self, walls, size)

	# The gable: each step is narrower than the one below.
	var width := size.x + overhang * 2.0
	var depth := size.z + overhang * 2.0
	var y := size.y
	while width > 1.0:
		var step := Vector3(0, y + roof_step * 0.5, 0)
		Kit.box(self, step, Vector3(width, roof_step, depth), roof_color)
		Kit.solid(self, step, Vector3(width, roof_step, depth))
		width -= roof_step * 2.6
		y += roof_step

	var front := size.x * 0.5 + 0.03
	var pane := Vector3(0.08, minf(1.1, size.y / maxf(floors, 1) * 0.5), minf(0.9, size.z / maxf(windows_per_floor, 1) * 0.5))
	var pane_color := window_color if lit else Color("1c2230")
	for level in floors:
		var pane_y := (level + 0.55) * size.y / floors
		for column in windows_per_floor:
			var pane_z := (column + 0.5) / windows_per_floor * size.z - size.z * 0.5
			Kit.box(self, Vector3(front, pane_y, pane_z), pane, pane_color, lit)
