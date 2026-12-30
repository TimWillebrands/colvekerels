extends "res://core/module.gd"
## The music room: a sheet from which the music of the match is played with,
## without a match. It chooses a track, moves the three numbers the music
## follows (by hand, or with the bus events of a match it makes up) and how
## loosely it is played, sends
## single events, silences parts and tries the instruments, and shows all the
## time where the music is.
##
## The button Partituur turns the sheet over: the sliders in one row, and under
## them the music as a score that is written while it plays (partituur.gd).
## The button Babbel turns to a third side, where the orchestra talks
## (babbelblad.gd).
##
## The layout and the words are muziekkamer.tscn, the look is
## sfeer/papier/thema.tres with muziekkamer_thema.tres over it. The matches it
## can play are resources in `matches` (schijnwedstrijd.gd); naspeler.gd sends
## their events.
##
## Uses service "music" (see modules/muziek/muziek.gd). Without it, without a
## track, or when it has nothing to play on, the sheet says so and only the way
## back works, and the babble side where there is a service: it writes along
## in silence.
## Bus: emits "match.reset", "waves.phase", "waves.lost", "waves.cleared",
## "mob.spawned", "mob.died", "mob.leaked", "progress.levelup", "tower.built"
## and "treasury.picked", as the modules of a real match do. So it does not
## belong in a ruleset that has those.
## Input: Esc goes back from the score and the babble side, and else to the
## start menu.

const Babbelblad = preload("res://modules/muziekkamer/babbelblad.gd")
const Toets = preload("res://sfeer/papier/toets.gd")
const Klavier = preload("res://modules/muziekkamer/klavier.gd")
const Naspeler = preload("res://modules/muziekkamer/naspeler.gd")
const Partijknop = preload("res://modules/muziekkamer/partijknop.gd")
const Partituur = preload("res://modules/muziekkamer/partituur.gd")
const Schuif = preload("res://modules/muziekkamer/schuif.gd")
const Tellamp = preload("res://modules/muziekkamer/tellamp.gd")

const CHOICE := &"Keuze"
const TROUBLE := &"Gevaar"
const NOTHING := "-"

## The matches that can be played, in the order of their buttons.
@export var matches: Array[Schijnwedstrijd] = []
## Waves of the match that the event buttons tell of when none was played.
@export_range(1, 30) var event_waves := 6
## The buttons of the parts; its root runs partijknop.gd.
@export var part_button: PackedScene

## Between the sliders when they stand in a row, over the score.
@export_range(0, 100) var row_gap := 34

@export_group("Instruments")
## The note an instrument plays when it is chosen and does not say where it
## is at home (60 is middle C). A kick says so: it is tried as a kick.
@export_range(0, 127) var audition_note := 60
@export_range(0.05, 1.0, 0.05) var audition_velocity := 0.8
@export_range(0.05, 10.0, 0.05, "suffix:s") var audition_seconds := 1.0

@export_group("Words")
@export var no_module_text := "Geen muziek in dit spel."
@export var no_sound_text := "Muziek staat uit of kon niet laden."
@export var no_tracks_text := "Geen muziekstukken beschikbaar."
@export var silent_text := "Stil"
@export var ending_text := "Slot"
## After the ending, while the music plays on.
@export var after_text := "Na de wedstrijd"
## Behind the act while its rest phrases play, and while it runs up to a flood.
@export var lull_text := "eb"
@export var run_up_text := "opmaat"
@export var no_match_text := "Geen wedstrijd."
@export var no_instruments_text := "Speel eerst een stuk."
## What the phases of a match are called on the sheet.
@export var phase_names: Dictionary[StringName, String] = {
	&"wacht": "voor het begin", &"eb": "eb", &"vloed": "vloed",
	&"gewonnen": "gewonnen", &"verloren": "verloren",
}

var _music: Object
var _naspeler: Naspeler
var _speed := 1.0
var _hand := true
var _track: StringName = &""
var _tracks: Array = []
var _instruments: Array = []
var _instrument: StringName = &""
var _part_names := PackedStringArray()

