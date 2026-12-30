extends Node2D
## Draws over the world what is no part of it: marks, outlines, handles, strokes, and
## where the others are. In pixels of the window and with an ink edge around every line,
## so that it reads as well on a black bog as on sand. Below the panels, over the lens.
## Gold is what you hold, as in the panels.
##
## wereld.gd fills these every frame, all in places of the world.

const Colours = preload("res://core/ui/colours.gd")
const Streek = preload("res://modules/werkplaats/wereld_streek.gd")
const Kiezer = preload("res://modules/werkplaats/wereld_kiezer.gd")

const AXES: Array[Color] = [Colours.KOI, Colours.LILY, Colours.SKY]
const CHOSEN := Colours.GOLD
const POINTED := Colours.INK
const EDGE := Colours.DEEP
const SIZES := 19

enum Grip { GROUND, AXIS, TURN, SCALE, EVEN, POINT, BETWEEN, NUMBER }

var eye: Camera3D
## The plain letter of the panels.
var _letters: Font = ThemeDB.fallback_font
var signs: Dictionary[int, Array] = {}   # id -> [place in the window, Kiezer.Look, how clear]
var chosen: Array[int] = []
var outlines: Array = []            # [lines, colour, how thick]
var handles := PackedFloat64Array() # nine numbers each, of SlarpWorkshopGrips
var pointed := -1                   # the handle under the pointer or in the hand
var point := -1                     # the point of the line that was chosen
var strokes: Array = []             # [wereld_streek.gd, colour, number or ""]
var brush: Variant = null           # Vector4: where the brush is
var people: Array = []
var pointer := Vector2.ZERO
var grid: Array = []                # [line, a colour for each of its points]
var box: Variant = null             # Rect2 in the window: what is being chosen
var dots := PackedVector3Array()    # the points of a line that is being laid
var said := ""                      # what a drag comes to, beside the pointer

var _front := Plane()


func _draw() -> void:
	if eye == null or not eye.is_inside_tree():
		return
	_front = Plane(-eye.global_basis.z, eye.global_position - eye.global_basis.z * (eye.near + 0.02))
	for line: Array in grid:
		_faint(line[0], line[1])
	for stroke: Array in strokes:
		_stroke(stroke[0], stroke[1], str(stroke[2]))
	_signs()
	for outline: Array in outlines:
		for line: PackedVector3Array in outline[0]:
			_line(line, outline[1], outline[2])
	for dot in dots:
		if _sees(dot):
			_dot(_flat(dot), 5.0, CHOSEN)
	_handles()
	if brush != null:
		_line(_circle(Vector3(brush.x, brush.y + 0.05, brush.z), Vector3.UP, brush.w), Colours.INK, 2.0)
	_people()
	if box != null:
		draw_rect(box, Color(Colours.HELD, 0.22))
		draw_rect(box, Colours.GOLD, false, 1.5)
	if said != "":
		_say(pointer + Vector2(20, -14), said, Colours.INK)


# --- lines -----------------------------------------------------------------

func _sees(at: Vector3) -> bool:
	return _front.is_point_over(at)


func _flat(at: Vector3) -> Vector2:
	return eye.unproject_position(at)


## A row of points as one line, cut where it goes behind the eye.
func _line(points: PackedVector3Array, colour: Color, thick: float, edge := true) -> void:
	var piece := PackedVector2Array()
	for index in points.size():
		var here := points[index]
		var sees := _sees(here)
		if index > 0 and sees != _sees(points[index - 1]):
			var cut: Variant = _front.intersects_segment(points[index - 1], here)
			if cut != null:
				piece.append(_flat(cut))
			if not sees:
				_ink(piece, colour, thick, edge)
				piece = PackedVector2Array()
		if sees:
			piece.append(_flat(here))
	_ink(piece, colour, thick, edge)


## What is far outside the window is cut off: a line to a place just before the eye would
## run on for thousands of pixels, and is drawn as shreds.
func _ink(piece: PackedVector2Array, colour: Color, thick: float, edge: bool) -> void:
	if piece.size() < 2:
		return
	var window := get_viewport_rect().grow(40.0)
	if _all_in(window, piece):
		_inked(piece, colour, thick, edge)
		return
	var part := PackedVector2Array()
	for index in piece.size() - 1:
		var cut := _cut(window, piece[index], piece[index + 1])
		if cut.is_empty():
			continue
		if part.is_empty() or part[-1] != cut[0]:
			_inked(part, colour, thick, edge)
			part = PackedVector2Array([cut[0]])
		part.append(cut[1])
	_inked(part, colour, thick, edge)


