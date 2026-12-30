extends Node
## The orchestra: the instruments of a track as voices of the sound engine,
## and the clock everything is played by. This is the only file that knows
## the engine, barelymusician (addons/barelymusician, MIT); to try another
## one, write this file again and keep its functions.
##
## The clock ticks TICKS times a beat. A tick comes from the engine at the
## exact sample it falls on, a little ahead of when it is heard (`lookahead`),
## so a note asked for inside `ticked` starts on that sample however the
## frames of the game fall, or a share of a tick later when it asks for that: a
## player is not on the grid. A note asked for anywhere else starts at once,
## which is good enough for a key pressed in the music room and not for
## music.
##
## Speech (babbel.gd) has a clock of its own, talk(): it counts seconds
## whatever the tempo of the music does, and neither clock knows of the other.
## Its instruments are guests, hire(): they stay when the track changes and do
## not give way with the music (give_way).
##
## Where nobody listens (open() with `unheard`) the sound card's clock means
## nothing. There the engine makes its sound on the clock of the game, a frame's
## worth every frame: a minute of music takes as long as it takes to make, and
## goes the same every time.
##
## The engine is one for the whole program and plays through one player it
## hangs on the root, BarelyAudioPlayer. Nothing here names the engine's
## classes as types, so the game runs without the addon: available() says
## whether it is there.

## Ticks in a beat: fine enough for a rolled chord, and it divides by 2 and 3.
const TICKS := 96
## Steps in a tick, for a note that begins between two: 1.5 ms at 105 beats a minute.
const FINE := 4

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

## Seconds between two steps of the clock of speech. The engine glides from
## one number to the next in about as long, so a mouth moves without a jump.
const TALK_STEP := 0.008

const ENGINE_NODE := ^"/root/BarelyAudioPlayer"

## The clock: `index` counts from 0 at start().
signal ticked(index: int)
## The clock of speech: seconds since talk(), a TALK_STEP further every time.
signal talked(seconds: float)

var _engine: Object
var _voices: Dictionary = {}     # id -> the engine's instrument node
var _klanken: Dictionary = {}    # id -> Klank
var _held: Dictionary = {}       # id -> {Klank property -> value} set by set_value
var _clock: Node
var _beat: Resource
var _tick := 0
var _step := 0                   # of the FINE in the tick that is now
var _soon: Array[Array] = []     # notes for later in this tick: [step, voice, pitch, velocity]
var _between: Dictionary = {}    # id -> {MIDI note halfway between two samples -> true}
var _guests: Dictionary = {}     # name -> the engine's instrument node
var _talk_clock: Node
var _talk_beat: Resource
var _talk_steps := 0
var _talking := false
var _lookahead := 0.0
var _way := 1.0                  # how loud the music may be now, 0..1
var _room := 1.0                 # and of that what has a tone, while a voice sings
var _bus: StringName = &"Master"
var _volume_db := 0.0
var _routed := false
var _source: AudioStreamPlayback   # what the engine plays through, when we draw the sound out of it
var _owed := 0.0                   # samples that were due and not drawn yet
var _warned: Dictionary = {}
## The unpacked samples of banks, by path: those of the instruments of now, those
## of keep(), and those that _slices was asked for since.
var _unpacked: Dictionary[String, Array] = {}
var _at_work: Dictionary[String, Array] = {}   # path -> [task, where its samples come]
var _kept: Dictionary[String, bool] = {}


## Whether the engine's addon is loaded on this machine.
static func available() -> bool:
	return ClassDB.class_exists(&"BarelyInstrument") and Engine.has_singleton(&"BarelyEngine")