@onready var _progress: Schuif = %Voortgang
@onready var _pressure: Schuif = %Druk
@onready var _rest: Schuif = %Rust
@onready var _looseness: Schuif = %Speelhand
@onready var _beats: Tellamp = %Tellamp
@onready var _keys: Klavier = %Klavier
@onready var _score: Partituur = %Partituur
@onready var _babble: Babbelblad = %Babbelblad
@onready var _part_list: Container = %Partijlijst
@onready var _instrument_list: Container = %Instrumentlijst
@onready var _match_list: Container = %Wedstrijden


func _module_setup() -> void:
	_naspeler = Naspeler.new(ctx.bus)
	_naspeler.ended.connect(func(_won: bool) -> void: _show_match())
	_wire()


func _module_start() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_music = ctx.service(&"music")
	_list_tracks()
	_list_matches()
	_list_instruments([])
	var can_play: bool = _music != null and _music.available()
	if Babbelblad.can_babble(_music):
		_babble.set_up(_music, _tracks if can_play else [])
	else:
		(%NaarBabbel as Button).disabled = true
	var trouble := ""
	if _music == null:
		trouble = no_module_text
	elif not _music.available():
		trouble = no_sound_text
	elif _tracks.is_empty():
		trouble = no_tracks_text
	if trouble != "":
		_close(trouble)
		return
	_music.set_score(true)
	_music.connect(&"bar_started", _on_bar)
	_looseness.value = _music.human
	_looseness.value_changed.connect(_set_looseness)
	_set_looseness(_looseness.value)
	_set_hand(true)
	(%Speel as Button).grab_focus()


func _module_teardown() -> void:
	set_process(false)
	_naspeler.stop()
	if _music != null and is_instance_valid(_music):
		_babble.hush()
	if _music != null and is_instance_valid(_music) and _music.is_connected(&"bar_started", _on_bar):
		_music.disconnect(&"bar_started", _on_bar)
		_music.set_score(false)
	_music = null


func _process(delta: float) -> void:
	if _music == null or not is_instance_valid(_music):
		return
	_naspeler.advance(delta * _speed)
	if _hand:
		_drive()
	_score.heard = _music.heard()
	var now: Dictionary = _music.state()
	_show(now)
	_babble.show_music(now)


func _input(event: InputEvent) -> void:
	if ctx != null and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if (%NaarPartituur as Button).button_pressed:
			(%NaarPartituur as Button).button_pressed = false
		elif (%NaarBabbel as Button).button_pressed:
			(%NaarBabbel as Button).button_pressed = false
			(%NaarBabbel as Button).grab_focus()
		else:
			ctx.leave()


# --- the controls ------------------------------------------------------------

func _wire() -> void:
	_on_press(%Terug, ctx.leave)
	Toets.on_button(%Terug, &"ui_cancel")
	(%NaarPartituur as Button).toggled.connect(_turn_over)
	(%NaarBabbel as Button).toggled.connect(_turn_to_babble)
	_babble.track_wanted.connect(_play_under)
	_babble.silence_wanted.connect(_stop)
	_score.pressed.connect(func() -> void:
		if not _music.state()["playing"]:
			_play())
	_on_press(%Speel, _play)
	_on_press(%Stop, _stop)
	_on_press(%Gewonnen, _finish.bind(true))
	_on_press(%Verloren, _finish.bind(false))
	_on_press(%Hand, _set_hand.bind(true))
	_on_press(%Volgen, _set_hand.bind(false))
	_on_press(%Afbreken, _break_off)
	_on_press(%Vaart1, _set_speed.bind(1.0))
	_on_press(%Vaart2, _set_speed.bind(2.0))
	_on_press(%Vaart4, _set_speed.bind(4.0))
	_on_press(%Vloed, _send_flood)
	_on_press(%Eb, _send_ebb)
	_on_press(%Geslagen, func() -> void:
		var at := _match_now()
		ctx.bus.emit(&"waves.cleared", {"wave": at["wave"], "of": at["of"], "flawless": true}))
	_on_press(%Lek, func() -> void:
		ctx.bus.emit(&"mob.leaked", {"id": 0, "kind": Naspeler.KIND, "pos": Vector3.ZERO, "steals": 1}))
	_on_press(%Niveau, func() -> void:
		ctx.bus.emit(&"progress.levelup", {"peer": ctx.net.local_id(), "level": 2}))
	_on_press(%Toren, func() -> void:
		ctx.bus.emit(&"tower.built", {"id": 0, "kind": &"", "pos": Vector3.ZERO, "by": ctx.net.local_id()}))
	_on_press(%Barnsteen, func() -> void:
		ctx.bus.emit(&"treasury.picked", {"pos": Vector3.ZERO, "amount": 1, "peer": ctx.net.local_id()}))
	_keys.key_pressed.connect(func(midi: int) -> void: _audition(midi))


