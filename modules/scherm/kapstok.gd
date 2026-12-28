extends Control
## The hat rack: a strip along the bottom with a card for every hat of the
## "hats" service, so the player sees their own kolver above it. While it is
## open the kolver's figure faces the player and the view is nearer, so a new
## hat or face shows at once.
##
## A card is kapstokvak.tscn: the hat the player wears is gold, a free one can
## be taken, one another player wears is grey and refused. The host has the
## last word: the cards change when "hat.changed" says so, not on the click.
##
## A doll whose player took no node of the web yet has no face (pop.gd), so
## another face says what it takes to see it.
##
## The play HUD is hidden behind an open screen, so what scherm.say() says
## meanwhile stands here, beside the title.
##
## The view is held every frame, because a wind-up that the rack interrupts
## still lets go of the view after the rack took it (slag.gd). Closing goes
## back to the plain view: 1, as the kolvers service has it.

const Pad = preload("res://core/pad.gd")
const Dienst = preload("res://modules/scherm/dienst.gd")
const VAK := preload("res://modules/scherm/kapstokvak.tscn")

const PLAIN_VIEW := 1.0

## How many times nearer the view is while the rack is open.
@export_range(1.0, 4.0, 0.1) var view_zoom := 1.6
## How long a refusal stands under the title, in seconds.
@export_range(0.5, 10.0, 0.1) var message_seconds := 2.6
@export var taken_text := "Die hoed draagt al iemand."
## A new face is a number from 1 to this.
@export var faces := 999999
## Said of another face while the player has no node of the "progress" service's
## web but the start they were given: the doll has no face to see then.
@export var face_later_text := "Je nieuwe gezicht verschijnt bij je eerste knoop."
@export_group("Motion")
@export_range(0.0, 1.0, 0.01) var open_seconds := 0.2
## The strip slides up over this many pixels.
@export_range(0.0, 300.0, 1.0) var open_slide := 60.0

var ctx: RefCounted
var scherm: Node

var _message_left := 0.0

@onready var _cards: Container = %Hoeden
@onready var _line: Label = %Regel
@onready var _face: Button = %AnderGezicht
@onready var _hint: Label = $Hint
@onready var _key_hint := _hint.text


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	set_process(false)
	# The theme gives a button no look of its own for the focus.
	_face.add_theme_stylebox_override(&"focus", _face.get_theme_stylebox(&"hover"))
	_face.pressed.connect(_on_face)
	ctx.bus.on(&"hat.changed", func(_data: Dictionary) -> void:
		if visible:
			_refresh())


## There is a hat to choose.
func has_hats() -> bool:
	return not _kinds().is_empty()


func open_screen() -> void:
	tell("", false)
	_refresh()
	visible = true
	set_process(true)
	_hold_view()
	modulate.a = 0.0
	position.y = open_slide
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, open_seconds)
	tween.tween_property(self, "position:y", 0.0, open_seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_first_focus().call_deferred(&"grab_focus")


func close_screen() -> void:
	visible = false
	set_process(false)
	Dienst.ask(ctx, &"kolvers", &"mirror_local", [false])
	Dienst.ask(ctx, &"kolvers", &"set_local_zoom", [PLAIN_VIEW])


## A line for the player while the rack is open; "" clears it.
func tell(text: String, urgent: bool) -> void:
	_line.text = text
	_line.theme_type_variation = &"Gevaar" if urgent and text != "" else &"Cursief"
	_message_left = message_seconds if text != "" else 0.0


## The number keys take the hats, in the order of the cards. Returns true when
## the key was used.
func key_pressed(event: InputEventKey) -> bool:
	var index := event.physical_keycode - KEY_1
	if index < 0 or index >= mini(9, _cards.get_child_count()):
		return false
	var card := _cards.get_child(index) as Control
	card.grab_focus()
	_on_pick(str(card.get(&"id")))
	return true


func _process(delta: float) -> void:
	_hold_view()
	_hint.text = "%s kiezen  ·  %s sluiten" % [Pad.button_name(JOY_BUTTON_A), Pad.button_name(JOY_BUTTON_B)] \
			if Pad.active else _key_hint
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			tell("", false)


func _hold_view() -> void:
	Dienst.ask(ctx, &"kolvers", &"mirror_local", [true])
	Dienst.ask(ctx, &"kolvers", &"set_local_zoom", [view_zoom])


func _refresh() -> void:
	var kinds := _kinds()
	while _cards.get_child_count() > kinds.size():
		_cards.get_child(-1).free()
	while _cards.get_child_count() < kinds.size():
		var made := VAK.instantiate()
		_cards.add_child(made)
		made.connect(&"picked", _on_pick)
	for index in kinds.size():
		var worn_by := int(kinds[index].get("worn_by", 0))
		var mine := worn_by == Dienst.local_id(ctx)
		_cards.get_child(index).call(&"show_hat", kinds[index], str(index + 1) if index < 9 else "",
				mine, worn_by != 0 and not mine)


func _on_pick(id: String) -> void:
	var worn_by := 0
	for kind in _kinds():
		if str(kind.get("id", "")) == id:
			worn_by = int(kind.get("worn_by", 0))
	if worn_by != 0 and worn_by != Dienst.local_id(ctx):
		scherm.call(&"say", taken_text, true)
		scherm.call(&"sound", "fout")
		return
	if worn_by == 0:
		Dienst.ask(ctx, &"hats", &"request_hat", [id])
	scherm.call(&"sound", "klik")


func _on_face() -> void:
	Dienst.ask(ctx, &"hats", &"request_face", [randi_range(1, faces)])
	scherm.call(&"sound", "klik")
	if Dienst.has(ctx, &"progress", &"web_nodes") and not _took_a_node():
		tell(face_later_text, false)


func _took_a_node() -> bool:
	for node: Dictionary in Dienst.ask(ctx, &"progress", &"web_nodes", [Dienst.local_id(ctx)], []):
		if node["taken"] and node["size"] != "start":
			return true
	return false


## The card of the hat the player wears, else the first.
func _first_focus() -> Control:
	var mine := str(Dienst.ask(ctx, &"hats", &"hat_of", [Dienst.local_id(ctx)], ""))
	for card in _cards.get_children():
		if str(card.get(&"id")) == mine:
			return card
	return _cards.get_child(0)


func _kinds() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var kinds: Variant = Dienst.ask(ctx, &"hats", &"kinds", [], [])
	for kind: Variant in (kinds if kinds is Array else []):
		if kind is Dictionary:
			found.append(kind)
	return found
