extends Node
## The orchestra: the instruments of a track as voices of the sound engine,
## and the clock everything is played by. This is the only file that knows
## the engine, barelymusician (addons/barelymusician, MIT); to try another
## one, write this file again and keep its functions.
##
## The clock ticks TICKS times a beat. A tick comes from the engine at the
## exact sample it falls on, a little ahead of when it is heard (`lookahead`),
## so a note asked for inside `ticked` starts on that sample however the
## frames of the game fall. A note asked for anywhere else starts at once,
## which is good enough for a key pressed in the music room and not for
## music.
##
## The engine is one for the whole program and plays through one player it
## hangs on the root, BarelyAudioPlayer. Nothing here names the engine's
## classes as types, so the game runs without the addon: available() says
## whether it is there.

## Ticks in a beat: fine enough for a rolled chord, and it divides by 2 and 3.
const TICKS := 96

## A Klank property and the engine's name for it.
const VOICE_NAMES := {
	&"osc_mix": &"osc_mix", &"osc_mode": &"osc_mode", &"osc_shape": &"osc_shape",
	&"osc_skew": &"osc_skew", &"osc_noise": &"osc_noise_mix", &"osc_tune": &"osc_pitch_shift",
	&"attack": &"attack", &"decay": &"decay", &"sustain": &"sustain", &"release": &"release",
	&"cutoff": &"filter_cutoff", &"resonance": &"filter_resonance", &"tone": &"filter_tone",
	&"distortion": &"distortion_mix", &"drive": &"distortion_drive",
	&"crush_depth": &"crush_depth", &"crush_rate": &"crush_rate",
	&"gain": &"gain", &"pan": &"stereo_pan", &"reverb": &"reverb_send", &"delay": &"delay_send",
	&"pump": &"sidechain_send", &"voices": &"voice_count", &"retrigger": &"retrigger",
	&"tune": &"pitch_shift", &"sample_mode": &"slice_mode",
}

## Where the engine's own effects stand when nothing says otherwise.
const ENGINE_REST := {
	&"gain": 1.0,
	&"reverb_mix": 0.35, &"reverb_room_size": 0.6, &"reverb_damping": 0.4, &"reverb_stereo_width": 1.0,
	&"delay_mix": 0.0, &"delay_time": 0.3, &"delay_feedback": 0.3, &"delay_ping_pong": 0.5,
	&"delay_lpf_cutoff": 0.7, &"delay_hpf_cutoff": 0.15, &"delay_reverb_send": 0.2,
	&"sidechain_mix": 1.0, &"sidechain_ratio": 0.0, &"sidechain_threshold": 0.2,
	&"sidechain_attack": 0.005, &"sidechain_release": 0.18,
	&"comp_mix": 1.0, &"comp_ratio": 0.3, &"comp_threshold": 0.5, &"comp_attack": 0.01, &"comp_release": 0.2,
}

const ENGINE_NODE := ^"/root/BarelyAudioPlayer"

## The clock: `index` counts from 0 at start().
signal ticked(index: int)

var _engine: Object
var _voices: Dictionary = {}     # id -> the engine's instrument node
var _klanken: Dictionary = {}    # id -> Klank
var _held: Dictionary = {}       # id -> {Klank property -> value} set by set_value
var _clock: Node
var _beat: Resource
var _tick := 0
var _bus: StringName = &"Master"
var _volume_db := 0.0
var _routed := false
var _warned: Dictionary = {}


## Whether the engine's addon is loaded on this machine.
static func available() -> bool:
	return ClassDB.class_exists(&"BarelyInstrument") and Engine.has_singleton(&"BarelyEngine")


## Takes the engine. False, and nothing was made, when the addon is missing.
func open(bus: StringName, volume_db: float, lookahead: float) -> bool:
	if not available():
		return false
	_engine = Engine.get_singleton(&"BarelyEngine")
	_engine.set(&"lookahead", lookahead)
	_bus = bus
	_volume_db = volume_db
	for parameter: StringName in ENGINE_REST:
		_engine.set(parameter, ENGINE_REST[parameter])
	_clock = ClassDB.instantiate(&"BarelyPerformer")
	_clock.name = "Klok"
	add_child(_clock)
	_beat = ClassDB.instantiate(&"BarelyTaskResource")
	_beat.set(&"position", 0.0)
	_beat.set(&"duration", 0.5 / TICKS)
	_clock.set(&"looping", true)
	_clock.set(&"loop_length", 1.0 / TICKS)
	_clock.set(&"tasks", [_beat])
	_beat.connect(&"task_begin", _on_beat)
	set_process(true)
	return true


func close() -> void:
	stop()
	if _beat != null and _beat.is_connected(&"task_begin", _on_beat):
		_beat.disconnect(&"task_begin", _on_beat)
	_beat = null
	set_instruments([])
	if _clock != null:
		_clock.queue_free()
		_clock = null
	_engine = null


func is_open() -> bool:
	return _engine != null


