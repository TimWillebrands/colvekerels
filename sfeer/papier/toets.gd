extends PanelContainer
## The sign of the key, mouse button or controller button that does something,
## drawn for whatever the player holds now (core/pad.gd). Give it an `action`
## of the Input Map and it finds the control itself, so another binding shows
## another sign.
##
## A key is the paper key cap of the theme (variation "Toets") with its letter
## in a Label; the first child is that Label, and its text in the scene shows
## while the action does not exist. Everything else is drawn here, in ink on
## the same paper. toetsregel.gd puts these signs in a line of words.
##
## Besides an action, `action` takes a name from SIGNS: things to do that are
## no action, or that are done another way on a controller.

const Pad = preload("res://core/pad.gd")
const Palet = preload("res://sfeer/palet.gd")

const CLICK := {"shape": "muis", "part": "links", "word": "LMB"}
const CLICK_RIGHT := {"shape": "muis", "part": "rechts", "word": "RMB"}
const WHEEL := {"shape": "muis", "part": "wiel", "word": "Wiel"}
const DRAG := {"shape": "muis", "part": "slepen", "word": "Slepen"}
const ARROWS := {"shape": "pijltjes", "word": "Pijltjes"}
const NOTHING := {"shape": "", "word": ""}

## name -> [with keyboard and mouse, with a controller]. A StringName is an
## action, a JoyButton that button.
const SIGNS := {
	&"klik": [CLICK, JOY_BUTTON_A],
	&"kiezen": [ARROWS, {"shape": "stok", "part": "L", "word": "Stick"}],
	&"richten": [DRAG, {"shape": "stok", "part": "R", "word": "Stick"}],
	&"slepen": [DRAG, NOTHING],
	&"zoom_uit": [WHEEL, Pad.TRIGGER_LEFT],
	&"zoom_in": [WHEEL, Pad.TRIGGER_RIGHT],
	&"links": [{"shape": "kap", "word": "1"}, JOY_BUTTON_LEFT_SHOULDER],
	&"rechts": [{"shape": "kap", "word": "2"}, JOY_BUTTON_RIGHT_SHOULDER],
	&"opzij": [NOTHING, JOY_BUTTON_DPAD_RIGHT],
	&"wiel_sluiten": [CLICK_RIGHT, JOY_BUTTON_B],
	&"ander_ambacht": [&"scherm_ambacht", JOY_BUTTON_Y],
	&"LMB": [CLICK, Pad.TRIGGER_RIGHT],
	&"RMB": [CLICK_RIGHT, Pad.TRIGGER_LEFT],
}
## What to show for an action that has no control on the device in hand.
const KEY_FOR := {&"bouwsels_op": WHEEL, &"bouwsels_neer": WHEEL}
const PAD_FOR := {&"scherm_kaart": &"scherm_boek"}
## The actions of the number keys that choose a stroke begin with this; a
## controller goes through the strokes instead.
const STROKE_KEYS := "slag_kies_"

const KEY_WORDS := {KEY_SPACE: "Spatie", KEY_ESCAPE: "Esc"}

## The action, or a name from SIGNS. "" leaves the key cap as the scene has it.
@export var action: StringName = &"":
	set(value):
		if action != value:
			action = value
			_look()
## Pixels at 1080p. A key cap is as high as its letter.
@export_range(12.0, 80.0, 1.0) var sign_height := 28.0:
	set(value):
		sign_height = value
		_look()
@export_group("Colours")
@export var paper := Color("d2c5b0")
@export var ink := Palet.INKT
## The half of the mouse, the arm of the cross that is meant.
@export var pointed := Palet.LAKROOD
@export var face_colours: Dictionary[JoyButton, Color] = {
	JOY_BUTTON_A: Palet.MOS, JOY_BUTTON_B: Palet.BAKSTEEN,
	JOY_BUTTON_X: Palet.SLOOT, JOY_BUTTON_Y: Palet.FOERIER,
}
## Behind the four shapes of a PlayStation controller.
@export var sony_colour := Palet.LEI
@export var face_ink := Palet.PERKAMENT

var _sign := {}
var _seen := -1
var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = get_child(0) as Label if get_child_count() > 0 else null
	if _label == null:
		_label = Label.new()
		_label.theme_type_variation = &"ToetsTekst"
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(_label)
	_look()


func _process(_delta: float) -> void:
	# A module registers its actions after the screens are made.
	if _seen != Pad.changes or (_sign.is_empty() and InputMap.has_action(action)):
		_look()


## A key cap with this on it, whatever the player holds.
func show_key(key: String) -> void:
	action = &""
	if _label != null:
		_label.text = key


