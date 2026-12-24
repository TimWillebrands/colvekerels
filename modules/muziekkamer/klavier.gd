@tool
extends Control
## A row of piano keys. The mouse plays them, also when it slides from one to
## the next; with the focus on it the left and right arrows choose a key and
## Enter or Space plays it.

const Palet = preload("res://sfeer/palet.gd")

const WHITE_STEPS := [0, 2, 4, 5, 7, 9, 11]
const OCTAVE := 12

signal key_pressed(midi: int)

## The MIDI note of the leftmost key, a C (60 is middle C).
@export_range(0, 108, 12) var first_note := 48:
	set(value):
		_cursor += value - first_note
		first_note = value
		queue_redraw()
@export_range(1, 5) var octaves := 2:
	set(value):
		octaves = value
		queue_redraw()
## How long a key that was played stays lit.
@export_range(0.05, 2.0, 0.05, "suffix:s") var lit_seconds := 0.3
@export var disabled := false:
	set(value):
		if disabled != value:
			disabled = value
			focus_mode = Control.FOCUS_NONE if value else Control.FOCUS_ALL
			queue_redraw()

@export_group("Look")
@export var white := Palet.PERKAMENT
@export var black := Palet.INKT
@export var line := Palet.SEPIA
@export var lit := Palet.BARNSTEEN
@export var chosen := Palet.LAKROOD

var _cursor := 60
var _sounding := -1   # the key that is lit
var _held := -1       # the key under the mouse button
var _serial := 0


func _ready() -> void:
	_cursor = clampi(_cursor, first_note, _last_note())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


## Plays a key as if it was pressed.
func press(midi: int) -> void:
	if disabled:
		return
	_cursor = midi
	_sounding = midi
	_serial += 1
	var serial := _serial
	queue_redraw()
	key_pressed.emit(midi)
	await get_tree().create_timer(lit_seconds).timeout
	if serial == _serial:
		_sounding = -1
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_held = _key_at(button.position) if button.pressed else -1
		if _held != -1:
			press(_held)
		accept_event()
	elif event is InputEventMouseMotion and _held != -1:
		var under := _key_at((event as InputEventMouseMotion).position)
		if under != -1 and under != _held:
			_held = under
			press(under)
	elif event.is_action_pressed(&"ui_left", true):
		_walk(-1)
	elif event.is_action_pressed(&"ui_right", true):
		_walk(1)
	elif event.is_action_pressed(&"ui_accept"):
		press(_cursor)
		accept_event()


func _walk(step: int) -> void:
	_cursor = clampi(_cursor + step, first_note, _last_note())
	queue_redraw()
	accept_event()


## The row ends with one more C.
func _last_note() -> int:
	return first_note + octaves * OCTAVE


func _is_white(midi: int) -> bool:
	return WHITE_STEPS.has(posmod(midi, OCTAVE))


func _key_rect(midi: int) -> Rect2:
	var wide := size.x / (octaves * WHITE_STEPS.size() + 1)
	var octave := (midi - first_note) / OCTAVE
	var step := posmod(midi - first_note, OCTAVE)
	if _is_white(midi):
		return Rect2((octave * WHITE_STEPS.size() + WHITE_STEPS.find(step)) * wide, 0.0, wide, size.y)
	var before := WHITE_STEPS.find(step - 1)
	return Rect2((octave * WHITE_STEPS.size() + before + 1) * wide - wide * 0.3, 0.0, wide * 0.6, size.y * 0.6)


func _key_at(at: Vector2) -> int:
	for want_white: bool in [false, true]:
		for midi in range(first_note, _last_note() + 1):
			if _is_white(midi) == want_white and _key_rect(midi).has_point(at):
				return midi
	return -1


func _draw() -> void:
	var fade := 0.4 if disabled else 1.0
	for want_white: bool in [true, false]:
		for midi in range(first_note, _last_note() + 1):
			if _is_white(midi) != want_white:
				continue
			var key := _key_rect(midi).grow_individual(-1.0, 0.0, -1.0, 0.0)
			var tone := lit if midi == _sounding else (white if want_white else black)
			draw_rect(key, Color(tone, fade))
			draw_rect(key, Color(line, fade), false, 2.0, true)
			if has_focus() and midi == _cursor:
				draw_circle(Vector2(key.get_center().x, key.end.y - 14.0), 6.0, chosen, true, -1.0, true)
