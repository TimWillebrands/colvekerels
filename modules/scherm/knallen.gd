@tool
extends Control
## Blast charges as a row of little powder pots: full ones amber, the one
## filling up drawn as a slice, empty ones only an ink ring.

@export var charges := 3.0:
	set(value):
		charges = value
		queue_redraw()
@export var maximum := 3:
	set(value):
		maximum = value
		update_minimum_size()
		queue_redraw()
@export var radius := 6.0
@export var spacing := 6.0
@export var full := Color(1, 0.722, 0.29)
@export var ink := Color(0.169, 0.129, 0.094, 0.95)
@export var edge := Color(0.957, 0.925, 0.839, 0.85)


func _get_minimum_size() -> Vector2:
	return Vector2(maximum * (radius * 2.0 + spacing), radius * 2.0 + 4.0)


func _draw() -> void:
	if maximum <= 0:
		return
	var width := maximum * radius * 2.0 + (maximum - 1) * spacing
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