func _on_press(button: Button, action: Callable) -> void:
	button.pressed.connect(action)


## Nothing can be played: say why, and leave only the way back.
func _close(why: String) -> void:
	var message := %Bericht as Label
	message.text = why
	message.theme_type_variation = TROUBLE
	for button: Button in %Kolommen.find_children("*", "Button", true, false):
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
	for slider: Schuif in [_progress, _pressure, _rest, _looseness]:
		slider.editable = false
		slider.focus_mode = Control.FOCUS_NONE
	_keys.disabled = true
	(%NaarPartituur as Button).disabled = true
	set_process(false)
	(%Terug as Button).grab_focus()


## From the first bar. Unless a match is being played, what is left of the one
## before goes first, so the track starts calm.
func _play() -> void:
	if not _naspeler.is_running():
		ctx.bus.emit(&"match.reset", {})
	_begin_track()


func _begin_track() -> void:
	_music.play(_track)
	if _hand:
		_drive()


func _stop() -> void:
	_break_off()
	_music.stop()


func _finish(won: bool) -> void:
	_naspeler.stop()
	_show_match()
	_music.finish(won)


func _drive() -> void:
	_music.set_progress(_progress.value)
	_music.set_pressure(_pressure.value)
	_music.set_rest(_rest.value)


## How loosely the players play, from a machine to twice as loose as the track
## means it. It is no number of the match, so the hand has it all the time.
func _set_looseness(value: float) -> void:
	_music.human = value
	(%SpeelhandGetal as Label).text = _percent(value)


## How fast a made-up match is played. Its clock to the flood runs as fast.
func _set_speed(speed: float) -> void:
	_speed = speed
	_naspeler.speed = speed


## By hand the sliders move the music, from where they stand; otherwise they
## show what the music makes of the match. A made-up match cannot go on while
## the hand has them.
func _set_hand(on: bool) -> void:
	_hand = on
	_music.set_manual(on)
	(%Hand as Button).set_pressed_no_signal(on)
	(%Volgen as Button).set_pressed_no_signal(not on)
	for slider: Schuif in [_progress, _pressure, _rest]:
		slider.editable = on
		slider.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
		slider.queue_redraw()
	if on:
		_break_off()


func _start_match(wedstrijd: Schijnwedstrijd) -> void:
	_set_hand(false)
	_naspeler.start(wedstrijd)
	_begin_track()
	_show_match()


## Ends the match that is being played, and what it left behind with it.
func _break_off() -> void:
	if _naspeler.is_running():
		_naspeler.stop()
		ctx.bus.emit(&"match.reset", {})
	_show_match()


## Where the match stands that the music heard of, for the event buttons:
## pressed in turn, Vloed and Eb walk through a whole match.
func _match_now() -> Dictionary:
	var inputs: Dictionary = _music.state()["inputs"]
	var over: bool = inputs["phase"] == Naspeler.GEWONNEN or inputs["phase"] == Naspeler.VERLOREN
	var of := int(inputs["of"]) if int(inputs["of"]) > 0 else event_waves
	return {"phase": inputs["phase"], "wave": 1 if over else clampi(int(inputs["wave"]), 1, of), "of": of}


func _send_flood() -> void:
	var at := _match_now()
	ctx.bus.emit(&"waves.phase", {"phase": Naspeler.VLOED, "wave": at["wave"], "of": at["of"], "seconds": 0.0})


func _send_ebb() -> void:
	var at := _match_now()
	var wave := int(at["wave"]) + (1 if at["phase"] == Naspeler.VLOED else 0)
	ctx.bus.emit(&"waves.phase", {"phase": Naspeler.EB, "wave": mini(wave, int(at["of"])), "of": at["of"], "seconds": 0.0})


