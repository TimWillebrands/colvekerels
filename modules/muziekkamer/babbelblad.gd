extends HBoxContainer
## The babble side of the music room: type a text, choose who says it and in
## what mood, and hear it babbled by the orchestra while a pen writes the
## melody of it down (babbelpapier.gd). Two voices can talk to each other: then
## every line of the text is a turn. Under it plays a track, or nothing.
##
## muziekkamer.gd gives it the service "music" with set_up(), opens and
## shuts it, and shows it the state of the music every frame. It plays no music
## itself: it asks for it with `track_wanted` and `silence_wanted`.
##
## The words and the layout are babbelblad.tscn; the ready texts are in `lines`.
## Input: Ctrl+Enter says the text, wherever the focus is; on a Mac Cmd+Enter too.

const Pad = preload("res://core/pad.gd")
const Papier = preload("res://modules/muziekkamer/babbelpapier.gd")
const Toets = preload("res://sfeer/papier/toets.gd")

const CHOICE := &"KeuzeKlein"
const HINT := &"Cursief"
const TROUBLE := &"Gevaar"
## The mood that is none: the text decides.
const BY_TEXT := &""

signal track_wanted(id: StringName)
signal silence_wanted

## The ready texts, in the order of their buttons.
@export var lines: Array[Babbelzin] = []
## Between two turns of a dialogue.
@export_range(0.0, 3.0, 0.05, "suffix:s") var turn_gap := 0.2
## The voice, by its place in the list, that is the second one at first.
@export_range(0, 20) var second_voice := 1

@export_group("Words")
@export var by_text_label := "De tekst beslist"
@export var by_text_note := "Elke zin krijgt de stemming die eruit spreekt."
@export var alone_hint := "{boos} slaat de stemming om, {} terug, *zo* is met nadruk."
@export var together_hint := "Elke regel is een beurt, om en om."
@export var nothing_text := "Er staat niets om te zeggen."
@export var silence_label := "Stilte"

var _music: Object
## Who talks: two times {"stem", "mood"}, and which of them the lists set.
var _speakers: Array[Dictionary] = [{"stem": &"", "mood": BY_TEXT}, {"stem": &"", "mood": BY_TEXT}]
var _setting := 0
var _together := false
var _stem_names: Dictionary = {}
var _mood_names: Dictionary = {}
var _turns: Array = []          # what is still to be said: [speaker, text]
var _praat: Praat
var _gap := 0.0
var _playing: StringName = &""
var _in_key := ""
var _key_cap: Control

@onready var _text: TextEdit = %Tekst
@onready var _hint: Label = %Hint
@onready var _paper: Papier = %Papier
@onready var _stem_list: Container = %Stemmen
@onready var _mood_list: Container = %Gemoederen
@onready var _track_list: Container = %Eronder


func _ready() -> void:
	(%Zeg as Button).pressed.connect(say)
	(%Zwijg as Button).pressed.connect(hush)
	(%Alleen as Button).pressed.connect(_set_together.bind(false))
	(%Samen as Button).pressed.connect(_set_together.bind(true))
	(%Eerste as Button).pressed.connect(_set_speaker.bind(0))
	(%Tweede as Button).pressed.connect(_set_speaker.bind(1))
	_text.text_changed.connect(_show_hint)
	_key_cap = Toets.on_button(%Zeg, &"")
	_key_cap.show_key("Ctrl+Enter")
	for line in lines:
		var button := _choice(line.label, _take.bind(line))
		button.toggle_mode = false
		button.name = line.label
		button.tooltip_text = line.text
		(%Regels as Container).add_child(button)
	# Straight down from there lies the paper; the pad has to come by the left.
	if %Regels.get_child_count() > 0:
		for button: Button in [%Zeg, %Zwijg]:
			button.focus_neighbor_bottom = button.get_path_to(%Regels.get_child(0))
	if not lines.is_empty():
		_text.text = lines[0].text
	set_process(false)


## Whether this service can babble.
static func can_babble(music: Object) -> bool:
	return music != null and music.has_method(&"say") and not (music.call(&"stems") as Array).is_empty()


## The voices and moods of the service, and the tracks to choose from; none
## when there is no music to be had.
func set_up(music: Object, tracks: Array) -> void:
	_music = music
	var stems: Array = music.stems()
	for stem: Dictionary in stems:
		_stem_names[stem["id"]] = str(stem["label"])
		_stem_list.add_child(_named(stem, _choose_stem))
	_mood_list.add_child(_named({"id": BY_TEXT, "label": by_text_label, "note": by_text_note}, _choose_mood))
	for mood: Dictionary in music.moods():
		_mood_names[mood["id"]] = str(mood["label"])
		_mood_list.add_child(_named(mood, _choose_mood))
	_speakers[0]["stem"] = stems[0]["id"]
	_speakers[1]["stem"] = stems[mini(second_voice, stems.size() - 1)]["id"]
	(%Muziekvak as Control).visible = not tracks.is_empty()
	if not tracks.is_empty():
		_track_list.add_child(_named({"id": &"", "label": silence_label, "note": ""},
				func(_id: StringName) -> void: silence_wanted.emit()))
		for track: Dictionary in tracks:
			_track_list.add_child(_named({"id": track["id"], "label": track["title"], "note": track["note"]},
					func(id: StringName) -> void: track_wanted.emit(id)))
	_set_together(false)
	_show_playing()