static func _all_in(window: Rect2, piece: PackedVector2Array) -> bool:
	for at in piece:
		if not window.has_point(at):
			return false
	return true


## The part of this stretch that lies in the window: two points, or none.
static func _cut(window: Rect2, from: Vector2, to: Vector2) -> PackedVector2Array:
	var way := to - from
	var first := 0.0
	var last := 1.0
	for axis in 2:
		if is_zero_approx(way[axis]):
			if from[axis] < window.position[axis] or from[axis] > window.end[axis]:
				return PackedVector2Array()
			continue
		var a := (window.position[axis] - from[axis]) / way[axis]
		var b := (window.end[axis] - from[axis]) / way[axis]
		first = maxf(first, minf(a, b))
		last = minf(last, maxf(a, b))
	if first >= last:
		return PackedVector2Array()
	return PackedVector2Array([from + way * first if first > 0.0 else from, from + way * last if last < 1.0 else to])


func _inked(piece: PackedVector2Array, colour: Color, thick: float, edge: bool) -> void:
	if piece.size() < 2:
		return
	if edge:
		draw_polyline(piece, Color(EDGE, 0.6 * colour.a), thick + 2.5, true)
	draw_polyline(piece, colour, thick, true)


## A line that fades: of the grid.
func _faint(points: PackedVector3Array, colours: PackedColorArray) -> void:
	var flat := PackedVector2Array()
	for at in points:
		if not _sees(at):
			return
		flat.append(_flat(at))
	if _all_in(get_viewport_rect().grow(4000.0), flat):
		draw_polyline_colors(flat, colours, 1.0, true)


static func _circle(at: Vector3, side: Vector3, radius: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	var u := (Vector3.UP if absf(side.x) > 0.9 else Vector3.RIGHT).slide(side).normalized()
	var v := side.cross(u)
	for step in 49:
		var angle := TAU * step / 48.0
		ring.append(at + (u * cos(angle) + v * sin(angle)) * radius)
	return ring


func _dot(at: Vector2, radius: float, colour: Color) -> void:
	draw_circle(at, radius + 1.5, Color(EDGE, 0.75 * colour.a), true, -1.0, true)
	draw_circle(at, radius, colour, true, -1.0, true)


func _shape(at: Vector2, points: PackedVector2Array, colour: Color) -> void:
	if not get_viewport_rect().grow(40.0).has_point(at):
		return
	var here := PackedVector2Array()
	for point_ in points:
		here.append(at + point_)
	draw_colored_polygon(here, colour)
	here.append(here[0])
	draw_polyline(here, Color(EDGE, 0.75 * colour.a), 1.5, true)


func _say(at: Vector2, text: String, colour: Color, middle := false) -> void:
	if middle:
		at.x -= _letters.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES).x * 0.5
	draw_string_outline(_letters, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES, 7, Color(EDGE, 0.9))
	draw_string(_letters, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES, colour)


# --- what there is ---------------------------------------------------------

func _signs() -> void:
	for id: int in signs:
		var is_chosen := chosen.has(id)
		if is_chosen and handles.size() > 0:
			continue     # its handles are there
		sign_at(signs[id][0], signs[id][1], signs[id][2], is_chosen)


## One small sign: a disc with what it is on it. The disc is as dark as the panels, so it
## reads over snow and over a bog.
func sign_at(at: Vector2, look: int, clear: float, held: bool) -> void:
	var ink := Color(Colours.DARK if held else Colours.INK, clear)
	draw_circle(at, Kiezer.SIGN, Color(CHOSEN if held else Colours.DEEP, clear * 0.85), true, -1.0, true)
	draw_arc(at, Kiezer.SIGN, 0.0, TAU, 28, Color(CHOSEN if held else Colours.SOFT, clear * 0.8), 1.2, true)
	var line := func(points: Array) -> void:
		draw_polyline(PackedVector2Array(points.map(func(point_: Vector2) -> Vector2: return at + point_)), ink, 1.8, true)
	match look:
		Kiezer.Look.HILL:
			line.call([Vector2(-6, 3), Vector2(-2.5, -3), Vector2(2.5, -3), Vector2(6, 3)])
		Kiezer.Look.LINE:
			line.call([Vector2(-6, 3), Vector2(-2, -3), Vector2(2, 3), Vector2(6, -3)])
		Kiezer.Look.LIGHT:
			draw_circle(at, 2.8, ink, true, -1.0, true)
			for ray in 6:
				var way := Vector2.from_angle(TAU * ray / 6.0)
				draw_line(at + way * 4.4, at + way * 6.6, ink, 1.6, true)
		Kiezer.Look.SOLID:
			line.call([Vector2(-4, -4), Vector2(4, -4), Vector2(4, 4), Vector2(-4, 4), Vector2(-4, -4)])
		Kiezer.Look.GATE:
			draw_arc(at + Vector2(0, -0.5), 4.0, PI, TAU, 12, ink, 1.8, true)
			line.call([Vector2(-4, -0.5), Vector2(-4, 5)])
			line.call([Vector2(4, -0.5), Vector2(4, 5)])
		Kiezer.Look.START:
			line.call([Vector2(-3, 5.5), Vector2(-3, -5.5), Vector2(4.5, -3), Vector2(-3, -0.5)])
		Kiezer.Look.ZONE:
			for part in 5:
				draw_arc(at, 5.0, TAU * part / 5.0, TAU * (part + 0.6) / 5.0, 6, ink, 1.8, true)
		_:
			line.call([Vector2(0, -5), Vector2(5, 0), Vector2(0, 5), Vector2(-5, 0), Vector2(0, -5)])


