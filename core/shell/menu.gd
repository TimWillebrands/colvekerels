extends Control
## The start menu: play alone, with friends on Steam, open a session on an
## address, or join one by address or by the code of a Steam game.
## The layout and the words are menu.tscn, the look is sfeer/papier/thema.tres
## with menu_thema.tres over it, and the view behind it is decor.tscn; this
## script only wires them and minds the focus, the keys and the status note.

signal solo_requested
signal host_requested
signal friends_requested
signal join_requested(address: String)
## A room off the menu: play that ruleset (a name in rulesets/) offline.
signal ruleset_requested(ruleset: String)
signal quit_requested

const Beeld = preload("res://sfeer/beeld/beeld.gd")

## The look of the status note, as type variations in the theme.
@export var note_style := &"Briefje"
@export var trouble_style := &"BriefjeMis"
@export var trouble_text_style := &"Mis"
## What the note says when someone joins without an address.
@export var no_address_text := "Vul een IP-adres of de code van een spel in."
## The ruleset behind the button Muziekkamer.
@export var music_room := "muziekkamer"
## And the one behind the button Editor.
@export var editor := "werkplaats"

## Where the focus goes when the menu opens: the last choice made.
var _choice: Control
var _view: Node

@onready var _status: Label = %Status
@onready var _note: PanelContainer = %Briefje
@onready var _address: LineEdit = %Adres
@onready var _port_hint := (%Host as Button).tooltip_text
@onready var _picture_text := (%Beeld as Button).text


func _ready() -> void:
	_choice = %Solo
	(%Solo as Button).pressed.connect(_choose.bind(%Solo, solo_requested))
	(%Host as Button).pressed.connect(_choose.bind(%Host, host_requested))
	(%Vrienden as Button).pressed.connect(_choose.bind(%Vrienden, friends_requested))
	(%Join as Button).pressed.connect(_request_join)
	(%Muziekkamer as Button).pressed.connect(_request_room.bind(%Muziekkamer, music_room))
	(%Editor as Button).pressed.connect(_request_room.bind(%Editor, editor))
	(%Sluiten as Button).pressed.connect(quit_requested.emit)
	(%Beeld as Button).pressed.connect(func() -> void: _show_picture(Beeld.choose_next(get_tree())))
	_show_picture(Beeld.stand(Beeld.chosen()))
	# The arrow keys would otherwise only select the field, not open it for typing.
	_address.focus_entered.connect(_address.edit)
	_address.text_submitted.connect(func(_text: String) -> void: _request_join())
	visibility_changed.connect(_on_visibility_changed)
	set_status("")
	_on_visibility_changed()


## Esc quits, and up and down walk on, also from the address field, which
## would otherwise keep these keys to itself.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# B on a controller is "back", and here there is nothing to go back to.
	if event.is_action_pressed(&"ui_cancel") and not event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		quit_requested.emit()
	elif _address.has_focus() and event.is_action_pressed(&"ui_up", true):
		_leave_address(SIDE_TOP)
	elif _address.has_focus() and event.is_action_pressed(&"ui_down", true):
		_leave_address(SIDE_BOTTOM)


func _leave_address(side: Side) -> void:
	get_viewport().set_input_as_handled()
	var next := _address.find_valid_focus_neighbor(side)
	if next != null:
		next.grab_focus()


## A line for the player; `trouble` is for what went wrong. "" takes it away.
func set_status(text: String, trouble: bool = false) -> void:
	_status.text = text
	_status.theme_type_variation = trouble_text_style if trouble else &""
	_note.theme_type_variation = trouble_style if trouble else note_style
	(%Zegel as Control).visible = trouble
	# Unseen instead of hidden: it keeps its place, so the sheet does not jump.
	_note.modulate.a = 0.0 if text == "" else 1.0


## Not where the game has no library for Steam.
func offer_friends(offered: bool) -> void:
	(%Vrienden as Button).visible = offered


## Not where the game came without its document.
func offer_editor(offered: bool) -> void:
	(%Editor as Button).visible = offered


## An invitation that came in by itself: one press on Meedoen takes it.
func offer_invitation(address: String, text: String) -> void:
	_address.text = address
	set_status(text)
	(%Join as Button).grab_focus()


func set_port(port: int) -> void:
	(%Host as Button).tooltip_text = _port_hint.format({"poort": port})


## Names the picture setting on its button.
func _show_picture(stand: Beeldstand) -> void:
	(%Beeld as Button).text = _picture_text.format({"stand": stand.title})


func _choose(choice: Control, request: Signal) -> void:
	_choice = choice
	request.emit()


func _request_room(choice: Control, ruleset: String) -> void:
	_choice = choice
	ruleset_requested.emit(ruleset)


func _request_join() -> void:
	_choice = _address
	var address := _address.text.strip_edges()
	if address == "":
		set_status(no_address_text, true)
		_address.grab_focus()
		return
	join_requested.emit(address)


## The view is a placeholder in the scene: it is built when the menu shows and
## freed when a match starts, so it costs nothing during play or on a headless
## host. Without it the plain sky behind it stays.
func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_choice.grab_focus()
		var place := %Decor as InstancePlaceholder
		if _view == null and place != null and ResourceLoader.exists(place.get_instance_path()):
			_view = place.create_instance()
	elif _view != null:
		_view.queue_free()
		_view = null