func open() -> void:
	show()
	set_process(true)
	if Pad.active:
		(%Zeg as Button).grab_focus()
	else:
		_text.grab_focus()
		_text.set_caret_line(_text.get_line_count() - 1)
		_text.set_caret_column(_text.get_line(_text.get_line_count() - 1).length())


## Nobody goes on talking behind the sheet.
func shut() -> void:
	hush()
	set_process(false)
	hide()


## What the music does now: which track to mark, and the key it is in.
func show_music(now: Dictionary) -> void:
	var track: StringName = now["track"] if now["playing"] else &""
	_in_key = "in %s %s" % [now["key"], str(now["scale"]).replace("_", " ")] if now["playing"] else ""
	if track != _playing:
		_playing = track
		_show_playing()


# --- talking -----------------------------------------------------------------

## Says the text from the start; what was being said breaks off.
func say() -> void:
	if _together:
		var turns := []
		for line: String in _text.text.split("\n", false):
			if line.strip_edges() != "":
				turns.append([turns.size() % 2, line])
		_begin(turns)
	else:
		_begin([[0, _text.text]])


func hush() -> void:
	_turns.clear()
	_gap = 0.0
	if _praat != null:
		var praat := _praat
		_let_go()
		_music.hush(praat)


func is_talking() -> bool:
	return _praat != null or not _turns.is_empty()


## The next choice of a voice or a mood is heard at once, as an instrument is.
func _try_out() -> void:
	var text := _text.text
	if _together:
		var own := Array(text.split("\n", false)).filter(func(line: String) -> bool: return line.strip_edges() != "")
		text = own[_setting] if own.size() > _setting else ""
	_begin([[_setting, text]])


func _begin(turns: Array) -> void:
	hush()
	_turns = turns
	_next_turn()
	if _praat == null:
		_hint.text = nothing_text
		_hint.theme_type_variation = TROUBLE
	else:
		_show_hint()


func _next_turn() -> void:
	while _praat == null and not _turns.is_empty():
		var turn: Array = _turns.pop_front()
		var speaker := _speakers[turn[0]]
		var praat: Praat = _music.say(turn[1], speaker["stem"], {"mood": speaker["mood"]})
		# With nothing to say, as in a tag alone, it is over before it began.
		if praat.is_playing():
			_praat = praat
			_praat.ended.connect(_on_ended)
			_paper.begin(_praat, _stem_names[speaker["stem"]], _in_key, _mood_names)


func _on_ended() -> void:
	_let_go()
	_gap = turn_gap


func _let_go() -> void:
	_praat.ended.disconnect(_on_ended)
	_praat = null
	_paper.finish()


func _process(delta: float) -> void:
	_key_cap.visible = not Pad.active
	if _praat == null and not _turns.is_empty():
		_gap -= delta
		if _gap <= 0.0:
			_next_turn()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree():
		return
	if (key.ctrl_pressed or key.meta_pressed) and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		if not key.echo:
			say()


# --- choosing ----------------------------------------------------------------

func _choice(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = CHOICE
	button.toggle_mode = true
	button.pressed.connect(action)
	return button


func _named(what: Dictionary, choose: Callable) -> Button:
	var button := _choice(str(what["label"]), choose.bind(what["id"]))
	button.tooltip_text = str(what["note"])
	button.set_meta(&"id", what["id"])
	button.name = str(what["label"]).validate_node_name()
	return button


## A ready text comes in the place of what was typed; Ctrl+Z brings that back.
func _take(line: Babbelzin) -> void:
	_set_together(line.together)
	_text.select_all()
	_text.insert_text_at_caret(line.text)
	say()


func _set_together(on: bool) -> void:
	hush()
	_together = on
	(%Alleen as Button).set_pressed_no_signal(not on)
	(%Samen as Button).set_pressed_no_signal(on)
	(%Sprekers as Control).visible = on
	_set_speaker(0)
	_show_hint()


func _set_speaker(at: int) -> void:
	_setting = at
	(%Eerste as Button).set_pressed_no_signal(at == 0)
	(%Tweede as Button).set_pressed_no_signal(at == 1)
	_show_speakers()


func _choose_stem(id: StringName) -> void:
	_speakers[_setting]["stem"] = id
	_show_speakers()
	_try_out()


func _choose_mood(id: StringName) -> void:
	_speakers[_setting]["mood"] = id
	_show_speakers()
	_try_out()


func _show_speakers() -> void:
	_mark(_stem_list, _speakers[_setting]["stem"])
	_mark(_mood_list, _speakers[_setting]["mood"])
	(%Eerste as Button).text = "1. " + str(_stem_names.get(_speakers[0]["stem"], ""))
	(%Tweede as Button).text = "2. " + str(_stem_names.get(_speakers[1]["stem"], ""))


func _show_playing() -> void:
	_mark(_track_list, _playing)


func _mark(list: Container, id: StringName) -> void:
	for button: Button in list.get_children():
		button.set_pressed_no_signal(button.get_meta(&"id") == id)


func _show_hint() -> void:
	_hint.theme_type_variation = HINT
	_hint.text = together_hint if _together else alone_hint
