extends Control
## The hand panel: what the local player holds now. With a tower or piece
## taken up: its picture, its name, its price (red, with what is missing, when
## the purse is short), and how to place it and put it away. Otherwise the
## weapon: the stroke's picture, name, whether the club is ready or
## for how long it still rests, and the other strokes small beside it with
## their number keys. Empty hands and no stroke: no panel.
##
## speelbeeld.gd owns it: it calls refresh() a few times a second and frame()
## every frame. It decides nothing and takes no input. The layout is in
## hand.tscn, an other stroke in slagvak.tscn.
##
## Reads, duck-typed: "towers" and "structures" (selected, kinds, hand_keys, placing),
## "buildmenu" (wheel_key), "treasury" (coins) and "stroke" (kinds,
## current_kind, cooldown, select, foot_ball), "ascent" (state) and "supply" (stoffen). A stroke service without kinds() still
## gives its current_label(), one without cooldown() is always ready, and one
## without select() has no number keys to show. hand_keys() says what each
## key does now with what is in hand ({place, turn, wheel, back}; "" hides a
## key); without it the words of hand.tscn stay. placing() gives the price of
## a piece made to measure as its ghost has it now ({cost}); without it the
## price is the kind's.

const Pad = preload("res://core/pad.gd")
const Dienst = preload("res://modules/scherm/dienst.gd")
const Toets = preload("res://sfeer/papier/toets.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

const SLAGVAK := preload("res://modules/scherm/slagvak.tscn")
## The part of %Doen that shows each key of hand_keys().
const KEY_PARTS := {"place": "Plaatsen", "turn": "Draaien", "wheel": "Passen", "back": "Wegleggen"}

## The seal behind a letter, for a stroke or a kind without a picture.
@export var seal_colour := Color(0.76, 0.6, 0.38)
@export var too_dear_colour := Color(0.62, 0.15, 0.12)
## What the panel says of a club that may strike.
@export var ready_text := "Slagvaardig"
## What it says of one that rests; %s is the seconds left, such as "1,4".
@export var resting_text := "Nog %s s"
## The same for the stroke that takes the mind along, when the player has learnt that:
## with their mind rested, and with the seconds until it is.
@export var ascent_text := "Slagvaardig, met uittreding"
@export var ascent_resting_text := "Slagvaardig  ·  uittreding over %d s"
## The stroke with the ball it will play, when towers eat that ball.
@export var with_ball_text := "%s met %s"
## A rest shorter than this many seconds in all is not shown: a stroke that
## goes on by itself would make the panel flicker.
@export_range(0.0, 3.0, 0.05) var least_rest := 0.5

var ctx: RefCounted

## The kind in hand, or "".
var building := ""
## 0..1: how much of the club's rest is still to come. 0 while building.
var rest := 0.0

var _shown := ""  # what the picture shows, so it is looked up once
var _key_words: Dictionary = {}  # key of KEY_PARTS -> the word hand.tscn gives it
var _others: Array[Control] = []

@onready var _picture: Plaatje = %Plaatje
@onready var _name: Label = %Naam
@onready var _price: Control = %Prijs
@onready var _amount: Label = %Bedrag
@onready var _short: Label = %Tekort
@onready var _how: Control = %Doen
@onready var _how_piece: Array[Control] = [%Draaien, %Passen]
@onready var _club: Control = %Kolf
@onready var _bar: ProgressBar = %Rustbalk
@onready var _bar_text: Label = %RustTekst
@onready var _beside: Control = %Naast
@onready var _row: Control = %Slagen
@onready var _wheel: Control = %Bouwen


## Everything but the club's rest.
func refresh() -> void:
	var kind := _kind_in_hand()
	building = str(kind.get("id", ""))
	var strokes := _strokes()
	visible = building != "" or Dienst.has(ctx, &"stroke")
	if building != "":
		_show_kind(kind)
	else:
		_show_stroke(strokes)
	_price.visible = building != ""
	_how.visible = building != ""
	_club.visible = building == ""
	_show_others(strokes)
	_wheel.visible = building == "" and str(Dienst.ask(ctx, &"buildmenu", &"wheel_key", [], "")) != ""
	_beside.visible = _wheel.visible or not _others.is_empty()
	frame()


## The club's rest, which moves every frame.
func frame() -> void:
	var left := 0.0
	var total := 0.0
	if building == "":
		var found: Variant = Dienst.ask(ctx, &"stroke", &"cooldown", [], {})
		if found is Dictionary:
			left = maxf(float(found.get("left", 0.0)), 0.0)
			total = maxf(float(found.get("total", 0.0)), left)
			if total < least_rest:
				left = 0.0
	rest = left / total if left > 0.0 else 0.0
	_bar.value = 1.0 - rest
	_bar.theme_type_variation = &"BalkGoud" if rest <= 0.0 else &"Balk"
	# Rounded up, so it never says 0,0 while the club still rests.
	_bar_text.text = _ready_words() if rest <= 0.0 else resting_text % String.num(ceilf(left * 10.0) / 10.0, 1).pad_decimals(1).replace(".", ",")
	if _picture.dimmed != (rest > 0.0):
		_picture.dimmed = rest > 0.0


func _ready_words() -> String:
	var ascent: Dictionary = Dienst.ask(ctx, &"ascent", &"state", [], {})
	if not bool(ascent.get("taught", false)) or str(ascent.get("kind", "")) != str(Dienst.ask(ctx, &"stroke", &"current_kind", [], "")):
		return ready_text
	var left := float(ascent.get("left", 0.0))
	return ascent_text if left <= 0.0 else ascent_resting_text % ceili(left)


## A short shake: what is in hand was refused.
func nudge() -> void:
	pivot_offset = size * 0.5
	var tween := create_tween()
	for offset: float in [-1.2, 1.2, -0.8, 0.0]:
		tween.tween_property(self, "rotation", deg_to_rad(offset), 0.04)


# --- a tower or piece --------------------------------------------------------

## The entry of the kind taken up, with `source`, or {} with empty hands.
func _kind_in_hand() -> Dictionary:
	for source: StringName in [&"towers", &"structures"]:
		var id := str(Dienst.ask(ctx, source, &"selected", [], ""))
		if id == "":
			continue
		var kinds: Variant = Dienst.ask(ctx, source, &"kinds", [], [])
		if kinds is Array:
			for entry: Variant in kinds:
				if entry is Dictionary and str(entry.get("id", "")) == id:
					return (entry as Dictionary).merged({"source": source})
		return {"id": id, "source": source}
	return {}


func _show_kind(kind: Dictionary) -> void:
	var label := str(kind.get("label", building.capitalize()))
	var cost := int(kind.get("cost", 0))
	# A piece made to measure costs what the ghost has it at now.
	var live: Variant = Dienst.ask(ctx, kind.get("source", &""), &"placing", [], {})
	if live is Dictionary and (live as Dictionary).has("cost"):
		cost = int(live["cost"])
	var missing := cost - int(Dienst.ask(ctx, &"treasury", &"coins", [], cost))
	_name.text = label
	_amount.text = str(cost)
	_short.visible = missing > 0
	_short.text = "·  %s te kort" % Dienst.count(missing, "duit", "duiten")
	if missing > 0:
		_amount.add_theme_color_override(&"font_color", too_dear_colour)
	else:
		_amount.remove_theme_color_override(&"font_color")
	for part in _how_piece:
		part.visible = kind.get("source") == &"structures"
	# What each key does now; the words of hand.tscn where the service says nothing.
	var keys: Variant = Dienst.ask(ctx, kind.get("source", &""), &"hand_keys", [], {})
	for key: String in KEY_PARTS:
		var part := _how.get_node(str(KEY_PARTS[key])) as Control
		var word := part.get_node(^"Tekst") as Label
		if not _key_words.has(key):
			_key_words[key] = word.text
		word.text = str(_key_words[key])
		if keys is Dictionary and (keys as Dictionary).has(key):
			part.visible = str(keys[key]) != ""
			if part.visible:
				word.text = str(keys[key])
	_show_picture("bouw/" + building, kind.get("icon"), building, label)


# --- the weapon --------------------------------------------------------------

## The strokes as the service lists them, each with its number `key`.
func _strokes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var kinds: Variant = Dienst.ask(ctx, &"stroke", &"kinds", [], [])
	if kinds is Array:
		for index in (kinds as Array).size():
			if kinds[index] is Dictionary:
				out.append((kinds[index] as Dictionary).merged({"key": str(index + 1) if index < 9 else ""}))
	return out


func _show_stroke(strokes: Array[Dictionary]) -> void:
	var id := str(Dienst.ask(ctx, &"stroke", &"current_kind", [], ""))
	var stroke := {}
	for entry in strokes:
		if str(entry.get("id", "")) == id:
			stroke = entry
	var label := str(stroke.get("label", ""))
	if label == "":
		label = str(Dienst.ask(ctx, &"stroke", &"current_label", [], id.capitalize()))
	var food := _food_at_foot()
	_name.text = label if food == "" else with_ball_text % [label, food.to_lower()]
	_show_picture("slag/" + id, stroke.get("icon"), "slag_" + id, label)


## What the ball at the player's feet is for a tower: "IJzer"; "" for an
## ordinary ball, or none.
func _food_at_foot() -> String:
	var ball: Dictionary = Dienst.ask(ctx, &"stroke", &"foot_ball", [], {})
	if ball.is_empty():
		return ""
	for entry: Dictionary in Dienst.ask(ctx, &"supply", &"stoffen", [], []):
		if str(entry.get("id", "")) == str(ball.get("kind", "")):
			return str(entry.get("label", ""))
	return ""


func _show_others(strokes: Array[Dictionary]) -> void:
	var id := str(Dienst.ask(ctx, &"stroke", &"current_kind", [], ""))
	var others: Array[Dictionary] = []
	if building == "":
		others = strokes.filter(func(stroke: Dictionary) -> bool: return str(stroke.get("id", "")) != id)
	while _others.size() < others.size():
		var made: Control = SLAGVAK.instantiate()
		_row.add_child(made)
		_others.append(made)
	while _others.size() > others.size():
		var gone: Control = _others.pop_back()
		_row.remove_child(gone)
		gone.queue_free()
	var by_key := Dienst.has(ctx, &"stroke", &"select")
	for index in others.size():
		var stroke := others[index]
		var stroke_id := str(stroke.get("id", ""))
		var label := str(stroke.get("label", stroke_id.capitalize()))
		var node := _others[index]
		# A controller has no number keys: the D-pad goes through the strokes.
		var cap := node.get_node(^"%Kap") as Toets
		if Pad.active:
			cap.action = &"slag_cycle"
		else:
			cap.show_key(str(stroke["key"]))
		(node.get_node(^"%Kap") as Control).visible = index == 0 if Pad.active else by_key and stroke["key"] != ""
		(node.get_node(^"%Naam") as Label).text = label
		var picture := node.get_node(^"%Plaatje") as Plaatje
		var texture := Plaatje.find(stroke.get("icon"), ["slag_" + stroke_id])
		picture.visible = texture != null
		if texture != null:
			picture.show_for(texture, [], label, seal_colour)


## `key` names what is shown; the picture is set again only when it changes.
func _show_picture(key: String, icon: Variant, picture_name: String, label: String) -> void:
	if _shown == key:
		return
	_shown = key
	_picture.show_for(icon, [picture_name], label, seal_colour)
