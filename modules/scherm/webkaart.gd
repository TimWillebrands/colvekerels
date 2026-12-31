extends Control
## A map of linked nodes for the book: the player's growth web (where a class
## is also chosen, by taking a start) and the guild's tree. Nodes stand at their positions, links are drawn between them, and
## each node shows its state: held, open to take now, or out of reach. Drag to
## pan, the wheel zooms, hovering or keyboard focus (arrow keys) shows the
## full text, and a click or Enter asks to take the node.
##
## It knows nothing of the services. show_nodes() gets a list of entries:
##   {id, label, description, pos: Vector2, links: [ids], state, size,
##    tint: Color, note: String, icon: Texture2D or null, cost: int}
##   state  "held", "open" (can be taken now), "next" (joins what is held,
##          but cannot be paid for now), "closed" (not yet) or "shut" (another
##          of its choice was taken: struck through, not to be had any more)
##   size   "klein", "groot", "meester" (the end of an arm) or "start"
##   tint   the colour of a start node (its class), or of a node's ring
##   note   one line under the description: why it can or cannot be taken
##   cost   drawn as a small badge when above 0 and not held
## and optionally caption (the name drawn under it, when not the label),
## glyph (a letter drawn inside when there is no icon), name_always (draw
## the name of a small node at every zoom), no_tip (show no text box for it,
## when the page says it elsewhere) and choice (a word: of the nodes with the
## same word only one can be had, so "of" stands between them) and tally (how far
## it is from opening, as "1/2", on a small badge while it is closed).
##
## The links of the node pointed at are drawn on top in `link_lit`, so that what
## leads to it can be followed through a crowd.
##
## `headings` puts words over parts of the map: [[pos, text], ...].

signal picked(id: String)
## The node under the pointer, else the one with keyboard focus, else "".
signal pointed(id: String)

## Node radii in pixels at zoom 1.
const Pad = preload("res://core/pad.gd")
@export var radius_small := 13.0
@export var radius_big := 20.0
@export var radius_master := 23.0
@export var radius_start := 26.0
## How far the zoom goes in and out.
@export var zoom_min := 0.35
@export var zoom_max := 2.4
## Each wheel step zooms by this factor.
@export var zoom_step := 1.12
## Free pixels around the nodes when the map is fitted.
@export var fit_margin := 64.0
## Labels of small nodes show from this zoom on; big and start nodes always.
@export var small_labels_from := 1.15
## Pixels the pointer may move before a press counts as a drag.
@export var drag_slop := 6.0
## Labels wrap at this width, in pixels.
@export var label_width := 150.0
@export var label_size := 17
@export var heading_size := 28
## The word between nodes of which only one can be had.
@export var or_text := "of"

@export_group("Colours")
@export var ink := Color(0.169, 0.129, 0.094)
@export var held_fill := Color(0.93, 0.68, 0.24)
@export var open_fill := Color(0.98, 0.95, 0.86)
@export var open_ring := Color(0.8, 0.45, 0.08)
@export var closed_fill := Color(0.6, 0.56, 0.5, 0.5)
@export var closed_ink := Color(0.353, 0.239, 0.157, 0.45)
@export var link_held := Color(0.45, 0.28, 0.1, 0.95)
@export var link_open := Color(0.55, 0.36, 0.16, 0.75)
@export var link_closed := Color(0.353, 0.239, 0.157, 0.22)
@export var link_lit := Color(0.72, 0.36, 0.05, 0.95)
## The stroke through a node that cannot be had any more.
@export var strike := Color(0.62, 0.15, 0.12, 0.75)

## Legend entries, in order: [state, text]. state "held", "open", "closed" or
## "start". Empty hides the legend.
var legend: Array = []
## Words over parts of the map, in order: [pos: Vector2, text].
var headings: Array = []
## The arrow keys walk only between nodes that can be taken now.
var walk_open_only := false

var _nodes: Array[Dictionary] = []
var _by_id: Dictionary = {}
var _zoom := 1.0
var _pan := Vector2.ZERO
var _hovered := ""
var _focused := ""
var _pressed := false
var _press_at := Vector2.ZERO
var _dragging := false
var _clock := 0.0
var _moved := false  # the player panned or zoomed since the last fit
var _pointed := ""
## Where names stand in this drawing.
var _names: Array[Rect2] = []
## The view as it was last drawn.
var _drawn_view: Array = []
## The halos breathe, so they are drawn anew for every picture. The rest is
## much work (every name is laid out) and is drawn only when it changes.
var _halos := Control.new()

