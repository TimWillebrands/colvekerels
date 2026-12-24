@tool
extends Control
## The beats of the bar as a row of small lamps; the one that sounds burns,
## the first of the bar larger than the others.

const Palet = preload("res://sfeer/palet.gd")

@export_range(1, 12) var beats := 4:
	set(value):
		if beats != value:
			beats = value
			update_minimum_size()
			queue_redraw()
## Counted from 1; 0 when nothing plays.
@export_range(0, 12) var beat := 0:
	set(value):
		if beat != value:
			beat = value
			queue_redraw()
@export var ink := Palet.INKT
@export var lit := Palet.BARNSTEEN
@export_range(2.0, 30.0, 0.5) var radius := 9.0
@export_range(4.0, 80.0, 1.0) var spacing := 32.0


func _get_minimum_size() -> Vector2:
	return Vector2(spacing * beats, radius * 3.0)


func _draw() -> void:
	for index in beats:
		var middle := Vector2(spacing * (index + 0.5), size.y * 0.5)
		var wide := radius * (1.3 if index == 0 else 1.0)
		var burns := index + 1 == beat
		if burns:
			draw_circle(middle, wide, lit, true, -1.0, true)
		draw_circle(middle, wide, Color(ink, 1.0 if burns else 0.5), false, 2.0, true)
