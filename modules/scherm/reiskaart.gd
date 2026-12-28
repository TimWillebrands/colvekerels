extends Control
## The map on the map-table screen: a picture with the hub, a pin for every
## chapter and the road that joins them. It shows the part of the map around
## the journey. It knows nothing of the services; kaart.gd tells it what to
## show.

signal picked(id: String)
## The pin under the pointer, or "".
signal pointed(id: String)

const SEAL := preload("res://sfeer/papier/beelden/zegel.png")

## How much of the map is in view, as a share of its width, at the least.
@export_range(0.1, 1.0, 0.01) var view_share := 0.4
## Free map around the journey, as a share of the map's width.
@export_range(0.0, 0.5, 0.01) var room := 0.09
@export var pin_radius := 25.0
@export var label_size := 24
@export_group("Colours")
@export var ink := Color(0.169, 0.129, 0.094)
@export var paper := Color(0.957, 0.925, 0.839)
## Laid over the map, so it is as old as the paper around it.
@export var age := Color(0.83, 0.74, 0.58)
@export var hub := Color(0.62, 0.15, 0.12)
@export var open_pin := Color(1.0, 0.72, 0.29)
@export var won_pin := Color(0.93, 0.68, 0.24)
@export var shut_pin := Color(0.6, 0.56, 0.5)

var _about: Dictionary = {}
var _chapters: Array = []
var _chosen := ""
var _hovered := ""
var _view := Rect2(0, 0, 1, 1)  # the part of the map in view, 0..1
var _clock := 0.0


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock += delta
		queue_redraw()


func show_journey(about: Dictionary, chapters: Array, chosen: String) -> void:
	_about = about
	_chapters = chapters
	_chosen = chosen
	_frame_view()


## Where a chapter's pin is, in this control's pixels. For tests and drivers.
func screen_position(id: String) -> Vector2:
	for chapter: Dictionary in _chapters:
		if str(chapter.get("id", "")) == id:
			return _to_screen(chapter.get("map_at", Vector2.ZERO))
	return Vector2.ZERO


## A square-pixelled part of the map around the hub and all pins, with the
## shape of this control.
func _frame_view() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	var box := Rect2(_about.get("hub_at", Vector2.ONE * 0.5), Vector2.ZERO)
	for chapter: Dictionary in _chapters:
		box = box.expand(chapter.get("map_at", box.position))
	box = box.grow(room)
	var shape := size.x / size.y
	var width := clampf(maxf(maxf(box.size.x, box.size.y * shape), view_share), 0.05, minf(1.0, shape))
	var span := Vector2(width, width / shape)
	var corner := (box.get_center() - span * 0.5).clamp(Vector2.ZERO, Vector2.ONE - span)
	_view = Rect2(corner, span)


func _to_screen(at: Vector2) -> Vector2:
	return (at - _view.position) / _view.size * size


func _draw() -> void:
	var map: Variant = _about.get("map")
	var whole := Rect2(Vector2.ZERO, size)
	if map is Texture2D:
		var pixels: Vector2 = (map as Texture2D).get_size()
		draw_texture_rect_region(map, whole, Rect2(_view.position * pixels, _view.size * pixels), age)
	else:
		draw_rect(whole, age)
	draw_rect(whole, ink, false, 3.0)
	var stops: Array[Vector2] = [_to_screen(_about.get("hub_at", Vector2.ZERO))]
	for chapter: Dictionary in _chapters:
		stops.append(_to_screen(chapter.get("map_at", Vector2.ZERO)))
	for index in range(1, stops.size()):
		var way := stops[index - 1].direction_to(stops[index])
		var from := stops[index - 1] + way * (pin_radius + 4.0)
		var to := stops[index] - way * (pin_radius + 4.0)
		if from.distance_to(to) > 6.0 and way.dot(to - from) > 0.0:
			draw_dashed_line(from, to, Color(paper, 0.9), 8.0, 13.0)
			draw_dashed_line(from, to, hub, 4.0, 13.0)
	var font := get_theme_font(&"font", &"Kop")
	draw_circle(stops[0], 12.0, ink)
	draw_circle(stops[0], 9.0, hub)
	_draw_words(font, stops[0] + Vector2(0, 14), str(_about.get("hub_name", "")), label_size - 4)
	for index in _chapters.size():
		_draw_pin(font, stops[index + 1], _chapters[index], index + 1)


func _draw_pin(font: Font, at: Vector2, chapter: Dictionary, number: int) -> void:
	var id := str(chapter.get("id", ""))
	var state := str(chapter.get("state", ""))
	var tint := shut_pin
	if state == "won":
		tint = won_pin
	elif state == "open":
		tint = open_pin
	var reach := pin_radius
	if id == _chosen:
		draw_circle(at, reach + 9.0 + 3.0 * sin(_clock * 4.0), Color(open_pin, 0.45))
	if id == _hovered:
		reach += 3.0
	draw_texture_rect(SEAL, Rect2(at - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), false, tint)
	var words := str(number)
	var number_size := int(reach * 1.15)
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size).x
	draw_string(font, at + Vector2(-width * 0.5, number_size * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size, ink)
	if state == "won":
		# A tick, in the hand of whoever keeps the minutes.
		draw_polyline(PackedVector2Array([at + Vector2(14, -18), at + Vector2(20, -10), at + Vector2(34, -30)]), hub, 5.0, true)
	_draw_words(font, at + Vector2(0, reach + 2.0), str(chapter.get("title", "")), label_size)


## Centred under a point, with paper around the letters.
func _draw_words(font: Font, under: Vector2, words: String, font_size: int) -> void:
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var left := clampf(under.x - width * 0.5, 8.0, maxf(size.x - width - 8.0, 8.0))
	var foot := Vector2(left, minf(under.y + font_size, size.y - 8.0))
	draw_string_outline(font, foot, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 9, Color(paper, 0.92))
	draw_string(font, foot, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_point_at((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_point_at((event as InputEventMouseButton).position)
		if _hovered != "":
			picked.emit(_hovered)
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_point_at(Vector2(-INF, -INF))
	elif what == NOTIFICATION_RESIZED:
		_frame_view()


func _point_at(point: Vector2) -> void:
	var found := ""
	for chapter: Dictionary in _chapters:
		if point.distance_to(_to_screen(chapter.get("map_at", Vector2.ZERO))) <= pin_radius + 6.0:
			found = str(chapter.get("id", ""))
	if found == _hovered:
		return
	_hovered = found
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if found != "" else Control.CURSOR_ARROW
	pointed.emit(found)