@onready var _tip: PanelContainer = %Uitleg
@onready var _tip_name: Label = %Naam
@onready var _tip_text: Label = %Over
@onready var _tip_note: Label = %Staat


func _ready() -> void:
	_tip.visible = false
	_halos.show_behind_parent = true
	_halos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halos.draw.connect(_draw_halos)
	add_child(_halos, false, Node.INTERNAL_MODE_FRONT)
	# Until the player moves the map, it keeps fitting its size.
	resized.connect(func() -> void:
		if not _moved:
			fit())
	focus_exited.connect(func() -> void:
		_focused = ""
		_update_tip())


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_halos.queue_redraw()
	var view := [size, _zoom, _pan, _hovered, _focused]
	if view != _drawn_view:
		_drawn_view = view
		queue_redraw()


## Replaces what is shown. Keeps the view, the hover and the focus.
func show_nodes(nodes: Array[Dictionary]) -> void:
	_nodes = nodes
	_by_id.clear()
	for node in _nodes:
		_by_id[str(node.get("id", ""))] = node
	if not _by_id.has(_hovered):
		_hovered = ""
	if not _by_id.has(_focused):
		_focused = ""
	_update_tip()
	queue_redraw()


## Zooms and pans so every node is in view, and keeps doing so when the
## control changes size until the player pans or zooms.
func fit() -> void:
	_moved = false
	if _nodes.is_empty() or size.x < 10.0 or size.y < 10.0:
		return
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for node in _nodes:
		var at: Vector2 = node.get("pos", Vector2.ZERO)
		low = low.min(at)
		high = high.max(at)
	for entry: Array in headings:
		low = low.min(entry[0])
		high = high.max(entry[0])
	var span := (high - low).max(Vector2.ONE)
	var room := size - Vector2.ONE * (fit_margin * 2.0 + radius_start * 2.0)
	_zoom = clampf(minf(room.x / span.x, room.y / span.y), zoom_min, zoom_max)
	_pan = size * 0.5 - (low + high) * 0.5 * _zoom
	_update_tip()
	queue_redraw()


## For a controller: something is always pointed at. The map stays where it is,
## for it may not have its size yet and still has to fit.
func begin_walk() -> void:
	if _focused == "":
		focus_node(_first_focus())


## Gives a node the keyboard focus without moving the map.
func focus_node(id: String) -> void:
	if not _by_id.has(id):
		return
	_focused = id
	_update_tip()


## Where a node is drawn, in this control's pixels. For tests and drivers.
func screen_position(id: String) -> Vector2:
	var node: Dictionary = _by_id.get(id, {})
	return _to_screen(node.get("pos", Vector2.ZERO))


# --- drawing -----------------------------------------------------------------

