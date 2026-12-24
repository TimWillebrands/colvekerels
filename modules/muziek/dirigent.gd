extends RefCounted
## The conductor: plays a track (a Stuk) on the orchestra, a bar at a time,
## and bends it to two numbers that whoever owns it keeps up to date:
##
##   progress  0..1  how far the match is. It picks the act.
##   pressure  0..1  how hard it goes right now. It picks, within the act,
##                   how full the playing is (force) and how much of the
##                   machine has got in (madness).
##
## At every bar line it decides where the music is (act, phrase, bar), reads
## the two numbers, and writes that bar: for every part whose window the
## moment falls in, the notes of its pattern over the bar's chords. So a
## change in the game is heard at the next bar, an act changes at the next
## place a phrase may be left, and what plays always fits what the others
## play.
##
## The same track, seed and inputs give the same notes.

const Harmonie = preload("res://modules/muziek/harmonie.gd")
const Orkest = preload("res://modules/muziek/orkest.gd")
const Patroon = preload("res://modules/muziek/patroon.gd")

const TICKS := Orkest.TICKS
## A part that plays keeps playing this far outside its window, so it does
## not flicker when the game hovers at its edge.
const STICK := 0.03
## A part that fades is never softer than this share of itself.
const FADE_FLOOR := 0.35
const ACCENT := 1.3
const GHOST := 0.55

## At every bar line, with state().
signal bar_started(state: Dictionary)
## An ending has played out and the last note has stopped.
signal ended

var progress := 0.0
var pressure := 0.0
## An act change may cut a phrase short at a bar that divides by this.
var leave_every := 4

var _stuk: Stuk
var _orkest: Orkest
var _playing := false
var _composing := false

# where the music is
var _act := 0
var _zin: Zin
var _bar := 0          # the bar of the phrase that plays now
var _next_bar := 0     # the bar of the phrase to write at the next bar line
var _bars := 0         # bars written since the start
var _rounds: Dictionary = {}   # Zin -> how often it has begun, minus one
var _order_at := 0
var _ending: Zin               # asked for, not begun yet
var _finishing := false        # the ending plays
var _halt_at_bar := false      # stop at the next bar line (no ending to play)

# the bar that plays now
var _bar_tick := 0
var _bar_ticks := TICKS * 4
var _next_bar_tick := 0
var _tick := 0
var _tempo := 105.0
var _key := 0
var _scale: Array = Harmonie.MAJOR
var _chords: Array = []
var _axes := PackedFloat32Array([0.0, 0.0, 0.0])  # by Partij.As

# the parts
var _part_on: Array[bool] = []
var _part_level := PackedFloat32Array()
var _muted: Dictionary = {}    # index of a part -> true

# notes on their way
var _events: Dictionary = {}    # tick -> Array of [on, voice, midi, velocity, serial]
var _ringing: Dictionary = {}   # voice * 256 + midi -> serial
var _serial := 0
var _voice_ids: Array[StringName] = []
var _stings: Array[StringName] = []
var _held: Dictionary = {}      # control -> true while it holds its number
var _rng := RandomNumberGenerator.new()

static var _words: Dictionary = {}  # word -> what it says


func is_playing() -> bool:
	return _playing


func track() -> Stuk:
	return _stuk