func _look() -> void:
	if _label == null:
		return
	_seen = Pad.changes
	_sign = sign_of(action)
	var shape := str(_sign.get("shape", "kap"))
	_label.visible = shape == "kap"
	if not _sign.is_empty():
		_label.text = str(_sign["word"])
	if shape == "kap":
		remove_theme_stylebox_override(&"panel")
		custom_minimum_size = Vector2.ZERO
	else:
		add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		custom_minimum_size = _sign_size(shape)
	queue_redraw()


# --- which sign --------------------------------------------------------------

## {shape, word, ...} for an action or a name from SIGNS, or {} when there is
## no such action (yet).
static func sign_of(name: StringName) -> Dictionary:
	if SIGNS.has(name):
		return _made(SIGNS[name][1 if Pad.active else 0])
	if name == &"" or not InputMap.has_action(name):
		return {}
	for event in InputMap.action_get_events(name):
		if Pad.active:
			if event is InputEventJoypadButton:
				return _made(event.button_index)
			if event is InputEventJoypadMotion:
				var across: bool = event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X]
				return {"shape": "stok", "part": "L" if event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] else "R",
						"way": (Vector2.RIGHT if across else Vector2.DOWN) * signf(event.axis_value), "word": "Stick"}
		elif event is InputEventKey:
			return {"shape": "kap", "word": _key_word(event)}
		elif event is InputEventMouseButton:
			return CLICK_RIGHT if event.button_index == MOUSE_BUTTON_RIGHT else CLICK
	if Pad.active:
		if String(name).begins_with(STROKE_KEYS):
			return sign_of(&"slag_cycle")
		return _made(PAD_FOR.get(name, NOTHING))
	return KEY_FOR.get(name, NOTHING)


## The name of that sign, for text that cannot hold a picture.
static func word_of(name: StringName) -> String:
	return str(sign_of(name).get("word", ""))


static func _made(what: Variant) -> Dictionary:
	if what is Dictionary:
		return what
	if what is StringName:
		return sign_of(what)
	var button: int = what
	var out := {"button": button, "word": Pad.button_name(button as JoyButton)}
	match button:
		JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y:
			out["shape"] = "rond"
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			out["shape"] = "kruis"
		JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK:
			out.merge({"shape": "stok", "press": true, "part": "L" if button == JOY_BUTTON_LEFT_STICK else "R"})
		JOY_BUTTON_START, JOY_BUTTON_BACK:
			out["shape"] = "midden"
		Pad.TRIGGER_LEFT, Pad.TRIGGER_RIGHT:
			out["shape"] = "trekker"
		_:
			out["shape"] = "schouder"
	return out


## What the player's own keyboard prints on that key; without a window there
## is no keyboard to ask.
static func _key_word(key: InputEventKey) -> String:
	var code := key.keycode
	if key.physical_keycode != KEY_NONE:
		code = key.physical_keycode
		if DisplayServer.get_name() != "headless":
			var printed := DisplayServer.keyboard_get_label_from_physical(code)
			code = printed if printed != KEY_NONE else code
	return KEY_WORDS.get(code, OS.get_keycode_string(code))


# --- drawing -----------------------------------------------------------------

func _sign_size(shape: String) -> Vector2:
	var wide := 1.0
	match shape:
		"":
			return Vector2.ZERO
		"schouder", "trekker", "midden":
			wide = 1.4
		"muis":
			wide = 1.25 if _sign["part"] == "slepen" else 0.8
		"stok":
			wide = 1.1
		"pijltjes":
			wide = 1.5
	return Vector2(wide, 1.0) * sign_height


func _draw() -> void:
	var shape := str(_sign.get("shape", "kap"))
	if shape in ["kap", ""]:
		return
	var box := Rect2((size - _sign_size(shape)) * 0.5, _sign_size(shape)).grow(-1.0)
	match shape:
		"rond": _draw_face(box)
		"kruis": _draw_cross(box)
		"stok": _draw_stick(box)
		"schouder": _draw_plate(box, [0.45, 0.45, 0.2, 0.2], 0.16)
		"trekker": _draw_plate(box, [0.5, 0.5, 0.14, 0.14], 0.0)
		"midden": _draw_middle(box)
		"muis": _draw_mouse(box)
		"pijltjes": _draw_arrows(box)


func _line() -> float:
	return maxf(sign_height * 0.075, 1.5)


