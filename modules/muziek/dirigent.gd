extends RefCounted
## The conductor: plays a track (a Stuk) on the orchestra, a bar at a time,
## and bends it to three numbers that whoever owns it keeps up to date:
##
##   progress  0..1  how far the match is. It picks the act.
##   pressure  0..1  how hard it goes right now. It picks, within the act,
##                   how full the playing is (force) and how much of the
##                   machine has got in (madness).
##   rest      0..1  how much of a lull it is: 1 between the waves, 0 in a
##                   flood. From a half up the act's rest phrases play.
##
## At every bar line it decides where the music is (act, phrase, bar), reads
## the numbers, and writes that bar: for every part whose window the moment
## falls in, the notes of its pattern over the bar's chords. So a change in
## the game is heard at the next bar, an act changes at the next place a
## phrase may be left, and what plays always fits what the others play.
##
## The tide of a match, in an act that has rest phrases:
##
##   flood -> lull   the phrase is cut at the next bar line, the act's
##                   cadence closes the wave, then its rest phrases come
##                   round. The act stays what it is all through the lull.
##   lull -> flood   with a clock (`flood_in`) the bars to the flood are
##                   counted, the tempo bends a little so they fit, the act's
##                   pickup plays as the last of them and the first bar of
##                   the act's own phrases falls on the flood. When that
##                   flood brings the next act (`flood_progress`), the bridge
##                   is the run-up and the new act begins with the wave.
##                   Without a clock, or when the flood comes early, the
##                   music goes over at the next bar line. That clock is the
##                   game's and the bars run on the sound card's: how far the
##                   two differ is measured in every lull and counted in.
##
## The same track, seed and inputs give the same notes.
##
## Several players hear the same music because one conductor decides and the
## others follow (`follows`). What a bar line decides is a sheet (sheet()):
## the phrase, its bar, the tempo, the axes, the parts that play. The notes
## follow from the sheet alone, so a follower that is handed one (hand()) can
## begin anywhere and has nothing to catch up on. It bends its tempo a little
## so that a sheet lies ready about `cushion` seconds before its bar. When one
## is late all the same it plays on from the newest sheet it has, the next bar
## of that phrase with the same parts, and is right again at the next bar.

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
## After a run-up the flood may be this many bars late before the music
## goes back to the lull.
const DUE_BARS := 2
## The clock to a flood has to run this many seconds, over whole bars, before
## its rate against the music is believed.
const RATE_SECONDS := 3.0
## And that rate is never taken to be further from one than this.
const RATE_FAR := 0.1

## How far a follower bends its tempo to stay with the one it follows.
const FOLLOW_BEND := 0.02
## The same when it is so far ahead that it has to guess: it holds back for a
## bar or two rather than guess for many.
const AHEAD_BEND := 0.08
## A follower plays on for this many bars past the last sheet it was handed;
## then the one it follows is gone, and it waits.
const MOST_GUESSES := 4
## More sheets than this waiting means it stood still: on with the newest.
const MOST_SHEETS := 2

## What the phrase that plays is to its act.
enum Rol {
	## One of the act's own phrases.
	SPEL,
	## The way to the next act.
	BRUG,
	## A rest phrase.
	RUST,
	## The close of a wave.
	CADENS,
	## The run-up to a flood.
	OPMAAT,
	## An ending.
	SLOT,
}

## At every bar line, with state().
signal bar_started(state: Dictionary)
## An ending has played out and the last note has stopped.
signal ended

var progress := 0.0
var pressure := 0.0
var rest := 0.0
## Seconds until the next flood while a clock runs toward it; below zero
## when nobody knows.
var flood_in := -1.0
## Where `progress` will stand once that flood has begun; below zero when
## nobody knows.
var flood_progress := -1.0
## How far the tempo may bend to make the first bar of a flood fall on it:
## 0.05 is a twentieth faster or slower.
var flood_bend := 0.05
## After an ending the music plays on in rest phrases until stop(): those of
## the first act after a win, of the act it was in after a loss. Without
## such phrases, and when this is off, it falls silent.
var linger := false
## An act change may cut a phrase short at a bar that divides by this.
var leave_every := 4
## Play what another conductor decides, from the sheets hand() is given, and
## nothing else. Set it before start().
var follows := false
## How long a sheet should lie ready before its bar begins: what the network
## may be late without a gap in the music.
var cushion := 0.08

