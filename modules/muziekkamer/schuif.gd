@tool
extends HSlider
## A slider drawn as an ink line with a wax seal on it. The seal is lakrood
## while the hand moves it and pale while the slider only shows a number.
## With `divisions` the line is cut into that many equal parts, each with its
## Roman numeral: the acts of a track.
##
## The theme gives the slider an unseen grabber as wide as `seal_size`, so
## what the mouse holds is what is drawn.

const Palet = preload("res://sfeer/palet.gd")

const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]

## Equal parts the line is marked in. Under two: no marks.
@export_range(0, 12) var divisions := 0:
	set(value):
		if divisions != value:
			divisions = value
			queue_redraw()
@export var seal: Texture2D
@export_range(8.0, 96.0, 1.0) var seal_size := 44.0
@export_range(1.0, 20.0, 0.5) var line_width := 5.0
@export var line_color := Palet.SEPIA
@export var hand_color := Palet.LAKROOD
@export var shown_color := Palet.KEI
@export_range(8, 48) var numeral_size := 20


func _ready() -> void:
	value_changed.connect(func(_value: float) -> void: queue_redraw())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _draw() -> void:
	var left := seal_size * 0.5
	var width := size.x - seal_size
	var numerals := divisions >= 2
	# The numerals hang under the line, so the line itself stays in the middle,
	# where the mouse finds the grabber.
	var y := size.y * 0.5
	var x := left + width * ratio
	draw_line(Vector2(left, y), Vector2(left + width, y), Color(line_color, 0.55), line_width, true)
	draw_line(Vector2(left, y), Vector2(x, y), line_color, line_width, true)
	if numerals:
		var font := get_theme_font(&"font", &"Button")
		for part in divisions:
			var from := left + width * part / divisions
			if part > 0:
				draw_line(Vector2(from, y - 17.0), Vector2(from, y + 17.0), line_color, 2.5, true)
			draw_string(font, Vector2(from, y + 32.0), ROMAN[part], HORIZONTAL_ALIGNMENT_CENTER,
					width / divisions, numeral_size, line_color)
	if seal != null:
		var tint := hand_color if editable else shown_color
		draw_texture_rect(seal, Rect2(x - seal_size * 0.5, y - seal_size * 0.5, seal_size, seal_size), false, tint)