## Takes the engine. False, and nothing was made, when the addon is missing.
func open(bus: StringName, volume_db: float, lookahead: float, unheard := false) -> bool:
	if not available():
		return false
	if unheard:
		get_tree().root.child_entered_tree.connect(_take_from_player)
		_source = (ClassDB.instantiate(&"BarelyAudioStream") as AudioStream).instantiate_playback()
		_source.start()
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
	_beat.set(&"duration", 0.5 / (TICKS * FINE))
	_clock.set(&"looping", true)
	_clock.set(&"loop_length", 1.0 / (TICKS * FINE))
	_clock.set(&"tasks", [_beat])
	_beat.connect(&"task_begin", _on_step)
	_lookahead = lookahead
	_talk_clock = ClassDB.instantiate(&"BarelyPerformer")
	_talk_clock.name = "Spreekklok"
	add_child(_talk_clock)
	_talk_beat = ClassDB.instantiate(&"BarelyTaskResource")
	_talk_beat.set(&"position", 0.0)
	_talk_beat.set(&"duration", 0.5 * TALK_STEP)
	_talk_clock.set(&"looping", true)
	_talk_clock.set(&"loop_length", TALK_STEP)
	_talk_clock.set(&"tasks", [_talk_beat])
	_talk_beat.connect(&"task_begin", _on_talk_step)
	set_process(true)
	return true


func close() -> void:
	stop()
	hush()
	for guest: StringName in _guests.keys():
		dismiss(guest)
	if _talk_beat != null and _talk_beat.is_connected(&"task_begin", _on_talk_step):
		_talk_beat.disconnect(&"task_begin", _on_talk_step)
	_talk_beat = null
	if _talk_clock != null:
		_talk_clock.queue_free()
		_talk_clock = null
	if _beat != null and _beat.is_connected(&"task_begin", _on_step):
		_beat.disconnect(&"task_begin", _on_step)
	_beat = null
	_kept.clear()
	for path: String in _at_work.keys():
		_samples(path)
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
	_soon.clear()
	_between.clear()
	_unpack_all(klanken)
	if _engine == null:
		return
	for klank: Klank in klanken:
		if klank == null or klank.id == &"":
			continue
		if _voices.has(klank.id):
			_warn("two instruments are called '%s'; the second is left out" % klank.id)
			continue
		_voices[klank.id] = _make(klank, str(klank.id))
		_klanken[klank.id] = klank
		_held[klank.id] = {}
		_between[klank.id] = _halfway(klank.roots)
	refresh()


func _make(klank: Klank, called: String) -> Node:
	var voice: Node = ClassDB.instantiate(&"BarelyInstrument")
	voice.name = called
	add_child(voice)
	voice.set(&"slices", _slices(klank))
	return voice


## Every number of an instrument of the track goes through here, so that it
## gives way whatever its Klank, the controls or a bar line say.
func _put(id: StringName, property: StringName, value: Variant) -> void:
	if property == &"gain":
		# The engine squares a gain: half as loud is a root of that. What is struck
		# keeps its place beside a singer; what has a tone makes room.
		var struck: bool = (_klanken[id] as Klank).sample_mode == Klank.Wijze.EENMAAL
		value = float(value) * sqrt(_way * (1.0 if struck else _room))
	(_voices[id] as Node).set(VOICE_NAMES[property], value)


func has_instrument(id: StringName) -> bool:
	return _voices.has(id)


## Reads every instrument's numbers again, so a change made in the editor is
## heard. A number that set_value holds stays as it was set.
func refresh() -> void:
	for id: StringName in _voices:
		var klank: Klank = _klanken[id]
		var held: Dictionary = _held[id]
		for property: StringName in VOICE_NAMES:
			if not held.has(property):
				_put(id, property, klank.get(property))


## Moves one number of an instrument away from what its Klank says, until
## release_value gives it back.
func set_value(id: StringName, property: StringName, value: float) -> void:
	if not _voices.has(id) or not VOICE_NAMES.has(property):
		return
	_held[id][property] = value
	_put(id, property, value)


