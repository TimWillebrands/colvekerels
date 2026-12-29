@tool
extends Control
## The crosshair: four short ink strokes around a gap, outlined in parchment so
## it reads on grass, cobbles and sky alike. Opens up a little while winding up.
## While the club rests a thin ring around it closes; whole, it is gone and the
## next stroke may come.

## Length of each stroke, in pixels at 1080p.
@export var arm := 9.0
## The empty middle.
@export var gap := 5.0
@export var thickness := 2.5
@export var ink := Color(0.169, 0.129, 0.094, 0.95)
@export var edge := Color(0.957, 0.925, 0.839, 0.85)
## The ring of a resting club: its radius, and the colour of the part done.
@export var rest_radius := 20.0
@export var rest_colour := Color(1.0, 0.722, 0.29)
## 0..1: how much of the rest is still to come. 0 draws no ring.
@export_range(0.0, 1.0) var rest := 0.0:
	set(value):
		if value != rest:
			rest = value
			queue_redraw()
## 0..1: how far the strokes have moved out (the wind-up).
@export_range(0.0, 1.0) var spread := 0.0:
	set(value):
		if value != spread:
			spread = value
			queue_redraw()
## Red ink, for a moment, when something was refused.
@export var warn := false:
	set(value):
		if value != warn:
			warn = value
			queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	var inner := gap + spread * 6.0
	var colour := Color(0.62, 0.15, 0.12, 0.95) if warn else ink
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var from := middle + direction * inner
		var to := middle + direction * (inner + arm)
		draw_line(from - direction, to + direction, edge, thickness + 3.0, true)
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(middle + direction * inner, middle + direction * (inner + arm), colour, thickness, true)
	draw_circle(middle, 2.6, edge)
	draw_circle(middle, 1.4, colour)
	if rest > 0.0:
		draw_arc(middle, rest_radius, 0.0, TAU, 40, Color(ink, 0.45), 5.0, true)
		draw_arc(middle, rest_radius, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - rest), 40, rest_colour, 3.0, true)
