extends CanvasLayer
## In a Steam game: the key that invites a friend, and the note that says so.
## The words, the place and the seconds are in uitnodiging.tscn.

## The player wants Steam's list of friends.
signal asked

const InputUtil = preload("res://core/input_util.gd")
const ACTION := &"uitnodigen"

@export var note_seconds := 14.0
## {toets} becomes the key.
@export_multiline var open_text := "Je spel staat open voor je vrienden op Steam. Druk op {toets} om iemand uit te nodigen."
@export_multiline var code_text := "Kies je vriend in het venster van Steam. Komt dat niet? Stuur dan deze code, voor in het startmenu. Hij staat al op je klembord:\n{code}"

var _code := ""
var _left := 0.0

@onready var _note: Control = %Briefje
@onready var _text: Label = %Tekst


func _ready() -> void:
	InputUtil.ensure_key(ACTION, KEY_I)
	_note.visible = false


func begin(code: String, with_note: bool) -> void:
	_code = code
	if with_note:
		_say(open_text.format({"toets": _key()}))


func _unhandled_input(event: InputEvent) -> void:
	if _code != "" and event.is_action_pressed(ACTION):
		get_viewport().set_input_as_handled()
		DisplayServer.clipboard_set(_code)
		_say(code_text.format({"code": _code}))
		asked.emit()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_note.visible = false


func _say(text: String) -> void:
	_text.text = text
	_note.visible = true
	_left = note_seconds


func _key() -> String:
	for event in InputMap.action_get_events(ACTION):
		if event is InputEventKey:
			return (event as InputEventKey).as_text_physical_keycode()
	return "?"