## The instruments to play with from now on; the ones before them go.
func set_instruments(klanken: Array) -> void:
	for voice: Node in _voices.values():
		voice.call(&"set_all_notes_off")
		voice.queue_free()
	_voices.clear()
	_klanken.clear()
	_held.clear()
	if _engine == null:
		return
	for klank: Klank in klanken:
		if klank == null or klank.id == &"":
			continue
		if _voices.has(klank.id):
			_warn("two instruments are called '%s'; the second is left out" % klank.id)
			continue
		var voice: Node = ClassDB.instantiate(&"BarelyInstrument")
		voice.name = str(klank.id)
		add_child(voice)
		voice.set(&"slices", _slices(klank))
		_voices[klank.id] = voice
		_klanken[klank.id] = klank
		_held[klank.id] = {}
	refresh()


func has_instrument(id: StringName) -> bool:
	return _voices.has(id)


## Reads every instrument's numbers again, so a change made in the editor is
## heard. A number that set_value holds stays as it was set.
func refresh() -> void:
	for id: StringName in _voices:
		var voice: Node = _voices[id]
		var klank: Klank = _klanken[id]
		var held: Dictionary = _held[id]
		for property: StringName in VOICE_NAMES:
			if not held.has(property):
				voice.set(VOICE_NAMES[property], klank.get(property))


## Moves one number of an instrument away from what its Klank says, until
## release_value gives it back.
func set_value(id: StringName, property: StringName, value: float) -> void:
	var voice: Node = _voices.get(id)
	if voice == null or not VOICE_NAMES.has(property):
		return
	_held[id][property] = value
	voice.set(VOICE_NAMES[property], value)


func release_value(id: StringName, property: StringName) -> void:
	var voice: Node = _voices.get(id)
	if voice == null or not (_held[id] as Dictionary).has(property):
		return
	(_held[id] as Dictionary).erase(property)
	voice.set(VOICE_NAMES[property], (_klanken[id] as Klank).get(property))


## One of the engine's own effects; see ENGINE_REST for the names.
func set_engine(parameter: StringName, value: float) -> void:
	if _engine != null and ENGINE_REST.has(parameter):
		_engine.set(parameter, value)


func set_tempo(bpm: float) -> void:
	if _engine != null:
		_engine.set(&"speed", maxf(bpm, 1.0) / 60.0)


func set_volume_db(volume_db: float) -> void:
	_volume_db = volume_db
	_routed = false


## A note of `velocity` 0..1. A MIDI note may lie between two keys. The same
## note of one instrument cannot sound twice: stop it first.
func note_on(id: StringName, midi: float, velocity: float) -> void:
	var voice: Node = _voices.get(id)
	if voice != null:
		voice.call(&"set_note_on", _pitch(midi), clampf(velocity, 0.0, 1.0))


func note_off(id: StringName, midi: float) -> void:
	var voice: Node = _voices.get(id)
	if voice != null:
		voice.call(&"set_note_off", _pitch(midi))


func all_off() -> void:
	for voice: Node in _voices.values():
		voice.call(&"set_all_notes_off")


## Starts the clock at tick 0.
func start() -> void:
	if _clock == null:
		return
	_tick = 0
	_clock.set(&"position", 0.0)
	_clock.call(&"start")


func stop() -> void:
	if _clock != null:
		_clock.call(&"stop")
	all_off()


func _on_beat() -> void:
	var index := _tick
	_tick += 1
	ticked.emit(index)


## The engine hangs its player on the root a frame after it is first asked
## for anything; until it is there, there is nothing to send to a bus.
func _process(_delta: float) -> void:
	if _routed or _engine == null:
		return
	var player := get_node_or_null(ENGINE_NODE) as AudioStreamPlayer
	if player == null:
		return
	if AudioServer.get_bus_index(_bus) != -1:
		player.bus = _bus
	player.volume_db = _volume_db
	_routed = true


## The engine counts in octaves from middle C.
static func _pitch(midi: float) -> float:
	return (midi - 60.0) / 12.0


func _slices(klank: Klank) -> Array:
	var out: Array = []
	for i in klank.samples.size():
		var stream := klank.samples[i]
		if stream == null:
			continue
		if stream.stereo:
			_warn("%s: a sample is stereo; the engine wants mono" % klank.id)
			continue
		var slice: Resource = ClassDB.instantiate(&"BarelySliceResource")
		slice.set(&"stream", stream)
		slice.set(&"root_pitch", _pitch(float(klank.roots[i]) if i < klank.roots.size() else 60.0))
		out.append(slice)
	if out.size() < klank.samples.size() or klank.roots.size() != klank.samples.size():
		_warn("%s: %d samples, %d roots, %d usable" % [klank.id, klank.samples.size(), klank.roots.size(), out.size()])
	return out


func _warn(text: String) -> void:
	if not _warned.has(text):
		_warned[text] = true
		push_warning("[muziek] " + text)