## Begins a track from its first bar, in the act `progress` points at.
func start(stuk: Stuk, orkest: Orkest) -> void:
	stop()
	if stuk == null or orkest == null or not orkest.is_open() or stuk.acts.is_empty():
		return
	_stuk = stuk
	_orkest = orkest
	_orkest.set_instruments(stuk.instruments)
	_voice_ids.clear()
	for klank: Klank in stuk.instruments:
		if klank != null:
			_voice_ids.append(klank.id)
	for parameter: StringName in Orkest.ENGINE_REST:
		_set_engine(parameter, float(stuk.engine.get(parameter, Orkest.ENGINE_REST[parameter])))
	if stuk.engine.has(&"delay_beats"):
		_set_engine(&"delay_beats", float(stuk.engine[&"delay_beats"]))
	_part_on.resize(stuk.parts.size())
	_part_on.fill(false)
	_part_level.resize(stuk.parts.size())
	_part_level.fill(0.0)
	_muted.clear()
	_act = _act_for(progress)
	_zin = null
	_bar = 0
	_next_bar = 0
	_bars = 0
	_rounds.clear()
	_order_at = 0
	_ending = null
	_finishing = false
	_halt_at_bar = false
	_events.clear()
	_ringing.clear()
	_stings.clear()
	_held.clear()
	_tick = 0
	_bar_tick = 0
	_next_bar_tick = 0
	_tempo = stuk.acts[_act].tempo
	_orkest.set_tempo(_tempo)
	_orkest.ticked.connect(_on_tick)
	_playing = true
	_composing = true
	_orkest.start()


## Stops at once.
func stop() -> void:
	if _orkest != null and _orkest.ticked.is_connected(_on_tick):
		_orkest.ticked.disconnect(_on_tick)
	if _playing and _orkest != null:
		_orkest.stop()
	_playing = false
	_composing = false
	_events.clear()
	_ringing.clear()


## Plays the track's ending from the next bar line, once, and then falls
## silent. Without such an ending the music stops at the next bar line.
func finish(won: bool) -> void:
	if not _playing or _finishing or _stuk == null:
		return
	_ending = _stuk.ending_won if won else _stuk.ending_lost
	_halt_at_bar = _ending == null


## Silences one part of the track, by its place in the track's list, until
## it is let go or another track starts.
func mute_part(index: int, muted: bool) -> void:
	if muted:
		_muted[index] = true
	else:
		_muted.erase(index)


## Lays every stinger of that id over the music, from the next beat.
func sting(id: StringName) -> void:
	if _playing and _composing and not _stings.has(id):
		_stings.append(id)


## Where the music is, for whoever shows it.
func state() -> Dictionary:
	var out := {
		"playing": _playing, "track": &"", "title": "", "act": 0, "acts": 0, "act_label": "",
		"phrase": &"", "bar": 0, "bars": 0, "beat": 0, "beats": 4, "tempo": _tempo,
		"key": "", "scale": "", "chord": "", "force": 0.0, "madness": 0.0,
		"pressure": pressure, "progress": progress, "ending": _finishing, "bar_count": _bars,
		"parts": [],
	}
	if _stuk == null:
		return out
	var act: Bedrijf = _stuk.acts[_act]
	out["track"] = _stuk.id
	out["title"] = _stuk.title
	out["act"] = _act + 1
	out["acts"] = _stuk.acts.size()
	out["act_label"] = act.label
	out["phrase"] = _zin.id if _zin != null else &""
	out["bar"] = _bar + 1
	out["bars"] = _zin.bars if _zin != null else 0
	out["beats"] = act.beats
	out["beat"] = mini((_tick - _bar_tick) / TICKS, act.beats - 1) + 1
	out["key"] = act.key
	out["scale"] = act.scale
	out["chord"] = _chord_symbol(float(_tick - _bar_tick) / maxf(_bar_ticks, 1.0))
	out["force"] = _axes[Partij.As.KRACHT]
	out["madness"] = _axes[Partij.As.WAAN]
	var parts: Array = []
	for i in _stuk.parts.size():
		var part := _stuk.parts[i]
		if part != null:
			parts.append({"index": i, "label": part.label, "instrument": part.instrument,
					"on": _part_on[i], "level": _part_level[i], "muted": _muted.has(i),
					"here": _here(part)})
	out["parts"] = parts
	return out