func release_value(id: StringName, property: StringName) -> void:
	if not _voices.has(id) or not (_held[id] as Dictionary).has(property):
		return
	(_held[id] as Dictionary).erase(property)
	_put(id, property, (_klanken[id] as Klank).get(property))


## One of the engine's own effects; see ENGINE_REST for the names.
func set_engine(parameter: StringName, value: float) -> void:
	if _engine != null and ENGINE_REST.has(parameter):
		_engine.set(parameter, value)


func set_tempo(bpm: float) -> void:
	if _engine != null:
		_engine.set(&"speed", maxf(bpm, 1.0) / 60.0)
		_keep_talk_time()


func set_volume_db(volume_db: float) -> void:
	_volume_db = volume_db
	_routed = false


## A note of `velocity` 0..1. A MIDI note may lie between two keys. The same
## note of one instrument cannot sound twice: stop it first. Inside `ticked` it
## may ask to begin `late`, a share of a tick.
func note_on(id: StringName, midi: float, velocity: float, late: float = 0.0) -> void:
	var voice: Node = _voices.get(id, _guests.get(id))
	if voice == null:
		return
	var step := mini(roundi(late * FINE), FINE - 1)
	if step > 0:
		_soon.append([step, voice, _pitch(_leaning(id, midi)), clampf(velocity, 0.0, 1.0)])
	else:
		voice.call(&"set_note_on", _pitch(_leaning(id, midi)), clampf(velocity, 0.0, 1.0))


func note_off(id: StringName, midi: float) -> void:
	var voice: Node = _voices.get(id, _guests.get(id))
	if voice != null:
		voice.call(&"set_note_off", _pitch(_leaning(id, midi)))


## The engine plays a note with the sample nearest to it. Halfway between two, a
## player a hair above or below the pitch would change samples from note to
## note: there the note always leans down, by as much.
func _leaning(id: StringName, midi: float) -> float:
	var key := roundi(midi)
	return key - absf(midi - key) if _between.has(id) and _between[id].has(key) else midi


static func _halfway(roots: PackedInt32Array) -> Dictionary:
	var out := {}
	var sorted := roots.duplicate()
	sorted.sort()
	for i in range(1, sorted.size()):
		if (sorted[i] + sorted[i - 1]) % 2 == 0:
			out[(sorted[i] + sorted[i - 1]) / 2] = true
	return out


func all_off() -> void:
	_soon.clear()
	for voice: Node in _voices.values():
		voice.call(&"set_all_notes_off")


## Starts the clock at tick 0.
func start() -> void:
	if _clock == null:
		return
	_tick = 0
	_step = 0
	_soon.clear()
	_clock.set(&"position", 0.0)
	_clock.call(&"start")


func stop() -> void:
	if _clock != null:
		_clock.call(&"stop")
	all_off()


# --- speech ------------------------------------------------------------------

## Starts the clock of speech at 0. Its first step comes with the next notes.
func talk() -> void:
	_talk_steps = 0
	_talking = true
	if _talk_clock != null:
		_keep_talk_time()
		_talk_clock.set(&"position", 0.0)
		_talk_clock.call(&"start")


func hush() -> void:
	_talking = false
	if _talk_clock != null:
		_talk_clock.call(&"stop")


func is_talking() -> bool:
	return _talking


## Seconds between the step now written and the one now heard.
func ahead() -> float:
	return _lookahead


## A clock of the engine runs in beats of the music. This one runs as much
## slower as those go faster, from the very moment the tempo changes.
func _keep_talk_time() -> void:
	if _talk_clock != null:
		_talk_clock.set(&"speed", 1.0 / maxf(float(_engine.get(&"speed")), 0.001))


func _on_talk_step() -> void:
	if not _talking:
		return
	var seconds := _talk_steps * TALK_STEP
	_talk_steps += 1
	talked.emit(seconds)