func _handles() -> void:
	for index in handles.size() / 9:
		var row := index * 9
		var kind := int(handles[row])
		var which := int(handles[row + 1])
		var at := Kern.vector(handles, row + 2)
		var way := Kern.vector(handles, row + 5)
		var long := handles[row + 8]
		var held := index == pointed
		match kind:
			Grip.AXIS, Grip.SCALE:
				var colour := POINTED if held else AXES[which]
				var tip := at + way * long
				_line([at + way * long * 0.25, tip], colour, 4.0 if held else 3.0)
				if _sees(tip) and _sees(at):
					var end := _flat(tip)
					var along := (end - _flat(at)).normalized()
					if kind == Grip.SCALE:
						_shape(end, [Vector2(-6, -6), Vector2(6, -6), Vector2(6, 6), Vector2(-6, 6)], colour)
					elif end.distance_to(_flat(at)) > 12.0:
						_shape(end, [along * 12.0, along.orthogonal() * 6.0, along.orthogonal() * -6.0], colour)
			Grip.TURN:
				_line(_circle(at, way, long), POINTED if held else AXES[which], 4.0 if held else 2.5)
			_:
				if not _sees(at):
					continue
				var here := _flat(at)
				match kind:
					Grip.GROUND:
						_dot(here, 9.0 if held else 7.5, POINTED if held else CHOSEN)
						_dot(here, 2.5, EDGE)
					Grip.POINT:
						_dot(here, 8.0 if held else 6.5, POINTED if held or which == point else Colours.INK)
						if which == point:
							_dot(here, 3.0, Colours.KOI)
					Grip.BETWEEN:
						_dot(here, 6.0 if held else 4.0, POINTED if held else Color(Colours.INK, 0.55))
					Grip.EVEN:
						_shape(here, [Vector2(-7, -7), Vector2(7, -7), Vector2(7, 7), Vector2(-7, 7)], POINTED if held else CHOSEN)
					Grip.NUMBER:
						_shape(here, [Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0)], POINTED if held else Colours.GOLD)


## What the brush covered, see-through, with an edge and the number of its note.
func _stroke(shape: Streek, colour: Color, number: String) -> void:
	shape.settle()
	var wash := Color(colour, 0.22)
	for index in range(0, shape.faces.size(), 3):
		if _sees(shape.faces[index]) and _sees(shape.faces[index + 1]) and _sees(shape.faces[index + 2]):
			draw_primitive([_flat(shape.faces[index]), _flat(shape.faces[index + 1]), _flat(shape.faces[index + 2])], [wash, wash, wash], [])
	for edge in shape.edges:
		_line(edge, colour, 2.0)
	if number == "" or shape.points.is_empty():
		return
	var first := Vector3(shape.points[0].x, shape.points[0].y, shape.points[0].z)
	if _sees(first):
		var at := _flat(first)
		draw_circle(at, 17.0, Colours.DARK, true, -1.0, true)
		draw_circle(at, 15.0, Colours.INK, true, -1.0, true)
		var wide := _letters.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES).x
		draw_string(_letters, at + Vector2(-wide * 0.5, 7.0), number, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES, Colours.DARK)


func _people() -> void:
	for person: Dictionary in people:
		var at: Vector3 = person["eye"]
		if not _sees(at):
			continue
		var here := _flat(at)
		var colour: Color = (person["colour"] as Color).lightened(0.25)
		_line([at, at + (person["way"] as Vector3) * 2.0], colour, 3.0)
		_dot(here, 8.0, colour)
		_say(here + Vector2(0, -16), person["name"], colour.lightened(0.3), true)