## Everything in a track that would not play as written: a pattern that
## does not parse, a word a part cannot read, an instrument or phrase that
## is not there. Empty when the track is sound.
static func problems(stuk: Stuk) -> PackedStringArray:
	var out := PackedStringArray()
	if stuk == null:
		return PackedStringArray(["no track"])
	var known := {}
	for klank: Klank in stuk.instruments:
		if klank == null or klank.id == &"":
			out.append("an instrument without an id")
		elif known.has(klank.id):
			out.append("two instruments are called '%s'" % klank.id)
		else:
			known[klank.id] = true
			if klank.roots.size() != klank.samples.size():
				out.append("instrument '%s' has %d samples and %d roots" % [klank.id, klank.samples.size(), klank.roots.size()])
			if klank.samples.is_empty() and klank.osc_mix <= 0.0:
				out.append("instrument '%s' has no samples and no oscillator" % klank.id)
	if stuk.acts.is_empty():
		out.append("no acts")
	var lines := {}
	var phrase_ids := {}
	var all_phrases: Array = []
	for a in stuk.acts.size():
		var act := stuk.acts[a]
		if act == null:
			out.append("act %d is empty" % (a + 1))
			continue
		if not Harmonie.SCALES.has(act.scale):
			out.append("act %d: no scale '%s'" % [a + 1, act.scale])
		if act.phrases.is_empty():
			out.append("act %d has no phrases" % (a + 1))
		var here := {}
		for zin: Zin in act.phrases:
			if zin != null:
				here[zin.id] = true
				all_phrases.append(["act %d, phrase '%s'" % [a + 1, zin.id], zin])
		for id: String in act.order:
			if not here.has(StringName(id)):
				out.append("act %d: its order names '%s', which it has no phrase for" % [a + 1, id])
		if act.bridge != null:
			all_phrases.append(["act %d, its bridge" % (a + 1), act.bridge])
	if stuk.ending_won != null:
		all_phrases.append(["the ending for a win", stuk.ending_won])
	if stuk.ending_lost != null:
		all_phrases.append(["the ending for a loss", stuk.ending_lost])
	for found: Array in all_phrases:
		var where: String = found[0]
		var zin: Zin = found[1]
		phrase_ids[zin.id] = true
		_check_pattern(out, where + ", chords", zin.chords)
		for bar in Patroon.bar_count(zin.chords):
			for event: Array in Patroon.events(zin.chords, bar):
				var wrong := Harmonie.problem_in(str(event[2]))
				if wrong != "":
					out.append("%s: %s" % [where, wrong])
		for line: StringName in zin.lines:
			lines[line] = true
			_check_pattern(out, "%s, line '%s'" % [where, line], zin.lines[line])
	for i in stuk.parts.size():
		var part := stuk.parts[i]
		if part == null:
			out.append("part %d is empty" % (i + 1))
			continue
		var where := "part '%s'" % part.label
		if not known.has(part.instrument):
			out.append("%s plays '%s', which is no instrument of the track" % [where, part.instrument])
		if part.line != &"" and not lines.has(part.line):
			out.append("%s plays the line '%s', which no phrase has" % [where, part.line])
		if part.line == &"" and part.patterns.is_empty():
			out.append("%s has nothing to play" % where)
		if not part.patterns.is_empty() and part.thresholds.size() != part.patterns.size() - 1:
			out.append("%s has %d patterns and %d thresholds (one fewer is right)" % [where, part.patterns.size(), part.thresholds.size()])
		for id: String in part.phrases:
			if not phrase_ids.has(StringName(id)):
				out.append("%s plays in phrase '%s', which is not there" % [where, id])
		for act_number: int in part.acts:
			if act_number < 1 or act_number > stuk.acts.size():
				out.append("%s plays in act %d, which is not there" % [where, act_number])
		for text: String in part.patterns:
			_check_pattern(out, where, text)
			_check_words(out, where, text)
		if part.line != &"":
			for found: Array in all_phrases:
				var zin: Zin = found[1]
				if zin.lines.has(part.line):
					_check_words(out, "%s in %s" % [where, found[0]], zin.lines[part.line])
	for control: Sturing in stuk.controls:
		if control == null:
			continue
		if control.instrument == &"":
			if control.parameter != &"delay_beats" and not Orkest.ENGINE_REST.has(control.parameter):
				out.append("a control moves the engine's '%s', which it has not" % control.parameter)
		elif not known.has(control.instrument):
			out.append("a control moves '%s', which is no instrument of the track" % control.instrument)
		elif not Orkest.VOICE_NAMES.has(control.parameter):
			out.append("a control moves '%s' of '%s', which an instrument has not" % [control.parameter, control.instrument])
	for steek: Steek in stuk.stingers:
		if steek == null:
			continue
		var where := "stinger '%s'" % steek.id
		if not known.has(steek.instrument):
			out.append("%s plays '%s', which is no instrument of the track" % [where, steek.instrument])
		_check_pattern(out, where, steek.pattern)
		_check_words(out, where, steek.pattern)
	return out


