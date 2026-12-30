extends "res://core/module.gd"
## Tries the music without a sound: the notation (patroon.gd), the harmony
## (harmonie.gd), the conductor (dirigent.gd) on an orchestra that only
## writes down what it is asked to play, every track of the music module
## next to it, and that module itself on a headless peer.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn \
##     --with=muziek:res://modules/muziek/muziek.tscn \
##     --with=test:res://tests/muziek_module.gd
##
## --muziek-verslag=FILE also writes, for every track and every match below,
## what was played (notes per instrument and act) as JSON, to read or plot.
##
## Prints MUZIEK PASS or MUZIEK FAIL: why, and exits 0 or 1.

const Dirigent = preload("res://modules/muziek/dirigent.gd")
const Harmonie = preload("res://modules/muziek/harmonie.gd")
const Orkest = preload("res://modules/muziek/orkest.gd")
const Patroon = preload("res://modules/muziek/patroon.gd")

const TICKS := Orkest.TICKS
## The tracks whose third act is the heavy stomp at 105.
const STOMP := ["zomeravond", "dwaallicht"]
## The pieces of a place, not of a match: one act and no ending.
const HOF := ["gildehof"]


## An orchestra without an engine: it keeps a list of what it was asked.
class NepOrkest extends "res://modules/muziek/orkest.gd":
	var notes: Array = []       # [tick, on, id, midi, velocity, pitch, share of a tick]
	var values: Dictionary = {} # "id.property" -> value
	var effects: Dictionary = {}
	var ids: Array = []
	var tempo := 0.0
	var running := false
	var now := 0
	var room := 1.0

	func make_room(share: float) -> void:
		room = share

	func open(_bus: StringName, _volume_db: float, _lookahead: float, _unheard := false) -> bool:
		return true

	func is_open() -> bool:
		return true

	func set_instruments(klanken: Array) -> void:
		ids.clear()
		for klank: Klank in klanken:
			if klank != null:
				ids.append(klank.id)

	func has_instrument(id: StringName) -> bool:
		return ids.has(id)

	func refresh() -> void:
		pass

	func set_value(id: StringName, property: StringName, value: float) -> void:
		values["%s.%s" % [id, property]] = value

	func release_value(id: StringName, property: StringName) -> void:
		values.erase("%s.%s" % [id, property])

	func set_engine(parameter: StringName, value: float) -> void:
		effects[parameter] = value

	func set_tempo(bpm: float) -> void:
		tempo = bpm

	func note_on(id: StringName, midi: float, velocity: float, late: float = 0.0) -> void:
		notes.append([now, true, id, roundi(midi), velocity, midi, late])

	func note_off(id: StringName, midi: float) -> void:
		notes.append([now, false, id, roundi(midi), 0.0, midi])

	func all_off() -> void:
		pass

	func start() -> void:
		running = true
		now = 0

	func stop() -> void:
		running = false

	## Lets the clock tick, as the engine would.
	func advance(ticks: int) -> void:
		for i in ticks:
			if not running:
				return
			ticked.emit(now)
			now += 1


## A conductor that remembers what it had played in each bar, as it was asked for:
## the ticks into the bar to a thousandth, instrument, key, length, loudness, pitch.
class Schrijver extends "res://modules/muziek/dirigent.gd":
	var bars := {}    # bar count -> Array of texts
	var struck := {}  # bar count -> Array of "instrument key"

	func _schedule(instrument: StringName, midi: int, on: float, ticks: float, velocity: float, pitch: float) -> void:
		if not bars.has(_bars + 1):
			bars[_bars + 1] = []
			struck[_bars + 1] = []
		bars[_bars + 1].append("%.3f %s %d %d %.4f %.4f" % [on - _bar_tick, instrument, midi, ticks, velocity, pitch])
		struck[_bars + 1].append("%s %d" % [instrument, midi])
		super(instrument, midi, on, ticks, velocity, pitch)


var _problems: Array[String] = []
var _report: Dictionary = {}


