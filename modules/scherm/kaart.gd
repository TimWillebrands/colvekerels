extends Control
## The map table: the campaign on the map it is played on. On the left the map,
## with the hub and a pin for every chapter and the road between them; on the
## right what is told of the campaign, or of the chapter pointed at, how high
## the water stands (the difficulty), and the button to set out.
##
## A pin that is open can be picked: the button then sets out for that chapter.
## Picking none, or the first, begins the campaign at its beginning.
##
## Everybody may choose; the host decides, and everyone sees the same choice.
## It reads the service "campaign": about, chapters, difficulties, countdown,
## and asks it to begin (request_start, request_run), to call off
## (request_cancel) and to change the difficulty (request_difficulty).

const Dienst = preload("res://modules/scherm/dienst.gd")
const Toets = preload("res://sfeer/papier/toets.gd")
const Pad = preload("res://core/pad.gd")

@export var refresh_seconds := 0.2
@export var go_text := "Vertrek"
@export var go_to_text := "Vertrek naar %s"
@export var stop_text := "Blijf hier  ·  vertrek over %d"
@export var won_text := "Gewonnen"
@export var shut_text := "Nog niet open"

var ctx: RefCounted
var scherm: Node

var _elapsed := 0.0
var _picked := ""   # the chapter to set out for, "" for the first
var _pointed := ""

@onready var _map: Control = %Kaart
@onready var _title: Label = %Titel
@onready var _place: Label = %Plaats
@onready var _text: Label = %Tekst
@onready var _state: Label = %Staat
@onready var _levels: Control = %Peilen
@onready var _level_line: Label = %PeilUitleg
@onready var _go: Button = %Vertrek


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	set_process(false)
	_map.connect(&"picked", _on_picked)
	_map.connect(&"pointed", _on_pointed)
	_go.pressed.connect(_on_go)
	Toets.on_button(_go, &"ui_accept")
	ctx.bus.on(&"campaign.changed", func(_data: Dictionary) -> void:
		if visible:
			_refresh())


func has_campaign() -> bool:
	return Dienst.has(ctx, &"campaign", &"about") and not _chapters().is_empty()


func open_screen() -> void:
	_picked = ""
	_pointed = ""
	_refresh()
	visible = true
	set_process(true)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)
	_go.call_deferred(&"grab_focus")


func close_screen() -> void:
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= refresh_seconds:
		_elapsed = 0.0
		_refresh()


## The number keys choose the difficulty.
func key_pressed(event: InputEventKey) -> bool:
	var index := event.physical_keycode - KEY_1
	var levels: Array = Dienst.ask(ctx, &"campaign", &"difficulties", [], [])
	if index < 0 or index >= levels.size():
		return false
	_choose_level(str(levels[index]["id"]))
	return true


## On a controller the D-pad goes along the pins, the shoulders change how
## high the water stands. Returns true when the button was used.
func pad_pressed(event: InputEventJoypadButton) -> bool:
	match event.button_index:
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var chapters := _chapters()
			var open := chapters.filter(func(chapter: Dictionary) -> bool: return str(chapter.get("state", "")) in ["open", "won"])
			var at := open.find(_find(chapters, _picked if _picked != "" else _first(chapters)))
			var next := at + (1 if event.button_index == JOY_BUTTON_DPAD_RIGHT else -1)
			if at >= 0 and next >= 0 and next < open.size():
				_on_picked(str(open[next]["id"]))
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			var levels: Array = Dienst.ask(ctx, &"campaign", &"difficulties", [], [])
			for index in levels.size():
				if bool(levels[index].get("chosen", false)):
					var next := index + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1)
					if next >= 0 and next < levels.size():
						_choose_level(str(levels[next]["id"]))
					break
		_:
			return false
	return true


func _chapters() -> Array:
	return Dienst.ask(ctx, &"campaign", &"chapters", [], [])


