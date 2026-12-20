extends PanelContainer
## A class card in the picker: picture, name, motto, what it is good at, and a
## button. The whole card can be clicked.

const Dienst = preload("res://modules/scherm/dienst.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

signal chosen(kind: String)

@export var hover_scale := 1.03

var kind := ""

@onready var _picture: Plaatje = %Plaatje
@onready var _name: Label = %Naam
@onready var _motto: Label = %Motto
@onready var _text: Label = %Uitleg
@onready var _button: Button = %Kies


func _ready() -> void:
	_button.pressed.connect(func() -> void: chosen.emit(kind))
	mouse_entered.connect(_grow.bind(true))
	mouse_exited.connect(_grow.bind(false))
	resized.connect(func() -> void: pivot_offset = size * 0.5)


## `info` is one entry of classes.kinds().
func show_class(info: Dictionary, key: int, current: bool) -> void:
	kind = str(info.get("id", ""))
	var label := str(info.get("label", kind.capitalize()))
	_name.text = label
	_motto.text = str(info.get("motto", ""))
	_motto.visible = _motto.text != ""
	_text.text = str(info.get("description", ""))
	var tint := Dienst.colour(info.get("color"), Color(0.6, 0.55, 0.48))
	_picture.show_for(info.get("icon"), ["kolver_" + kind], label, tint)
	_name.add_theme_color_override(&"font_color", tint.darkened(0.35))
	_button.text = "Dit ben ik al" if current else "Word %s  (%d)" % [label.to_lower(), key]
	_button.disabled = current


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _button.disabled:
		chosen.emit(kind)
		accept_event()


func _grow(inside: bool) -> void:
	create_tween().tween_property(self, "scale", Vector2.ONE * (hover_scale if inside else 1.0), 0.1)