static func _check_pattern(out: PackedStringArray, where: String, text: String) -> void:
	var wrong := Patroon.error_in(text)
	if wrong != "":
		out.append("%s: %s" % [where, wrong])


static func _check_words(out: PackedStringArray, where: String, text: String) -> void:
	var seen := {}
	for bar in Patroon.bar_count(text):
		for round in 4:
			for event: Array in Patroon.events(text, bar, round):
				var word := str(event[2])
				if not seen.has(word) and _read_word(word).is_empty():
					out.append("%s: cannot read the word '%s'" % [where, word])
				seen[word] = true


# --- the clock ---------------------------------------------------------------

func _on_tick(index: int) -> void:
	_tick = index
	if _composing and index >= _next_bar_tick:
		_begin_bar(index)
	if _composing and (index - _bar_tick) % TICKS == 0:
		_on_beat(index)
	var due: Variant = _events.get(index)
	if due != null:
		_events.erase(index)
		_play(due)
	if not _composing and _playing and _events.is_empty():
		_playing = false
		_orkest.ticked.disconnect(_on_tick)
		_orkest.stop()
		ended.emit()


func _play(due: Array) -> void:
	# What stops goes first, so a note that ends where the same note begins
	# makes room for it.
	for event: Array in due:
		if not event[0]:
			var key := int(event[1]) * 256 + int(event[2])
			if _ringing.get(key) == event[4]:
				_ringing.erase(key)
				_orkest.note_off(_voice_ids[event[1]], float(event[2]))
	for event: Array in due:
		if event[0]:
			var key := int(event[1]) * 256 + int(event[2])
			if _ringing.has(key):
				_orkest.note_off(_voice_ids[event[1]], float(event[2]))
			_ringing[key] = event[4]
			_orkest.note_on(_voice_ids[event[1]], float(event[2]), float(event[3]))


## A note of `ticks` long from `on`; never in the past.
func _schedule(instrument: StringName, midi: int, on: int, ticks: float, velocity: float) -> void:
	var voice := _voice_ids.find(instrument)
	if voice == -1 or midi < 0 or midi > 127 or velocity <= 0.0:
		return
	on = maxi(on, _tick)
	var off := on + maxi(int(round(ticks)), 1)
	_serial += 1
	if not _events.has(on):
		_events[on] = []
	(_events[on] as Array).append([true, voice, midi, velocity, _serial])
	if not _events.has(off):
		_events[off] = []
	(_events[off] as Array).append([false, voice, midi, 0.0, _serial])


# --- the form ----------------------------------------------------------------

func _act_for(at: float) -> int:
	var count := _stuk.acts.size()
	return clampi(int(floor(at * count)), 0, count - 1)


## How far through its act the match is, 0..1.
func _place_in_act() -> float:
	return clampf(progress * _stuk.acts.size() - _act, 0.0, 1.0)