func _draw() -> void:
	var font := get_theme_font(&"font", &"Label")
	var heading := get_theme_font(&"font", &"Kop")
	var drawn := {}
	for node in _nodes:
		var id := str(node.get("id", ""))
		for other: Variant in node.get("links", []):
			var far: Dictionary = _by_id.get(str(other), {})
			var key := [id, str(other)] if id < str(other) else [str(other), id]
			if far.is_empty() or drawn.has(key):
				continue
			drawn[key] = true
			_draw_link(node, far)
	var lit := _hovered if _hovered != "" else _focused
	for other: Variant in (_by_id.get(lit, {}) as Dictionary).get("links", []):
		if _by_id.has(str(other)):
			draw_line(_to_screen(_by_id[lit].get("pos", Vector2.ZERO)), _to_screen(_by_id[str(other)].get("pos", Vector2.ZERO)),
					link_lit, 4.0 * _scale(), true)
	_draw_choices(font)
	for entry: Array in headings:
		var words := str(entry[1])
		var width := heading.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, heading_size).x
		draw_string(heading, _to_screen(entry[0]) + Vector2(-width * 0.5, 0.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1,
				heading_size, Color(ink, 0.8))
	for node in _nodes:
		_draw_node(node, heading)
	# The names, the most telling first; one that finds no room stays out
	# until the player zooms in or points at its node.
	_names.clear()
	for kind: String in ["start", "meester", "groot", "klein"]:
		for node in _nodes:
			if str(node.get("size", "klein")) == kind:
				_draw_label(node, font, heading)
	if not legend.is_empty():
		_draw_legend(font)


func _draw_link(a: Dictionary, b: Dictionary) -> void:
	var states := [str(a.get("state", "")), str(b.get("state", ""))]
	var colour := link_closed
	var width := 2.0
	if states == ["held", "held"]:
		colour = link_held
		width = 5.0
	elif states.has("held") and (states.has("open") or states.has("next")):
		colour = link_open
		width = 3.0
	draw_line(_to_screen(a.get("pos", Vector2.ZERO)), _to_screen(b.get("pos", Vector2.ZERO)), colour, width * _scale(), true)


## A dotted line with "of" between each two neighbours of one choice.
func _draw_choices(font: Font) -> void:
	var groups := {}
	for node in _nodes:
		var word := str(node.get("choice", ""))
		if word != "":
			groups[word] = groups.get(word, []) + [node]
	var or_size := maxi(12, int(label_size * 0.95))
	var or_width := font.get_string_size(or_text, HORIZONTAL_ALIGNMENT_LEFT, -1, or_size).x
	for word: String in groups:
		var group: Array = groups[word]
		group.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].x < b["pos"].x)
		for index in range(1, group.size()):
			var a: Dictionary = group[index - 1]
			var b: Dictionary = group[index]
			var from := _to_screen(a["pos"])
			var to := _to_screen(b["pos"])
			var way := from.direction_to(to)
			from += way * (_radius(a) + 6.0)
			to -= way * (_radius(b) + 6.0)
			var middle := (from + to) * 0.5
			var gap := or_width * 0.5 + 5.0
			var soft := Color(ink, 0.4)
			if from.distance_to(to) > gap * 2.0 + 8.0:
				draw_dashed_line(from, middle - way * gap, soft, 2.0, 5.0)
				draw_dashed_line(middle + way * gap, to, soft, 2.0, 5.0)
			draw_string(font, middle + Vector2(-or_width * 0.5, or_size * 0.33), or_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					or_size, Color(ink, 0.7))


## A soft halo that breathes round every node that can be taken now.
func _draw_halos() -> void:
	var pulse := 0.5 + 0.5 * sin(_clock * 4.0)
	for node in _nodes:
		if str(node.get("state", "")) == "open":
			_halos.draw_circle(_to_screen(node.get("pos", Vector2.ZERO)), _radius(node) + (5.0 + 4.0 * pulse) * _scale(),
					Color(open_ring, 0.18 + 0.2 * pulse))