## Keep the notes of the bar that plays, for whoever draws them (written()).
var note_down := false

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
var _rest_at := 0              # the same for the rest phrases
var _role := Rol.SPEL
var _to_flood := -1            # bars until the flood, the one to write included; -1: not counted
var _bend := 1.0               # the tempo, bent to make those bars fit
var _lead_in := false          # the phrase that plays is the run-up to a flood
var _due := false              # the run-up has played: the flood is taken as begun
var _due_bars := 0
var _late := false             # that flood never came: its clock counts for nothing
var _rate := 1.0               # seconds of music in a second of the clock to the flood
var _clock_was := -1.0         # that clock at the last bar line
var _clock_ran := 0.0          # how far it ran over the bars of this lull
var _music_ran := 0.0          # and how many seconds of music those bars were
var _ending: Zin               # asked for, not begun yet
var _finishing := false        # the ending plays
var _won := false
var _lingering := false        # the ending has played; rest phrases until stop()
var _halt_at_bar := false      # stop at the next bar line (no ending to play)

# following
var _sheets: Array[Dictionary] = []   # handed, not played; "came" is the tick they came at
var _newest: Dictionary = {}   # the last sheet handed; "late": ticks after its bar had begun here
var _waiting := true            # it stands still and waits for a sheet
var _guessed := false          # the bar that plays is not from a sheet of its own

# the bar that plays now
var _bar_tick := 0
var _bar_ticks := TICKS * 4
var _next_bar_tick := 0
var _tick := 0
var _tempo := 105.0
var _key := 0
var _scale: Array = Harmonie.MAJOR
var _chords: Array = []
var _axes := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # by Partij.As

# the parts
var _part_on: Array[bool] = []
var _part_level := PackedFloat32Array()
var _muted: Dictionary = {}    # index of a part -> true

# notes on their way
var _events: Dictionary = {}    # tick -> Array of [on, voice, midi, velocity, serial]
var _ringing: Dictionary = {}   # voice * 256 + midi -> serial
var _written: Array[Array] = []
var _answering := false        # what is written now is a stinger
var _serial := 0
var _voice_ids: Array[StringName] = []
var _stings: Array[StringName] = []
var _sting_rounds: Dictionary = {}  # id of a stinger -> how often it has sounded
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
	_rest_at = 0
	_role = Rol.SPEL
	_to_flood = -1
	_bend = 1.0
	_lead_in = false
	_due = false
	_due_bars = 0
	_late = false
	_rate = 1.0
	_clock_was = -1.0
	_clock_ran = 0.0
	_music_ran = 0.0
	_ending = null
	_finishing = false
	_won = false
	_lingering = false
	_halt_at_bar = false
	_sheets.clear()
	_newest = {}
	_waiting = true
	_guessed = false
	_events.clear()
	_ringing.clear()
	_stings.clear()
	_sting_rounds.clear()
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
## silent, or plays on in rest phrases (see `linger`). Without such an ending
## the music stops at the next bar line.
func finish(won: bool) -> void:
	if not _playing or _finishing or _lingering or _stuk == null:
		return
	_won = won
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


## Whether a stinger of that id would be heard on the next beat: the track
## has one, and it plays. A follower without a bar to play stands still.
func has_sting(id: StringName) -> bool:
	if not _playing or not _composing or (follows and _waiting):
		return false
	for steek: Steek in _stuk.stingers:
		if steek != null and steek.id == id:
			return true
	return false


## What the last bar line decided: all a follower needs to play the same bar.
func sheet() -> Dictionary:
	var playing := PackedInt32Array()
	for i in _part_on.size():
		if _part_on[i]:
			playing.append(i)
	return {
		"track": _stuk.id, "bars": _bars, "act": _act, "role": _role, "phrase": _zin.id, "bar": _bar,
		"round": _rounds.get(_zin, 0), "tempo": _tempo, "axes": _axes.duplicate(), "parts": playing,
		"lingering": _lingering, "run_up": _lead_in, "to_flood": _to_flood,
	}