func _begin_bar(tick: int) -> void:
	var leave := _zin == null or _next_bar >= _zin.bars
	if _halt_at_bar:
		_composing = false
		return
	if _ending != null and not _finishing:
		leave = true
	elif not leave and not _finishing and _zin != _stuk.acts[_act].bridge \
			and _act_for(progress) != _act and _next_bar % maxi(leave_every, 1) == 0:
		leave = true
	if leave:
		if _finishing:
			_composing = false
			return
		_next_phrase()
	_bar = _next_bar
	_next_bar += 1

	var act: Bedrijf = _stuk.acts[_act]
	var build := smoothstep(act.build_from, 1.0, _place_in_act()) if act.build_from < 1.0 else 0.0
	_axes[Partij.As.KRACHT] = lerpf(act.force_low, act.force_high, pressure)
	_axes[Partij.As.WAAN] = clampf(lerpf(act.madness_low, act.madness_high, pressure) + act.madness_build * build, 0.0, 1.0)
	_axes[Partij.As.DRUK] = clampf(pressure, 0.0, 1.0)
	_tempo = act.tempo + act.tempo_rise * clampf(pressure, 0.0, 1.0) + act.tempo_build * build
	_orkest.set_tempo(_tempo)
	_key = Harmonie.key(act.key)
	_scale = Harmonie.scale(act.scale)
	_bar_tick = tick
	_bar_ticks = act.beats * TICKS
	_next_bar_tick = tick + _bar_ticks
	var round: int = _rounds.get(_zin, 0)
	_chords = Patroon.events(_zin.chords, _bar, round)
	_rng.seed = hash([_stuk.seed, _bars])
	_orkest.refresh()
	for i in _stuk.parts.size():
		if _stuk.parts[i] != null:
			_write_part(i, _stuk.parts[i], round)
	_bars += 1
	bar_started.emit(state())


func _next_phrase() -> void:
	_next_bar = 0
	if _ending != null:
		_zin = _ending
		_ending = null
		_finishing = true
		_rounds[_zin] = int(_rounds.get(_zin, -1)) + 1
		return
	var target := _act_for(progress)
	if target != _act:
		var bridge: Zin = _stuk.acts[_act].bridge
		if target > _act and bridge != null and _zin != bridge:
			_zin = bridge
			_rounds[_zin] = int(_rounds.get(_zin, -1)) + 1
			return
		_act = target
		_order_at = 0
	_zin = _pick(_stuk.acts[_act])
	_rounds[_zin] = int(_rounds.get(_zin, -1)) + 1


## The next phrase of the act's order that the pressure of this moment
## allows; the act's first when none does.
func _pick(act: Bedrijf) -> Zin:
	var by_id := {}
	var order: Array = []
	for zin: Zin in act.phrases:
		if zin != null:
			by_id[zin.id] = zin
			order.append(zin.id)
	if not act.order.is_empty():
		order.clear()
		for id: String in act.order:
			order.append(StringName(id))
	for i in order.size():
		var zin: Zin = by_id.get(order[(_order_at + i) % order.size()])
		if zin != null and pressure >= zin.pressure_from - 0.001 and pressure <= zin.pressure_to + 0.001:
			_order_at = (_order_at + i + 1) % order.size()
			return zin
	_order_at = 1
	return by_id.values()[0] if not by_id.is_empty() else Zin.new()


# --- the parts ---------------------------------------------------------------

func _wants(part: Partij, on: bool) -> bool:
	if not _belongs(part):
		return false
	var value := _axes[part.axis]
	var slack := STICK if on else 0.0
	return value >= part.from - slack and value <= part.to + slack


## Whether the part may play in this act and phrase at all, whatever the
## axis says. An ending is played only by the parts that name it, in any act.
func _belongs(part: Partij) -> bool:
	if _finishing:
		return part.phrases.has(String(_zin.id))
	return (part.acts.is_empty() or part.acts.has(_act + 1)) \
			and (part.phrases.is_empty() or part.phrases.has(String(_zin.id)))


## Whether the part has anything to play in this act, or in this ending: what
## a sheet shows of the parts while the track plays.
func _here(part: Partij) -> bool:
	if _zin == null or _finishing:
		return _zin != null and part.phrases.has(String(_zin.id))
	if not (part.acts.is_empty() or part.acts.has(_act + 1)):
		return false
	if part.phrases.is_empty():
		return true
	var act: Bedrijf = _stuk.acts[_act]
	for zin in act.phrases:
		if zin != null and part.phrases.has(String(zin.id)):
			return true
	return act.bridge != null and part.phrases.has(String(act.bridge.id))