func _refresh() -> void:
	var about: Dictionary = Dienst.ask(ctx, &"campaign", &"about", [], {})
	var chapters := _chapters()
	_map.call(&"show_journey", about, chapters, _picked if _picked != "" else _first(chapters))
	_show_told(about, chapters)
	_show_levels()
	var going: Dictionary = Dienst.ask(ctx, &"campaign", &"countdown", [], {})
	if not going.is_empty():
		_go.text = stop_text % ceili(float(going.get("seconds", 0.0)))
		_go.disabled = false
		return
	var target := _find(chapters, _picked if _picked != "" else _first(chapters))
	_go.disabled = str(target.get("state", "")) not in ["open", "won"]
	_go.text = go_text if _picked == "" else go_to_text % str(target.get("title", ""))


## The right page: the chapter pointed at, else the one picked, else the campaign.
func _show_told(about: Dictionary, chapters: Array) -> void:
	var chapter := _find(chapters, _pointed if _pointed != "" else _picked)
	if chapter.is_empty():
		_title.text = str(about.get("title", ""))
		_place.text = Dienst.count(chapters.size(), "tocht", "tochten")
		_text.text = str(about.get("prologue", ""))
		_state.text = ""
	else:
		_title.text = str(chapter.get("title", ""))
		_place.text = str(chapter.get("place", ""))
		var state := str(chapter.get("state", ""))
		# What waits there is only told to whoever may go.
		_text.text = str(chapter.get("intro", "")) if state in ["open", "won"] else ""
		_state.text = str(chapter.get("line", "")) if state != "open" else ""
	_state.visible = _state.text != ""


func _show_levels() -> void:
	var levels: Array = Dienst.ask(ctx, &"campaign", &"difficulties", [], [])
	_levels.get_parent().visible = not levels.is_empty()
	while _levels.get_child_count() > levels.size():
		_levels.get_child(-1).free()
	while _levels.get_child_count() < levels.size():
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 52.0
		button.pressed.connect(func() -> void: _choose_level(str(button.get_meta(&"level", ""))))
		_levels.add_child(button)
		button.set_meta(&"sign", Toets.on_button(button, &"", true))
	for index in levels.size():
		var button: Button = _levels.get_child(index)
		var level: Dictionary = levels[index]
		button.set_meta(&"level", str(level["id"]))
		button.text = str(level["label"])
		# The shoulders walk along them; the line below the map says so.
		var key: Control = button.get_meta(&"sign")
		key.visible = not Pad.active
		key.call(&"show_key", str(index + 1))
		button.set_pressed_no_signal(bool(level.get("chosen", false)))
		if bool(level.get("chosen", false)):
			_level_line.text = str(level.get("line", ""))


func _choose_level(id: String) -> void:
	Dienst.ask(ctx, &"campaign", &"request_difficulty", [id])
	scherm.call(&"sound", "klik")
	_refresh.call_deferred()


func _on_go() -> void:
	scherm.call(&"sound", "klik")
	var going: Dictionary = Dienst.ask(ctx, &"campaign", &"countdown", [], {})
	if not going.is_empty():
		Dienst.ask(ctx, &"campaign", &"request_cancel")
		return
	if _picked == "":
		Dienst.ask(ctx, &"campaign", &"request_run")
	else:
		Dienst.ask(ctx, &"campaign", &"request_start", [_picked])
	# The countdown stands on the HUD; there is time for a last ball.
	scherm.call(&"close_screen")


func _on_picked(id: String) -> void:
	var chapters := _chapters()
	if str(_find(chapters, id).get("state", "")) not in ["open", "won"]:
		scherm.call(&"sound", "fout")
		return
	_picked = "" if id == _first(chapters) else id
	scherm.call(&"sound", "klik")
	_refresh()


func _on_pointed(id: String) -> void:
	_pointed = id
	_refresh()


func _first(chapters: Array) -> String:
	return str(chapters[0].get("id", "")) if not chapters.is_empty() else ""


func _find(chapters: Array, id: String) -> Dictionary:
	for chapter: Dictionary in chapters:
		if str(chapter.get("id", "")) == id:
			return chapter
	return {}
