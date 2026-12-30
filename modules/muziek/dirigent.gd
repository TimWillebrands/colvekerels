extends RefCounted
## The conductor runs native Slarp to play a track (a Stuk) on the orchestra, a bar at a time,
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

const Mond = preload("res://modules/muziek/mond.gd")
const Harmonie = preload("res://modules/muziek/harmonie.gd")
const Orkest = preload("res://modules/muziek/orkest.gd")
const Patroon = preload("res://modules/muziek/patroon.gd")

const TICKS := Orkest.TICKS
const Speelplan = preload("res://modules/muziek/speelplan.gd")
const Rol = Speelplan.Rol
## The players sound this many seconds behind the clock: the notes of a bar are
## written when it begins, and one of them may come before its bar, but never
## earlier than this (REACH in slarp/muziek/music.slarp).
const BEHIND := 0.045
## In a track that is sung they sound later: the consonants of a syllable come
## before its beat, and the words of a bar are known only when it begins.
const BEHIND_SUNG := 0.14
## Seconds in which the band makes room for a voice (Bedrijf.sung_room_db), and in
## which it is back.
const ROOM_SECONDS := 0.08
const ROOM_BACK_SECONDS := 0.45
## One player does not strike one note twice within this many seconds.
const TWICE := 0.025
const ACCENT := 1.3
const GHOST := 0.55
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

## How human the players are, over what the track says of them (Stuk.human).
var human := 1.0

## Keep the notes of the bar that plays, for whoever draws them (written()).
var note_down := false

## Babbel.sing(mouth, voice, words, notes) gives a part its own mouth on
## peers with sound, or says false when the words do not fit the notes. Hosts
## without audio can conduct the same score.
var sing: Callable
var _singers: Dictionary[int, Mond] = {}
var _sung: Dictionary[int, bool] = {}    # parts whose words sound in this bar, instead of their instrument
var _room := 1.0
var _holding: Dictionary[int, Array] = {}   # part -> [phrase, bar] in which its last note must go on

var _stuk: Stuk
var _orkest: Orkest
var _playing := false
var _composing := false

# where the music is
var _act := 0
var _zin: Zin
var _bar := 0          # the bar of the phrase that plays now
var _bars := 0         # bars written since the start
var _plan: Speelplan
var _player: Object            # one native Slarp session per performance
var _round := 0
var _role := Rol.SPEL
var _to_flood := -1
var _lead_in := false
var _rate := 1.0
var _finishing := false
var _lingering := false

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
var _bent_tempo := 105.0        # the same as a follower plays it
var _key := 0
var _scale: Array = Harmonie.MAJOR
var _chords: Array = []
var _axes := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # by Partij.As

# the parts
var _part_on: Array[bool] = []
var _here: Array[bool] = []
var _part_level := PackedFloat32Array()
var _muted: Dictionary = {}    # index of a part -> true

# notes on their way
var _behind := 0.0              # BEHIND, or 0 when nobody in this track is human
var _events: Dictionary = {}    # tick -> Array of [on, voice, midi, velocity, serial, pitch, share of a tick]
var _ringing: Dictionary = {}   # voice * 256 + midi -> [serial, pitch, tick it was struck]
var _written: Array[Array] = []
var _serial := 0
var _voice_ids: Array[StringName] = []
var _stings: Array[StringName] = []
var _sting_rounds: Dictionary = {}  # id of a stinger -> how often it has sounded
var _held: Dictionary = {}      # control -> true while it holds its number
var _patterns := {}  # text -> period of each segment
var _pages := {}     # resolved notes of this performance, before Slarp's random draws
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
	_stuk = null
	_plan = Speelplan.new(stuk)
	_player = _plan.start(progress, stuk.seed, maxi(1, leave_every), linger)
	if _player == null:
		push_warning("[muziek] %s: %s" % [stuk.id, _plan.error])
		return
	_stuk = stuk
	_behind = 0.0
	for layer: Array in _plan.layers:
		if layer[7] > 0.0 or layer[9] != 0.0:
			_behind = BEHIND
	if stuk.parts.any(func(part: Partij) -> bool: return part != null and part.singer != null):
		_behind = BEHIND_SUNG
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
	_here.resize(stuk.parts.size())
	_here.fill(false)
	_part_on.resize(stuk.parts.size())
	_part_on.fill(false)
	_part_level.resize(stuk.parts.size())
	_part_level.fill(0.0)
	_muted.clear()
	_act = clampi(floori(progress * stuk.acts.size()), 0, stuk.acts.size() - 1)
	_zin = null
	_bar = 0
	_bars = 0
	_round = 0
	_role = Rol.SPEL
	_to_flood = -1
	_lead_in = false
	_rate = 1.0
	_finishing = false
	_lingering = false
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
	_bent_tempo = _tempo
	_orkest.set_tempo(_tempo)
	_orkest.ticked.connect(_on_tick)
	_playing = true
	_composing = true
	_orkest.start()


