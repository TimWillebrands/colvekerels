@tool
extends Control
## Blast charges as a row of little powder pots: full ones amber, the one
## filling up drawn as a slice, empty ones only an ink ring. Beside them the
## vaulting pole, slanted: amber when it is ready, filling from its foot while
## it rests.

@export var charges := 3.0:
	set(value):
		if charges != value:
			charges = value
			queue_redraw()
@export var maximum := 3:
	set(value):
		if maximum != value:
			maximum = value
			update_minimum_size()
			queue_redraw()
## How far the pole is ready again, 0..1; below 0 there is none.
@export var pole := -1.0:
	set(value):
		if pole != value:
			pole = value
			queue_redraw()
@export var radius := 6.0
@export var spacing := 6.0
@export var full := Color(1, 0.722, 0.29)
@export var ink := Color(0.169, 0.129, 0.094, 0.95)
@export var edge := Color(0.957, 0.925, 0.839, 0.85)


## The keys beside the pots and the pole, when the scene has them.
@onready var _blast_key := get_node_or_null(^"KnalToets") as Control
@onready var _pole_key := get_node_or_null(^"StokToets") as Control


func _process(_delta: float) -> void:
	if _blast_key == null or _pole_key == null:
		return
	var half := (maximum * radius * 2.0 + maxi(maximum - 1, 0) * spacing) * 0.5
	_blast_key.visible = maximum > 0
	_blast_key.position = Vector2(size.x * 0.5 - half - 8.0 - _blast_key.size.x, (size.y - _blast_key.size.y) * 0.5)
	_pole_key.visible = pole >= 0.0
	_pole_key.position = Vector2(size.x * 0.5 + half + 27.0, (size.y - _pole_key.size.y) * 0.5)


func _get_minimum_size() -> Vector2:
	return Vector2(maximum * (radius * 2.0 + spacing), radius * 2.0 + 4.0)


func _draw() -> void:
	var width := maxf(maximum * radius * 2.0 + (maximum - 1) * spacing, 0.0)
	if pole >= 0.0:
		var foot := Vector2(size.x * 0.5 + width * 0.5 + 12.0, size.y * 0.5 + 9.0)
		var top := foot + Vector2(9.0, -18.0)
		draw_line(foot, top, edge, 7.0, true)
		draw_line(foot, top, Color(0.353, 0.239, 0.157), 4.0, true)
		if pole > 0.0:
			draw_line(foot, foot.lerp(top, pole), full if pole >= 1.0 else Color(full, 0.6), 3.0, true)
	if maximum <= 0:
		return
	var x := (size.x - width) * 0.5 + radius
	var y := size.y * 0.5
	for index in maximum:
		var centre := Vector2(x, y)
		draw_circle(centre, radius + 2.0, edge)
		draw_circle(centre, radius, Color(0.353, 0.239, 0.157, 0.6))
		var fill := clampf(charges - index, 0.0, 1.0)
		if fill >= 1.0:
			draw_circle(centre, radius, full)
		elif fill > 0.0:
			var points := PackedVector2Array([centre])
			var steps := 16
			for step in steps + 1:
				var angle := -PI * 0.5 + TAU * fill * step / steps
				points.append(centre + Vector2(cos(angle), sin(angle)) * radius)
			draw_colored_polygon(points, Color(full, 0.75))
		draw_arc(centre, radius, 0.0, TAU, 20, ink, 1.6, true)
		x += radius * 2.0 + spacing