func _write_part(index: int, part: Partij, round: int) -> void:
	var on := _part_on[index]
	var wanted := _wants(part, on)
	if wanted != on and (_bar % part.enter_every == 0 or not _belongs(part)):
		on = wanted
		_part_on[index] = on
	if not on or _muted.has(index):
		_part_level[index] = 0.0
		return
	var value := _axes[part.axis]
	var level := 1.0
	if part.fade > 0.0:
		if part.from > 0.0:
			level = clampf((value - part.from) / part.fade, 0.0, 1.0)
		if part.to < 1.0:
			level = minf(level, clampf((part.to - value) / part.fade, 0.0, 1.0))
		level = lerpf(FADE_FLOOR, 1.0, level)
	_part_level[index] = level
	var text := ""
	if part.line != &"" and _zin.lines.has(part.line):
		text = _zin.lines[part.line]
	elif not part.patterns.is_empty():
		var pick := 0
		for threshold: float in part.thresholds:
			if value >= threshold:
				pick += 1
		text = part.patterns[mini(pick, part.patterns.size() - 1)]
	if text == "":
		return
	var window := clampf((value - part.from) / maxf(part.to - part.from, 0.001), 0.0, 1.0)
	var velocity := (part.velocity + part.velocity_rise * window) * level
	_write(text, _bar, round, _bar_tick, part.instrument, part.kind, part.octave,
			_key_note(part.note) if part.follow_key else part.note,
			part.chord_notes, part.transpose, velocity, part.length, part.loose, part.roll, part.wander)


## The note nearest to `note` that bears the name of this act's key: where a
## drum with a pitch is struck (follow_key), so it is in tune with the rest.
func _key_note(note: int) -> int:
	var act: Bedrijf = _stuk.acts[_act]
	return note + posmod(Harmonie.key(act.key) - note + 6, 12) - 6


## Writes one bar of a pattern as notes, from `from_tick`.
func _write(text: String, bar: int, round: int, from_tick: int, instrument: StringName, kind: Partij.Soort,
		octave: int, note: int, chord_notes: int, transpose: int, velocity: float, length: float,
		loose_ms: float, roll_ms: float, wander: float) -> void:
	var ticks_per_ms := _tempo / 60.0 * TICKS / 1000.0
	for event: Array in Patroon.events(text, bar, round, _rng):
		var word := _read_word(str(event[2]))
		if word.is_empty():
			continue
		var begin := float(event[0])
		var span := (float(event[1]) - begin) * _bar_ticks
		var chord := _chord_at((float(from_tick - _bar_tick) + begin * _bar_ticks) / _bar_ticks)
		var notes := _notes(kind, word, chord, octave, note, chord_notes)
		var on := from_tick + int(round(begin * _bar_ticks))
		if loose_ms > 0.0:
			on += int(round(_rng.randf_range(-loose_ms, loose_ms) * ticks_per_ms))
		var loud := velocity * float(word["loud"])
		if wander > 0.0:
			loud *= 1.0 + _rng.randf_range(-wander, wander)
		var ticks := span * length * (0.5 if word["short"] else 1.0)
		for i in notes.size():
			_schedule(instrument, int(notes[i]) + transpose, on + int(round(i * roll_ms * ticks_per_ms)), ticks, loud)


func _notes(kind: Partij.Soort, word: Dictionary, chord: Dictionary, octave: int, note: int, chord_notes: int) -> Array:
	var number := int(word["number"])
	var high := octave + int(word["octave"])
	var alter := int(word["alter"])
	match kind:
		Partij.Soort.SLAG:
			return [note + alter + 12 * int(word["octave"])]
		Partij.Soort.VLAK:
			var close := Harmonie.voicing(chord, 12 * (high + 1) + 6, chord_notes)
			if number <= 0:
				return close
			var index := number - 1
			return [int(close[posmod(index, close.size())]) + 12 * int(floor(float(index) / close.size())) + alter]
		Partij.Soort.AKKOORD:
			if word["root"]:
				return [Harmonie.chord_root(chord, high) + alter]
			return [Harmonie.chord_tone(chord, maxi(number, 1), high) + alter]
	if word["root"]:
		return [Harmonie.chord_root(chord, high) + alter]
	return [Harmonie.degree(_key, _scale, number if number != 0 else 1, high, alter)]