## A sheet of paper with an ink rim. `round` is of each corner, as a share of
## the height, from the top left clockwise.
func _sheet(box: Rect2, round: Array, fill := paper) -> void:
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = fill
	sheet.border_color = ink
	sheet.set_border_width_all(roundi(_line()))
	sheet.corner_radius_top_left = roundi(round[0] * box.size.y)
	sheet.corner_radius_top_right = roundi(round[1] * box.size.y)
	sheet.corner_radius_bottom_right = roundi(round[2] * box.size.y)
	sheet.corner_radius_bottom_left = roundi(round[3] * box.size.y)
	draw_style_box(sheet, box)


func _write(text: String, middle: Vector2, height: float, colour: Color) -> void:
	var font := get_theme_font(&"font", &"ToetsTekst")
	var points := roundi(height)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var down := (font.get_ascent(points) - font.get_descent(points)) * 0.5
	draw_string(font, middle + Vector2(-wide * 0.5, down), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, colour)


func _arrow(tip: Vector2, way: Vector2, long: float, colour: Color) -> void:
	var across := way.orthogonal() * long * 0.75
	draw_colored_polygon(PackedVector2Array([tip, tip - way * long + across, tip - way * long - across]), colour)


func _draw_face(box: Rect2) -> void:
	var button: JoyButton = _sign["button"]
	var middle := box.get_center()
	var radius := box.size.y * 0.5
	var fill: Color = sony_colour if Pad.sony else face_colours.get(button, paper)
	draw_circle(middle, radius, ink, true, -1.0, true)
	draw_circle(middle, radius - _line(), fill, true, -1.0, true)
	if not Pad.sony:
		_write(str(_sign["word"]), middle, box.size.y * 0.78, ink if fill.get_luminance() > 0.28 else face_ink)
		return
	var r := radius * 0.45
	match button:
		JOY_BUTTON_A:
			draw_line(middle + Vector2(-r, -r), middle + Vector2(r, r), face_ink, _line(), true)
			draw_line(middle + Vector2(-r, r), middle + Vector2(r, -r), face_ink, _line(), true)
		JOY_BUTTON_B:
			draw_circle(middle, r * 1.1, face_ink, false, _line(), true)
		JOY_BUTTON_X:
			draw_rect(Rect2(middle - Vector2(r, r), Vector2(r, r) * 2.0), face_ink, false, _line(), true)
		JOY_BUTTON_Y:
			draw_polyline(PackedVector2Array([middle + Vector2(0, -r * 1.2), middle + Vector2(r * 1.1, r * 0.8),
					middle + Vector2(-r * 1.1, r * 0.8), middle + Vector2(0, -r * 1.2)]), face_ink, _line(), true)


## A shoulder button is low, a trigger is as high as the line.
func _draw_plate(box: Rect2, round: Array, lower: float) -> void:
	box = box.grow_individual(0.0, -box.size.y * lower, 0.0, -box.size.y * lower * 0.5)
	_sheet(box, round)
	_write(str(_sign["word"]), box.get_center(), sign_height * 0.62, ink)


func _draw_cross(box: Rect2) -> void:
	var middle := box.get_center()
	var reach := box.size.y * 0.5
	var arm := reach * 0.36
	var button: int = _sign["button"]
	for pass_line: bool in [true, false]:
		var grow := 0.0 if pass_line else -_line()
		var colour := ink if pass_line else paper
		draw_rect(Rect2(middle - Vector2(arm, reach), Vector2(arm, reach) * 2.0).grow(grow), colour)
		draw_rect(Rect2(middle - Vector2(reach, arm), Vector2(reach, arm) * 2.0).grow(grow), colour)
	# Left and right are one thing to do (the next, the one before).
	var ways: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT]
	if button == JOY_BUTTON_DPAD_UP:
		ways = [Vector2.UP]
	elif button == JOY_BUTTON_DPAD_DOWN:
		ways = [Vector2.DOWN]
	for way in ways:
		_arrow(middle + way * (reach - _line() * 1.6), way, reach * 0.42, pointed)


func _draw_stick(box: Rect2) -> void:
	var middle := box.get_center()
	var radius := box.size.y * 0.5
	draw_circle(middle, radius, ink, true, -1.0, true)
	draw_circle(middle, radius - _line(), paper.darkened(0.18), true, -1.0, true)
	var way: Vector2 = _sign.get("way", Vector2.ZERO)
	var knob := radius * 0.62
	var at := middle - way * radius * 0.2
	draw_circle(at, knob, ink, true, -1.0, true)
	draw_circle(at, knob - _line() * 0.7, paper, true, -1.0, true)
	_write(str(_sign["part"]), at, sign_height * 0.5, ink)
	if way != Vector2.ZERO:
		_arrow(middle + way * (radius + 1.0), way, radius * 0.42, pointed)
	elif _sign.get("press", false):
		_arrow(middle + Vector2(0, -radius * 0.42), Vector2.DOWN, radius * 0.5, pointed)