## An instrument beside those of the track, until dismiss(). False when there
## is nothing to play it on.
func hire(guest: StringName, klank: Klank) -> bool:
	if _engine == null or klank == null:
		return false
	dismiss(guest)
	var voice := _make(klank, "Gast %d" % (_guests.size() + 1))
	for property: StringName in VOICE_NAMES:
		voice.set(VOICE_NAMES[property], klank.get(property))
	_guests[guest] = voice
	return true


func dismiss(guest: StringName) -> void:
	var voice: Node = _guests.get(guest)
	if voice != null:
		voice.call(&"set_all_notes_off")
		voice.queue_free()
		_guests.erase(guest)


## A number of a guest, by its name in Klank.
func set_guest(guest: StringName, property: StringName, value: Variant) -> void:
	var voice: Node = _guests.get(guest)
	if voice != null:
		voice.set(VOICE_NAMES[property], value)


## Gives a guest a sound of its own instead of the samples of its instrument: it
## plays that as it is at MIDI note 60. What the guest played before stops.
func give_guest(guest: StringName, sound: AudioStreamWAV) -> void:
	var voice: Node = _guests.get(guest)
	if voice != null:
		var slice: Resource = ClassDB.instantiate(&"BarelySliceResource")
		slice.set(&"stream", sound)
		slice.set(&"root_pitch", 0.0)
		voice.set(&"slices", [slice])


## The sample of an instrument nearest to a note: [the sound, its MIDI note].
## Empty when the instrument has no samples.
func sample_near(klank: Klank, midi: float) -> Array:
	if klank == null or not klank.sampled():
		return []
	var streams: Array[AudioStreamWAV] = klank.samples if not klank.samples.is_empty() else _samples(klank.bank)
	var best := -1
	for i in mini(streams.size(), klank.roots.size()):
		if streams[i] != null and streams[i].format == AudioStreamWAV.FORMAT_16_BITS and not streams[i].stereo \
				and (best < 0 or absf(klank.roots[i] - midi) < absf(klank.roots[best] - midi)):
			best = i
	return [streams[best], float(klank.roots[best])] if best >= 0 else []


## How loud the music may be, 0..1 of its own level.
func accompaniment_level() -> float:
	return _way


func give_way(share: float) -> void:
	if is_equal_approx(share, _way):
		return
	_way = clampf(share, 0.0, 1.0)
	_level()


## How loud what has a tone may be beside a voice of the score, 0..1.
func make_room(share: float) -> void:
	if is_equal_approx(share, _room):
		return
	_room = clampf(share, 0.0, 1.0)
	_level()


func _level() -> void:
	for id: StringName in _voices:
		_put(id, &"gain", (_held[id] as Dictionary).get(&"gain", (_klanken[id] as Klank).gain))


func _on_step() -> void:
	if _step == 0:
		_on_beat()
	elif not _soon.is_empty():
		for note: Array in _soon:
			if note[0] == _step:
				(note[1] as Node).call(&"set_note_on", note[2], note[3])
		if _step == FINE - 1:
			_soon.clear()
	_step = (_step + 1) % FINE


func _on_beat() -> void:
	var index := _tick
	_tick += 1
	ticked.emit(index)


## The engine hangs its player on the root a frame after it is first asked
## for anything; until it is there, there is nothing to send to a bus.
func _process(delta: float) -> void:
	if _source != null:
		_owed += delta * AudioServer.get_mix_rate()
		_source.mix_audio(1.0, int(_owed))
		_owed -= int(_owed)
	if _routed or _engine == null:
		return
	var player := get_node_or_null(ENGINE_NODE) as AudioStreamPlayer
	if player == null:
		return
	if AudioServer.get_bus_index(_bus) != -1:
		player.bus = _bus
	player.volume_db = _volume_db
	_routed = true


## The player of the engine must not draw the sound too, from the thread of the
## sound card: without a stream it has nothing to play.
func _take_from_player(node: Node) -> void:
	if get_tree().root.get_path_to(node) == NodePath(String(ENGINE_NODE).trim_prefix("/root/")):
		(node as AudioStreamPlayer).stream = null
		get_tree().root.child_entered_tree.disconnect(_take_from_player)


