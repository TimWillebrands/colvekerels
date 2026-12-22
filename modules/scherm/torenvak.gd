extends PanelContainer
## One tower or piece in the build bar or on the build wheel: its key,
## picture, name and what it costs this player, or how the team unlocks it.
## torenvak.tscn is the slot of the bar, wielvak.tscn the smaller card of the
## build wheel; both hold the same named parts.

const Plaatje = preload("res://modules/scherm/plaatje.gd")

const COIN := preload("res://modules/scherm/beelden/duit.png")
const LOCK := preload("res://modules/scherm/beelden/slot.png")

## How much a chosen tower grows.
@export var selected_scale := 1.08
## Where it grows from, down its height: 1 is its bottom edge (a slot standing
## on the bar), 0.5 its middle (a card on the build wheel).
@export_range(0.0, 1.0, 0.05) var grow_from := 1.0
@export var too_dear_colour := Color(0.62, 0.15, 0.12)
## The size of the price, and of the line that says how to unlock it.
@export var price_size := 22
@export var unlock_size := 16

var kind := ""
var _selected := false

@onready var _key: Label = %Toets
@onready var _name: Label = %Naam
@onready var _picture: Plaatje = %Plaatje
@onready var _coin: TextureRect = %Munt
@onready var _price: Label = %Bedrag


func _ready() -> void:
	resized.connect(func() -> void: pivot_offset = Vector2(size.x * 0.5, size.y * grow_from))


## `info` is one kind of buildmenu.groups(), with how to unlock it in
## `unlock`. `key` is the key that takes it, or "" for none.
func show_kind(info: Dictionary, key: String, coins: int, selected: bool) -> void:
	var first := kind != str(info.get("id", ""))
	kind = str(info.get("id", ""))
	var label := str(info.get("label", kind.capitalize()))
	var cost := int(info.get("cost", 0))
	var unlocked := bool(info.get("unlocked", true))
	var dear := unlocked and coins < cost
	_key.text = key
	(_key.get_parent() as Control).visible = key != ""
	_name.text = label
	if first:
		_picture.show_for(info.get("icon"), [kind], label, Color(0.76, 0.6, 0.38))
	_picture.dimmed = not unlocked or dear
	if unlocked:
		_coin.texture = COIN
		_price.text = str(cost)
		_price.theme_type_variation = &"Kop"
		_price.add_theme_font_size_override(&"font_size", price_size)
		if dear:
			_price.add_theme_color_override(&"font_color", too_dear_colour)
		else:
			_price.remove_theme_color_override(&"font_color")
	else:
		_coin.texture = LOCK
		_price.text = str(info.get("unlock", ""))
		if _price.text == "":
			_price.text = "Op slot"
		_price.theme_type_variation = &"Klein"
		_price.add_theme_font_size_override(&"font_size", unlock_size)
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