## Start is three lines, Back two sheets, as they stand on the controller.
func _draw_middle(box: Rect2) -> void:
	box = box.grow_individual(0.0, -box.size.y * 0.08, 0.0, -box.size.y * 0.08)
	_sheet(box, [0.5, 0.5, 0.5, 0.5])
	var middle := box.get_center()
	var r := box.size.y * 0.24
	if _sign["button"] == JOY_BUTTON_START:
		for step: float in [-1.0, 0.0, 1.0]:
			draw_line(middle + Vector2(-r * 1.3, step * r * 0.85), middle + Vector2(r * 1.3, step * r * 0.85), ink, _line(), true)
	else:
		draw_rect(Rect2(middle + Vector2(-r * 1.2, -r), Vector2(r, r) * 1.5), ink, false, _line() * 0.8, true)
		draw_rect(Rect2(middle + Vector2(-r * 0.4, -r * 0.4), Vector2(r, r) * 1.5), paper)
		draw_rect(Rect2(middle + Vector2(-r * 0.4, -r * 0.4), Vector2(r, r) * 1.5), ink, false, _line() * 0.8, true)


func _draw_mouse(box: Rect2) -> void:
	var part := str(_sign["part"])
	var body := Rect2(box.get_center() - Vector2(0.36, 0.5) * box.size.y, Vector2(0.72, 1.0) * box.size.y)
	_sheet(body, [0.34, 0.34, 0.36, 0.36])
	var middle := body.get_center().x
	var split := body.position.y + body.size.y * 0.45
	if part in ["links", "rechts", "slepen"]:
		var button := StyleBoxFlat.new()
		button.bg_color = pointed
		var half := Rect2(body.position, Vector2(body.size.x * 0.5, body.size.y * 0.45)).grow(-_line())
		if part == "rechts":
			half.position.x += body.size.x * 0.5
			button.corner_radius_top_right = roundi(body.size.y * 0.27)
		else:
			button.corner_radius_top_left = roundi(body.size.y * 0.27)
		draw_style_box(button, half)
	draw_line(Vector2(body.position.x, split), Vector2(body.end.x, split), ink, _line() * 0.8, true)
	draw_line(Vector2(middle, body.position.y), Vector2(middle, split), ink, _line() * 0.8, true)
	if part == "wiel":
		var wheel := Rect2(middle - body.size.x * 0.14, body.position.y + body.size.y * 0.1, body.size.x * 0.28, body.size.y * 0.34)
		draw_rect(wheel.grow(_line() * 0.7), ink)
		draw_rect(wheel, pointed)
	elif part == "slepen":
		_arrow(Vector2(box.position.x, box.get_center().y), Vector2.LEFT, box.size.y * 0.17, ink)
		_arrow(Vector2(box.end.x, box.get_center().y), Vector2.RIGHT, box.size.y * 0.17, ink)


func _draw_arrows(box: Rect2) -> void:
	var side := box.size.y * 0.5
	var middle := box.get_center()
	for entry: Array in [[Vector2(0, -1), Vector2.UP], [Vector2(-1, 0), Vector2.LEFT],
			[Vector2(0, 0), Vector2.DOWN], [Vector2(1, 0), Vector2.RIGHT]]:
		var cap := Rect2(middle + Vector2(-side * 0.5, 0) + (entry[0] as Vector2) * side, Vector2(side, side))
		draw_rect(cap, ink)
		draw_rect(cap.grow(-_line() * 0.7), paper)
		_arrow(cap.get_center() + (entry[1] as Vector2) * side * 0.24, entry[1], side * 0.44, ink)


# --- on a button -------------------------------------------------------------

## Puts the sign in a button, at its right edge or its left, and gives it back.
static func on_button(button: Button, for_action: StringName, left := false) -> Control:
	var made: PanelContainer = (load("res://sfeer/papier/toets.gd") as GDScript).new()
	made.theme_type_variation = &"Toets"
	made.set(&"action", for_action)
	button.add_child(made)
	made.set_anchors_preset(Control.PRESET_CENTER_LEFT if left else Control.PRESET_CENTER_RIGHT)
	made.grow_vertical = Control.GROW_DIRECTION_BOTH
	made.grow_horizontal = Control.GROW_DIRECTION_END if left else Control.GROW_DIRECTION_BEGIN
	made.offset_left = 16.0 if left else -16.0
	made.offset_right = made.offset_left
	made.offset_top = 0.0
	made.offset_bottom = 0.0
	return made