func _module_start() -> void:
	_notation()
	_harmony()
	_conductor()
	_between_two_ticks()
	_two_parts_of_one_player()
	_tide()
	_clocks()
	_together()
	_drums_in_key()
	_tracks()
	_sung_melody()
	_singers()
	await _module_on_a_headless_peer()
	_answers()
	_attack()
	_hub()
	if ctx.args.has("muziek-verslag"):
		var file := FileAccess.open(str(ctx.args["muziek-verslag"]), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t"))
	print("MUZIEK PASS" if _problems.is_empty() else "MUZIEK FAIL: " + "; ".join(_problems))
	get_tree().quit(0 if _problems.is_empty() else 1)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_problems.append(what)


func _same(found: Variant, wanted: Variant, what: String) -> void:
	if str(found) != str(wanted):
		_problems.append("%s: %s, not %s" % [what, found, wanted])


# --- patroon.gd --------------------------------------------------------------

## Events as text: "begin-end word" in hundredths of the bar.
func _shown(text: String, bar: int = 0, round: int = 0, rng: RandomNumberGenerator = null) -> String:
	var out: Array[String] = []
	for event: Array in Patroon.events(text, bar, round, rng):
		out.append("%d-%d %s" % [roundi(float(event[0]) * 100.0), roundi(float(event[1]) * 100.0), event[2]])
	return ", ".join(out)


func _notation() -> void:
	_same(_shown("1 2 3 4"), "0-25 1, 25-50 2, 50-75 3, 75-100 4", "four steps")
	_same(_shown("1 _ 3 ~"), "0-50 1, 50-75 3", "a hold and a rest")
	_same(_shown("1 [2 3] 4*2 5@2"), "0-20 1, 20-30 2, 30-40 3, 40-50 4, 50-60 4, 60-100 5", "group, times, weight")
	_same(_shown("[1,3,5] ~"), "0-50 1, 0-50 3, 0-50 5", "a stack")
	_same(_shown("<1 2> 3", 0, 0), "0-50 1, 50-100 3", "alternation, round 0")
	_same(_shown("<1 2> 3", 0, 1), "0-50 2, 50-100 3", "alternation, round 1")
	_same(_shown("x(3,8)"), "0-13 x, 38-50 x, 75-88 x", "Euclid 3 over 8")
	_same(_shown("x(3,8,1)"), "25-38 x, 63-75 x, 88-100 x", "Euclid turned")
	_same(_shown("1 | 2 2", 1), "0-50 2, 50-100 2", "second bar")
	_same(_shown("<1 2> | 3", 2), "0-100 2", "the pattern comes round: next round")
	_same(Patroon.bar_count("1 | 2 | 3"), 3, "bar count")
	_same(Patroon.bar_count(""), 0, "an empty pattern has no bars")
	_same(Patroon.word_at("I | IV V", 1, 0.6), "V", "word at a moment")
	_check(Patroon.error_in("[1 2") != "", "a missing ] is no error")
	_check(Patroon.error_in("<1 2") != "", "a missing > is no error")
	_check(Patroon.error_in("1 [2 3]*2 <4 5>? x(3,8) | ~ _") == "", "a sound pattern has an error: " + Patroon.error_in("1 [2 3]*2 <4 5>? x(3,8) | ~ _"))
	_same(Patroon.events("x*8?", 0).size(), 8, "without dice every ? plays")
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var first := _shown("x*16?", 0, 0, dice)
	dice.seed = 7
	_same(_shown("x*16?", 0, 0, dice), first, "the same dice, the same notes")
	var played := Patroon.events("x*16?", 0, 0, dice).size()
	_check(played > 0 and played < 16, "? played %d of 16" % played)
	dice.seed = 3
	_same(Patroon.events("x*200?0.9", 0, 0, dice).size() < 60, true, "?0.9 leaves most out")


# --- harmonie.gd -------------------------------------------------------------

func _harmony() -> void:
	_same(Harmonie.key("Bb"), 10, "key Bb")
	_same(Harmonie.key("F#"), 6, "key F#")
	var major: Array = Harmonie.scale("majeur")
	_same(Harmonie.degree(0, major, 1, 4), 60, "degree 1 in C4")
	_same(Harmonie.degree(0, major, 8, 4), 72, "degree 8")
	_same(Harmonie.degree(0, major, 0, 4), 59, "degree 0 is the note below")
	_same(Harmonie.degree(7, major, 5, 4), 74, "degree 5 of G")
	_same(Harmonie.degree(9, Harmonie.scale("harmonisch"), 7, 4), 80, "the leading note of A minor")
	_same(Harmonie.note_name(61), "C#4", "note name")
	_same(Harmonie.chord("V7", 0)["root"], 7, "V7 root")
	_same(Harmonie.chord("V7", 0)["tones"], [0, 4, 7, 10], "V7 tones")
	_same(Harmonie.chord("ii", 0)["tones"], [0, 3, 7], "ii is minor")
	_same(Harmonie.chord("bVI", 0)["root"], 8, "bVI root")
	_same(Harmonie.chord("V7/V", 0)["root"], 2, "V7/V root")
	_same(Harmonie.chord("vii°7", 0)["tones"], [0, 3, 6, 9], "diminished seventh")
	_same(Harmonie.chord("iiø7", 0)["tones"], [0, 3, 6, 10], "half diminished")
	_same(Harmonie.chord("IV", 7)["root"], 0, "IV in G")
	var first: Dictionary = Harmonie.chord("V7^1", 0)
	var tones: Array = []
	for number in range(1, 6):
		tones.append(Harmonie.chord_tone(first, number, 3))
	_same(tones, [59, 62, 65, 67, 71], "V7 with its third in the bass, upward")
	_same(Harmonie.chord_root(first, 3), 55, "its root all the same")
	_same(Harmonie.voicing(Harmonie.chord("I", 0), 66, 3), [60, 64, 67], "I close around F#4")
	_same(Harmonie.voicing(Harmonie.chord("V", 0), 66, 3), [62, 67, 71], "V close around F#4")
	_same(Harmonie.voicing(Harmonie.chord("I", 0), 66, 5), [55, 60, 64, 67, 72], "five notes of a triad")
	_check(Harmonie.problem_in("IV") == "" and Harmonie.problem_in("bVII7") == "" and Harmonie.problem_in("V7^3/ii") == "", "good chords have a problem")
	_check(Harmonie.problem_in("H") != "" and Harmonie.problem_in("Vx") != "" and Harmonie.problem_in("V^5") != "", "bad chords have none")


# --- dirigent.gd on a small track --------------------------------------------

func _klank(id: StringName) -> Klank:
	var klank := Klank.new()
	klank.id = id
	klank.osc_mix = 1.0
	return klank


func _zin(id: StringName, bars: int, chords: String, lines: Dictionary = {}) -> Zin:
	var zin := Zin.new()
	zin.id = id
	zin.bars = bars
	zin.chords = chords
	for line: String in lines:
		zin.lines[StringName(line)] = lines[line]
	return zin


func _small_track() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"klein"
	stuk.instruments = [_klank(&"a"), _klank(&"b"), _klank(&"k")]
	var one := Bedrijf.new()
	one.key = "C"
	one.scale = "majeur"
	one.tempo = 90.0
	one.tempo_rise = 10.0
	one.phrases = [
		_zin(&"A", 2, "I | V7", {"melodie": "1 2 3 4 | 5 _ _ ~"}),
		_zin(&"B", 2, "IV | I", {"melodie": "4 _ 6 _ | 5 _ 3 _"}),
	]
	one.phrases[1].pressure_from = 0.5
	one.bridge = _zin(&"brug", 1, "V7", {"melodie": "5 6 7 8"})
	one.force_low = 0.2
	one.force_high = 0.8
	var two := Bedrijf.new()
	two.key = "A"
	two.scale = "harmonisch"
	two.tempo = 105.0
	two.phrases = [_zin(&"C", 4, "i | iv | V7 | i", {"melodie": "1 ~ ~ ~"})]
	two.force_low = 0.3
	two.force_high = 0.9
	two.madness_low = 0.2
	two.madness_high = 0.9
	stuk.acts = [one, two]

	var melody := Partij.new()
	melody.label = "melodie"
	melody.instrument = &"a"
	melody.line = &"melodie"
	melody.wander = 0.0
	var chords := Partij.new()
	chords.label = "akkoorden"
	chords.instrument = &"b"
	chords.kind = Partij.Soort.VLAK
	chords.patterns = PackedStringArray(["x ~ ~ ~", "x ~ x ~"])
	chords.thresholds = PackedFloat32Array([0.5])
	chords.wander = 0.0
	var kick := Partij.new()
	kick.label = "stamp"
	kick.instrument = &"k"
	kick.kind = Partij.Soort.SLAG
	kick.note = 36
	kick.patterns = PackedStringArray(["x x x x"])
	kick.acts = PackedInt32Array([2])
	kick.axis = Partij.As.WAAN
	kick.from = 0.5
	kick.enter_every = 2
	var last := Partij.new()
	last.label = "slot"
	last.instrument = &"a"
	last.line = &"melodie"
	last.phrases = PackedStringArray(["slot"])
	stuk.parts = [melody, chords, kick, last]

	var control := Sturing.new()
	control.instrument = &"b"
	control.parameter = &"cutoff"
	control.axis = Partij.As.DRUK
	control.low = 0.2
	control.high = 1.0
	stuk.controls = [control]
	var steek := Steek.new()
	steek.id = &"lek"
	steek.instrument = &"a"
	steek.pattern = "8 ~ ~ ~"
	stuk.stingers = [steek]
	stuk.ending_won = _zin(&"slot", 1, "I", {"melodie": "1 _ _ _"})
	stuk.breath = 0.0
	return stuk


## The notes one instrument began, as "tick:midi".
func _ons(orkest: NepOrkest, id: StringName, from: int = 0, to: int = 1 << 30) -> Array:
	var out: Array = []
	for note: Array in orkest.notes:
		if note[1] and note[2] == id and int(note[0]) >= from and int(note[0]) < to:
			out.append("%d:%d" % [note[0], note[3]])
	return out


## What is wrong with a list of notes: a note begun twice, or stopped while
## it did not sound, or still sounding at the end. "" when it is sound.
func _wrong_notes(orkest: NepOrkest, must_be_silent: bool) -> String:
	var ringing := {}
	for note: Array in orkest.notes:
		var key := "%s:%d" % [note[2], note[3]]
		if note[1]:
			if ringing.has(key):
				return "%s was struck at tick %d while it sounded" % [key, note[0]]
			ringing[key] = note[5]
		else:
			if not ringing.has(key):
				return "%s was stopped at tick %d while it did not sound" % [key, note[0]]
			if ringing[key] != note[5]:
				return "%s was struck at %f and stopped at %f, tick %d" % [key, ringing[key], note[5], note[0]]
			ringing.erase(key)
	if must_be_silent and not ringing.is_empty():
		return "still sounding at the end: %s" % [ringing.keys()]
	return ""


## A voice that remembers when it was struck and how high.
class NepStem extends Node:
	var now := 0
	var struck: Array = []

	func set_note_on(pitch: float, _loud: float) -> void:
		struck.append([now, snappedf(pitch * 12.0 + 60.0, 0.001)])

	func set_note_off(pitch: float) -> void:
		struck.append([-now, snappedf(pitch * 12.0 + 60.0, 0.001)])

	func set_all_notes_off() -> void:
		pass


## The real orchestra without its engine: a note that asks for it begins within
## its tick, and one between two samples always takes the same.
func _between_two_ticks() -> void:
	var orkest := Orkest.new()
	var stem := NepStem.new()
	orkest._voices[&"luit"] = stem
	orkest._between[&"luit"] = Orkest._halfway(PackedInt32Array([62, 50, 56, 67]))
	orkest.ticked.connect(func(index: int) -> void:
		if index == 1:
			orkest.note_on(&"luit", 60.02, 0.5, 0.5)
			orkest.note_on(&"luit", 59.1, 0.5, 0.99)
			orkest.note_on(&"luit", 59.02, 0.5, 0.0)
		elif index == 2:
			orkest.note_off(&"luit", 59.02))
	for step in 4 * Orkest.FINE:
		stem.now = step
		orkest._on_step()
	_same(stem.struck, [[Orkest.FINE, 58.98], [Orkest.FINE + Orkest.FINE / 2, 60.02], [2 * Orkest.FINE - 1, 58.9],
			[-2 * Orkest.FINE, 58.98]], "notes between two ticks")
	stem.free()
	orkest.free()


## One player does not strike one string twice at once; a machine does as it is told.
func _two_parts_of_one_player() -> void:
	for loose: float in [0.0, 6.0]:
		var stuk := _small_track()
		stuk.instruments[0].loose = loose
		var second: Partij = stuk.parts[0].duplicate()
		second.length = 0.5
		stuk.parts.append(second)
		var orkest := NepOrkest.new()
		var dirigent := Dirigent.new()
		dirigent.start(stuk, orkest)
		orkest.advance(4 * TICKS * 8 + TICKS)
		dirigent.stop()
		var struck := orkest.notes.filter(func(note: Array) -> bool: return note[1] and note[2] == &"a").size()
		_check(struck == 42 if loose == 0.0 else struck >= 21 and struck < 25, "two parts in unison, %.0f ms loose: %d notes struck" % [loose, struck])
		_same(_wrong_notes(orkest, false), "", "two parts in unison, %.0f ms loose" % loose)
		orkest.free()


func _conductor() -> void:
	var stuk := _small_track()
	_same(Dirigent.problems(stuk), PackedStringArray(), "the small track is sound")
	var broken := _small_track()
	broken.acts[0].phrases[0].chords = "I | Q"
	broken.parts[0].instrument = &"niemand"
	broken.parts[1].patterns[0] = "[x"
	broken.parts[2].patterns[0] = "x zz"
	_same(Dirigent.problems(broken).size(), 4, "four things wrong with the broken track: %s" % [Dirigent.problems(broken)])

	var bar := 4 * TICKS
	var orkest := NepOrkest.new()
	var dirigent := Dirigent.new()
	var invalid := _small_track()
	invalid.acts[0].beats = 33
	dirigent.start(invalid, orkest)
	_check(not dirigent.is_playing() and not orkest.running, "an invalid Slarp score started the clock")
	var seen: Array = []  # "act phrase bar" at every bar line
	dirigent.bar_started.connect(func(now: Dictionary) -> void: seen.append("%d %s %d" % [now["act"], now["phrase"], now["bar"]]))
	dirigent.start(stuk, orkest)
	_check(dirigent.is_playing(), "the conductor does not play after start")
	orkest.advance(1)
	# Reject a late row of another player's batch without resetting this bar.
	var other := Dirigent.new()
	var second := NepOrkest.new()
	var bad_chord := _small_track()
	bad_chord.parts[1].roll = -1.0
	other.start(bad_chord, second)
	second.advance(1)
	_check(not other.is_playing() and not second.running and second.notes.is_empty(),
			"a rejected chord left a partial bar playing")
	other.stop()
	second.free()
	orkest.advance(2 * bar - 1)
	_same(_ons(orkest, &"a"), ["0:60", "96:62", "192:64", "288:65", "384:67"], "the melody of phrase A")
	_same(_ons(orkest, &"b"), ["0:60", "0:64", "0:67", "384:62", "384:67", "384:71"], "the chords under it")
	_same(_ons(orkest, &"k"), [], "no kick in act 1")
	var held := -1
	for note: Array in orkest.notes:
		if not note[1] and note[2] == &"a" and int(note[3]) == 67:
			held = int(note[0])
	_same(held, 384 + roundi(288 * 0.95), "the held note stops after three beats, a little short")
	_same(orkest.tempo, 90.0, "tempo at no pressure")
	_same(orkest.values.get("b.cutoff"), 0.2, "the control at no pressure")
	_same(dirigent.state()["chord"], "V7", "the chord of the second bar")
	_same(dirigent.written(), [], "notes kept for a score nobody asked for")
	_check(dirigent.place() > 1.9 and dirigent.place() <= 2.1, "after two bars the music is at %s" % dirigent.place())
	_check(dirigent.place(0.5) < dirigent.place(), "what is heard is not behind what is written")

	# The same two bars, kept for the score.
	var kept := Dirigent.new()
	var pages: Array = []
	kept.note_down = true
	kept.bar_started.connect(func(_now: Dictionary) -> void: pages.append(kept.written()))
	_same(kept.place(), -1.0, "the place before the start")
	kept.start(stuk, NepOrkest.new())
	(kept.get(&"_orkest") as NepOrkest).advance(2 * bar)
	var melody: Array = []
	for note: Array in pages[0]:
		if note[2] == &"a":
			melody.append([note[0], note[1], note[3], note[5]])
	_same(melody, [[0.0, 0.25, 60, false], [0.25, 0.5, 62, false], [0.5, 0.75, 64, false], [0.75, 1.0, 65, false]], "the first bar in the score")
	_check(pages[1].any(func(note: Array) -> bool: return note[2] == &"a" and note[3] == 67 and is_equal_approx(note[1] - note[0], 0.75)),
			"the held note is not three beats long in the score: %s" % [pages[1]])

	# Calm: phrase A again and again. Under pressure: B joins in.
	orkest.advance(2 * bar)
	dirigent.pressure = 0.8
	orkest.advance(4 * bar)
	_same(seen, ["1 A 1", "1 A 2", "1 A 1", "1 A 2", "1 B 1", "1 B 2", "1 A 1", "1 A 2"], "phrases by pressure")
	_same(orkest.tempo, 98.0, "tempo under pressure")
	_check(is_equal_approx(float(orkest.values.get("b.cutoff")), 0.84), "the control under pressure is %s" % [orkest.values.get("b.cutoff")])
	_same(_ons(orkest, &"b", 6 * bar, 7 * bar).size(), 6, "the fuller chord pattern under pressure")

	# A stinger asked for in the middle of a beat sounds on the next one.
	orkest.advance(10)
	dirigent.sting(&"lek")
	orkest.advance(TICKS)
	_check(_ons(orkest, &"a", 8 * bar, 9 * bar).has("%d:72" % (8 * bar + TICKS)), "no stinger on the next beat: %s" % [_ons(orkest, &"a", 8 * bar, 9 * bar)])

	# On to act 2: the bridge first, then the new key, tempo and parts.
	dirigent.progress = 0.6
	dirigent.pressure = 0.3
	orkest.advance(2 * bar - TICKS - 10)
	seen.clear()
	orkest.advance(5 * bar)
	_same(seen, ["1 brug 1", "2 C 1", "2 C 2", "2 C 3", "2 C 4"], "the way to act 2")
	_same(orkest.tempo, 105.0, "tempo of act 2")
	_same(_ons(orkest, &"a", 11 * bar, 12 * bar), ["%d:69" % (11 * bar)], "the key note of A minor")
	_same(_ons(orkest, &"k", 11 * bar, 15 * bar), [], "madness 0.41: no kick yet")
	# The kick comes in under pressure, at a bar that divides by two, and
	# stays through a dip just under its window.
	dirigent.pressure = 0.6
	orkest.advance(4 * bar)
	_same(_ons(orkest, &"k", 15 * bar, 16 * bar).size(), 4, "the kick at madness 0.62")
	dirigent.pressure = 0.4
	orkest.advance(bar)
	_same(_ons(orkest, &"k", 19 * bar, 20 * bar).size(), 4, "the kick stays at madness 0.48, just under its window")
	dirigent.pressure = 0.1
	orkest.advance(2 * bar)
	_same(_ons(orkest, &"k", 21 * bar, 22 * bar).size(), 0, "the kick leaves at madness 0.27")
	var parts: Array = dirigent.state()["parts"]
	_check(parts.size() == 4 and parts[0]["on"] and not parts[2]["on"], "the parts in state(): %s" % [parts])

	# A muted part writes nothing.
	dirigent.mute_part(0, true)
	orkest.advance(bar)
	_same(_ons(orkest, &"a", 22 * bar, 23 * bar), [], "a muted melody")
	dirigent.mute_part(0, false)

	# The ending: one bar, then silence, and every note has stopped.
	var ended := [false]
	dirigent.ended.connect(func() -> void: ended[0] = true)
	dirigent.finish(true)
	seen.clear()
	orkest.advance(4 * bar)
	_same(seen, ["2 slot 1"], "the ending plays once")
	_same(_ons(orkest, &"a", 23 * bar), ["%d:69" % (23 * bar)], "only the part that names the ending plays it")
	_same(_ons(orkest, &"b", 23 * bar), [], "the other parts are silent in the ending")
	_check(ended[0] and not dirigent.is_playing() and not orkest.running, "the music did not end after its ending")
	_same(_wrong_notes(orkest, true), "", "the notes of the small track")

	# The same match twice gives the same notes, also with dice in the patterns.
	stuk.parts[1].patterns[1] = "x*8?"
	stuk.parts[1].loose = 12.0
	stuk.parts[1].wander = 0.2
	var runs: Array = []
	for run in 2:
		var again := NepOrkest.new()
		var conductor := Dirigent.new()
		conductor.pressure = 0.9
		conductor.start(stuk, again)
		again.advance(12 * bar)
		conductor.stop()
		runs.append(str(again.notes))
		again.free()
	_check(runs[0] == runs[1], "two runs of the same match differ")
	_check(runs[0].length() > 2000, "the runs with dice played next to nothing")
	orkest.free()


## The small track with a lull in its first act: a rest phrase, a cadence
## and a pickup, a part for each, and the other parts kept to the flood.
func _tide_track() -> Stuk:
	var stuk := _small_track()
	stuk.instruments.append(_klank(&"r"))
	var one := stuk.acts[0]
	one.rest_phrases = [_zin(&"R", 2, "I | IV", {"rust": "1 _ 3 _ | 4 _ _ _"})]
	one.cadence = _zin(&"cad", 1, "V7", {"sluit": "5 _ _ _"})
	one.pickup = _zin(&"op", 2, "V | V7")
	for i in 3:
		stuk.parts[i].tide = Partij.Tij.VLOED
	var rest := Partij.new()
	rest.label = "rust"
	rest.instrument = &"r"
	rest.line = &"rust"
	rest.tide = Partij.Tij.EB
	rest.wander = 0.0
	var close := Partij.new()
	close.label = "sluit"
	close.instrument = &"r"
	close.line = &"sluit"
	close.phrases = PackedStringArray(["cad"])
	close.wander = 0.0
	var lead := Partij.new()
	lead.label = "opmaat"
	lead.instrument = &"k"
	lead.kind = Partij.Soort.SLAG
	lead.note = 40
	lead.patterns = PackedStringArray(["x x x x"])
	lead.phrases = PackedStringArray(["op"])
	stuk.parts.append_array([rest, close, lead])
	var built := Steek.new()
	built.id = &"bouw"
	built.instrument = &"r"
	built.pattern = "<1 3 5> ~ ~ ~"
	stuk.stingers.append(built)
	return stuk


## Lets the clock tick while a clock of the game runs down to a flood, `to`
## seconds away, as the module would tell of it. With `comes` the flood
## begins when that clock is at zero. `rate` is how many seconds of music go
## in a second of that clock. Returns the tick the flood fell on.
func _run_to_flood(orkest: NepOrkest, dirigent: Dirigent, to: float, ticks: int, comes: bool = true,
		flood_progress: float = -1.0, rate: float = 1.0) -> int:
	var left := to
	var at := -1
	dirigent.flood_progress = flood_progress
	for i in ticks:
		if at == -1:
			dirigent.flood_in = maxf(left, 0.0)
			if left <= 0.0 and comes:
				at = orkest.now
				dirigent.rest = 0.0
				dirigent.flood_in = -1.0
				dirigent.flood_progress = -1.0
				if flood_progress >= 0.0:
					dirigent.progress = flood_progress
		orkest.advance(1)
		left -= 60.0 / (maxf(orkest.tempo, 1.0) * TICKS) / rate
	return at


## The clock to the flood is the game's and the bars run on the sound
## card's. Where the two differ by a few hundredths (as they do without a
## sound card) the conductor measures it and the wave still falls on its bar.
func _clocks() -> void:
	var bar := 4 * TICKS
	var bar_seconds := 4 * 60.0 / 90.0
	for rate: float in [0.97, 1.03]:
		var orkest := NepOrkest.new()
		var dirigent := Dirigent.new()
		var lines: Array = []   # [tick, "act phrase bar"]
		dirigent.bar_started.connect(func(now: Dictionary) -> void:
			lines.append([orkest.now, "%d %s %d" % [now["act"], now["phrase"], now["bar"]]]))
		dirigent.rest = 1.0
		dirigent.start(_tide_track(), orkest)
		orkest.advance(2 * bar)
		lines.clear()
		var flood := _run_to_flood(orkest, dirigent, 8.0 * bar_seconds, 10 * bar, true, -1.0, rate)
		var first := -1
		for i in lines.size():
			if str(lines[i][1]) == "1 A 1":
				first = i
				break
		_check(first >= 2 and str(lines[first - 1][1]) == "1 op 2", "the run-up on a clock at %.2f: %s" % [rate, lines])
		_check(first >= 0 and absi(int(lines[first][0]) - flood) <= 3,
				"on a clock at %.2f the flood fell on tick %d and its first bar on %d" % [rate, flood, lines[maxi(first, 0)][0]])
		_check(absf(float(dirigent.state()["clock_rate"]) - rate) < 0.002,
				"a clock at %.2f was measured as %.4f" % [rate, dirigent.state()["clock_rate"]])
		dirigent.stop()
		orkest.free()


## Two peers on one match: the host's conductor decides, the guest's is
## handed its sheets late and unevenly, on a sound card of another speed, and
## joins halfway. The guest's own match says something else all the while.
## Every bar has to be the same notes, and never far behind.
func _together() -> void:
	for id: String in ["windeken", "zomeravond", "dwaallicht", "springtij"]:
		for speed: float in [0.985, 1.0, 1.01]:
			_play_together(load("res://modules/muziek/stukken/%s.tres" % id), speed)
		_play_together(load("res://modules/muziek/stukken/%s.tres" % id), 1.0, true)

	# A guest never makes up a bar: it waits for its host.
	var orkest := NepOrkest.new()
	var dirigent := Dirigent.new()
	dirigent.follows = true
	dirigent.start(_tide_track(), orkest)
	orkest.advance(60 * TICKS)
	_same(orkest.notes.size(), 0, "notes of a guest that still waits for its host")
	var host_orkest := NepOrkest.new()
	var host := Dirigent.new()
	host.progress = 0.9
	host.start(_tide_track(), host_orkest)
	host_orkest.advance(1)
	var sheet := host.sheet()
	_check(not dirigent.hand(sheet.merged({"axes": PackedFloat32Array([0.0])}, true)), "a truncated sheet was accepted")
	_check(not dirigent.hand(sheet.merged({"bar": -1}, true)), "an impossible bar was accepted")
	_check(dirigent.hand(sheet), "a sheet of the same track was refused")
	_check(dirigent.hand(sheet), "a duplicate sheet was not acknowledged")
	orkest.advance(4 * TICKS)
	_check(not orkest.notes.is_empty() and dirigent.state()["act"] == host.state()["act"], "a guest does not begin with its host")
	var bars := int(dirigent.state()["bar_count"])
	orkest.advance(60 * TICKS)
	_same(dirigent.state()["bar_count"], bars + Dirigent.MOST_GUESSES, "bars of a guest whose host fell silent")
	for wrong: Dictionary in [{"track": &"ander"}, {"act": 9}, {"phrase": &"nergens"}, {"parts": PackedInt32Array([99])}]:
		_check(not dirigent.hand(sheet.merged(wrong, true)), "a sheet with %s was taken" % [wrong])
	for one: Dirigent in [host, dirigent]:
		one.stop()
	orkest.free()
	host_orkest.free()


## With `bad` one bar in six comes 0.2 to 0.7 seconds later (a packet lost and
## sent again), and from 80 seconds on every bar comes 0.3 seconds later.
func _play_together(stuk: Stuk, speed: float, bad: bool = false) -> void:
	const STEP := 0.002
	const JOINS := 21.0
	const SECONDS := 150.0
	var what := "%s, guest at %.3f%s" % [stuk.id, speed, ", bad network" if bad else ""]
	var guessed := {}             # bar count -> true
	var ended := {}               # bar count -> true for the last bar of an ending
	var gap := 0.0                # the longest the guest stood still at a bar line
	var other := 0                # guesses with other notes, however and whenever struck
	var orkesten: Array = [NepOrkest.new(), NepOrkest.new()]
	var peers: Array = [Schrijver.new(), Schrijver.new()]
	var began: Array = [{}, {}]   # bar count -> [second, tick]
	var post: Array = []          # [second it arrives, sheet]
	var chance := RandomNumberGenerator.new()
	chance.seed = 7
	var now := [0.0]
	for i in 2:
		peers[i].linger = true
		peers[i].bar_started.connect(func(state: Dictionary) -> void:
			began[i][state["bar_count"]] = [now[0], orkesten[i].now]
			if i == 1 and state["ending"] and state["bar"] == state["bars"]:
				ended[state["bar_count"]] = true
			if i == 1 and state["guessed"]:
				guessed[state["bar_count"]] = true
			if i == 0:
				var at: float = now[0] + 0.03 + chance.randf_range(0.0, 0.05)
				if bad:
					at += (chance.randf_range(0.2, 0.7) if chance.randf() < 1.0 / 6.0 else 0.0) + (0.3 if now[0] > 80.0 else 0.0)
				if not post.is_empty():
					at = maxf(at, post.back()[0])
				post.append([at, bytes_to_var(var_to_bytes(peers[0].sheet()))]))
	peers[0].start(stuk, orkesten[0])
	peers[1].follows = true
	var ran := [0.0, 0.0]
	var most := 0.0
	while now[0] < SECONDS:
		var t: float = now[0]
		# A match in waves of 25 seconds with a lull of 10 after each.
		peers[0].progress = minf(t / (SECONDS - 20.0), 1.0)
		peers[0].pressure = 0.5 + 0.45 * sin(t / 9.0)
		peers[0].rest = 1.0 if fmod(t, 35.0) > 25.0 else 0.0
		peers[0].flood_in = 35.0 - fmod(t, 35.0) if peers[0].rest > 0.5 else -1.0
		peers[1].pressure = 0.1
		if t >= SECONDS - 20.0 and t - STEP < SECONDS - 20.0:
			peers[0].finish(true)
		if t >= JOINS and not peers[1].is_playing():
			peers[1].start(stuk, orkesten[1])
		while not post.is_empty() and post[0][0] <= t:
			var letter: Array = post.pop_front()
			if peers[1].is_playing():
				_check(peers[1].hand(letter[1]), "%s: a sheet was refused" % what)
		for i in 2:
			if peers[i].is_playing():
				ran[i] += STEP * orkesten[i].tempo / 60.0 * TICKS * (speed if i == 1 else 1.0)
				orkesten[i].advance(int(ran[i]))
				ran[i] -= int(ran[i])
		now[0] += STEP
	var bars: Array = began[1].keys()
	var gaps: Array = []
	var wrong := 0
	for bar: int in bars.slice(0, -1):
		if not began[0].has(bar + 1):
			continue
		var behind: float = began[1][bar][0] - began[0][bar][0]
		most = maxf(most, behind)
		gaps.append(behind)
		if peers[0].bars.get(bar) != peers[1].bars.get(bar):
			wrong += 1
			other += int(peers[0].struck.get(bar) != peers[1].struck.get(bar))
			if bad and not guessed.has(bar):
				_problems.append("%s: bar %d differs and was no guess" % [what, bar])
	for bar: int in bars.slice(1):
		if ended.has(bar - 1):
			continue   # what follows an ending only the host knows
		# Longer than its bar by whole beats' worth of ticks: it stood still.
		var ticks: int = began[1][bar][1] - began[1][bar - 1][1]
		gap = maxf(gap, float(ticks % TICKS))
	_same(gap, 0.0, "%s: ticks the guest stood still" % what)
	_check(bars.size() > 40, "%s: the guest played %d bars" % [what, bars.size()])
	_same(range(bars.min(), bars.max() + 1), bars, "%s: the bars of the guest" % what)
	if bad:
		_check(not guessed.is_empty() and other < guessed.size(), "%s: %d guesses, %d wrong" % [what, guessed.size(), other])
		_check(gaps.back() > 0.35, "%s: the guest did not fall back with its network: %.3f s" % [what, gaps.back()])
	else:
		_same(wrong, 0, "%s: bars with other notes than the host's, of %d" % [what, gaps.size()])
	_check(most < (1.2 if bad else 0.25), "%s: the guest was %.3f s behind" % [what, most])
	_report["samen %s" % what] = {"bars": gaps.size(), "wrong": wrong, "guessed": guessed.size(), "other": other, "most_behind": most,
			"mean_behind": gaps.reduce(func(sum: float, gap: float) -> float: return sum + gap, 0.0) / gaps.size()}
	for i in 2:
		peers[i].stop()
		orkesten[i].free()
	peers.clear()   # each holds a function that holds this list


## The lull between the waves: rest phrases, the cadence into them, the
## run-up out of them, a flood that comes on the clock, early, or never, an
## act that begins with its wave, and the music after the match.
func _tide() -> void:
	var stuk := _tide_track()
	_same(Dirigent.problems(stuk), PackedStringArray(), "the small track with a lull is sound")
	var orphan := _tide_track()
	orphan.parts[6].phrases = PackedStringArray()
	orphan.acts[0].rest_order = PackedStringArray(["Q"])
	_same(Dirigent.problems(orphan).size(), 2, "two things wrong with the lull: %s" % [Dirigent.problems(orphan)])

	var bar := 4 * TICKS
	var bar_seconds := 4 * 60.0 / 90.0
	var orkest := NepOrkest.new()
	var dirigent := Dirigent.new()
	var seen: Array = []    # "act phrase bar" at every bar line
	var lines: Array = []   # [tick, tempo] of the same
	dirigent.bar_started.connect(func(now: Dictionary) -> void:
		seen.append("%d %s %d" % [now["act"], now["phrase"], now["bar"]])
		lines.append([orkest.now, now["tempo"]]))

	# Before the first wave: the rest phrase, and only the part of the ebb.
	dirigent.rest = 1.0
	dirigent.start(stuk, orkest)
	orkest.advance(4 * bar)
	_same(seen, ["1 R 1", "1 R 2", "1 R 1", "1 R 2"], "the lull before the first wave")
	_same(_ons(orkest, &"r", 0, 2 * bar), ["0:60", "192:64", "384:65"], "the part of the ebb")
	_same(_ons(orkest, &"a").size() + _ons(orkest, &"b").size() + _ons(orkest, &"k").size(), 0, "notes of the flood in the lull")
	_check(dirigent.state()["resting"] and is_equal_approx(float(dirigent.state()["rest"]), 1.0), "state() does not tell of the lull")

	# The flood comes with no clock: over at the next bar line, from the top.
	orkest.advance(10)
	dirigent.rest = 0.0
	seen.clear()
	orkest.advance(3 * bar)
	_same(seen, ["1 A 1", "1 A 2", "1 A 1"], "the flood after the lull")
	_same(_ons(orkest, &"r", 5 * bar), [], "the part of the ebb in the flood")
	_same(_ons(orkest, &"a", 5 * bar, 6 * bar).size(), 4, "the melody is back in the flood")
	_check(not dirigent.state()["resting"], "state() still tells of a lull in the flood")

	# The wave is beaten: the cadence, played by the part that names it, then rest.
	dirigent.rest = 1.0
	seen.clear()
	orkest.advance(3 * bar)
	_same(seen, ["1 cad 1", "1 R 1", "1 R 2"], "the way into the lull")
	_same(_ons(orkest, &"r", 8 * bar, 9 * bar), ["%d:67" % (8 * bar)], "the cadence")
	_same(_ons(orkest, &"a", 8 * bar).size() + _ons(orkest, &"b", 8 * bar).size(), 0, "notes of the flood after the cadence began")

	# A clock runs to the flood, 5.2 bars after the next bar line: the bars
	# are counted, the tempo bends, the pickup is the last two and the first
	# bar of the flood falls on the flood.
	seen.clear()
	lines.clear()
	var flood := _run_to_flood(orkest, dirigent, (5.2 + float(bar - 10) / bar) * bar_seconds, 8 * bar)
	_same(seen.slice(0, 6), ["1 R 1", "1 R 2", "1 R 1", "1 op 1", "1 op 2", "1 A 1"], "the run-up to the flood")
	_check(flood > 0 and absi(int(lines[5][0]) - flood) <= 2, "the flood fell on tick %d and its first bar on %d" % [flood, lines[5][0]])
	for i in 5:
		_check(absf(float(lines[i][1]) / 90.0 - 1.0) <= 0.0501 and float(lines[i][1]) < 90.0,
				"bar %d of the lull bent the tempo to %.2f" % [i, lines[i][1]])
	_same(lines[5][1], 90.0, "the tempo of the flood")
	_same(_ons(orkest, &"k", int(lines[3][0]), int(lines[5][0])).size(), 8, "the pickup by the part that names it")
	_same(_ons(orkest, &"r", int(lines[3][0]), int(lines[5][0])), [], "the part of the ebb in the pickup")
	_same(_ons(orkest, &"k", int(lines[5][0])), [], "the pickup after the flood began")

	# The flood is called early: no pickup, over at the next bar line.
	dirigent.rest = 1.0
	orkest.advance(int(lines.back()[0]) + bar - orkest.now + 3 * bar)
	seen.clear()
	dirigent.flood_in = 8.0 * bar_seconds
	orkest.advance(2 * bar)
	dirigent.rest = 0.0
	dirigent.flood_in = -1.0
	orkest.advance(bar)
	_same(seen.slice(-2), ["1 R 2", "1 A 1"], "a flood called early")

	# A flood that never comes: after the pickup the act plays three bars,
	# then the music goes back to the lull and no longer counts.
	dirigent.rest = 1.0
	orkest.advance(int(lines.back()[0]) + bar - orkest.now + 3 * bar)
	seen.clear()
	_run_to_flood(orkest, dirigent, (3.0 + float(bar) / bar) * bar_seconds, 13 * bar, false)
	_same(seen.slice(0, 11), ["1 R 1", "1 R 2", "1 op 1", "1 op 2", "1 A 1", "1 A 2", "1 A 1", "1 cad 1", "1 R 1", "1 R 2", "1 R 1"],
			"a flood that never came")

	# The flood that brings act 2: the bridge is the run-up and the act
	# begins with the wave.
	dirigent.flood_in = -1.0
	dirigent.rest = 0.0
	orkest.advance(int(lines.back()[0]) + bar - orkest.now + 2 * bar)
	dirigent.rest = 1.0
	orkest.advance(4 * bar)
	seen.clear()
	lines.clear()
	flood = _run_to_flood(orkest, dirigent, (4.0 + float(bar) / bar) * bar_seconds, 8 * bar, true, 0.6)
	var first := seen.find("2 C 1")
	_check(first > 0 and seen[first - 1] == "1 brug 1" and str(seen[first - 2]).begins_with("1 R"), "the bridge as the run-up: %s" % [seen])
	_check(first > 0 and absi(int(lines[first][0]) - flood) <= 2, "act 2 began on tick %d and its wave on %d" % [lines[maxi(first, 0)][0], flood])
	_same(_ons(orkest, &"a", int(lines[maxi(first, 1) - 1][0]), int(lines[maxi(first, 0)][0])).size(), 4, "the bridge by the parts of the flood")
	_same(_wrong_notes(orkest, false), "", "the notes of the lull")

	# A stinger counts its own rounds: three in a row climb.
	var before := orkest.notes.size()
	for i in 3:
		dirigent.sting(&"bouw")
		orkest.advance(TICKS)
	var climbed: Array = []
	for note: Array in orkest.notes.slice(before):
		if note[1] and note[2] == &"r":
			climbed.append(note[3])
	_same(climbed, [69, 72, 76], "a stinger that climbs")

	# After the match: the ending, then on in the rest phrases of act 1 for a
	# win, until someone stops it.
	var ended := [false]
	dirigent.ended.connect(func() -> void: ended[0] = true)
	dirigent.linger = true
	dirigent.finish(true)
	orkest.advance(int(lines.back()[0]) + bar - orkest.now)
	seen.clear()
	orkest.advance(5 * bar)
	_same(seen, ["2 slot 1", "1 R 1", "1 R 2", "1 R 1", "1 R 2"], "the music after a won match")
	var now := dirigent.state()
	_check(now["lingering"] and now["resting"] and not now["ending"] and dirigent.is_playing() and not ended[0], "state() after the ending: %s" % [now])
	dirigent.finish(false)
	orkest.advance(2 * bar)
	_check(dirigent.is_playing() and not ended[0], "a second ending stopped the music after the match")
	dirigent.stop()
	_check(not dirigent.is_playing() and not orkest.running, "stop() does not end the music after the match")

	# After a loss it stays in its act, and an act without rest phrases ends.
	dirigent.progress = 0.6
	dirigent.rest = 0.0
	dirigent.start(stuk, orkest)
	orkest.advance(2 * bar)
	stuk.ending_lost = stuk.ending_won
	dirigent.finish(false)
	orkest.advance(4 * bar)
	_check(ended[0] and not dirigent.is_playing(), "a lost match in an act without rest phrases did not end")
	for connection: Dictionary in dirigent.bar_started.get_connections():
		dirigent.bar_started.disconnect(connection["callable"])
	orkest.free()


## A drum with a pitch is struck on the note of its act's key; another drum
## stays where its part says.
func _drums_in_key() -> void:
	var stuk := _small_track()
	var kick: Partij = stuk.parts[2]
	kick.acts = PackedInt32Array()
	kick.axis = Partij.As.KRACHT
	kick.from = 0.0
	kick.enter_every = 1
	kick.note = 28
	kick.follow_key = true
	var plain := kick.duplicate() as Partij
	plain.instrument = &"b"
	plain.follow_key = false
	stuk.parts.append(plain)
	var kettle := Steek.new()
	kettle.id = &"lek"
	kettle.instrument = &"k"
	kettle.kind = Partij.Soort.SLAG
	kettle.pattern = "x ~ ~ ~"
	kettle.note = 52
	kettle.follow_key = true
	stuk.stingers = [kettle]
	_same(Dirigent.problems(stuk), PackedStringArray(), "the track with tuned drums is sound")

	var bar := 4 * TICKS
	var orkest := NepOrkest.new()
	var dirigent := Dirigent.new()
	dirigent.start(stuk, orkest)
	orkest.advance(bar)
	# Act 1 is in C: the E under it (28) goes down to the C (24).
	_same(_pitches(orkest, &"k"), [24], "the kick in C")
	_same(_pitches(orkest, &"b", true), [28], "a drum that does not follow the key")
	dirigent.sting(&"lek")
	orkest.advance(bar)
	_same(_pitches(orkest, &"k"), [24, 48], "the kettle of a stinger in C")
	# Act 2 is in A: up to the A (33), and the kettle to the A over it (57).
	dirigent.progress = 0.6
	orkest.advance(8 * bar)
	var from := orkest.now
	_same(dirigent.state()["act"], 2, "the second act for the drums")
	dirigent.sting(&"lek")
	orkest.advance(2 * bar)
	_same(_pitches(orkest, &"k", false, from), [33, 57], "the kick and the kettle in A")
	_same(_pitches(orkest, &"b", true, from), [28], "the other drum in A")
	dirigent.stop()
	orkest.free()


## The different notes one instrument began from a tick on, low to high.
## `hits`: only those of the drum part, which are below the chords.
func _pitches(orkest: NepOrkest, id: StringName, hits: bool = false, from: int = 0) -> Array:
	var found := {}
	for note: Array in orkest.notes:
		if note[1] and note[2] == id and int(note[0]) >= from and (not hits or int(note[3]) < 40):
			found[int(note[3])] = true
	var out := found.keys()
	out.sort()
	return out


# --- the real tracks ---------------------------------------------------------

## A match as the music hears it: progress and pressure at every bar, by
## how far the match is (0..1).
func _play_match(stuk: Stuk, bars: int, pressure_at: Callable, won: bool) -> Dictionary:
	var orkest := NepOrkest.new()
	var dirigent := Dirigent.new()
	var log: Array = []  # per bar: {act, phrase, tempo, force, madness, from (index in notes)}
	dirigent.bar_started.connect(func(now: Dictionary) -> void:
		var here := 0
		var stray := 0
		for part: Dictionary in now["parts"]:
			here += 1 if part["here"] else 0
			stray += 1 if part["on"] and not part["here"] else 0
		log.append({"act": now["act"], "phrase": str(now["phrase"]), "tempo": now["tempo"], "force": now["force"],
			"madness": now["madness"], "tick": orkest.now, "ending": now["ending"], "here": here, "stray": stray,
			"parts": (now["parts"] as Array).size()})
		var at := float(log.size()) / bars
		dirigent.progress = clampf(at, 0.0, 0.999)
		dirigent.pressure = clampf(float(pressure_at.call(at)), 0.0, 1.0))
	dirigent.progress = 0.0
	dirigent.pressure = clampf(float(pressure_at.call(0.0)), 0.0, 1.0)
	dirigent.start(stuk, orkest)
	var guard := 0
	while log.size() < bars and guard < 4000:
		orkest.advance(TICKS)
		guard += 1
	dirigent.finish(won)
	guard = 0
	while dirigent.is_playing() and guard < 400:
		orkest.advance(TICKS)
		guard += 1
	var out := {"bars": log, "notes": orkest.notes.duplicate(), "ended": not dirigent.is_playing(),
		"wrong": _wrong_notes(orkest, true)}
	dirigent.stop()
	# The listener above holds the conductor it is connected to; let go.
	for connection: Dictionary in dirigent.bar_started.get_connections():
		dirigent.bar_started.disconnect(connection["callable"])
	orkest.free()
	return out


## Per act: notes begun per bar, and which instruments played.
func _summary(played: Dictionary) -> Dictionary:
	var bars: Array = played["bars"]
	var acts := {}
	var at := 0
	for note: Array in played["notes"]:
		if not note[1]:
			continue
		while at + 1 < bars.size() and int(note[0]) >= int(bars[at + 1]["tick"]):
			at += 1
		var act := int(bars[at]["act"])
		if not acts.has(act):
			acts[act] = {"notes": 0, "bars": 0, "instruments": {}, "loudness": 0.0}
		acts[act]["notes"] += 1
		acts[act]["loudness"] += float(note[4])
		acts[act]["instruments"][str(note[2])] = int(acts[act]["instruments"].get(str(note[2]), 0)) + 1
	for line: Dictionary in bars:
		var act := int(line["act"])
		if acts.has(act):
			acts[act]["bars"] += 1
	for act: int in acts:
		acts[act]["per_bar"] = float(acts[act]["notes"]) / maxf(float(acts[act]["bars"]), 1.0)
		acts[act]["loud_per_bar"] = float(acts[act]["loudness"]) / maxf(float(acts[act]["bars"]), 1.0)
	return acts


func _sung_melody() -> void:
	var piece := _small_track()
	piece.parts[0].singer = load("res://modules/muziek/stemmen/smid.tres")
	var phrase := piece.acts[0].phrases[0]
	phrase.lyrics[&"melodie"] = PackedStringArray(["Dag Jan, dag Piet!", "Dag Jan"])
	piece.acts[0].sung_room_db = -6.0
	var band := NepOrkest.new()
	var conductor := Dirigent.new()
	conductor.sing = get_parent().get_node(^"muziek/Babbel").sing
	conductor.start(piece, band)
	band.advance(2 * TICKS)
	_check(absf(linear_to_db(band.room) + 6.0) < 0.1, "the band stands %.1f dB back for a singer, not 6" % -linear_to_db(band.room))
	band.advance(2 * TICKS)
	_same(_ons(band, &"a"), [], "the instrument doubled a sung melody")
	# Two syllables cannot fit on the second bar's single note.
	band.advance(4 * TICKS)
	_same(_ons(band, &"a").size(), 1, "the instrument did not cover a mismatched lyric")
	_check(conductor.state()["lyrics"].is_empty(), "the rejected line left a caption")
	_same(band.room, 1.0, "the band's level when nobody sings")
	conductor.stop()
	band.free()


## Walk every bar at score speed. The room test covers the controls on the audio clock.
## Every bar with words is sung by the voice it was written for: in the flood of
## each act, in its lull, on the way to the next act and in both endings.
func _singers() -> void:
	var piece := load("res://modules/muziek/stukken/ijzeren_ring.tres") as Stuk
	for a in piece.acts.size():
		var act := piece.acts[a]
		var stage := _stage(piece, (a + 0.5) / piece.acts.size())
		var band: NepOrkest = stage[0]
		var conductor: Dirigent = stage[1]
		var bar_ticks := act.beats * Dirigent.TICKS
		var order: Array = Array(act.order) if not act.order.is_empty() else act.phrases.map(func(z: Zin) -> String: return z.id)
		var lines := 0
		for id: String in order:
			var phrase: Zin = act.phrases[act.phrases.find_custom(func(z: Zin) -> bool: return z.id == id)]
			lines += _sung_as_written(phrase, conductor, band, bar_ticks)
		_check(lines > 0, "nobody sings in act %d" % (a + 1))
		conductor.rest = 1.0
		band.advance(bar_ticks + 1)
		_check(conductor.state()["resting"] and conductor.state()["lyrics"].is_empty(), "a singer crossed into the lull")
		band.advance(bar_ticks * act.cadence.bars - bar_ticks - 1)
		var quiet := 0
		for phrase in act.rest_phrases:
			conductor.pressure = (phrase.pressure_from + phrase.pressure_to) / 2.0
			quiet += _sung_as_written(phrase, conductor, band, bar_ticks)
		_check(quiet > 0, "nobody sings in the lull of act %d" % (a + 1))
		conductor.stop()
		band.free()
	for won: bool in [true, false]:
		var stage := _stage(piece, 0.99)
		var band: NepOrkest = stage[0]
		var conductor: Dirigent = stage[1]
		var bar_ticks := piece.acts[-1].beats * Dirigent.TICKS
		conductor.finish(won)
		_check(_sung_as_written(piece.ending_won if won else piece.ending_lost, conductor, band, bar_ticks) > 0, "nobody sings at the end")
		conductor.stop()
		band.free()


func _stage(piece: Stuk, progress: float) -> Array:
	var band := NepOrkest.new()
	var conductor := Dirigent.new()
	conductor.progress = progress
	conductor.pressure = 1.0
	conductor.sing = get_parent().get_node(^"muziek/Babbel").sing
	conductor.start(piece, band)
	return [band, conductor]


## Plays the phrase that begins with the next tick, and counts the lines in it.
func _sung_as_written(phrase: Zin, conductor: Dirigent, band: NepOrkest, bar_ticks: int) -> int:
	var spelled := RegEx.create_from_string("\\{([^|}]*)\\|[^}]*\\}")
	var total := 0
	for bar in phrase.bars:
		band.advance(1)
		var now := conductor.state()
		_same(now["phrase"], phrase.id, "Ring phrase")
		var words: PackedStringArray = now["lyrics"]
		var wanted := {}
		for line in phrase.lyrics:
			var text := phrase.lyrics[line][bar]
			if text.is_empty():
				continue
			if text.begins_with("{") and not text.substr(0, text.find("}")).contains("|"):
				text = text.substr(text.find("}") + 1)
			text = spelled.sub(text, "$1", true).replace("~", "")
			wanted[text] = true
			_check(words.has(text), "%s bar %d lost %s: %s" % [phrase.id, bar + 1, line, text])
		_same(words.size(), wanted.size(), "%s bar %d captions" % [phrase.id, bar + 1])
		total += words.size()
		band.advance(bar_ticks - 1)
	return total


func _tracks() -> void:
	var muziek := get_parent().get_node_or_null(^"muziek")
	if muziek == null:
		_problems.append("no muziek module next to the test; add it with --with=muziek:...")
		return
	var tracks: Array = muziek.get(&"tracks")
	_check(tracks.size() >= 2, "the music module has %d tracks; two were asked for" % tracks.size())
	var matches := {
		"rustig": func(at: float) -> float: return 0.06 + 0.1 * at,
		"midden_zwaar": func(at: float) -> float: return 0.12 + 0.8 * exp(-pow((at - 0.5) / 0.14, 2.0)),
		"alles_mis": func(at: float) -> float: return minf(0.15 + 1.1 * at, 1.0),
	}
	for stuk: Stuk in tracks:
		if stuk == null:
			_problems.append("an empty track in the music module")
			continue
		var name := str(stuk.id)
		_same(Dirigent.problems(stuk), PackedStringArray(), "track %s is sound" % name)
		if HOF.has(name):
			if Dirigent.problems(stuk).is_empty():
				_place(stuk)
			continue
		_same(stuk.acts.size(), 3, "track %s has three acts" % name)
		_check(stuk.ending_won != null and stuk.ending_lost != null, "track %s has no endings" % name)
		if not Dirigent.problems(stuk).is_empty() or stuk.acts.size() != 3:
			continue
		var found := {}
		_report[name] = {}
		for label: String in matches:
			var played := _play_match(stuk, 96, matches[label], label != "alles_mis")
			found[label] = _summary(played)
			_report[name][label] = {"acts": found[label], "bars": played["bars"]}
			_same(played["wrong"], "", "track %s, match %s: its notes" % [name, label])
			_check(played["ended"], "track %s, match %s: the ending never ended" % [name, label])
			# What a sheet shows of the parts: all that sound, and not the other acts'.
			var stray := 0
			var most := 0
			for bar: Dictionary in played["bars"]:
				stray += int(bar["stray"])
				most = maxi(most, int(bar["here"]))
			_same(stray, 0, "track %s, match %s: parts that sound outside their act" % [name, label])
			_check(most > 0 and most <= int(played["bars"][0]["parts"]) / 2,
					"track %s, match %s: %d parts belong to one act" % [name, label, most])
			for act in [1, 2, 3]:
				_check(found[label].has(act) and float(found[label][act]["per_bar"]) > 1.0,
						"track %s, match %s: act %d is next to silent" % [name, label, act])
		if _problems.size() > 12:
			return
		var calm: Dictionary = found["rustig"]
		var middle: Dictionary = found["midden_zwaar"]
		var wrong: Dictionary = found["alles_mis"]
		# The arc: every act is busier than the one before, in every match.
		for label: String in found:
			var acts: Dictionary = found[label]
			_check(float(acts[3]["loud_per_bar"]) > float(acts[1]["loud_per_bar"]) * 1.5,
					"track %s, match %s: act 3 (%.1f) is not clearly more than act 1 (%.1f)" % [
					name, label, acts[3]["loud_per_bar"], acts[1]["loud_per_bar"]])
		# The match is heard: a hard middle plays more in act 2 than a calm one,
		# and with instruments the calm one never calls for there.
		_check(float(middle[2]["loud_per_bar"]) > float(calm[2]["loud_per_bar"]) * 1.4,
				"track %s: a hard middle (%.1f) is not clearly more than a calm one (%.1f) in act 2" % [
				name, middle[2]["loud_per_bar"], calm[2]["loud_per_bar"]])
		var extra := 0
		for id: String in middle[2]["instruments"]:
			if not calm[2]["instruments"].has(id):
				extra += 1
		_check(extra >= 2, "track %s: a hard middle brings %d new instruments into act 2" % [name, extra])
		_check(float(wrong[3]["loud_per_bar"]) > float(calm[3]["loud_per_bar"]) * 1.25,
				"track %s: act 3 of a lost match (%.1f) is not clearly more than of a calm one (%.1f)" % [
				name, wrong[3]["loud_per_bar"], calm[3]["loud_per_bar"]])
		# Act 3 plays at the tempo it was written at, and in the two tracks
		# with a machine in them that is the stomp at 105.
		var written := stuk.acts[2].tempo
		if STOMP.has(name):
			_same(written, 105.0, "track %s: the tempo of act 3" % name)
		for line: Dictionary in _report[name]["rustig"]["bars"]:
			if int(line["act"]) == 3 and not line["ending"] and str(line["phrase"]) != "":
				_check(absf(float(line["tempo"]) - written) < 8.0, "track %s: act 3 at %.0f bpm, written at %.0f" % [name, line["tempo"], written])
				break
		_lulls(stuk)


## Plays a track with the three numbers as given, bar by bar until `bars`
## have begun, and returns what was played: per bar {act, phrase, tick,
## tempo, resting, run_up, wrong (parts that sound against their tide),
## notes, loud}. `clock`: seconds to a flood that comes when they are up, and
## `flood_progress` where the match stands then.
func _play_tide(dirigent: Dirigent, orkest: NepOrkest, stuk: Stuk, bars: int, clock: float = -1.0,
		flood_progress: float = -1.0) -> Dictionary:
	var log: Array = []
	var listen := func(now: Dictionary) -> void:
		var wrong := 0
		for part: Dictionary in now["parts"]:
			var tide: Partij.Tij = stuk.parts[int(part["index"])].tide
			if part["on"] and now["resting"] and tide == Partij.Tij.VLOED:
				wrong += 1
			if part["on"] and not now["resting"] and not now["run_up"] and not now["ending"] and tide == Partij.Tij.EB:
				wrong += 1
		log.append({"act": now["act"], "phrase": str(now["phrase"]), "tick": orkest.now, "tempo": now["tempo"],
			"resting": now["resting"], "run_up": now["run_up"], "wrong": wrong, "notes": 0, "loud": 0.0})
	dirigent.bar_started.connect(listen)
	var from := orkest.notes.size()
	var left := clock
	var flood := -1
	dirigent.flood_progress = flood_progress if clock >= 0.0 else -1.0
	var guard := 0
	while log.size() < bars and guard < 200000:
		guard += 1
		if clock >= 0.0 and flood == -1:
			dirigent.flood_in = maxf(left, 0.0)
			if left <= 0.0:
				flood = orkest.now
				dirigent.rest = 0.0
				dirigent.flood_in = -1.0
				dirigent.flood_progress = -1.0
				if flood_progress >= 0.0:
					dirigent.progress = flood_progress
		orkest.advance(1)
		left -= 60.0 / (maxf(orkest.tempo, 1.0) * TICKS)
	dirigent.bar_started.disconnect(listen)
	# The bar that has only just begun is not played yet: leave it out.
	log.pop_back()
	var at := 0
	for note: Array in orkest.notes.slice(from):
		if not note[1] or log.is_empty() or int(note[0]) < int(log[0]["tick"]):
			continue
		while at + 1 < log.size() and int(note[0]) >= int(log[at + 1]["tick"]):
			at += 1
		log[at]["notes"] += 1
		log[at]["loud"] += float(note[4])
	return {"bars": log, "flood": flood, "behind": dirigent.behind()}


## The tick at which the first beat of a bar is heard.
func _heard(bar: Dictionary, behind: float) -> int:
	return int(bar["tick"]) + roundi(behind * float(bar["tempo"]) / 60.0 * TICKS)


func _loud_per_bar(bars: Array, phrases: Array = []) -> float:
	var sum := 0.0
	var count := 0
	for bar: Dictionary in bars:
		if phrases.is_empty() or phrases.has(bar["phrase"]):
			sum += float(bar["loud"])
			count += 1
	return sum / maxf(count, 1.0)


func _ids(phrases: Array) -> Array:
	var out: Array = []
	for zin: Zin in phrases:
		if zin != null:
			out.append(str(zin.id))
	return out


## The lull of every act of a track: its rest phrases by pressure and only
## the parts of the ebb, the cadence into it, the run-up out of it on the
## clock, and the act that begins with its wave.
func _lulls(stuk: Stuk) -> void:
	var name := str(stuk.id)
	_report[name]["eb"] = {}
	for a in stuk.acts.size():
		var act := stuk.acts[a]
		var where := "track %s, act %d" % [name, a + 1]
		_check(not act.rest_phrases.is_empty() and act.cadence != null and act.pickup != null,
				where + ": no rest phrases, cadence or pickup")
		if act.rest_phrases.is_empty() or act.cadence == null or act.pickup == null:
			continue
		var rest_ids := _ids(act.rest_phrases)
		var own_ids := _ids(act.phrases)
		var told := {}
		for pressure: float in [0.1, 0.85]:
			var orkest := NepOrkest.new()
			var dirigent := Dirigent.new()
			dirigent.progress = (a + 0.3) / stuk.acts.size()
			dirigent.pressure = pressure
			# The flood, the wave beaten, the lull. Long enough for a player's
			# louder and softer moments to even out.
			dirigent.rest = 0.0
			dirigent.start(stuk, orkest)
			var flood: Array = _play_tide(dirigent, orkest, stuk, 17)["bars"]
			dirigent.rest = 1.0
			var lull: Array = _play_tide(dirigent, orkest, stuk, 3 + 16)["bars"]
			var label := "%s at pressure %.2f" % [where, pressure]
			_same(lull[0]["phrase"], str(act.cadence.id), label + ": the first bar after the wave")
			_check(int(lull[0]["notes"]) + int(lull[1]["notes"]) > 0, label + ": a silent cadence")
			var rest: Array = lull.slice(act.cadence.bars)
			var wrong := 0
			var silent := 0
			var seen := {}
			for bar: Dictionary in flood + lull:
				wrong += int(bar["wrong"])
			for bar: Dictionary in rest:
				seen[bar["phrase"]] = true
				silent += 1 if int(bar["notes"]) == 0 else 0
				_check(rest_ids.has(bar["phrase"]) and bar["resting"], label + ": '%s' plays in the lull" % bar["phrase"])
			_same(wrong, 0, label + ": parts that sound against their tide")
			_check(silent <= rest.size() / 4, label + ": %d of %d bars of the lull are silent" % [silent, rest.size()])
			told["%.2f" % pressure] = {"flood": _loud_per_bar(flood), "lull": _loud_per_bar(rest), "phrases": seen.keys()}
			# The lull is less than the flood it follows.
			_check(_loud_per_bar(rest) < _loud_per_bar(flood) * 0.85,
					label + ": the lull (%.1f) is not less than the flood (%.1f)" % [_loud_per_bar(rest), _loud_per_bar(flood)])

			# A clock runs to the flood: the pickup is the last of the lull and
			# the act's own phrases begin on the flood.
			var bar_seconds := act.beats * 60.0 / orkest.tempo
			var ran := _play_tide(dirigent, orkest, stuk, 16, 11.3 * bar_seconds)
			var bars: Array = ran["bars"]
			var first := -1
			for i in bars.size():
				if own_ids.has(bars[i]["phrase"]):
					first = i
					break
			_check(first >= act.pickup.bars, label + ": the flood never began: %s" % [bars.map(func(bar: Dictionary) -> String: return bar["phrase"])])
			if first >= act.pickup.bars:
				var lead := 0
				for i in range(first - act.pickup.bars, first):
					_same(bars[i]["phrase"], str(act.pickup.id), label + ": bar %d before the flood" % (first - i))
					lead += int(bars[i]["notes"])
				_check(lead > 0, label + ": a silent pickup")
				_check(absi(_heard(bars[first], ran["behind"]) - int(ran["flood"])) <= 3,
						label + ": the flood fell on tick %d, its first bar on %d" % [ran["flood"], bars[first]["tick"]])
				for i in first:
					_check(absf(float(bars[i]["tempo"]) / (bar_seconds * orkest.tempo / bar_seconds) - 1.0) < 0.2,
							label + ": the tempo ran away in the lull")
			_same(_wrong_notes(orkest, false), "", label + ": its notes")
			dirigent.stop()
			orkest.free()
		_report[name]["eb"][a + 1] = told
		_check(told.has("0.10") and told.has("0.85") and told["0.10"]["phrases"] != told["0.85"]["phrases"],
				where + ": the same rest phrases after a calm wave and a hard one: %s" % [told])

		# The flood that brings the next act: the bridge is the run-up and
		# the act begins with the wave.
		if a + 1 >= stuk.acts.size() or act.bridge == null:
			continue
		var orkest := NepOrkest.new()
		var dirigent := Dirigent.new()
		dirigent.progress = (a + 0.9) / stuk.acts.size()
		dirigent.pressure = 0.3
		dirigent.rest = 1.0
		dirigent.start(stuk, orkest)
		var bar_seconds := act.beats * 60.0 / orkest.tempo
		var ran := _play_tide(dirigent, orkest, stuk, 18, 12.4 * bar_seconds, (a + 1.2) / stuk.acts.size())
		var bars: Array = ran["bars"]
		var first := -1
		for i in bars.size():
			if int(bars[i]["act"]) == a + 2:
				first = i
				break
		_check(first >= act.bridge.bars, where + ": the next act never began")
		if first >= act.bridge.bars:
			for i in range(first - act.bridge.bars, first):
				_same(bars[i]["phrase"], str(act.bridge.id), where + ": bar %d before the next act" % (first - i))
			_check(absi(_heard(bars[first], ran["behind"]) - int(ran["flood"])) <= 3,
					where + ": the flood fell on tick %d, the next act on %d" % [ran["flood"], bars[first]["tick"]])
		dirigent.stop()
		orkest.free()


## A piece of a place: one act, whose lull is what plays there and whose own
## phrases are for when spirits walk.
func _place(stuk: Stuk) -> void:
	var name := str(stuk.id)
	_same(stuk.acts.size(), 1, "piece %s has one act" % name)
	if stuk.acts.size() != 1 or stuk.acts[0].rest_phrases.is_empty():
		_problems.append("piece %s has no rest phrases" % name)
		return
	var act := stuk.acts[0]
	var orkest := NepOrkest.new()
	var dirigent := Dirigent.new()
	dirigent.rest = 1.0
	dirigent.start(stuk, orkest)
	# One whole round, a phrase that comes back in it as often as it does.
	var length := {}
	for zin: Zin in act.rest_phrases:
		length[String(zin.id)] = zin.bars
	var round_bars := 0
	for id: String in (act.rest_order if not act.rest_order.is_empty() else PackedStringArray(length.keys())):
		round_bars += int(length[id])
	var lull: Array = _play_tide(dirigent, orkest, stuk, 1 + round_bars)["bars"]
	dirigent.rest = 0.0
	dirigent.pressure = 0.4
	var flood: Array = _play_tide(dirigent, orkest, stuk, 1 + 16)["bars"]
	dirigent.rest = 1.0
	var back: Array = _play_tide(dirigent, orkest, stuk, 1 + 4)["bars"]
	var seen := {}
	var wrong := 0
	for bar: Dictionary in lull:
		seen[bar["phrase"]] = true
		_check(int(bar["notes"]) > 0 and bar["resting"], "piece %s: bar '%s' of its lull is silent" % [name, bar["phrase"]])
	for bar: Dictionary in lull + flood + back:
		wrong += int(bar["wrong"])
	_same(seen.size(), act.rest_phrases.size(), "piece %s: the rest phrases that came round" % name)
	_same(wrong, 0, "piece %s: parts that sound against their tide" % name)
	_check(_ids(act.phrases).has(flood[1]["phrase"]) and not flood[1]["resting"], "piece %s: no dance when spirits walk: %s" % [name, flood[1]])
	_check(_loud_per_bar(flood.slice(1)) > _loud_per_bar(lull) * 1.2, "piece %s: its dance (%.1f) is not more than its lull (%.1f)" % [
			name, _loud_per_bar(flood.slice(1)), _loud_per_bar(lull)])
	_check(back.back()["resting"], "piece %s: it does not come back to its lull" % name)
	_same(_wrong_notes(orkest, false), "", "piece %s: its notes" % name)
	_report[name] = {"lull": _loud_per_bar(lull), "dance": _loud_per_bar(flood.slice(1))}
	dirigent.stop()
	orkest.free()


# --- the module --------------------------------------------------------------

func _module_on_a_headless_peer() -> void:
	var music := ctx.service(&"music")
	if music == null:
		_problems.append("no service music")
		return
	if not ctx.headless or ctx.args.has("muziek-zonder-beeld"):
		return
	var buses := AudioServer.bus_count
	ctx.bus.emit(&"waves.phase", {"phase": &"vloed", "wave": 3, "of": 6, "seconds": 0.0})
	for i in 5:
		ctx.bus.emit(&"mob.spawned", {"id": i, "kind": &"kaasdief", "pos": Vector3.ZERO})
	ctx.bus.emit(&"mob.leaked", {"id": 1, "kind": &"kaasdief", "pos": Vector3.ZERO, "steals": 1})
	ctx.bus.emit(&"waves.lost", {"left": 10, "max": 20, "lost": 1, "pos": Vector3.ZERO})
	music.call(&"play")
	music.call(&"sting", &"lek")
	music.call(&"finish", true)
	for i in 10:
		await get_tree().physics_frame
	ctx.bus.emit(&"match.reset", {})
	var now: Dictionary = music.call(&"state")
	_check(not bool(music.call(&"available")) and not bool(now.get("playing", true)), "the music plays on a headless peer")
	_check(AudioServer.bus_count == buses, "the music module made an audio bus on a headless peer")
	_check((music as Node).find_children("*", "", true, false).size() == 1, "the music module made nodes on a headless peer")
	_check((music.call(&"track_list") as Array).size() >= 2, "track_list() is short")


## What the module says it answers is what it answers: for every event of its
## tables, every track, in a flood and in a lull, the notes it sets off.
func _answers() -> void:
	var music := ctx.service(&"music")
	if music == null or not ctx.headless or ctx.args.has("muziek-zonder-beeld"):
		return
	if not music.has_method(&"answers"):
		_problems.append("the music does not say what it answers")
		return
	# event, data, stinger, only in a lull
	var events := [
		[&"waves.phase", {"phase": &"vloed"}, &"vloed", false],
		[&"waves.phase", {"phase": &"eb"}, &"eb", false],
		[&"waves.cleared", {"wave": 1}, &"golf_klaar", false],
		[&"waves.cleared", {"wave": 1, "flawless": true}, &"foutloos", false],
		[&"mob.leaked", {"id": 1}, &"lek", false],
		[&"progress.levelup", {"peer": 1, "level": 2}, &"niveau", false],
		[&"progress.unlocked", {"node": "molenaars", "unlocks": "windmolen"}, &"niveau", false],
		[&"progress.unlocked", {"node": "gilde", "unlocks": ""}, &"niveau", false],
		[&"nest.broken", {"label": "Nest", "left": 2, "heart": false}, &"nest", false],
		[&"tower.fed", {"id": 1, "call": &"raak"}, &"", false],
		[&"tower.fed", {"id": 1, "call": &"verre"}, &"", false],
		[&"tower.fed", {"id": 1, "call": &"kanjer"}, &"kanjer", false],
		[&"race.finished", {"peer": 1, "seconds": 40.0, "best": 40.0}, &"gehaald", false],
		[&"tower.built", {"id": 1}, &"bouw", true],
		[&"tower.sold", {"id": 1}, &"sloop", true],
		[&"treasury.picked", {"amount": 5}, &"oogst", true],
		[&"mob.hit", {"id": 1}, &"", false],
	]
	_check(not music.call(&"answers", &"mob.leaked", {}), "a silent module says it answers")
	for stuk: Stuk in music.get(&"tracks"):
		var has := stuk.stingers.map(func(steek: Steek) -> StringName: return steek.id)
		_check(has.has(&"niveau"), "track %s has no stinger 'niveau'" % stuk.id)
		for id: StringName in ([&"gehaald"] if HOF.has(str(stuk.id)) else [&"nest", &"kanjer"]):
			_check(has.has(id), "track %s has no stinger '%s'" % [stuk.id, id])
		for rest: float in [0.0, 1.0]:
			var plain: Array = _answered(music, stuk, rest, &"", {})[1]
			for event: Array in events:
				var where := "track %s, rest %d, %s %s" % [stuk.id, rest, event[0], event[1]]
				var got := _answered(music, stuk, rest, event[0], event[1])
				var wanted: bool = has.has(event[2]) and (rest > 0.5 or not event[3])
				_same(got[0], wanted, where + ": answers()")
				_same(got[1] != plain, wanted, where + ": a stinger")


## A bar and a bit of a track on the module's own conductor, with the event in
## the middle of the first beat: [what answers() said, the notes].
func _answered(music: Object, stuk: Stuk, rest: float, event: StringName, data: Dictionary) -> Array:
	var orkest := NepOrkest.new()
	var dirigent := Dirigent.new()
	dirigent.rest = rest
	dirigent.start(stuk, orkest)
	music.set(&"_dirigent", dirigent)
	music.set(&"_audible", true)
	orkest.advance(10)
	var said := false
	if event != &"":
		said = music.call(&"answers", event, data)
		ctx.bus.emit(event, data)
		_same(music.call(&"answers", event, data), said, "%s: answers() after the event" % event)
	orkest.advance(4 * TICKS)
	var notes := orkest.notes.duplicate()
	dirigent.stop()
	_check(not music.call(&"answers", event, data), "%s: stopped music says it answers" % event)
	music.set(&"_dirigent", null)
	music.set(&"_audible", false)
	orkest.free()
	return [said, notes]


# --- an attack, and a place that is no match -----------------------------------

class NepAanval extends RefCounted:
	var now: StringName = &"wacht"
	var nests: Array[Dictionary] = []
	func kind() -> StringName: return &"bestorming"
	func phase() -> StringName: return now
	func wave_count() -> int: return nests.size()
	func wave() -> int:
		return mini(nests.filter(func(nest: Dictionary) -> bool: return nest["down"]).size() + 1, nests.size())
	func lives() -> int: return 20
	func lives_max() -> int: return 20
	func seconds_left() -> float: return 20.0
	func targets() -> Array[Dictionary]: return nests


class NepGeesten extends RefCounted:
	var posts := {}  # id -> it stands on a post
	var close: Array = []
	func ids() -> Array: return posts.keys()
	func alive_count() -> int: return posts.size()
	func standing(id: int) -> bool: return posts[id]
	func in_range(_at: Vector3, _metres: float) -> Array: return close


class NepKolvers extends RefCounted:
	var places := {1: Vector3.ZERO}
	func peer_ids() -> Array: return places.keys()
	func kolver_count() -> int: return places.size()
	func position_of(peer: int) -> Variant: return places.get(peer)


## A music module of its own among these services, on an orchestra that only
## writes down. Move it with _pass().
func _music_among(services: Dictionary, track: StringName) -> Node:
	var music: Node = (load("res://modules/muziek/muziek.tscn") as PackedScene).instantiate()
	var own := Context.new()
	own.net = ctx.net
	own.bus = ctx.bus
	own.args = ctx.args
	own.headless = true
	for service_name: StringName in services:
		own.provide(service_name, services[service_name])
	music.set(&"ctx", own)
	add_child(music)
	music.set_process(false)
	music.call(&"_module_setup")
	var dirigent := Dirigent.new()
	var orkest := NepOrkest.new()
	music.set(&"_dirigent", dirigent)
	music.set(&"_orkest", orkest)
	music.add_child(orkest)
	music.set(&"track", track)
	music.call(&"_read_match")
	music.call(&"play")
	return music


## So many seconds by the clock of the match, and enough of the music to hear it.
func _pass(music: Node, seconds: float) -> Dictionary:
	for i in ceili(seconds * 10.0):
		music.call(&"_process", 0.1)
	(music.get(&"_orkest") as NepOrkest).advance(TICKS * 4 * 40)
	return (music.get(&"_dirigent") as Dirigent).state()


func _drop_music(music: Node) -> void:
	music.call(&"_module_teardown")
	music.queue_free()


func _attack() -> void:
	var aanval := NepAanval.new()
	for i in 4:
		aanval.nests.append({"label": "Nest %d" % i, "hp": 100.0, "hp_max": 100.0, "pos": Vector3(100.0 * (i + 1), 0, 0),
				"down": false, "heart": i == 3, "open": i < 3})
	var geesten := NepGeesten.new()
	geesten.posts = {1: true, 2: true, 3: true, 4: true}
	var kolvers := NepKolvers.new()
	var music := _music_among({&"waves": aanval, &"mobs": geesten, &"kolvers": kolvers}, &"dwaallicht")
	var tell := func(phase: StringName) -> void:
		aanval.now = phase
		ctx.bus.emit(&"waves.phase", {"phase": phase, "wave": aanval.wave(), "of": 4, "seconds": 20.0 if phase == &"eb" else 0.0})

	var now := _pass(music, 5.0)
	_check(now["resting"] and int(now["act"]) == 1, "attack: before it begins the music rests in act 1: %s" % [now])
	_same(music.call(&"state")["inputs"]["alive"], 0, "attack: nests that count as spirits out")
	# Each nest in turn: the act it is fought in, and the quiet after it.
	for nest in 3:
		tell.call(&"vloed")
		now = _pass(music, 5.0)
		_same(now["act"], [1, 2, 2][nest], "attack: the act with %d nests broken" % nest)
		_check(not now["resting"], "attack: a lull while nest %d is fought" % nest)
		aanval.nests[nest]["down"] = true
		geesten.posts.erase(nest + 1)
		geesten.posts[10 + nest] = false  # its last file still walks
		tell.call(&"eb")
		for i in 50:
			music.call(&"_process", 0.1)
		_check(float((music.get(&"_dirigent") as Dirigent).rest) > 0.9, "attack: no quiet after nest %d, with a file still walking" % nest)
		_check(float((music.get(&"_dirigent") as Dirigent).progress) < 0.6667, "attack: the last act before the heart")
	_check(float((music.get(&"_dirigent") as Dirigent).flood_progress) >= 0.6667, "attack: the run-up does not know the heart comes")
	aanval.nests[3]["open"] = true
	tell.call(&"vloed")
	now = _pass(music, 5.0)
	_same(now["act"], 3, "attack: the act of the heart")
	var whole: float = (music.get(&"_dirigent") as Dirigent).progress
	aanval.nests[3]["hp"] = 25.0
	_pass(music, 1.0)
	_check(float((music.get(&"_dirigent") as Dirigent).progress) > whole + 0.2, "attack: the finale does not follow the heart")

	# Pressure: far from everything, then at the nest, then in a crowd there.
	var far := _settled(music)
	kolvers.places[1] = Vector3(395, 0, 0)
	var near := _settled(music)
	geesten.close = [10, 11, 12]
	var fight := _settled(music)
	_check(near > far + 0.2, "attack: no more pressure at the nest (%.2f) than far away (%.2f)" % [near, far])
	_check(fight > near + 0.1, "attack: no more pressure in a fight (%.2f) than near the nest (%.2f)" % [fight, near])
	_drop_music(music)

	# The same three numbers in a defence are what they were.
	var plain := _music_among({}, &"dwaallicht")
	ctx.bus.emit(&"waves.phase", {"phase": &"vloed", "wave": 3, "of": 6, "seconds": 0.0})
	_pass(plain, 1.0)
	_check(is_equal_approx(float((plain.get(&"_dirigent") as Dirigent).progress), 2.5 / 6.0), "defence: progress in wave 3 of 6 is %.3f" % (plain.get(&"_dirigent") as Dirigent).progress)
	_drop_music(plain)


## The pressure once it has had the time to get where it goes.
func _settled(music: Node) -> float:
	music.set(&"_quick", 0.0)
	music.set(&"_memory", 0.0)
	for i in 200:
		music.call(&"_process", 0.1)
	return (music.get(&"_dirigent") as Dirigent).pressure


func _hub() -> void:
	var geesten := NepGeesten.new()
	geesten.posts = {1: true, 2: true}
	var kolvers := NepKolvers.new()
	var music := _music_among({&"mobs": geesten, &"kolvers": kolvers}, &"gildehof")
	var alone := _settled(music)
	var now := _pass(music, 1.0)
	_check(now["resting"], "hub: no calm with nobody running, only targets on the range")
	for peer in 4:
		kolvers.places[peer + 1] = Vector3.ZERO
	_check(_settled(music) > alone + 0.15, "hub: company does not make it livelier")
	kolvers.places = {1: Vector3.ZERO}
	ctx.bus.emit(&"race.started", {"peer": 1})
	now = _pass(music, 2.0)
	_check(not now["resting"], "hub: a race is no dance")
	ctx.bus.emit(&"race.checkpoint", {"peer": 1, "order": 2, "of": 4, "seconds": 70.0})
	var slow := _paced(music)
	ctx.bus.emit(&"race.checkpoint", {"peer": 2, "order": 2, "of": 4, "seconds": 22.0})
	var quick := _paced(music)
	_check(quick > slow + 0.3, "hub: a fast run (%.2f) is not more than a slow one (%.2f)" % [quick, slow])
	ctx.bus.emit(&"race.finished", {"peer": 1, "seconds": 140.0, "best": 140.0})
	ctx.bus.emit(&"race.finished", {"peer": 2, "seconds": 45.0, "best": 45.0})
	now = _pass(music, 4.0)
	_check(not now["resting"], "hub: the dance stops at the bell")
	now = _pass(music, 12.0)
	_check(now["resting"], "hub: the dance does not end after the race")
	_drop_music(music)


func _paced(music: Node) -> float:
	music.set(&"_quick", 0.0)
	music.set(&"_memory", 0.0)
	for i in 100:
		music.call(&"_process", 0.1)
	return (music.get(&"_dirigent") as Dirigent).pressure
