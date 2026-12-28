extends PanelContainer
## One hat on the rack: its key, picture, name, and whether the player wears
## it, may take it, or somebody else has it. A click takes it, and so does
## Enter while it has the focus; the card with the focus is the big one. The
## parts are in kapstokvak.tscn.

const Pad = preload("res://core/pad.gd")
const Toets = preload("res://sfeer/papier/toets.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

## The player asks for this hat.
signal picked(id: String)

## How much the card with the focus grows.
@export_range(1.0, 1.5, 0.01) var focus_scale := 1.12
@export_range(0.0, 1.0, 0.01) var focus_seconds := 0.12
## The seal that stands in for a hat without a picture.
@export var seal_colour := Color(0.76, 0.6, 0.38)
@export var mine_text := "Op je hoofd"
@export var free_text := "Vrij"
@export var taken_text := "Bezet"

var id := ""
var _number := ""

@onready var _key: Label = %Toets
@onready var _cap: Toets = _key.get_parent()
@onready var _name: Label = %Naam
@onready var _picture: Plaatje = %Plaatje
@onready var _state: Label = %Staat


func _ready() -> void:
	focus_entered.connect(_grow.bind(true))
	focus_exited.connect(_grow.bind(false))


## `info` is one entry of hats.kinds(). `key` is the key that takes it, or ""
## for none. `mine`: the player wears it; `taken`: another player does.
func show_hat(info: Dictionary, key: String, mine: bool, taken: bool) -> void:
	var first := id != str(info.get("id", ""))
	id = str(info.get("id", ""))
	name = "Hoed_" + id
	var label := str(info.get("label", id.capitalize()))
	_number = key
	_show_key()
	_name.text = label
	if first:
		_picture.show_for(info.get("icon"), ["hoed_" + id], label, seal_colour)
	_picture.dimmed = taken
	_state.text = mine_text if mine else (taken_text if taken else free_text)
	theme_type_variation = &"VakGekozen" if mine else (&"VakDicht" if taken else &"Vak")


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if (click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT) \
			or (event.is_action_pressed(&"ui_accept") and not event.is_echo()):
		accept_event()
		picked.emit(id)


func _process(_delta: float) -> void:
	_show_key()


## Its number; on a controller the button that takes it, on the card in focus.
func _show_key() -> void:
	if Pad.active:
		_cap.action = &"ui_accept"
		_cap.visible = has_focus()
	else:
		if _key.text != _number or _cap.action != &"":
			_cap.show_key(_number)
		_cap.visible = _number != ""


func _grow(big: bool) -> void:
	z_index = 1 if big else 0
	pivot_offset = size * 0.5
	create_tween().tween_property(self, "scale", Vector2.ONE * (focus_scale if big else 1.0), focus_seconds) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
