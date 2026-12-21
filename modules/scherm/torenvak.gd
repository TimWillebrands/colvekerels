extends PanelContainer
## One tower or piece in the build bar: its key, picture, name and what it
## costs this player, or how the team unlocks it.

const Plaatje = preload("res://modules/scherm/plaatje.gd")

const COIN := preload("res://modules/scherm/beelden/duit.png")
const LOCK := preload("res://modules/scherm/beelden/slot.png")

## How much a chosen tower grows.
@export var selected_scale := 1.08
@export var too_dear_colour := Color(0.62, 0.15, 0.12)

var kind := ""
var _selected := false

@onready var _key: Label = %Toets
@onready var _name: Label = %Naam
@onready var _picture: Plaatje = %Plaatje
@onready var _coin: TextureRect = %Munt
@onready var _price: Label = %Bedrag


func _ready() -> void:
	resized.connect(func() -> void: pivot_offset = Vector2(size.x * 0.5, size.y))


## `info` is one entry of towers.kinds() or structures.kinds(). `unlock` says
## how to unlock it.
func show_kind(info: Dictionary, key: String, coins: int, selected: bool, unlock: String) -> void:
	var first := kind != str(info.get("id", ""))
	kind = str(info.get("id", ""))
	var label := str(info.get("label", kind.capitalize()))
	var cost := int(info.get("cost", 0))
	var unlocked := bool(info.get("unlocked", true))
	var dear := unlocked and coins < cost
	_key.text = key
	_name.text = label
	if first:
		_picture.show_for(info.get("icon"), [kind], label, Color(0.76, 0.6, 0.38))
	_picture.dimmed = not unlocked or dear
	if unlocked:
		_coin.texture = COIN
		_price.text = str(cost)
		_price.theme_type_variation = &"Kop"
		_price.add_theme_font_size_override(&"font_size", 22)
		if dear:
			_price.add_theme_color_override(&"font_color", too_dear_colour)
		else:
			_price.remove_theme_color_override(&"font_color")
	else:
		_coin.texture = LOCK
		_price.text = unlock
		_price.theme_type_variation = &"Klein"
		_price.add_theme_font_size_override(&"font_size", 16)
		_price.remove_theme_color_override(&"font_color")
	theme_type_variation = &"VakGekozen" if selected else (&"Vak" if unlocked else &"VakDicht")
	if selected != _selected:
		_selected = selected
		create_tween().tween_property(self, "scale", Vector2.ONE * (selected_scale if selected else 1.0), 0.12) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A short shake when this kind was refused.
func nudge() -> void:
	var tween := create_tween()
	for offset: float in [-3.0, 3.0, -2.0, 0.0]:
		tween.tween_property(self, "rotation", deg_to_rad(offset), 0.04)