## Stops at once.
func stop() -> void:
	_close_singers()
	_player = null
	_plan = null
	_patterns.clear()
	_pages.clear()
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
	if not _composing or _finishing or _lingering or _stuk == null:
		return
	_player.finish(won)


## Silences one part of the track, by its place in the track's list, until
## it is let go or another track starts.
func mute_part(index: int, muted: bool) -> void:
	if muted:
		_muted[index] = true
		if _singers.has(index):
			_singers[index].stop()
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
		"round": _round, "tempo": _tempo, "axes": _axes.duplicate(), "parts": playing,
		"lingering": _lingering, "run_up": _lead_in, "to_flood": _to_flood,
	}


## Follower: the sheet of the next bar. False when this track has no such bar.
func hand(sheet_in: Dictionary) -> bool:
	if not _playing or not follows or sheet_in.get("track") != _stuk.id or not _valid_sheet(sheet_in):
		return false
	if not _newest.is_empty() and _newest["bars"] == sheet_in["bars"]:
		return true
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


## Seconds that what is written for a moment sounds after it.
func behind() -> float:
	return _behind


## Bars since the start, as a fraction, `ago` seconds before the tick written
## now. Below zero when nothing plays.
func place(ago: float = 0.0) -> float:
	if not _playing or _bars == 0:
		return -1.0
	var ticks := float(_tick - _bar_tick) - (ago + _behind) * _tempo / 60.0 * TICKS
	return maxf(_bars - 1 + minf(ticks / _bar_ticks, 1.0), 0.0)


## What sounds at this moment, for whoever joins in: {"key" (pitch class),
## "scale", "chord" (see harmonie.gd), "beat" (seconds), "to_beat" (seconds to
## the next one)}. Empty when nothing plays.
func harmony() -> Dictionary:
	if not _playing or _zin == null:
		return {}
	var tick := 60.0 / (maxf(_tempo, 1.0) * TICKS)
	var into := _tick - _bar_tick - _behind / tick
	return {"key": _key, "scale": _scale, "chord": _chord_at(into / maxf(_bar_ticks, 1.0)),
			"beat": tick * TICKS, "to_beat": tick * (TICKS - fposmod(into, TICKS))}