func _audition(midi: int) -> void:
	if _instrument != &"":
		_music.audition(_instrument, midi, audition_velocity, audition_seconds)


# --- the other sides ---------------------------------------------------------

## Between the sheet with everything on it and the side that talks.
func _turn_to_babble(to_babble: bool) -> void:
	if to_babble:
		(%NaarPartituur as Button).button_pressed = false
	(%Kolommen as Control).visible = not to_babble
	if to_babble:
		_babble.open()
	else:
		_babble.shut()


## The babble side asks for a track, which is then the one of this sheet too.
func _play_under(id: StringName) -> void:
	for index in _tracks.size():
		if _tracks[index]["id"] == id:
			(%Stukken.get_child(index) as Button).button_pressed = true
	_choose_track(id)
	_play()


## Between the sheet with everything on it and the score.
func _turn_over(to_score: bool) -> void:
	if to_score:
		(%NaarBabbel as Button).button_pressed = false
	(%Links as Control).visible = not to_score
	for panel: Control in (%Muziekpapier as Control).get_parent().get_children():
		if panel != %Muziekpapier and not panel.is_ancestor_of(_progress):
			panel.visible = not to_score
	(%Muziekpapier as Control).visible = to_score
	(%RijSpeelhand as Control).visible = not to_score
	(%Rijen as BoxContainer).vertical = not to_score
	(%Rijen as BoxContainer).add_theme_constant_override(&"separation", row_gap if to_score else 2)


func _on_bar(now: Dictionary) -> void:
	_score.begin_bar(now, _music.score())


# --- the lists ---------------------------------------------------------------