## Follower: the sheet of the next bar. False when this track has no such bar.
func hand(sheet_in: Dictionary) -> bool:
	if not _playing or sheet_in["track"] != _stuk.id or _phrase_on(sheet_in) == null:
		return false
	var waiting := sheet_in.duplicate()
	waiting["came"] = _tick
	_newest = waiting
	# Its bar was played already, on a guess: it only tells where to go on.
	# (Further back than a guess can be, the other began the track again.)
	var past := _bars - (int(sheet_in["bars"]) - 1)
	if past > 0 and past <= MOST_GUESSES:
		waiting["late"] = maxi(_tick - _bar_tick, 0)
		return true
	_sheets.append(waiting)
	if _sheets.size() > MOST_SHEETS:
		_sheets = [waiting]
	return true


## The notes of the bar that plays, when `note_down` is on: [begin and end as
## fractions of the bar, instrument, midi, velocity, whether a stinger]. As
## composed: not the few milliseconds a player is early. Stingers come into it
## while the bar plays, and may begin or end past it.
func written() -> Array[Array]:
	return _written


## Bars since the start, as a fraction, `ago` seconds before the tick written
## now. Below zero when nothing plays.
func place(ago: float = 0.0) -> float:
	if not _playing or _bars == 0:
		return -1.0
	var ticks := float(_tick - _bar_tick) - ago * _tempo / 60.0 * TICKS
	return maxf(_bars - 1 + minf(ticks / _bar_ticks, 1.0), 0.0)


