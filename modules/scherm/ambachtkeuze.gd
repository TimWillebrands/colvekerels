extends Control
## The class picker: one card per entry of classes.kinds(). Click a card or
## press its number. Choosing asks the classes module and closes the picker.

const Dienst = preload("res://modules/scherm/dienst.gd")

const KAART := preload("res://modules/scherm/kaart.tscn")

var ctx: RefCounted
var scherm: Node

@onready var _cards: HBoxContainer = %Kaarten
@onready var _hint: Label = %Hint


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false


func open_screen() -> void:
	_fill()
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)


func close_screen() -> void:
	visible = false


## Number keys choose a card. Returns true when the key was used.
func key_pressed(event: InputEventKey) -> bool:
	var index := event.physical_keycode - KEY_1
	if index < 0 or index >= _cards.get_child_count():
		return false
	_choose(_cards.get_child(index).get(&"kind"))
	return true


func _fill() -> void:
	for child in _cards.get_children():
		child.free()
	var kinds: Variant = Dienst.ask(ctx, &"classes", &"kinds", [], [])
	var mine := str(Dienst.ask(ctx, &"classes", &"class_of", [Dienst.local_id(ctx)], ""))
	if not (kinds is Array):
		return
	for index in (kinds as Array).size():
		var info: Variant = kinds[index]
		if not (info is Dictionary):
			continue
		var card: Control = KAART.instantiate()
		_cards.add_child(card)
		card.call(&"show_class", info, index + 1, str(info.get("id", "")) == mine)
		card.connect(&"chosen", _choose)
	_hint.text = "Klik op een kaart of druk op %s  ·  Esc sluit" % _keys_text(_cards.get_child_count()) \
			if mine == "" else "Esc: ik blijf %s" % str(scherm.call(&"find_class", mine).get("label", mine)).to_lower()


## "1", "1 of 2", "1, 2 of 3" ...
func _keys_text(count: int) -> String:
	var keys: Array[String] = []
	for index in count:
		keys.append(str(index + 1))
	if keys.size() < 2:
		return "".join(keys)
	return "%s of %s" % [", ".join(keys.slice(0, keys.size() - 1)), keys[-1]]


func _choose(kind: String) -> void:
	if kind == "":
		return
	var mine := str(Dienst.ask(ctx, &"classes", &"class_of", [Dienst.local_id(ctx)], ""))
	if kind != mine:
		Dienst.ask(ctx, &"classes", &"request_class", [kind])
	scherm.call(&"sound", "klik")
	scherm.call(&"close_screen")