func _choice(text: String, group: ButtonGroup, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = CHOICE
	button.toggle_mode = true
	button.button_group = group
	button.pressed.connect(action)
	return button


func _clear(list: Container) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


func _list_tracks() -> void:
	_tracks = _music.track_list() if _music != null else []
	var list := %Stukken as Container
	_clear(list)
	var group := ButtonGroup.new()
	for track: Dictionary in _tracks:
		var button := _choice(str(track["title"]) if str(track["title"]) != "" else str(track["id"]),
				group, _choose_track.bind(track["id"]))
		button.tooltip_text = str(track["note"])
		list.add_child(button)
	if not _tracks.is_empty():
		(list.get_child(0) as Button).button_pressed = true
		_choose_track(_tracks[0]["id"])


func _choose_track(id: StringName) -> void:
	_track = id


func _list_matches() -> void:
	_clear(_match_list)
	for wedstrijd: Schijnwedstrijd in matches:
		var button := _choice(wedstrijd.label, null, _start_match.bind(wedstrijd))
		button.tooltip_text = wedstrijd.note
		_match_list.add_child(button)


func _list_instruments(instruments: Array) -> void:
	_instruments = instruments
	for instrument: Dictionary in instruments:
		_score.names[instrument["id"]] = instrument["label"]
	_clear(_instrument_list)
	_keys.disabled = instruments.is_empty()
	(%InstrumentenUitleg as Label).text = no_instruments_text if instruments.is_empty() else ""
	_instrument = &""
	var group := ButtonGroup.new()
	for instrument: Dictionary in instruments:
		var button := _choice(str(instrument["label"]), group, func() -> void:
			_audition(_choose_instrument(instrument)))
		_instrument_list.add_child(button)
	if not instruments.is_empty():
		_choose_instrument(instruments[0])
		(_instrument_list.get_child(0) as Button).set_pressed_no_signal(true)


## Takes the instrument to the keys and lays them round the note it is at home
## on, which it returns: middle C for most, far lower for a kick.
func _choose_instrument(instrument: Dictionary) -> int:
	_instrument = instrument["id"]
	var home := int(instrument.get("note", audition_note))
	_keys.first_note = clampi((home / 12 - 1) * 12, 0, 96)
	return home


func _list_parts(parts: Array) -> void:
	_clear(_part_list)
	for part: Dictionary in parts:
		var button := part_button.instantiate() as Partijknop
		button.text = str(part["label"])
		button.tooltip_text = "%s (%s)  ·  Aan/uit" % [part["label"], part["instrument"]]
		button.pressed.connect(func() -> void: _music.mute_part(int(part["index"]), not button.silenced))
		_part_list.add_child(button)


# --- what the music does -----------------------------------------------------

func _show(now: Dictionary) -> void:
	var playing: bool = now["playing"]
	_progress.divisions = int(now.get("acts", 0))
	# What the music follows: the lull of the match, or the hand on the slider.
	var lull := _rest.value if _hand else float(now["inputs"]["rest"])
	if not _hand:
		_progress.value = float(now.get("progress", 0.0))
		_pressure.value = float(now.get("pressure", 0.0))
		_rest.value = lull
	(%VoortgangGetal as Label).text = _percent(float(now.get("progress", 0.0)))
	(%DrukGetal as Label).text = _percent(float(now.get("pressure", 0.0)))
	(%RustGetal as Label).text = _percent(lull)

	(%Bericht as Label).text = "   ·   ".join(now["lyrics"])
	var heading := silent_text
	if playing and now["ending"]:
		heading = ending_text
	elif playing and now["lingering"]:
		heading = "%s: %s" % [after_text, now["act_label"]]
	elif playing:
		heading = "Bedrijf %d van %d: %s" % [now["act"], now["acts"], now["act_label"]]
		if now["run_up"]:
			heading += " · " + run_up_text
		elif now["resting"]:
			heading += " · " + lull_text
	(%Bedrijf as Label).text = heading
	_beats.beats = clampi(int(now.get("beats", 4)), 1, 12)
	_beats.beat = int(now["beat"]) if playing else 0
	(%Zin as Label).text = str(now["phrase"]) if playing else NOTHING
	(%Maat as Label).text = "%d van %d" % [now["bar"], now["bars"]] if playing else NOTHING
	(%Tempo as Label).text = "%d bpm" % roundi(float(now["tempo"])) if playing else NOTHING
	(%Toonsoort as Label).text = "%s %s" % [now["key"], str(now["scale"]).replace("_", " ")] if playing else NOTHING
	(%Akkoord as Label).text = str(now["chord"]) if playing else NOTHING
	var force := float(now["force"]) if playing else 0.0
	var madness := float(now["madness"]) if playing else 0.0
	(%Kracht as ProgressBar).value = force
	(%KrachtGetal as Label).text = _percent(force)
	(%Waan as ProgressBar).value = madness
	(%WaanGetal as Label).text = _percent(madness)

	_show_parts(now.get("parts", []), playing)
	var instruments: Array = _music.instruments()
	if instruments != _instruments:
		_list_instruments(instruments)
	(%Verloop as ProgressBar).value = _naspeler.place()
	_show_inputs(now["inputs"])


func _show_parts(parts: Array, playing: bool) -> void:
	var names := PackedStringArray()
	for part: Dictionary in parts:
		names.append("%s:%s" % [part["label"], part["instrument"]])
	if names != _part_names:
		_part_names = names
		_list_parts(parts)
	for index in parts.size():
		var part: Dictionary = parts[index]
		var button := _part_list.get_child(index) as Partijknop
		# While it plays, only the parts of this act (or of this ending).
		button.visible = not playing or bool(part.get("here", true))
		button.playing = playing and part["on"]
		button.level = float(part["level"])
		button.silenced = part["muted"]


func _show_inputs(inputs: Dictionary) -> void:
	var text := no_match_text
	if int(inputs["of"]) > 0:
		var phase: String = phase_names.get(inputs["phase"], str(inputs["phase"]))
		if float(inputs["flood_in"]) >= 0.0:
			phase += ", vloed over %d s" % ceili(float(inputs["flood_in"]))
		text = "Golf %d van %d, %s · %s · %s verloren" % [inputs["wave"], inputs["of"], phase,
				"1 geest" if int(inputs["alive"]) == 1 else "%d geesten" % inputs["alive"],
				_percent(float(inputs["lost_share"]))]
	(%Stand as Label).text = text


func _show_match() -> void:
	var at := matches.find(_naspeler.running())
	for index in _match_list.get_child_count():
		(_match_list.get_child(index) as Button).set_pressed_no_signal(index == at)
	(%Afbreken as Button).disabled = at == -1


func _percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)