## The chord that sounds at a moment of the bar (0..1).
func _chord_at(moment: float) -> Dictionary:
	return Harmonie.chord(_chord_symbol(moment), _key)


func _chord_symbol(moment: float) -> String:
	var symbol := "I"
	for i in _chords.size():
		var event: Array = _chords[i]
		if i == 0 or float(event[0]) <= moment + 0.0001:
			symbol = str(event[2])
	return symbol


## What a word of a pattern says: {"number" (0 for a hit), "alter", "octave",
## "loud", "short", "root"}. Empty for a word that says nothing.
static func _read_word(text: String) -> Dictionary:
	var found: Variant = _words.get(text)
	if found != null:
		return found
	var out := {"number": 0, "alter": 0, "octave": 0, "loud": 1.0, "short": false, "root": false}
	var at := 0
	var ok := true
	while at < text.length() and (text[at] == "#" or (text[at] == "b" and at + 1 < text.length())):
		out["alter"] = int(out["alter"]) + (1 if text[at] == "#" else -1)
		at += 1
	var start := at
	while at < text.length() and text[at].is_valid_int():
		at += 1
	if at > start:
		out["number"] = int(text.substr(start, at - start))
	elif at < text.length() and text[at] in "xXor":
		match text[at]:
			"X":
				out["loud"] = ACCENT
			"o":
				out["loud"] = GHOST
			"r":
				out["root"] = true
		at += 1
	else:
		ok = false
	while ok and at < text.length():
		match text[at]:
			"+":
				out["octave"] = int(out["octave"]) + 1
			"-":
				out["octave"] = int(out["octave"]) - 1
			"!":
				out["loud"] = float(out["loud"]) * ACCENT
			"'":
				out["short"] = true
			_:
				ok = false
		at += 1
	if not ok:
		out = {}
	_words[text] = out
	return out


# --- every beat --------------------------------------------------------------

func _on_beat(tick: int) -> void:
	for control: Sturing in _stuk.controls:
		if control != null:
			_steer(control)
	if _stings.is_empty():
		return
	for id: StringName in _stings:
		for steek: Steek in _stuk.stingers:
			if steek != null and steek.id == id:
				_write(steek.pattern, 0, _bars, tick, steek.instrument, steek.kind, steek.octave,
						_key_note(steek.note) if steek.follow_key else steek.note,
						steek.chord_notes, 0, steek.velocity, steek.length, 0.0, 0.0, 0.0)
	_stings.clear()


func _steer(control: Sturing) -> void:
	var works := control.acts.is_empty() or control.acts.has(_act + 1)
	if not works:
		if _held.has(control):
			_held.erase(control)
			if control.instrument != &"":
				_orkest.release_value(control.instrument, control.parameter)
			else:
				_set_engine(control.parameter, _rest_of(control.parameter))
		return
	var at := clampf((_axes[control.axis] - control.from) / maxf(control.to - control.from, 0.0001), 0.0, 1.0)
	var value := lerpf(control.low, control.high, pow(at, control.curve))
	_held[control] = true
	if control.instrument != &"":
		_orkest.set_value(control.instrument, control.parameter, value)
	else:
		_set_engine(control.parameter, value)


func _rest_of(parameter: StringName) -> float:
	if _stuk.engine.has(parameter):
		return float(_stuk.engine[parameter])
	return float(Orkest.ENGINE_REST.get(parameter, 0.0))


## The engine's own effects; delay_beats is the delay time counted in beats
## of this moment's tempo.
func _set_engine(parameter: StringName, value: float) -> void:
	if parameter == &"delay_beats":
		_orkest.set_engine(&"delay_time", value * 60.0 / maxf(_tempo, 1.0))
	else:
		_orkest.set_engine(parameter, value)