## The notes of a stinger that is played by itself, outside the bars of a
## track: [begin and end as shares of its bar, midi, loudness].
static func lay(steek: Steek, round: int, key: int, scale: Array, chord: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	for event: Array in Patroon.events(steek.pattern, 0, round):
		var word := _read_word(str(event[2]))
		if word.is_empty():
			continue
		var span := (float(event[1]) - float(event[0])) * steek.length * (0.5 if word.short else 1.0)
		for midi: int in _notes(steek.kind, word, chord, steek.octave, steek.note, steek.chord_notes, key, scale):
			if midi >= 0 and midi <= 127:
				out.append([float(event[0]), float(event[0]) + span, midi, word.loud * steek.velocity])
	return out


## Where the music is, for whoever shows it.
func state() -> Dictionary:
	var out := {
		"playing": _playing, "track": &"", "title": "", "act": 0, "acts": 0, "act_label": "",
		"phrase": &"", "bar": 0, "bars": 0, "beat": 0, "beats": 4, "tempo": _tempo,
		"key": "", "scale": "", "chord": "", "force": 0.0, "madness": 0.0,
		"pressure": pressure, "progress": progress, "ending": _finishing, "bar_count": _bars,
		"rest": 0.0, "resting": false, "run_up": false, "lingering": _lingering, "to_flood": _to_flood,
		"clock_rate": _rate, "guessed": _guessed,
		"parts": [], "lyrics": PackedStringArray(),
	}
	if _stuk == null:
		return out
	var act: Bedrijf = _stuk.acts[_act]
	out["track"] = _stuk.id
	out["title"] = _stuk.title
	out["act"] = _act + 1
	out["acts"] = _stuk.acts.size()
	out["act_label"] = act.label
	var lyrics: PackedStringArray = out["lyrics"]
	for index in _sung:
		var line := _singers[index].praat
		if line != null and not lyrics.has(line.text):
			lyrics.append(line.text)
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
					"here": _here[i]})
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
			if klank.samples.is_empty() and klank.bank != "":
				if not FileAccess.file_exists(klank.bank):
					out.append("instrument '%s' plays a bank that is not there: %s" % [klank.id, klank.bank])
			elif klank.roots.size() != klank.samples.size():
				out.append("instrument '%s' has %d samples and %d roots" % [klank.id, klank.samples.size(), klank.roots.size()])
			if not klank.sampled() and klank.osc_mix <= 0.0:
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
		for line in zin.lyrics:
			if not zin.lines.has(line) or zin.lyrics[line].size() != zin.bars:
				out.append("%s needs a melody and one lyric entry per bar for '%s'" % [where, line])
		for line: StringName in zin.lines:
			lines[line] = true
			_check_pattern(out, "%s, line '%s'" % [where, line], zin.lines[line])
	for i in stuk.parts.size():
		var part := stuk.parts[i]
		if part == null:
			out.append("part %d is empty" % (i + 1))
			continue
		var where := "part '%s'" % part.label
		if part.singer != null and part.line == &"":
			out.append("%s has a voice and no melody to sing" % where)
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
	if not _singers.is_empty():
		_step_singers((index - _bar_tick) * 60.0 / (_bent_tempo * TICKS))
	if _composing and index < _next_bar_tick and (index - _bar_tick) % TICKS == 0:
		_on_beat(index)
	var due: Variant = _events.get(index)
	if due != null:
		_events.erase(index)
		_play(due)
	if not _composing and _playing and _events.is_empty():
		_close_singers()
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
			var ringing: Array = _ringing.get(key, [-1])
			if ringing[0] == event[4]:
				_ringing.erase(key)
				_orkest.note_off(_voice_ids[event[1]], ringing[1])
	for event: Array in due:
		if event[0]:
			var key := int(event[1]) * 256 + int(event[2])
			if _ringing.has(key):
				var ringing: Array = _ringing[key]
				if _behind > 0.0 and _tick - int(ringing[2]) <= _ticks_in(TWICE):
					# Two parts of one player meet on a note: it is struck once
					# and lasts as long as the later of the two.
					ringing[0] = event[4]
					continue
				_orkest.note_off(_voice_ids[event[1]], ringing[1])
			_ringing[key] = [event[4], event[5], _tick]
			_orkest.note_on(_voice_ids[event[1]], event[5], event[3], event[6])


## A note of `ticks` long from `on`, which may lie between two ticks; never in
## the past. `pitch` is `midi` as its player hits it.
func _schedule(instrument: StringName, midi: int, on: float, ticks: float, velocity: float, pitch: float) -> void:
	var voice := _voice_ids.find(instrument)
	if voice == -1 or midi < 0 or midi > 127 or velocity <= 0.0:
		return
	on = maxf(on + _behind * _tempo / 60.0 * TICKS, _tick)
	var at := floori(on)
	var off := at + maxi(int(round(ticks)), 1)
	_serial += 1
	if not _events.has(at):
		_events[at] = []
	(_events[at] as Array).append([true, voice, midi, velocity, _serial, pitch, on - at])
	if not _events.has(off):
		_events[off] = []
	(_events[off] as Array).append([false, voice, midi, 0.0, _serial])


# --- the form ----------------------------------------------------------------

