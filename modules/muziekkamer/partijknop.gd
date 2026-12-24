@tool
extends Button
## One part of the track: a lamp that burns while the part plays, its name,
## and under that a line as long as it is loud. Pressing it silences the part;
## a silent part is struck through.

const Palet = preload("res://sfeer/palet.gd")

@export var playing := false:
	set(value):
		if playing != value:
			playing = value
			queue_redraw()
@export var silenced := false:
	set(value):
		if silenced != value:
			silenced = value
			queue_redraw()
@export_range(0.0, 1.0, 0.01) var level := 0.0:
	set(value):
		if not is_equal_approx(level, value):
			level = value
			queue_redraw()

@export_group("Look")
@export var ink := Palet.INKT
@export var lit := Palet.BARNSTEEN
@export var loudness := Palet.SEPIA
@export var strike := Palet.LAKROOD
@export_range(2.0, 20.0, 0.5) var lamp_radius := 7.0


func _draw() -> void:
	var margin := get_theme_stylebox(&"normal").get_margin(SIDE_LEFT)
	var lamp := Vector2(margin * 0.5, size.y * 0.5)
	var burns := playing and not silenced
	if burns:
		draw_circle(lamp, lamp_radius, lit, true, -1.0, true)
	draw_circle(lamp, lamp_radius, Color(ink, 1.0 if burns else 0.45), false, 2.0, true)
	var width := size.x - margin - 10.0
	var under := size.y - 4.0
	if burns:
		draw_line(Vector2(margin, under), Vector2(margin + width * level, under), loudness, 2.5, true)
	if silenced:
		var font := get_theme_font(&"font")
		var long := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size(&"font_size")).x
		var middle := size.y * 0.54
		draw_line(Vector2(margin - 3.0, middle), Vector2(margin + minf(long, width) + 3.0, middle), strike, 2.5, true)