## The engine counts in octaves from middle C.
static func _pitch(midi: float) -> float:
	return (midi - 60.0) / 12.0


## What the engine plays of an instrument: a slice for every sample, its own .wav
## files or else those of its bank. A sample it cannot use is left out, with a warning.
func _slices(klank: Klank) -> Array:
	var streams: Array[AudioStreamWAV] = klank.samples
	if streams.is_empty() and klank.bank != "":
		streams = _samples(klank.bank)
		if streams.is_empty():
			_warn("%s: no samples in %s, so it is silent; it is missing or broken" % [klank.id, klank.bank])
			return []
	var out: Array = []
	for i in streams.size():
		var stream := streams[i]
		if stream == null:
			continue
		if stream.stereo or stream.format != AudioStreamWAV.FORMAT_16_BITS:
			_warn("%s: a sample is not mono and 16 bits, as the engine wants it" % klank.id)
			continue
		var slice: Resource = ClassDB.instantiate(&"BarelySliceResource")
		slice.set(&"stream", stream)
		slice.set(&"root_pitch", _pitch(float(klank.roots[i]) if i < klank.roots.size() else 60.0))
		out.append(slice)
	if out.size() < streams.size() or klank.roots.size() != streams.size():
		_warn("%s: %d samples, %d roots, %d usable" % [klank.id, streams.size(), klank.roots.size(), out.size()])
	return out


## Unpacks the samples of these instruments in the background and holds them
## until close(), whatever track plays. For guests: they come in the middle of a
## bar, and nobody may wait for them then.
func keep(klanken: Array) -> void:
	for path in _banks_of(klanken):
		_kept[path] = true
		_begin(path, false)


## Unpacks the banks of these instruments side by side, and forgets the others
## but for those of keep().
func _unpack_all(klanken: Array) -> void:
	var banks := _banks_of(klanken)
	for path: String in _unpacked.keys():
		if not banks.has(path) and not _kept.has(path):
			_unpacked.erase(path)
	if _engine == null:
		return
	for path in banks:
		_begin(path, true)
	for path in banks:
		_samples(path)


static func _banks_of(klanken: Array) -> Array[String]:
	var out: Array[String] = []
	for klank: Klank in klanken:
		if klank != null and klank.samples.is_empty() and klank.bank != "" and not out.has(klank.bank):
			out.append(klank.bank)
	return out


func _begin(path: String, urgent: bool) -> void:
	if _engine == null or _unpacked.has(path) or _at_work.has(path):
		return
	var found: Array[Array] = [[]]
	_at_work[path] = [WorkerThreadPool.add_task(func() -> void: found[0] = unpack(path), urgent, "unpack an instrument"), found]


## The samples of a bank, as soon as they are there.
func _samples(path: String) -> Array[AudioStreamWAV]:
	if _at_work.has(path):
		var job: Array = _at_work[path]
		WorkerThreadPool.wait_for_task_completion(job[0])
		_unpacked[path] = job[1][0]
		_at_work.erase(path)
	elif not _unpacked.has(path):
		_unpacked[path] = unpack(path)
	return _unpacked[path]


## The samples in a bank, low to high. Empty when it is missing or broken.
static func unpack(path: String) -> Array[AudioStreamWAV]:
	var out: Array[AudioStreamWAV] = []
	var press := Kern.make(&"SlarpPress")
	if press == null or not FileAccess.file_exists(path):
		return out
	for i: int in press.open(FileAccess.get_file_as_bytes(path)):
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.data = press.next()
		stream.mix_rate = press.rate()
		out.append(stream)
	return out


func _warn(text: String) -> void:
	if not _warned.has(text):
		_warned[text] = true
		push_warning("[muziek] " + text)