func _begin_bar(tick: int, led_by: Dictionary = {}) -> void:
	var last_bar := _bar_ticks * 60.0 / (_bent_tempo * TICKS)
	for mouth: Mond in _singers.values():
		mouth.carry(last_bar)
	_sung.clear()
	var last_act := _act
	var refresh_parts := _zin == null or _finishing
	if not _player.settings(maxi(1, leave_every), linger, flood_bend, minf(_stuk.human * human, 4.0), _stuk.breath):
		_failed("invalid settings")
		return
	if follows:
		if not _read_sheet(led_by, tick):
			_failed("rejected sheet")
			return
	else:
		# The flood falls on the bar as it is heard.
		var until := flood_in if flood_in < 0.0 else maxf(flood_in - _behind, 0.0)
		var id: Variant = _player.bar(progress, pressure, rest, until, flood_progress)
		if id == null or id < -1 or id >= _plan.zinnen.size():
			_failed("invalid cue or bar")
			return
		if id == -1:
			_composing = false
			_player = null
			return
		_zin = _plan.zinnen[id]
		_role = _plan.roles[id]
		_act = _plan.owners[id]
		_bar = _player.index()
		_round = _player.round()
		_tempo = _player.tempo()
		_finishing = _role == Rol.SLOT
		_lingering = _player.lingering()
		_lead_in = _player.run_up()
		_to_flood = _player.left()
		_rate = _player.rate()
		for i in _axes.size():
			_axes[i] = _player.axis(i)
		_part_on.fill(false)
		var next := 0
		while next < _part_on.size():
			var active: Variant = _player.next_active(next)
			if active == -1:
				break
			if active == null or active < next or active >= _part_on.size():
				_failed("invalid active part")
				return
			_part_on[active] = true
			next = active + 1
		_orkest.set_tempo(_tempo)
		_bent_tempo = _tempo
	var act: Bedrijf = _stuk.acts[_act]
	_key = Harmonie.key(act.key)
	_scale = Harmonie.scale(act.scale)
	_bar_tick = tick
	_bar_ticks = act.beats * TICKS
	_next_bar_tick = tick + _bar_ticks
	_chords = Patroon.events(_zin.chords, _bar, _round)
	_rng.seed = hash([_stuk.seed, _bars])
	_orkest.refresh()
	_written = []
	# A note that was to go on here has lost its phrase.
	for index in _holding.keys():
		if not _part_on[index] or _muted.has(index) or _holding[index] != [_zin, _bar]:
			_singers[index].stop()
			_holding.erase(index)
	var candidates: Array[Step] = []
	for i in _stuk.parts.size():
		if refresh_parts or last_act != _act or _finishing:
			_here[i] = _visible(_stuk.parts[i])
		if not _part_on[i] or _muted.has(i):
			_part_level[i] = 0.0
			continue
		_part_level[i] = _player.level(i)
		candidates.append_array(_part_steps(i, _stuk.parts[i]))
	if not _write_notes(candidates):
		_failed("invalid note in bar")
		return
	_bars += 1
	bar_started.emit(state())


func _failed(reason: String) -> void:
	push_warning("[muziek] %s: %s" % [_stuk.id, reason])
	stop()
	ended.emit()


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
	var zin := _plan.zinnen[_plan.find_phrase(_newest.act, _newest.role, _newest.phrase)]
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
func _read_sheet(sheet_in: Dictionary, tick: int) -> bool:
	_act = sheet_in["act"]
	_role = sheet_in["role"]
	var id := _plan.find_phrase(_act, _role, sheet_in["phrase"])
	_zin = _plan.zinnen[id]
	_round = sheet_in["round"]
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
	if not _player.follow(_act, id, _bar, _round, _bars + 1, _tempo,
			_axes[0], _axes[1], _axes[2], _axes[3]):
		return false
	for i: int in sheet_in["parts"]:
		if not _player.follow_layer(i):
			return false
	var beats: int = _stuk.acts[_act].beats
	var seconds_a_tick := 60.0 / (maxf(_tempo, 1.0) * TICKS)
	var behind := (tick - int(sheet_in["came"])) * seconds_a_tick - cushion
	_bent_tempo = _tempo * (1.0 + clampf(behind / (beats * TICKS * seconds_a_tick), -AHEAD_BEND if _guessed else -FOLLOW_BEND, FOLLOW_BEND))
	_orkest.set_tempo(_bent_tempo)
	return true


func _valid_sheet(data: Dictionary) -> bool:
	for field in ["act", "role", "bar", "bars", "round", "to_flood"]:
		if not data.get(field) is int:
			return false
	if not data.get("phrase") is StringName and not data.get("phrase") is String:
		return false
	if not data.get("run_up") is bool or not data.get("lingering") is bool:
		return false
	if not data.get("parts") is PackedInt32Array or not data.get("axes") is PackedFloat32Array:
		return false
	if data.axes.size() != _axes.size() or data.bars < 1 or data.bars > 2147483647 or data.round < 0 or data.round > 2147483647:
		return false
	if not data.get("tempo") is float or not is_finite(data.tempo) or data.tempo < 1.0 or data.tempo > 5000.0:
		return false
	for value: float in data.axes:
		if not is_finite(value) or value < 0.0 or value > 1.0:
			return false
	for i: int in data.parts:
		if i < 0 or i >= _stuk.parts.size():
			return false
	var id := _plan.find_phrase(data.act, data.role, data.phrase)
	return id >= 0 and data.bar >= 0 and data.bar < _plan.zinnen[id].bars