## Where the music is, for whoever shows it.
func state() -> Dictionary:
	var out := {
		"playing": _playing, "track": &"", "title": "", "act": 0, "acts": 0, "act_label": "",
		"phrase": &"", "bar": 0, "bars": 0, "beat": 0, "beats": 4, "tempo": _tempo,
		"key": "", "scale": "", "chord": "", "force": 0.0, "madness": 0.0,
		"pressure": pressure, "progress": progress, "ending": _finishing, "bar_count": _bars,
		"rest": 0.0, "resting": false, "run_up": false, "lingering": _lingering, "to_flood": _to_flood,
		"clock_rate": _rate, "guessed": _guessed,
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
	out["rest"] = _axes[Partij.As.RUST]
	out["resting"] = _role == Rol.RUST or _role == Rol.CADENS
	out["run_up"] = _lead_in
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
		var resting := {}
		for zin: Zin in act.rest_phrases:
			if zin != null:
				resting[zin.id] = true
				all_phrases.append(["act %d, rest phrase '%s'" % [a + 1, zin.id], zin])
		for id: String in act.rest_order:
			if not resting.has(StringName(id)):
				out.append("act %d: its rest order names '%s', which it has no rest phrase for" % [a + 1, id])
		for found: Array in [["cadence", act.cadence], ["pickup", act.pickup]]:
			var zin: Zin = found[1]
			if zin == null:
				continue
			all_phrases.append(["act %d, its %s" % [a + 1, found[0]], zin])
			if act.rest_phrases.is_empty():
				out.append("act %d has a %s and no rest phrases, so it never plays" % [a + 1, found[0]])
			var played := false
			for part: Partij in stuk.parts:
				if part != null and part.phrases.has(String(zin.id)) and (part.acts.is_empty() or part.acts.has(a + 1)):
					played = true
			if not played:
				out.append("act %d: no part names its %s '%s', so nothing plays it" % [a + 1, found[0], zin.id])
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
		if not follows:
			_begin_bar(index)
		else:
			var next := _next_sheet(index)
			if not next.is_empty():
				_begin_bar(index, next)
	if _composing and index < _next_bar_tick and (index - _bar_tick) % TICKS == 0:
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


func _begin_bar(tick: int, led_by: Dictionary = {}) -> void:
	if follows:
		_read_sheet(led_by, tick)
	elif _halt_at_bar or not _advance():
		_composing = false
		return
	else:
		_bar = _next_bar
		_decide()
	_next_bar = _bar + 1

	var act: Bedrijf = _stuk.acts[_act]
	_key = Harmonie.key(act.key)
	_scale = Harmonie.scale(act.scale)
	_bar_tick = tick
	_bar_ticks = act.beats * TICKS
	_next_bar_tick = tick + _bar_ticks
	var round: int = _rounds.get(_zin, 0)
	_chords = Patroon.events(_zin.chords, _bar, round)
	_rng.seed = hash([_stuk.seed, _bars])
	_orkest.refresh()
	_written = []
	for i in _stuk.parts.size():
		if _stuk.parts[i] != null:
			_write_part(i, _stuk.parts[i], round)
	_bars += 1
	bar_started.emit(state())


## The numbers of the bar that begins, and the parts that play in it.
func _decide() -> void:
	var act: Bedrijf = _stuk.acts[_act]
	_axes[Partij.As.KRACHT] = lerpf(act.force_low, act.force_high, pressure)
	_axes[Partij.As.WAAN] = clampf(lerpf(act.madness_low, act.madness_high, pressure) + act.madness_build * _build(act), 0.0, 1.0)
	_axes[Partij.As.DRUK] = clampf(pressure, 0.0, 1.0)
	_axes[Partij.As.RUST] = 1.0 if _lingering else clampf(rest, 0.0, 1.0)
	_tempo = _base_tempo(act)
	if _to_flood > 0 and (_lead_in or _role == Rol.RUST or _role == Rol.CADENS):
		_tempo *= _bend
		_to_flood -= 1
	_orkest.set_tempo(_tempo)
	for i in _stuk.parts.size():
		var part := _stuk.parts[i]
		if part == null:
			continue
		var wanted := _wants(part, _part_on[i])
		if wanted != _part_on[i] and (_bar % part.enter_every == 0 or not _belongs(part)):
			_part_on[i] = wanted


# --- following ---------------------------------------------------------------

## The sheet to play from this bar line. Empty: wait.
func _next_sheet(index: int) -> Dictionary:
	if not _sheets.is_empty():
		# From a standstill it lets the first sheet lie, so the next has time.
		if _waiting and index - int(_sheets[0]["came"]) < _ticks_in(cushion):
			return {}
		_waiting = false
		_guessed = false
		return _sheets.pop_front()
	if not _waiting:
		var guess := _guess(index)
		if not guess.is_empty():
			_guessed = true
			return guess
	_waiting = true
	return {}


## The sheet of this bar as the newest one lets expect it: further on in the
## same phrase, or round again. Empty when that one is too old, or an ending
## that is over.
func _guess(index: int) -> Dictionary:
	var on := _bars - (int(_newest["bars"]) - 1)
	var zin := _phrase_on(_newest)
	var bar := int(_newest["bar"]) + on
	if on > MOST_GUESSES or (bar >= zin.bars and int(_newest["role"]) == Rol.SLOT):
		return {}
	var guess := _newest.duplicate()
	guess["bars"] = _bars + 1
	guess["bar"] = bar % zin.bars
	guess["round"] = int(_newest["round"]) + bar / zin.bars
	guess["to_flood"] = maxi(int(_newest["to_flood"]) - on, -1)
	# A sheet that came after its bar says how far this one is ahead; when
	# none came there is nothing to go by, and it keeps its tempo.
	guess["came"] = index + int(_newest["late"]) if _newest.has("late") else index - _ticks_in(cushion)
	return guess


func _ticks_in(seconds: float) -> int:
	return roundi(seconds * _tempo / 60.0 * TICKS)


## Takes what another conductor decided for the bar that begins.
func _read_sheet(sheet_in: Dictionary, tick: int) -> void:
	_act = sheet_in["act"]
	_role = sheet_in["role"]
	_zin = _phrase_on(sheet_in)
	_rounds[_zin] = sheet_in["round"]
	_bar = sheet_in["bar"]
	# The sheet is made after its bar was counted.
	_bars = int(sheet_in["bars"]) - 1
	_axes = (sheet_in["axes"] as PackedFloat32Array).duplicate()
	_finishing = _role == Rol.SLOT
	_lingering = sheet_in["lingering"]
	_lead_in = sheet_in["run_up"]
	_to_flood = sheet_in["to_flood"]
	_part_on.fill(false)
	for i: int in sheet_in["parts"]:
		_part_on[i] = true
	# The notes are written in the tempo of the sheet and played a little
	# faster when it lay waiting too long, slower when it came just in time.
	_tempo = sheet_in["tempo"]
	var beats: int = _stuk.acts[_act].beats
	var seconds_a_tick := 60.0 / (maxf(_tempo, 1.0) * TICKS)
	var behind := (tick - int(sheet_in["came"])) * seconds_a_tick - cushion
	_orkest.set_tempo(_tempo * (1.0 + clampf(behind / (beats * TICKS * seconds_a_tick), -AHEAD_BEND if _guessed else -FOLLOW_BEND, FOLLOW_BEND)))


## The phrase a sheet means; null when this track has no such bar.
func _phrase_on(sheet_in: Dictionary) -> Zin:
	var at: int = sheet_in["act"]
	if at < 0 or at >= _stuk.acts.size():
		return null
	for i: int in sheet_in["parts"]:
		if i < 0 or i >= _stuk.parts.size():
			return null
	var act: Bedrijf = _stuk.acts[at]
	var among: Array = []
	match int(sheet_in["role"]):
		Rol.SPEL:
			among.assign(act.phrases)
		Rol.BRUG:
			among = [act.bridge]
		Rol.RUST:
			among.assign(act.rest_phrases)
		Rol.CADENS:
			among = [act.cadence]
		Rol.OPMAAT:
			among = [act.pickup]
		Rol.SLOT:
			among = [_stuk.ending_won, _stuk.ending_lost]
	for zin: Zin in among:
		if zin != null and zin.id == StringName(sheet_in["phrase"]):
			return zin
	return null


## How far the build of the act has come, 0..1: the run-up to the next act.
func _build(act: Bedrijf) -> float:
	if _lingering or act.build_from >= 1.0:
		return 0.0
	return smoothstep(act.build_from, 1.0, _place_in_act())


## The tempo of this moment, before it bends to a flood.
func _base_tempo(act: Bedrijf) -> float:
	return act.tempo + act.tempo_rise * clampf(pressure, 0.0, 1.0) + act.tempo_build * _build(act)


## Decides at a bar line what plays from here: on in the phrase, or the
## first bar of another (or, for a run-up cut short, a later one). False
## when the music is over.
func _advance() -> bool:
	_measure()
	var over := _zin == null or _next_bar >= _zin.bars
	if _ending != null and not _finishing:
		_finishing = true
		_lead_in = false
		_to_flood = -1
		_take(_ending, Rol.SLOT)
		_ending = null
		return true
	if _finishing:
		if over:
			_finishing = false
			return _begin_linger()
		return true
	var act: Bedrijf = _stuk.acts[_act]
	if _lingering:
		if over:
			_take(_pick(act, true), Rol.RUST)
		return true

	if _due:
		if rest < 0.5:
			_due = false          # the flood has come
		else:
			_due_bars += 1
			if _due_bars > DUE_BARS:   # or it never did
				_due = false
				_late = true
	var lull := not _due and rest >= 0.5 and not act.rest_phrases.is_empty()
	_count_down(act)
	match _role:
		Rol.OPMAAT, Rol.BRUG:
			# A run-up and a bridge play to their end.
			if over:
				if _lead_in:
					_lead_in = false
					_due = true
					_due_bars = 0
					lull = false
				_next_phrase(lull)
		Rol.RUST, Rol.CADENS:
			if not lull:
				_next_phrase(false)   # the flood came with no clock to tell of it
			elif _to_flood == 0:
				_due = true
				_due_bars = 0
				_next_phrase(false)
			elif _to_flood > 0 and _to_flood <= _lead_bars(act):
				_begin_lead(act)
			elif over:
				_next_phrase(true)
		_:
			if lull or over or (_target() != _act and _next_bar % maxi(leave_every, 1) == 0):
				_next_phrase(lull)
	return true


## Counts the bars to the flood a clock runs toward, and how far the tempo
## has to bend for the last of them to end on it.
func _count_down(act: Bedrijf) -> void:
	_bend = 1.0
	if flood_in < 0.0 or rest < 0.5:
		_late = false
	if flood_in < 0.0 or rest < 0.5 or _due or _late:
		_to_flood = -1
		return
	var exact := flood_in * _rate / (act.beats * 60.0 / maxf(_base_tempo(act), 1.0))
	# Counted once and then held: bending the tempo makes up for what the
	# count is off. Counted again only when that is more than bending mends,
	# and never inside the run-up.
	if _to_flood < 0 or (not _lead_in and absf(_to_flood - exact) > 0.5 + flood_bend * exact):
		_to_flood = maxi(roundi(exact), 0)
	if _to_flood > 0 and exact > 0.01:
		_bend = clampf(_to_flood / exact, 1.0 - flood_bend, 1.0 + flood_bend)


## The clock to the flood is the game's, the bars run on the sound card's,
## and the two need not agree: a game that runs a little slow, a sound thread
## that gets no time, a run without a sound card. Measures over the bars of a
## lull how many seconds of music go in a second of that clock, at every bar
## line, from the bar that has just played.
func _measure() -> void:
	var was := _clock_was
	_clock_was = flood_in
	if flood_in <= 0.0 or was <= flood_in:
		if flood_in < 0.0 or was < flood_in:   # no clock, or a new one
			_clock_ran = 0.0
			_music_ran = 0.0
		return
	var ran := was - flood_in
	var music := _bar_ticks * 60.0 / (TICKS * maxf(_tempo, 1.0))
	if absf(music / ran - 1.0) > 2.0 * RATE_FAR:
		# The clock jumped or stood still for a while: that is no rate.
		_clock_ran = 0.0
		_music_ran = 0.0
		return
	_clock_ran += ran
	_music_ran += music
	if _clock_ran >= RATE_SECONDS:
		_rate = clampf(_music_ran / _clock_ran, 1.0 - RATE_FAR, 1.0 + RATE_FAR)


## The act the music is on its way to: where the match is, or where it will
## be once the flood has begun that the lull runs up to.
func _target() -> int:
	return _act_for(maxf(progress, flood_progress))


## What runs up to the flood from this act: its bridge when the flood brings
## the next act, else its pickup. Null when it has neither.
func _lead(act: Bedrijf) -> Zin:
	if _target() > _act and act.bridge != null:
		return act.bridge
	return act.pickup


func _lead_bars(act: Bedrijf) -> int:
	var lead := _lead(act)
	return lead.bars if lead != null else 0


## Begins the run-up so that it ends on the flood: from its first bar, or
## further in when there are fewer bars left than it has.
func _begin_lead(act: Bedrijf) -> void:
	var lead := _lead(act)
	_take(lead, Rol.BRUG if lead == act.bridge else Rol.OPMAAT)
	_next_bar = clampi(lead.bars - _to_flood, 0, lead.bars - 1)
	_lead_in = true


func _take(zin: Zin, role: Rol) -> void:
	_zin = zin
	_role = role
	_next_bar = 0
	_rounds[zin] = int(_rounds.get(zin, -1)) + 1


## The next phrase: of the lull, or of the flood.
func _next_phrase(lull: bool) -> void:
	var act: Bedrijf = _stuk.acts[_act]
	var target := _target()
	# A bridge that has played has brought the next act, whatever follows.
	if _role == Rol.BRUG and target != _act:
		_enter(target)
		act = _stuk.acts[_act]
	if lull:
		if _role == Rol.SPEL and _zin != null and act.cadence != null:
			_take(act.cadence, Rol.CADENS)
		else:
			_take(_pick(act, true), Rol.RUST)
		return
	if target != _act:
		if target > _act and act.bridge != null:
			_take(act.bridge, Rol.BRUG)
			return
		_enter(target)
		act = _stuk.acts[_act]
	_take(_pick(act, false), Rol.SPEL)


func _enter(act: int) -> void:
	_act = act
	_order_at = 0
	_rest_at = 0


## After an ending: on into rest phrases, when that was asked for and there
## are any. False when the music is over instead.
func _begin_linger() -> bool:
	if not linger:
		return false
	var at := 0 if _won else _act
	var act: Bedrijf = _stuk.acts[at]
	if act.rest_phrases.is_empty():
		return false
	_enter(at)
	_lingering = true
	_take(_pick(act, true), Rol.RUST)
	return true


## The next phrase of the act's order (of its rest order, in a lull) that
## the pressure of this moment allows; the first when none does.
func _pick(act: Bedrijf, lull: bool) -> Zin:
	var phrases := act.rest_phrases if lull else act.phrases
	var named := act.rest_order if lull else act.order
	var at := _rest_at if lull else _order_at
	var by_id := {}
	var order: Array = []
	for zin: Zin in phrases:
		if zin != null:
			by_id[zin.id] = zin
			order.append(zin.id)
	if not named.is_empty():
		order.clear()
		for id: String in named:
			order.append(StringName(id))
	var found: Zin = null
	for i in order.size():
		var zin: Zin = by_id.get(order[(at + i) % order.size()])
		if zin != null and pressure >= zin.pressure_from - 0.001 and pressure <= zin.pressure_to + 0.001:
			at = (at + i + 1) % order.size()
			found = zin
			break
	if found == null:
		at = 1
		found = by_id.values()[0] if not by_id.is_empty() else Zin.new()
	if lull:
		_rest_at = at
	else:
		_order_at = at
	return found


# --- the parts ---------------------------------------------------------------

func _wants(part: Partij, on: bool) -> bool:
	if not _belongs(part):
		return false
	var value := _axes[part.axis]
	var slack := STICK if on else 0.0
	return value >= part.from - slack and value <= part.to + slack


## Whether the part may play in this act and phrase at all, whatever the
## axis says. An ending is played only by the parts that name it, in any act;
## a cadence and a pickup only by the parts of the act that name them; the
## other phrases by the parts whose tide it is.
func _belongs(part: Partij) -> bool:
	var named := part.phrases.has(String(_zin.id))
	if _role == Rol.SLOT:
		return named
	if not (part.acts.is_empty() or part.acts.has(_act + 1)):
		return false
	match _role:
		Rol.CADENS, Rol.OPMAAT:
			return named
		Rol.RUST:
			return part.tide != Partij.Tij.VLOED and (named or part.phrases.is_empty())
	return part.tide != Partij.Tij.EB and (named or part.phrases.is_empty())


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
	var all: Array = [act.bridge, act.cadence, act.pickup]
	all.append_array(act.phrases)
	all.append_array(act.rest_phrases)
	for zin: Zin in all:
		if zin != null and part.phrases.has(String(zin.id)):
			return true
	return false


func _write_part(index: int, part: Partij, round: int) -> void:
	if not _part_on[index] or _muted.has(index):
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
			if note_down:
				var from := float(from_tick - _bar_tick) / _bar_ticks + begin
				_written.append([from, from + span / _bar_ticks, instrument, int(notes[i]) + transpose, loud, _answering])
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
	# First the controls that let go, then the ones that hold: so a number one
	# of them drops falls to the other that moves it, not to where it rests.
	for holds: bool in [false, true]:
		for control: Sturing in _stuk.controls:
			if control != null and _works(control) == holds:
				_steer(control, holds)
	if _stings.is_empty():
		return
	for id: StringName in _stings:
		# A stinger counts its own rounds, so <1 3 5> climbs a step each
		# time it sounds.
		var round := int(_sting_rounds.get(id, 0))
		_sting_rounds[id] = round + 1
		for steek: Steek in _stuk.stingers:
			if steek != null and steek.id == id:
				_answering = true
				_write(steek.pattern, 0, round, tick, steek.instrument, steek.kind, steek.octave,
						_key_note(steek.note) if steek.follow_key else steek.note,
						steek.chord_notes, 0, steek.velocity, steek.length, 0.0, 0.0, 0.0)
				_answering = false
	_stings.clear()


## Whether a control has a say in this act and at this tide.
func _works(control: Sturing) -> bool:
	if not (control.acts.is_empty() or control.acts.has(_act + 1)):
		return false
	var lull := _role == Rol.RUST or _role == Rol.CADENS
	return control.tide == Partij.Tij.ALTIJD or (control.tide == Partij.Tij.EB) == lull


func _steer(control: Sturing, works: bool) -> void:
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