func _draw_node(node: Dictionary, heading: Font) -> void:
	var id := str(node.get("id", ""))
	var at := _to_screen(node.get("pos", Vector2.ZERO))
	var radius := _radius(node)
	var state := str(node.get("state", "closed"))
	var kind := str(node.get("size", "klein"))
	var tint: Color = node.get("tint", ink)
	var lit := id == _hovered or id == _focused
	var fill := closed_fill
	var edge := closed_ink
	var edge_width := 2.0
	match state:
		"held":
			fill = held_fill
			edge = ink
			edge_width = 2.5
		"open":
			fill = open_fill
			edge = open_ring
			edge_width = 3.0
		"next":
			fill = open_fill
			edge = Color(open_ring, 0.55)
			edge_width = 2.0
	if kind == "start":
		var full := state == "held" or state == "open"
		fill = tint if full else Color(tint, 0.35)
		edge = tint.darkened(0.45) if full else Color(tint.darkened(0.2), 0.85)
		edge_width = 3.5
	if kind == "meester":
		# A star, so that the goals show at the first look.
		var star := _star(at, radius)
		draw_colored_polygon(star, fill)
		star.append(star[0])
		draw_polyline(star, edge, edge_width * _scale(), true)
		draw_circle(at, radius * 0.42, Color(edge, edge.a * 0.6), false, 1.5 * _scale(), true)
	else:
		draw_circle(at, radius, fill)
		draw_circle(at, radius, edge, false, edge_width * _scale(), true)
	if kind == "groot" or kind == "start":
		draw_circle(at, radius - 4.5 * _scale(), Color(edge, edge.a * 0.6), false, 1.5 * _scale(), true)
	var icon: Variant = node.get("icon")
	if icon is Texture2D:
		var side := radius * 1.45
		draw_texture_rect(icon, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false,
				Color.WHITE if state not in ["closed", "shut"] else Color(1, 1, 1, 0.5))
	elif str(node.get("glyph", "")) != "":
		var glyph := str(node["glyph"])
		var glyph_size := int(radius * 1.1)
		var glyph_width := heading.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size).x
		var glyph_ink := ink if state == "held" else Color(edge, 0.9)
		if kind == "start":
			glyph_ink = open_fill
		draw_string(heading, at + Vector2(-glyph_width * 0.5, glyph_size * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1,
				glyph_size, glyph_ink)
	var cost := int(node.get("cost", 0))
	if state == "shut":
		var arm := Vector2(radius, radius) * 0.82
		draw_line(at - arm, at + arm, strike, 4.0 * _scale(), true)
	var badge := maxf(10.0, 11.0 * _scale())
	var corner := Vector2(radius, -radius) * 0.75
	if cost > 0 and state not in ["held", "shut"]:
		_draw_badge(at + corner, badge, str(cost), 1.3, ink if state == "open" else closed_ink, heading)
	var tally := str(node.get("tally", ""))
	if state == "closed" and tally != "":
		# Clear of the price, also on a small node.
		var wide := badge * 1.3
		_draw_badge(at + Vector2(minf(-corner.x, corner.x - badge - wide - 1.0), corner.y), wide, tally, 1.05,
				Color(closed_ink, 0.85) if tally.begins_with("0") else link_lit, heading)
	if lit:
		draw_circle(at, radius + 7.0 * _scale(), ink, false, 2.0, true)


func _draw_badge(at: Vector2, radius: float, text: String, share: float, fill: Color, heading: Font) -> void:
	var font_size := int(radius * share)
	var width := heading.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_circle(at, radius, fill)
	draw_string(heading, at + Vector2(-width * 0.5, font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, open_fill)


func _draw_label(node: Dictionary, font: Font, heading: Font) -> void:
	var kind := str(node.get("size", "klein"))
	var id := str(node.get("id", ""))
	if kind == "klein" and _zoom < small_labels_from and id != _hovered and id != _focused \
			and not bool(node.get("name_always", false)):
		return
	var at := _to_screen(node.get("pos", Vector2.ZERO))
	var state := str(node.get("state", "closed"))
	var text := str(node.get("caption", node.get("label", "")))
	var use := heading if kind != "klein" else font
	var font_size := label_size + (2 if kind != "klein" else 0)
	var colour := ink if state not in ["closed", "shut"] else Color(ink, 0.6 if state == "closed" else 0.4)
	if bool(node.get("name_always", false)) and kind == "klein":
		use = font
		font_size = label_size - 1
	if kind == "start":
		colour = (node.get("tint", ink) as Color).darkened(0.5)
	# One long word does not wrap: shrink it until it fits.
	var longest := 0.0
	for word in text.split(" "):
		longest = maxf(longest, use.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	if longest > label_width:
		font_size = maxi(11, int(font_size * label_width / longest))
	var sure := kind == "start" or bool(node.get("name_always", false)) or id == _hovered or id == _focused
	var room := use.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, label_width, font_size, 2)
	var place := _room_for(at, room, _radius(node), sure)
	if place == Vector2.INF:
		return
	_names.append(Rect2(place, room))
	var top := Vector2(place.x + (room.x - label_width) * 0.5, place.y + use.get_ascent(font_size))
	draw_multiline_string_outline(use, top, text, HORIZONTAL_ALIGNMENT_CENTER, label_width, font_size, 2, 5,
			Color(open_fill, 0.85), TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	draw_multiline_string(use, top, text, HORIZONTAL_ALIGNMENT_CENTER, label_width, font_size, 2, colour,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)


## Where a name of this size goes: under its node, else over it or beside it.
## Vector2.INF when it would cover another name or node; `sure` takes the
## place under the node all the same.
func _room_for(at: Vector2, room: Vector2, radius: float, sure: bool) -> Vector2:
	var under := at + Vector2(-room.x * 0.5, radius + 3.0)
	if sure:
		return under
	for place: Vector2 in [under, at + Vector2(-room.x * 0.5, -radius - 3.0 - room.y),
			at + Vector2(radius + 5.0, -room.y * 0.5), at + Vector2(-radius - 5.0 - room.x, -room.y * 0.5)]:
		var spot := Rect2(place, room)
		if _names.any(func(other: Rect2) -> bool: return other.intersects(spot)):
			continue
		var core := spot.grow(-2.0)
		if _nodes.any(func(node: Dictionary) -> bool:
				var middle := _to_screen(node.get("pos", Vector2.ZERO))
				return middle.distance_to(middle.clamp(core.position, core.end)) < _radius(node) * 0.7):
			continue
		return place
	return Vector2.INF


func _star(at: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in 16:
		points.append(at + Vector2.UP.rotated(TAU * index / 16.0) * radius * (1.0 if index % 2 == 0 else 0.74))
	return points


func _draw_legend(font: Font) -> void:
	var font_size := 16
	var row := 24.0
	var at := Vector2(14.0, size.y - 12.0 - row * legend.size())
	var widest := 0.0
	for entry: Array in legend:
		widest = maxf(widest, font.get_string_size(str(entry[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	draw_rect(Rect2(at - Vector2(8, 8), Vector2(widest + 48, row * legend.size() + 8)), Color(open_fill, 0.7))
	for index in legend.size():
		var entry: Array = legend[index]
		var middle := at + Vector2(10, row * index + 8)
		var fake := {"state": entry[0], "size": "start" if entry[0] == "start" else "klein",
				"tint": entry[2] if entry.size() > 2 else ink}
		if fake["state"] == "start":
			fake["state"] = "held"
		_draw_swatch(middle, fake)
		draw_string(font, middle + Vector2(18, 6), str(entry[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


func _draw_swatch(at: Vector2, node: Dictionary) -> void:
	var state := str(node["state"])
	var fill := closed_fill
	var edge := closed_ink
	if state == "held":
		fill = held_fill
		edge = ink
	elif state == "open":
		fill = open_fill
		edge = open_ring
	elif state == "next":
		fill = open_fill
		edge = Color(open_ring, 0.55)
	if node["size"] == "start":
		fill = node["tint"]
		edge = (node["tint"] as Color).darkened(0.45)
	draw_circle(at, 7.0, fill)
	draw_circle(at, 7.0, edge, false, 2.0, true)
	if state == "shut":
		draw_line(at - Vector2(6, 6), at + Vector2(6, 6), strike, 3.0, true)


# --- input -------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				_zoom_at(button.position, zoom_step if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / zoom_step)
			accept_event()
		elif button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if button.pressed:
				_pressed = true
				_dragging = false
				_press_at = button.position
				grab_focus()
			else:
				if _pressed and not _dragging and button.button_index == MOUSE_BUTTON_LEFT:
					var hit := _node_at(button.position)
					if hit != "":
						picked.emit(hit)
				_pressed = false
				_dragging = false
			accept_event()
	elif event is InputEventMouseMotion and not Pad.active:
		var motion := event as InputEventMouseMotion
		if _pressed and (_dragging or motion.position.distance_to(_press_at) > drag_slop):
			_dragging = true
			_moved = true
			_pan += motion.relative
			_hovered = ""
		else:
			_hovered = _node_at(motion.position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hovered != "" else Control.CURSOR_ARROW
		_update_tip()
		accept_event()
	elif event is InputEventKey and event.pressed:
		var key := event as InputEventKey
		var directions := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}
		if directions.has(key.keycode):
			_move_focus(directions[key.keycode])
			accept_event()
		elif key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and _focused != "":
			picked.emit(_focused)
			accept_event()
		elif key.keycode in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD]:
			_zoom_at(size * 0.5, zoom_step)
			accept_event()
		elif key.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			_zoom_at(size * 0.5, 1.0 / zoom_step)
			accept_event()


	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_pad_input(event)


## A stick sends many events for one push, so only the one that sets the
## action off counts. All of them stay here: else the focus would walk away.
func _pad_input(event: InputEvent) -> void:
	_hovered = ""
	var ways := {&"ui_left": Vector2.LEFT, &"ui_right": Vector2.RIGHT, &"ui_up": Vector2.UP, &"ui_down": Vector2.DOWN}
	for action: StringName in ways:
		if event.is_action(action):
			if Input.is_action_just_pressed_by_event(action, event):
				_move_focus(ways[action])
			accept_event()
			return
	if not event is InputEventJoypadButton or not event.is_pressed():
		return
	var button := (event as InputEventJoypadButton).button_index
	if event.is_action(&"ui_accept"):
		if _focused != "":
			picked.emit(_focused)
	elif button == Pad.TRIGGER_RIGHT or button == Pad.TRIGGER_LEFT:
		_zoom_at(size * 0.5, zoom_step if button == Pad.TRIGGER_RIGHT else 1.0 / zoom_step)
	else:
		return
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hovered = ""
		_update_tip()


func _zoom_at(point: Vector2, factor: float) -> void:
	var before := _zoom
	_moved = true
	_zoom = clampf(_zoom * factor, zoom_min, zoom_max)
	_pan = point - (point - _pan) * (_zoom / before)
	_update_tip()


## Keyboard: the nearest node roughly in that direction.
func _move_focus(direction: Vector2) -> void:
	if _focused == "":
		_focused = _first_focus()
	else:
		var from: Vector2 = _by_id[_focused].get("pos", Vector2.ZERO)
		var best := ""
		var best_score := INF
		for node in _nodes:
			if walk_open_only and str(node.get("state", "")) != "open":
				continue
			var offset: Vector2 = (node.get("pos", Vector2.ZERO) as Vector2) - from
			var along := offset.dot(direction)
			if along <= 1.0:
				continue
			var score := along + (offset - direction * along).length() * 2.0
			if score < best_score:
				best_score = score
				best = str(node.get("id", ""))
		if best != "":
			_focused = best
	_keep_in_view(_focused)
	_update_tip()


## The node a keyboard starts on: the first that can be taken, else the first held.
func _first_focus() -> String:
	for state in ["open", "held", "next", "closed"]:
		for node in _nodes:
			if str(node.get("state", "")) == state:
				return str(node.get("id", ""))
	return ""


func _keep_in_view(id: String) -> void:
	if id == "":
		return
	var at := screen_position(id)
	var inside := Rect2(Vector2.ONE * 60.0, size - Vector2.ONE * 120.0)
	if not inside.has_point(at):
		_moved = true
		_pan += size * 0.5 - at


# --- the tip -----------------------------------------------------------------

func _update_tip() -> void:
	if not is_node_ready():
		return
	var id := _hovered if _hovered != "" else _focused
	if id != _pointed:
		_pointed = id
		pointed.emit(id)
	var node: Dictionary = _by_id.get(id, {})
	_tip.visible = not node.is_empty() and not bool(node.get("no_tip", false))
	if not _tip.visible:
		return
	_tip_name.text = str(node.get("label", id))
	_tip_text.text = str(node.get("description", ""))
	_tip_note.text = str(node.get("note", ""))
	_tip_note.visible = _tip_note.text != ""
	_tip.reset_size()
	var at := screen_position(id)
	var gap := _radius(node) + 14.0
	var spot := at + Vector2(gap, -_tip.size.y * 0.5)
	if spot.x + _tip.size.x > size.x - 6.0:
		spot.x = at.x - gap - _tip.size.x
	spot.x = clampf(spot.x, 6.0, maxf(size.x - _tip.size.x - 6.0, 6.0))
	spot.y = clampf(spot.y, 6.0, maxf(size.y - _tip.size.y - 6.0, 6.0))
	_tip.position = spot


# --- helpers -----------------------------------------------------------------

func _to_screen(pos: Vector2) -> Vector2:
	return pos * _zoom + _pan


## Nodes and lines grow more slowly than the map, so they stay readable when
## zoomed out.
func _scale() -> float:
	return clampf(sqrt(_zoom), 0.7, 1.4)


func _radius(node: Dictionary) -> float:
	match str(node.get("size", "klein")):
		"groot":
			return radius_big * _scale()
		"meester":
			return radius_master * _scale()
		"start":
			return radius_start * _scale()
	return radius_small * _scale()


func _node_at(point: Vector2) -> String:
	var best := ""
	var best_gap := INF
	for node in _nodes:
		var gap := point.distance_to(_to_screen(node.get("pos", Vector2.ZERO)))
		if gap <= _radius(node) + 6.0 and gap < best_gap:
			best_gap = gap
			best = str(node.get("id", ""))
	return best