## Whether the part has anything to play in this act, or in this ending: what
## a sheet shows of the parts while the track plays.
func _visible(part: Partij) -> bool:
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


func _part_steps(index: int, part: Partij) -> Array[Step]:
	var value := _axes[part.axis]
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
		return []
	return _page(index, part, text)


func _write_notes(candidates: Array[Step]) -> bool:
	if candidates.is_empty():
		return true
	var rows := PackedFloat64Array()
	for step in candidates:
		rows.append_array(step.args)
	# As it is played: tick, length, pitch and velocity of each.
	var played: PackedFloat64Array = _player.notes(rows)
	if played.size() != candidates.size() * 4:
		return false
	if sing.is_valid() and not _zin.lyrics.is_empty():
		_sing(candidates, played)
	for i in candidates.size():
		var velocity: float = played[4 * i + 3]
		if velocity == 0.0:
			continue
		var step := candidates[i]
		var instrument := _voice_ids[step.voice]
		if note_down:
			_written.append([step.begin, step.end, instrument, step.midi, velocity, false])
		if _sung.has(step.part):
			continue
		_schedule(instrument, step.midi, _bar_tick + played[4 * i], played[4 * i + 1], velocity, played[4 * i + 2])
	return true


## Words that begin so go on with the note of the bar before.
const HELD := "_"

class SungNote:
	var at: float
	var seconds: float
	var pitch: float
	var velocity: float


## The score and the singers use the same Slarp performance, including its
## timing and accents. Only replace a part once the whole bar fits.
##
## The words of a bar that begin with "_" have its first note go on from the bar
## before: that one is sung as long as both.
func _sing(steps_in_bar: Array[Step], played: PackedFloat64Array) -> void:
	var tick := 60.0 / (_bent_tempo * TICKS)
	var i := 0
	while i < steps_in_bar.size():
		var index := steps_in_bar[i].part
		var part := _stuk.parts[index]
		var first := i
		while i < steps_in_bar.size() and steps_in_bar[i].part == index:
			i += 1
		if part.singer == null or not _zin.lyrics.has(part.line):
			continue
		var words := _words_of(part, _bar)
		if words == "":
			continue
		var notes: Array[SungNote] = []
		for j in range(first, i):
			var note := SungNote.new()
			note.at = maxf(0.0, _behind + played[4 * j] * tick)
			note.seconds = played[4 * j + 1] * tick
			note.pitch = played[4 * j + 2]
			note.velocity = played[4 * j + 3]
			if note.velocity > 0.0:
				notes.append(note)
		if words.begins_with(HELD):
			words = words.trim_prefix(HELD).strip_edges()
			if not notes.is_empty():
				notes.pop_front()
			if _holding.has(index):
				_sung[index] = true
		_holding.erase(index)
		if notes.is_empty() or words == "":
			continue
		if _words_of(part, _bar + 1).begins_with(HELD):
			var on := Patroon.events(_zin.lines[part.line], _bar + 1, _round)
			if not on.is_empty():
				notes[-1].seconds = _behind + (_bar_ticks * (1.0 + float(on[0][1]) * part.length)) * tick - notes[-1].at
				_holding[index] = [_zin, _bar + 1]
		if not _singers.has(index):
			_singers[index] = Mond.new(_orkest, "zang%d" % index)
		if sing.call(_singers[index], part.singer, words, notes):
			_sung[index] = true


func _words_of(part: Partij, bar: int) -> String:
	var lyrics: PackedStringArray = _zin.lyrics.get(part.line, PackedStringArray())
	return lyrics[bar] if bar < lyrics.size() else ""


