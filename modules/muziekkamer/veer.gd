extends RefCounted
## The goose quill that writes in the music room: on the score (partituur.gd)
## and on the babble sheet (babbelpapier.gd).

const Palet = preload("res://sfeer/palet.gd")


## Draws the quill on `on`, with its tip at `tip`.
static func draw(on: CanvasItem, tip: Vector2, ink: Color, second_ink: Color) -> void:
	tip += Vector2(3.0, -2.0)
	var along := Vector2(0.62, -0.78)
	var across := Vector2(-along.y, along.x)
	var spine := func(t: float) -> Vector2: return tip + along * 118.0 * t + across * 13.0 * t * t
	var vane := PackedVector2Array()
	var back := PackedVector2Array()
	for i in 13:
		var t := 0.3 + 0.7 * i / 12.0
		var out := sin((t - 0.3) / 0.7 * PI * 0.92 + 0.12)
		vane.append(spine.call(t) - across * 11.0 * out)
		back.append(spine.call(t) + across * 6.0 * out)
	back.reverse()
	vane.append_array(back)
	on.draw_colored_polygon(vane, Palet.PERKAMENT)
	vane.append(vane[0])
	on.draw_polyline(vane, second_ink, 1.3, true)
	var shaft := PackedVector2Array()
	for i in 9:
		shaft.append(spine.call(i / 8.0))
	on.draw_polyline(shaft, second_ink, 2.2, true)
	for i in 5:
		var t := 0.42 + i * 0.11
		on.draw_line(spine.call(t), spine.call(t + 0.09) - across * 8.0, Color(second_ink, 0.45), 1.0, true)
	on.draw_circle(tip, 1.8, ink, true, -1.0, true)