func _step_singers(at: float) -> void:
	var act: Bedrijf = _stuk.acts[_act]
	var heard := false
	for index in _singers:
		var mouth := _singers[index]
		if mouth.praat != null:
			mouth.near = _orkest.accompaniment_level() * db_to_linear(act.sung_db)
			mouth.step(at)
			heard = heard or mouth.is_heard(at)
	var least := db_to_linear(act.sung_room_db)
	var step := (1.0 - least) * 60.0 / (_bent_tempo * TICKS)
	_room = move_toward(_room, least if heard else 1.0, step / (ROOM_SECONDS if heard else ROOM_BACK_SECONDS))
	_orkest.make_room(_room)


func _close_singers() -> void:
	for mouth in _singers.values():
		mouth.close()
	_singers.clear()
	_sung.clear()
	_holding.clear()
	_room = 1.0
	if _orkest != null:
		_orkest.make_room(1.0)


## The note nearest to `note` that bears the name of this act's key: where a
## drum with a pitch is struck (follow_key), so it is in tune with the rest.
func _key_note(note: int) -> int:
	var act: Bedrijf = _stuk.acts[_act]
	return note + posmod(Harmonie.key(act.key) - note + 6, 12) - 6


## The same musical attack has two spans. The score shows the whole
## written interval, even when the instrument releases the note early.
class Step:
	var part: int
	var begin: float
	var end: float
	var voice: int
	var midi: int
	var tick: int
	var duration: int
	var accent: float
	var chance: float
	var args: PackedFloat64Array

	func row(low: float, high: float, period: int, turn: int) -> Array:
		var result := Array(args)
		result[8] = low
		result[9] = high
		result[10] = period
		result[11] = turn
		return result


func _page(index: int, part: Partij, text: String) -> Array[Step]:
	if not _patterns.has(text):
		_patterns[text] = Patroon.bars(text).map(Patroon.period_of)
	var periods: Array = _patterns[text]
	if periods.is_empty():
		return []
	var segment := _bar % periods.size()
	var period: int = periods[segment]
	if period == 0:
		return steps(part, index, Patroon.events(text, _bar, _round, _rng, true))
	var turn := (_round + _bar / periods.size()) % period
	var key := [index, text, segment, turn, _act, null if part.kind == Partij.Soort.SLAG else _chords]
	if not _pages.has(key):
		_pages[key] = steps(part, index, Patroon.events(text, segment, turn, null, true))
	return _pages[key]


func steps(part: Resource, index: int, events: Array, offset := 0.0) -> Array[Step]:
	var result: Array[Step] = []
	var voice := _voice_ids.find(part.instrument)
	if voice < 0:
		return result
	var pitch: int = _key_note(part.note) if part.follow_key else part.note
	for event: Array in events:
		var word := _read_word(str(event[2]))
		if word.is_empty():
			continue
		var begin := float(event[0])
		var span := float(event[1]) - begin
		var chord := {} if part.kind == Partij.Soort.SLAG else _chord_at(offset + begin)
		var notes := _notes(part.kind, word, chord, part.octave, pitch, part.chord_notes, _key, _scale)
		var first := true
		for i in notes.size():
			var midi := int(notes[i]) + (int(part.transpose) if part is Partij else 0)
			if midi < 0 or midi > 127:
				continue
			var step := Step.new()
			step.part = index
			step.begin = offset + begin
			step.end = step.begin + span
			step.voice = voice
			step.midi = midi
			step.tick = roundi(begin * _bar_ticks)
			step.duration = maxi(1, roundi(span * _bar_ticks * part.length * (0.5 if word.short else 1.0)))
			step.accent = word.loud
			step.chance = event[3] if event.size() > 3 else 1.0
			if part is Partij:
				step.args = PackedFloat64Array([index, voice, midi, step.tick, step.duration, step.accent, i * part.roll,
						step.chance, 0.0, 2.0, 1, 0, int(first)])
			result.append(step)
			first = false
	return result


static func _notes(kind: Partij.Soort, word: Dictionary, chord: Dictionary, octave: int, note: int, chord_notes: int,
		key: int, scale: Array) -> Array:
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
	return [Harmonie.degree(key, scale, number if number != 0 else 1, high, alter)]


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
				var events := Patroon.events(steek.pattern, 0, round, _rng)
				for step in steps(steek, -1, events, float(tick - _bar_tick) / _bar_ticks):
					var loud := step.accent * steek.velocity
					if note_down:
						_written.append([step.begin, step.end, steek.instrument, step.midi, loud, true])
					_schedule(steek.instrument, step.midi, tick + step.tick, step.duration, loud, step.midi)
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
