extends SceneTree
## The tracks as they were written: text that builds a Stuk and saves it
## as modules/muziek/stukken/ID.tres. A track is a resource and can be made
## and changed in the inspector alone; this is the quicker way to write one,
## and the example to copy for the next.
##
##   godot --headless --path . -s tools/schrijf_stukken.gd                 # says which it knows
##   godot --headless --path . -s tools/schrijf_stukken.gd -- zomeravond   # writes that one
##
## Writing a track replaces its .tres, and with it what was changed there in
## the inspector. So a track is kept in one of the two: here, or in its .tres.
## A track with a problem (Dirigent.problems) is saved, and the run exits 1.

const KLANKEN := "res://modules/muziek/klanken/"
const UIT := "res://modules/muziek/stukken/"
const TOON := Partij.Soort.TOONLADDER
const AKK := Partij.Soort.AKKOORD
const VLAK := Partij.Soort.VLAK
const SLAG := Partij.Soort.SLAG
const KRACHT := Partij.As.KRACHT
const WAAN := Partij.As.WAAN
const DRUK := Partij.As.DRUK
const RUST := Partij.As.RUST
const EB := Partij.Tij.EB
const VLOED := Partij.Tij.VLOED
## The drums that have a pitch, and the note their sample sounds at (see the
## table in tools/maak_klanken.py). A part or stinger that strikes one gets
## that note and follows the key of its act, so the drum is in tune there.
const DRUM_NOTE := {"stamp": 28, "stamp_hard": 28, "dreun": 28, "zuiger": 40, "ketel": 52, "klap": 52, "bastrom": 38}


func _init() -> void:
	var known := {"zomeravond": _zomeravond, "dwaallicht": _dwaallicht, "windeken": _windeken, "gildehof": _gildehof, "springtij": _springtij}
	var wanted := OS.get_cmdline_user_args()
	if wanted.is_empty():
		print("Name the tracks to write: %s" % ", ".join(known.keys()))
		quit(0)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(UIT))
	var ok := true
	for id in wanted:
		if not known.has(id):
			printerr("no track '%s'; there are: %s" % [id, ", ".join(known.keys())])
			ok = false
			continue
		ok = _save((known[id] as Callable).call()) and ok
	quit(0 if ok else 1)


func _save(stuk: Stuk) -> bool:
	var problems: PackedStringArray = load("res://modules/muziek/dirigent.gd").problems(stuk)
	for problem in problems:
		printerr("%s: %s" % [stuk.id, problem])
	var err := ResourceSaver.save(stuk, UIT + str(stuk.id) + ".tres")
	print("%s: %d instruments, %d parts, %d controls, %d problems, saved %s" % [
		stuk.id, stuk.instruments.size(), stuk.parts.size(), stuk.controls.size(), problems.size(), error_string(err)])
	return err == OK and problems.is_empty()


# --- helpers -----------------------------------------------------------------

func _instruments(ids: Array) -> Array[Klank]:
	var out: Array[Klank] = []
	for id: String in ids:
		var klank: Klank = load(KLANKEN + id + ".tres")
		assert(klank != null, "no klank " + id)
		out.append(klank)
	return out


func _zin(id: String, bars: int, chords: String, lines: Dictionary = {}, from: float = 0.0, to: float = 1.0) -> Zin:
	var zin := Zin.new()
	zin.id = StringName(id)
	zin.bars = bars
	zin.chords = chords
	for line: String in lines:
		zin.lines[StringName(line)] = lines[line]
	zin.pressure_from = from
	zin.pressure_to = to
	return zin


func _act(label: String, key: String, scale: String, tempo: float, beats: int, phrases: Array, order: Array, more: Dictionary) -> Bedrijf:
	var act := Bedrijf.new()
	act.label = label
	act.key = key
	act.scale = scale
	act.tempo = tempo
	act.beats = beats
	var typed: Array[Zin] = []
	for zin: Zin in phrases:
		typed.append(zin)
	act.phrases = typed
	act.order = PackedStringArray(order)
	for key_name: String in more:
		assert(key_name in act, "no Bedrijf." + key_name)
		act.set(key_name, more[key_name])
	return act


## `what`: a StringName is the line of the phrase it plays; a String one
## pattern; an Array [patterns, thresholds].
func _part(label: String, instrument: String, kind: Partij.Soort, what: Variant, more: Dictionary = {}) -> Partij:
	var part := Partij.new()
	part.label = label
	part.instrument = StringName(instrument)
	part.kind = kind
	if what is StringName:
		part.line = what
	elif what is String:
		part.patterns = PackedStringArray([what])
	else:
		part.patterns = PackedStringArray(what[0])
		part.thresholds = PackedFloat32Array(what[1])
	for key: String in more:
		assert(key in part, "no Partij." + key)
		var value: Variant = more[key]
		if key == "acts":
			value = PackedInt32Array(value)
		elif key == "phrases":
			value = PackedStringArray(value)
		part.set(key, value)
	if kind == SLAG and DRUM_NOTE.has(instrument):
		part.note = DRUM_NOTE[instrument]
		part.follow_key = true
	return part


## Keeps every part written so far to the flood. What a lull plays is added
## after this: rest parts with "tide": EB, and the parts of a cadence or a
## pickup, which name it in "phrases".
func _keep_to_flood(parts: Array) -> void:
	for part: Partij in parts:
		part.tide = VLOED


## Gives an act its lull: the rest phrases (in `order`, or as listed), the
## cadence that leads into them and the pickup that leads out of them.
func _lull(act: Bedrijf, rest: Array, cadence: Zin, pickup: Zin, order: Array = []) -> void:
	var typed: Array[Zin] = []
	for zin: Zin in rest:
		typed.append(zin)
	act.rest_phrases = typed
	act.rest_order = PackedStringArray(order)
	act.cadence = cadence
	act.pickup = pickup


func _ctl(instrument: String, parameter: String, axis: Partij.As, from: float, to: float, low: float, high: float, acts: Array = [], curve: float = 1.0, tide: Partij.Tij = Partij.Tij.ALTIJD) -> Sturing:
	var control := Sturing.new()
	control.instrument = StringName(instrument)
	control.parameter = StringName(parameter)
	control.axis = axis
	control.from = from
	control.to = to
	control.low = low
	control.high = high
	control.curve = curve
	control.acts = PackedInt32Array(acts)
	control.tide = tide
	return control


func _steek(id: String, instrument: String, kind: Partij.Soort, pattern: String, more: Dictionary = {}) -> Steek:
	var steek := Steek.new()
	steek.id = StringName(id)
	steek.instrument = StringName(instrument)
	steek.kind = kind
	steek.pattern = pattern
	for key: String in more:
		assert(key in steek, "no Steek." + key)
		steek.set(key, more[key])
	if kind == SLAG and DRUM_NOTE.has(instrument):
		steek.note = DRUM_NOTE[instrument]
		steek.follow_key = true
	return steek


func _typed_parts(list: Array) -> Array[Partij]:
	var out: Array[Partij] = []
	for part: Partij in list:
		out.append(part)
	return out


## Every part of an act so much louder (a factor on its velocity).
func _lift(parts: Array, act: int, factor: float) -> void:
	for part: Partij in parts:
		if part.acts.size() == 1 and part.acts[0] == act:
			part.velocity = snappedf(minf(part.velocity * factor, 1.0), 0.01)


func _typed_controls(list: Array) -> Array[Sturing]:
	var out: Array[Sturing] = []
	for control: Sturing in list:
		out.append(control)
	return out


func _typed_stingers(list: Array) -> Array[Steek]:
	var out: Array[Steek] = []
	for steek: Steek in list:
		out.append(steek)
	return out


func _typed_acts(list: Array) -> Array[Bedrijf]:
	var out: Array[Bedrijf] = []
	for act: Bedrijf in list:
		out.append(act)
	return out


## The parts the first two tracks end with, the stingers they answer the game with.
func _ending_parts() -> Array:
	var both := ["gewonnen", "verloren"]
	return [
		_part("slot: strijkers", "strijkers", VLAK, "x", {"phrases": both, "octave": 4, "chord_notes": 4, "velocity": 0.72, "length": 1.0}),
		_part("slot: koor", "koor", VLAK, "x", {"phrases": both, "octave": 4, "chord_notes": 3, "velocity": 0.6, "length": 1.0}),
		_part("slot: cello", "cello", AKK, "1", {"phrases": both, "octave": 2, "velocity": 0.75, "length": 1.0}),
		_part("slot: contrabas", "contrabas", AKK, "1", {"phrases": both, "octave": 1, "velocity": 0.75, "length": 1.0}),
		_part("slot gewonnen: harp", "harp", VLAK, "x ~ x ~ | x ~ x ~ | x ~ ~ ~ | ~", {"phrases": ["gewonnen"], "octave": 4, "chord_notes": 5, "velocity": 0.75, "roll": 38.0, "length": 2.0}),
		_part("slot gewonnen: klokkenspel", "klokkenspel", AKK, "1 2 3 4 | 2 3 4 5 | [1 2 3 4] [5 6 7 8] ~ ~ | ~", {"phrases": ["gewonnen"], "octave": 5, "velocity": 0.7, "length": 2.0}),
		_part("slot gewonnen: fluit", "fluit", TOON, &"melodie", {"phrases": ["gewonnen"], "octave": 4, "velocity": 0.8}),
		_part("slot gewonnen: pauken", "pauken", AKK, "~ | ~ | r ~ ~ ~ | ~", {"phrases": ["gewonnen"], "octave": 2, "velocity": 0.8}),
		_part("slot verloren: buisklokken", "buisklokken", AKK, "r ~ ~ ~ | ~ | r ~ ~ ~ | ~", {"phrases": ["verloren"], "octave": 3, "velocity": 0.8, "length": 4.0}),
		_part("slot verloren: pauken", "pauken", AKK, "r ~ ~ ~ | ~ | r ~ ~ ~ | ~", {"phrases": ["verloren"], "octave": 2, "velocity": 0.7}),
		_part("slot verloren: dreun", "dreun", SLAG, "x ~ ~ ~ | ~ | ~ | ~", {"phrases": ["verloren"], "velocity": 0.7}),
	]


func _endings(stuk: Stuk) -> void:
	# Written to hold in any key, scale and metre: an ending plays in the act
	# the match ended in.
	stuk.ending_won = _zin("gewonnen", 4, "bVI | bVII | I | I", {"melodie": "1 _ _ _ | 2 _ 4 _ | 5 _ _ _ | 8 _ _ ~"})
	stuk.ending_lost = _zin("verloren", 4, "iv | bII^1 | i | i")


func _stingers() -> Array:
	return [
		_steek("vloed", "pauken", AKK, "r [r r] r ~", {"octave": 2, "velocity": 0.8}),
		_steek("vloed", "hoorn", AKK, "1 [1 1] 3 _", {"octave": 3, "velocity": 0.7}),
		_steek("eb", "harp", AKK, "[1 2 3 4] [5 6 7 8] ~ ~", {"octave": 3, "velocity": 0.65, "length": 3.0}),
		_steek("golf_klaar", "klokkenspel", AKK, "[1 2] [3 4] 5 ~", {"octave": 5, "velocity": 0.7, "length": 2.0}),
		_steek("golf_klaar", "harp", VLAK, "x ~ ~ ~", {"octave": 4, "chord_notes": 4, "velocity": 0.6, "length": 2.0}),
		_steek("lek", "buisklokken", AKK, "r ~ ~ ~", {"octave": 3, "velocity": 0.8, "length": 3.0}),
		_steek("lek", "ketel", SLAG, "x ~ ~ ~", {"velocity": 0.6}),
		_steek("niveau", "speeldoos", AKK, "[1 2 3 4] 5 ~ ~", {"octave": 5, "velocity": 0.7, "length": 2.0}),
		# A wave that let nothing through.
		_steek("foutloos", "klokkenspel", AKK, "[1 2] [3 4] [3 4] 5", {"octave": 5, "velocity": 0.7, "length": 2.0}),
		_steek("foutloos", "harp", VLAK, "x ~ x ~", {"octave": 4, "chord_notes": 5, "velocity": 0.65, "length": 2.0}),
		_steek("foutloos", "hoorn", AKK, "1 _ 3 4", {"octave": 3, "velocity": 0.6}),
		# What the players do in a lull: a note of the chord each, a step on every time.
		_steek("bouw", "harp", AKK, "<1 3 2 4 3 5> ~ ~ ~", {"octave": 4, "velocity": 0.6, "length": 3.0}),
		_steek("bouw", "pizzicato", AKK, "<1 3 2 4 3 5> ~ ~ ~", {"octave": 3, "velocity": 0.5}),
		_steek("sloop", "pizzicato", AKK, "[3 2] 1 ~ ~", {"octave": 3, "velocity": 0.5}),
		_steek("oogst", "klokkenspel", AKK, "<1 2 3 4 5 6 5 4 3 2> ~ ~ ~", {"octave": 5, "velocity": 0.42, "length": 2.0}),
		# A tower fed from very far: the bells go up. A nest that falls: the
		# drums and one low bell, under the close of the wave (golf_klaar).
		_steek("kanjer", "buisklokken", AKK, "[1 3] 4 ~ ~", {"octave": 4, "velocity": 0.8, "length": 3.0}),
		_steek("kanjer", "hoorn", AKK, "[1 1] 3 _ ~", {"octave": 3, "velocity": 0.6}),
		_steek("nest", "pauken", AKK, "[r r r] r ~ ~", {"octave": 2, "velocity": 0.85}),
		_steek("nest", "buisklokken", AKK, "~ r ~ ~", {"octave": 3, "velocity": 0.8, "length": 3.0}),
		_steek("nest", "hoorn", AKK, "1 _ 4 _", {"octave": 3, "velocity": 0.65}),
	]


# --- 1. Zomeravond ------------------------------------------------------------

func _zomeravond() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"zomeravond"
	stuk.title = "Zomeravond in het dorp"
	stuk.note = "Een wiegelied voor speeldoos, fluit, harp en strijkers in G groot, in de trant van Belle van Zuylen. In het tweede bedrijf trekt er onweer over in e klein, met klavecimbel en pauken. In het derde slaat het uurwerk van de speeldoos op hol, op 105 tellen per minuut."
	stuk.seed = 1740
	stuk.instruments = _instruments(["speeldoos", "fluit", "hobo", "harp", "strijkers", "koor", "hoorn", "cello", "contrabas",
		"pizzicato", "klokkenspel", "klavecimbel", "viool", "fagot", "pauken", "tremolo", "buisklokken",
		"stamp", "stamp_hard", "klap", "tik", "sis", "ketel", "zuiger", "dreun", "ruis_op", "ruis_neer",
		"bas", "sub", "zaagstapel", "zoemer"])
	stuk.engine[&"reverb_mix"] = 0.4
	stuk.engine[&"reverb_room_size"] = 0.72
	stuk.engine[&"reverb_damping"] = 0.45
	stuk.engine[&"delay_mix"] = 0.6
	stuk.engine[&"delay_feedback"] = 0.35
	stuk.engine[&"delay_beats"] = 0.75
	stuk.engine[&"sidechain_threshold"] = 0.12
	stuk.engine[&"sidechain_release"] = 0.16

	# I. A lullaby in three, G major.
	var a := _zin("A", 8, "I | I | IV | I | vi | ii | V7 | V", {
		"melodie": "3 _ 5 | 8 _ 5 | 6 [8 6] 4 | 5 _ _ | 3 _ 8 | 6 [5 4] 2 | 2 [3 2] 7- | 2 _ ~",
		"tegenstem": "1 _ _ | 3 _ _ | 4 _ _ | 3 _ 2 | 1 _ 3 | 4 _ _ | 4 _ 2 | 7- _ ~",
		"glans": "8 ~ ~ | ~ ~ ~ | 6 ~ ~ | ~ ~ 5 | ~ ~ ~ | 6 ~ ~ | ~ ~ ~ | 2 ~ ~",
	})
	var b := _zin("B", 8, "I | I | IV | I | ii^1 | I^2 | V7 | I", {
		"melodie": "3 _ 5 | 8 _ 5 | 6 [8 6] 4 | 5 _ 8 | 6 [5 4] 6 | 5 _ 3 | 4 [3 2] 7- | 1 _ ~",
		"tegenstem": "1 _ _ | 3 _ _ | 4 _ _ | 3 _ _ | 4 _ _ | 3 _ 1 | 2 _ _ | 1 _ ~",
		"glans": "8 ~ ~ | ~ ~ ~ | 6 ~ ~ | ~ ~ ~ | ~ ~ 6 | 5 ~ ~ | ~ ~ ~ | 8 ~ 5",
	})
	var c := _zin("C", 8, "vi | iii | IV | I^1 | ii | V7/V | V | V7", {
		"melodie": "3 _ 8 | 7 _ 5 | 6 _ 8 | 5 [4 3] 5 | 6 _ 4 | #4 _ 6 | 5 _ _ | 2 _ 4",
		"tegenstem": "3 _ _ | 7- _ _ | 1 _ _ | 1 _ 3 | 4 _ _ | 1 _ _ | 7- _ _ | 7- _ 2",
		"glans": "~ ~ ~ | 7 ~ ~ | ~ ~ ~ | ~ ~ 5 | 6 ~ ~ | #4 ~ ~ | 5 ~ ~ | ~ ~ ~",
	}, 0.0, 0.8)
	var d := _zin("D", 8, "vi | V7/vi | vi | IV | ii | V7/V | V | V7", {
		"melodie": "[3 8] [7 8] 10 | 9 [7 #5] 7 | [8 10] [8 7] 6 | [6 8] [6 4] 6 | [4 6] [4 2] 4 | [#4 6] [8 6] #4 | 5 [7 9] [7 5] | [4 2] [7- 2] 4",
		"tegenstem": "3 _ _ | 2 _ _ | 1 _ _ | 1 _ _ | 6- _ _ | 1 _ _ | 7- _ _ | 7- _ 2",
	}, 0.55, 1.0)
	var brug1 := _zin("brug1", 4, "vi | vi | V7/vi | V7/vi", {
		"melodie": "3 _ 8 | 10 _ 8 | 9 _ 7 | #5 _ _",
	})
	var one := _act("Wiegelied", "G", "majeur", 86.0, 3, [a, b, c, d], ["A", "B", "C", "D", "B"], {
		"tempo_rise": 6.0, "bridge": brug1,
		"force_low": 0.08, "force_high": 0.75, "madness_low": 0.0, "madness_high": 0.1,
	})

	# II. The storm, E minor, in four.
	var e := _zin("E", 8, "i | iv | bVII | bIII | bVI | ii° | V7 | i", {
		"melodie": "10 _ 8 [9 10] | 11 _ 8 [b7 6] | 9 _ b7 [8 9] | 10 _ b7 [6 5] | 8 _ 6 [b7 8] | 9 _ 6 [5 4] | 7 _ 5 [4 2] | 3 _ 1 ~",
		"tegenstem": "5 _ _ _ | 6 _ _ _ | 4 _ _ _ | 5 _ _ _ | 3 _ _ _ | 4 _ _ _ | 4 _ 2 _ | 5- _ _ ~",
	})
	var f := _zin("F", 8, "i | V^1 | i | iv^1 | V | bVI | iiø7^1 | V7", {
		"melodie": "5@3 6 5 _ 3 _ | 7@3 8 7 _ 5 _ | 8@3 9 10 _ 8 _ | 11@3 10 8 _ 6 _ | 9@3 8 7 _ 5 _ | 8@3 b7 8 _ 10 _ | 11@3 10 9 _ 6 _ | 5 7 9 11",
		"tegenstem": "3 _ _ _ | 2 _ _ _ | 3 _ _ _ | 4 _ _ _ | 2 _ _ _ | 3 _ _ _ | 4 _ _ _ | 2 _ 4 _",
	})
	var g := _zin("G", 8, "i | V^1 | bIII^2 | IV^1 | bVI | V7 | i iv^1 | V7", {
		"melodie": "5 _ 8 _ | 9 _ 7 _ | 10 _ b7 _ | 11 _ 8 _ | 10 _ 8 [b7 6] | 9 _ 7 [5 7] | 8 _ [6 8] 11 | 9 [8 7] 5 ~",
	}, 0.45, 1.0)
	var brug2 := _zin("brug2", 2, "V7 | V7")
	var two := _act("Onweer", "E", "harmonisch", 94.0, 4, [e, f, g], ["E", "F", "E", "G", "F"], {
		"tempo_rise": 5.0, "tempo_build": 6.0, "bridge": brug2,
		"force_low": 0.25, "force_high": 0.95, "madness_low": 0.0, "madness_high": 0.45,
		"madness_build": 0.5, "build_from": 0.55,
	})

	# III. The clockwork runs wild: the stomp at 105.
	var h := _zin("stamp", 8, "i | i | bVI | bVII | i | i | <bII iv> | V7", {
		"melodie": "3 5 8 5 | 6 _ _ 5 _ _ 3 _ | 6 8 10 8 | b7 _ _ 9 _ _ 11 _ | 10 8 5 8 | 6 _ _ 5 _ _ 3 _ | <[b9 _ _ 6 _ _ 4 _] [11 _ _ 8 _ _ 6 _]> | 7 9 11 9",
	})
	var j := _zin("wijsje", 8, "i | i | iv | i | bVI | iiø7 | V7 | V7", {
		"melodie": "3 _ 5 _ | 8 _ 5 _ | 6 _ [8 6] 4 | 5 _ _ ~ | 3 _ 8 _ | 6 _ [5 4] 2 | 2 _ [3 2] 7- | 2 _ _ ~",
	})
	var k := _zin("storing", 8, "i | i | i | i | bII | bII | V7 | V7", {
		"melodie": "3*4 ~ 5*2 ~ | ~ 8*4 ~ 5 | 3*4 ~ 5*2 ~ | 8 ~ 8*3 ~ | b2*4 ~ 4*2 ~ | ~ 6*4 ~ 4 | 7*4 ~ 9*2 ~ | 11 9 7 5*4",
	}, 0.5, 1.0)
	var three := _act("Het uurwerk slaat op hol", "E", "harmonisch", 105.0, 4, [h, j, k], ["stamp", "wijsje", "storing"], {
		"force_low": 0.5, "force_high": 1.0, "madness_low": 0.55, "madness_high": 1.0,
	})
	stuk.acts = _typed_acts([one, two, three])
	_endings(stuk)

	# Between the waves. I: the music box by itself over the harp, the lullaby
	# in pieces; after a wave that went badly it stays in the relative minor
	# and does not come home. II: the oboe alone with the harpsichord while
	# the clock ticks on. III: the machine idles, and the box plays on, broken.
	_lull(one, [
		_zin("rust", 8, "I | IV | I | V | I | IV | V7 | I", {
			"doos": "3 _ 5 | 6 _ ~ | 5 _ 3 | 2 _ ~ | 3 _ 5 | <[8 _ 6] [6 _ 4]> | 5 [4 3] 2 | 1 _ ~",
			"glans": "~ ~ ~ | ~ ~ 8 | ~ ~ ~ | ~ ~ 7 | ~ ~ ~ | ~ ~ ~ | ~ ~ ~ | ~ ~ 8",
		}, 0.0, 0.45),
		_zin("onrust", 8, "vi | ii | vi | V7/vi | vi | IV | ii | V7/vi", {
			"doos": "6 _ 8 | 9 _ 6 | 8 _ 6 | 7 _ #5 | 6 _ 3 | 4 _ 6 | 9 _ 8 | 7 _ ~",
		}, 0.4, 1.0),
	], _zin("cadens", 2, "V7 | I", {"doos": "5 4 2 | 1 _ _"}), _zin("opmaat", 2, "IV | V7"))
	_lull(two, [
		_zin("rust", 8, "i | iv | i | V | i | bVI | iv | V", {
			"klacht": "5 _ _ 3 | 4 _ _ 6 | 5 _ 3 _ | 2 _ _ ~ | 5 _ _ 8 | 6 _ _ 8 | 4 _ 6 _ | 5 _ _ ~",
		}, 0.0, 0.45),
		_zin("onrust", 8, "i | bII^1 | i^2 | V7 | bVI | iv | V7 | V7", {
			"klacht": "5 _ _ 3 | 4 _ b2 _ | 3 _ _ 5 | 7- _ 2 _ | 6 _ _ 8 | 6 _ 4 _ | 7- _ 2 _ | 4 _ _ ~",
		}, 0.4, 1.0),
	], _zin("cadens", 2, "V7 | i", {"klacht": "2 _ 7- _ | 1 _ _ _"}), _zin("opmaat", 2, "iv | V7"))
	_lull(three, [
		_zin("rust", 8, "i | bVI | iv | V | i | bVI | iiø7 | V7", {
			"doos": "3 _ 5 _ | 8 _ 6 _ | 4 _ 6 _ | 5 _ _ ~ | 3 _ 5 _ | 6 _ 8 _ | 6 _ 4 _ | 2 _ _ ~",
		}, 0.0, 0.5),
		_zin("onrust", 8, "i | i | bII | V7 | i | i | bII | V7", {
			"doos": "3*2 ~ 5 ~ | ~ 8 ~ 5 | b2*2 ~ 4 ~ | 7- ~ 2 ~ | 3*2 ~ 5 ~ | 8*3 ~ | b2*2 ~ 6 ~ | 2 ~ 7- ~",
		}, 0.45, 1.0),
	], _zin("cadens", 2, "V7 | i", {"doos": "2 4 2 7- | 1 _ _ _"}), _zin("opmaat", 2, "V7 | V7"))

	var parts: Array = [
		# --- I
		_part("I speeldoos: de wijs", "speeldoos", TOON, &"melodie", {"acts": [1], "to": 0.42, "fade": 0.12, "velocity": 0.82, "length": 1.0, "loose": 6.0}),
		_part("I fluit: de wijs", "fluit", TOON, &"melodie", {"acts": [1], "from": 0.3, "fade": 0.15, "velocity": 0.72, "velocity_rise": 0.15, "length": 0.93, "enter_every": 4}),
		_part("I hobo: de wijs mee", "hobo", TOON, &"melodie", {"acts": [1], "from": 0.62, "fade": 0.1, "velocity": 0.55, "length": 0.93, "enter_every": 4}),
		_part("I harp: gebroken akkoorden", "harp", AKK, [["1 2 3", "1 2 3 4 3 2"], [0.38]], {"acts": [1], "octave": 3, "velocity": 0.6, "velocity_rise": 0.15, "length": 1.6, "loose": 8.0}),
		_part("I pizzicato: bas op de één", "pizzicato", AKK, "1 ~ ~", {"acts": [1], "octave": 2, "from": 0.1, "to": 0.45, "fade": 0.1, "velocity": 0.6}),
		_part("I pizzicato: na de tel", "pizzicato", VLAK, "~ x x", {"acts": [1], "octave": 4, "from": 0.45, "velocity": 0.4, "loose": 6.0, "enter_every": 2}),
		_part("I strijkers: bed", "strijkers", VLAK, "x _ _", {"acts": [1], "octave": 4, "from": 0.22, "fade": 0.2, "velocity": 0.5, "velocity_rise": 0.25, "length": 1.0, "enter_every": 2}),
		_part("I cello: bas", "cello", AKK, "1 _ _", {"acts": [1], "octave": 2, "from": 0.3, "fade": 0.1, "velocity": 0.65, "length": 1.0, "enter_every": 2}),
		_part("I koor: neuriën", "koor", VLAK, "x _ _", {"acts": [1], "octave": 4, "chord_notes": 2, "from": 0.4, "fade": 0.2, "velocity": 0.45, "velocity_rise": 0.2, "length": 1.0, "enter_every": 4}),
		_part("I hoorn: tegenstem", "hoorn", TOON, &"tegenstem", {"acts": [1], "octave": 3, "from": 0.5, "fade": 0.15, "velocity": 0.6, "enter_every": 4}),
		_part("I klokkenspel: glans", "klokkenspel", TOON, &"glans", {"acts": [1], "octave": 5, "from": 0.15, "velocity": 0.5, "velocity_rise": 0.2, "length": 2.0}),
		_part("I brug: pauken", "pauken", AKK, "r ~ ~ | r ~ ~ | r ~ r | [r r] [r r] [r r]", {"acts": [1], "phrases": ["brug1"], "octave": 2, "velocity": 0.6}),
		_part("I brug: tremolo", "tremolo", VLAK, "x _ _", {"acts": [1], "phrases": ["brug1"], "octave": 4, "velocity": 0.45, "length": 1.0}),

		# --- II
		_part("II hobo: de wijs", "hobo", TOON, &"melodie", {"acts": [2], "velocity": 0.7, "velocity_rise": 0.15, "length": 0.92}),
		_part("II fluit: de wijs mee", "fluit", TOON, &"melodie", {"acts": [2], "from": 0.6, "fade": 0.1, "velocity": 0.55, "length": 0.92, "enter_every": 4}),
		_part("II viool: tegenstem", "viool", TOON, &"tegenstem", {"acts": [2], "from": 0.4, "fade": 0.1, "velocity": 0.6, "enter_every": 4}),
		_part("II klavecimbel: continuo", "klavecimbel", AKK, [["1 3 2 3 1 3 2 3", "1 2 3 2 4 3 2 3 1 2 3 2 4 3 2 3"], [0.6]], {"acts": [2], "octave": 3, "velocity": 0.55, "velocity_rise": 0.2, "length": 0.9, "loose": 5.0}),
		_part("II strijkers", "strijkers", VLAK, [["x _ _ _", "x _ x _", "x*8"], [0.5, 0.75]], {"acts": [2], "octave": 4, "velocity": 0.5, "velocity_rise": 0.3, "length": 0.9, "enter_every": 2}),
		_part("II tremolo", "tremolo", VLAK, "x _ _ _", {"acts": [2], "octave": 5, "chord_notes": 2, "from": 0.68, "fade": 0.1, "velocity": 0.4, "length": 1.0, "enter_every": 2}),
		_part("II cello: bas", "cello", AKK, [["1 _ _ _", "1 _ 1 _", "1*8"], [0.45, 0.75]], {"acts": [2], "octave": 2, "velocity": 0.65, "velocity_rise": 0.15, "length": 0.85}),
		_part("II contrabas", "contrabas", AKK, "1 _ _ _", {"acts": [2], "octave": 1, "from": 0.35, "velocity": 0.7, "length": 1.0, "enter_every": 2}),
		_part("II fagot: bas mee", "fagot", AKK, "1 1 1 1", {"acts": [2], "octave": 2, "from": 0.55, "velocity": 0.55, "length": 0.5, "enter_every": 2}),
		_part("II hoorn: liggende tonen", "hoorn", VLAK, "x _ _ _", {"acts": [2], "octave": 3, "chord_notes": 2, "from": 0.5, "fade": 0.1, "velocity": 0.5, "length": 1.0, "enter_every": 2}),
		_part("II pauken", "pauken", AKK, [["r ~ ~ ~", "r ~ ~ [r r]", "r ~ r [r r]"], [0.7, 0.85]], {"acts": [2], "octave": 2, "from": 0.55, "velocity": 0.6, "velocity_rise": 0.2, "enter_every": 2}),
		_part("II koor", "koor", VLAK, "x _ _ _", {"acts": [2], "octave": 4, "from": 0.8, "fade": 0.1, "velocity": 0.5, "length": 1.0, "enter_every": 4}),
		_part("II tik: het uurwerk", "tik", SLAG, [["x ~ x ~ x ~ x ~", "x x x x x x x x", "X o o o X o o o X o o o X o o o"], [0.45, 0.7]], {"acts": [2], "axis": WAAN, "from": 0.18, "fade": 0.15, "velocity": 0.5, "velocity_rise": 0.25}),
		_part("II sis", "sis", SLAG, "~ x ~ x ~ x ~ x", {"acts": [2], "axis": WAAN, "from": 0.35, "fade": 0.1, "velocity": 0.5, "enter_every": 2}),
		_part("II zuiger", "zuiger", SLAG, "~ ~ x ~ ~ ~ x ~", {"acts": [2], "axis": WAAN, "from": 0.45, "velocity": 0.6, "enter_every": 2}),
		_part("II dreun", "dreun", SLAG, "x ~ ~ ~ | ~ | ~ | ~", {"acts": [2], "axis": WAAN, "from": 0.3, "velocity": 0.7, "enter_every": 4}),
		_part("II zaagbas: pols", "bas", AKK, [["r ~ ~ ~ r ~ ~ ~", "r ~ r ~ r ~ r ~", "~ r ~ r ~ r ~ r"], [0.7, 0.85]], {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.5, "fade": 0.1, "velocity": 0.7, "length": 0.6, "enter_every": 2}),
		_part("II stamp", "stamp", SLAG, [["x ~ ~ ~ x ~ ~ ~", "x ~ x ~ x ~ x ~"], [0.86]], {"acts": [2], "axis": WAAN, "from": 0.72, "velocity": 0.85, "enter_every": 2}),
		_part("II klap", "klap", SLAG, "~ ~ x ~ ~ ~ x ~", {"acts": [2], "axis": WAAN, "from": 0.8, "velocity": 0.7, "enter_every": 2}),
		_part("II brug: ruis omhoog", "ruis_op", SLAG, "x ~ ~ ~ | ~", {"acts": [2], "phrases": ["brug2"], "velocity": 0.8}),
		_part("II brug: roffel", "klap", SLAG, "~ ~ ~ ~ | x x [x x] [x x x x]", {"acts": [2], "phrases": ["brug2"], "velocity": 0.7}),
		_part("II brug: pauken", "pauken", AKK, "r ~ r ~ | r r [r r] [r r r r]", {"acts": [2], "phrases": ["brug2"], "octave": 2, "velocity": 0.8}),

		# --- III
		_part("III stamp", "stamp", SLAG, [["x ~ ~ ~ x ~ ~ ~", "x ~ x ~ x ~ x ~", "x ~ x ~ x ~ x ~ | x ~ x ~ x ~ x ~ | x ~ x ~ x ~ x ~ | x ~ x ~ x ~ [x x] x"], [0.66, 0.9]], {"acts": [3], "axis": WAAN, "velocity": 0.9, "wander": 0.0}),
		_part("III stamp, hard", "stamp_hard", SLAG, [["x ~ ~ ~ ~ ~ ~ ~", "x ~ ~ ~ x ~ ~ ~"], [0.85]], {"acts": [3], "axis": WAAN, "from": 0.7, "velocity": 0.8, "wander": 0.0, "enter_every": 4}),
		_part("III klap", "klap", SLAG, [["~ ~ x ~ ~ ~ x ~", "~ ~ x ~ ~ ~ x ~ | ~ ~ x ~ ~ ~ x ~ | ~ ~ x ~ ~ ~ x ~ | ~ ~ x ~ ~ x x [x x x x]"], [0.88]], {"acts": [3], "axis": WAAN, "velocity": 0.85}),
		_part("III sis", "sis", SLAG, [["~ x ~ x ~ x ~ x", "o o X o o o X o o o X o o o X o"], [0.8]], {"acts": [3], "axis": WAAN, "velocity": 0.7}),
		_part("III tik: het uurwerk", "tik", SLAG, [["x(7,16)", "x(11,16,2)", "x(11,16,2) | x*16?0.15"], [0.7, 0.9]], {"acts": [3], "axis": WAAN, "velocity": 0.65, "wander": 0.15}),
		_part("III ketel", "ketel", SLAG, [["~ | ~ ~ ~ ~ ~ ~ x ~", "~ ~ ~ x ~ ~ x ~", "x(3,8,1)"], [0.75, 0.92]], {"acts": [3], "axis": WAAN, "from": 0.6, "velocity": 0.7, "enter_every": 2}),
		_part("III zuiger", "zuiger", SLAG, "x(5,16,3)", {"acts": [3], "axis": WAAN, "from": 0.72, "velocity": 0.6, "enter_every": 2}),
		_part("III dreun", "dreun", SLAG, "x ~ ~ ~ | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [3], "velocity": 0.65}),
		_part("III ruis omlaag", "ruis_neer", SLAG, "x ~ ~ ~ | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [3], "velocity": 0.5}),
		_part("III zaagbas", "bas", AKK, [["~ r ~ r ~ r ~ r", "r ~ r r ~ r r ~ r ~ r r ~ r r ~", "r r r+ r r r+ r r r r r+ r r r+ r+ r"], [0.68, 0.9]], {"acts": [3], "axis": WAAN, "octave": 2, "velocity": 0.75, "length": 0.7, "wander": 0.0}),
		_part("III onderbas", "sub", AKK, "r", {"acts": [3], "axis": WAAN, "octave": 1, "from": 0.6, "velocity": 0.55, "length": 0.95, "wander": 0.0}),
		_part("III zaagstapel: stoten", "zaagstapel", VLAK, [["x ~ ~ x ~ ~ x ~", "x ~ ~ x ~ ~ x ~ ~ x ~ ~ x ~ x ~"], [0.85]], {"acts": [3], "axis": WAAN, "octave": 4, "chord_notes": 4, "from": 0.62, "velocity": 0.7, "length": 0.5, "enter_every": 2}),
		_part("III zoemer: loopje", "zoemer", AKK, "1 2? 3 4 3? 2 3 4? 1 2 3? 4 5 4? 3 2", {"acts": [3], "axis": WAAN, "octave": 4, "from": 0.78, "velocity": 0.6, "length": 0.5, "enter_every": 4}),
		_part("III klavecimbel: gehamerd", "klavecimbel", TOON, &"melodie", {"acts": [3], "phrases": ["stamp", "storing"], "velocity": 0.9, "length": 0.8}),
		_part("III viool: de wijs", "viool", TOON, &"melodie", {"acts": [3], "phrases": ["stamp"], "from": 0.7, "velocity": 0.6, "transpose": 12, "enter_every": 4}),
		_part("III speeldoos: het wijsje", "speeldoos", TOON, &"melodie", {"acts": [3], "phrases": ["wijsje"], "velocity": 0.85, "length": 1.0}),
		_part("III klokkenspel: het wijsje", "klokkenspel", TOON, &"melodie", {"acts": [3], "phrases": ["wijsje"], "from": 0.65, "velocity": 0.55, "transpose": 12, "length": 1.5}),
		_part("III viool: het wijsje", "viool", TOON, &"melodie", {"acts": [3], "phrases": ["wijsje"], "from": 0.75, "velocity": 0.55, "enter_every": 4}),
		_part("III strijkers: stoten", "strijkers", VLAK, "x*8", {"acts": [3], "octave": 3, "from": 0.6, "velocity": 0.55, "length": 0.45, "enter_every": 2}),
		_part("III cello: galop", "cello", AKK, [["1*8", "1 [1 1] 1 [1 1] 1 [1 1] 1 [1 1]"], [0.85]], {"acts": [3], "octave": 2, "from": 0.55, "velocity": 0.7, "length": 0.5, "enter_every": 2}),
		_part("III koor: koud", "koor", VLAK, "x _ _ _", {"acts": [3], "octave": 4, "from": 0.75, "fade": 0.1, "velocity": 0.5, "length": 1.0, "enter_every": 4}),
		_part("III buisklokken", "buisklokken", AKK, "r ~ ~ ~ | ~ | ~ | ~", {"acts": [3], "octave": 3, "velocity": 0.6, "length": 4.0}),
		_part("III pauken", "pauken", AKK, "r ~ ~ ~ ~ ~ r r", {"acts": [3], "octave": 2, "from": 0.8, "velocity": 0.7, "enter_every": 2}),
	]
	_lift(parts, 1, 1.19)
	_lift(parts, 2, 1.26)
	_keep_to_flood(parts)
	parts.append_array([
		# --- I, between the waves
		_part("I eb: speeldoos", "speeldoos", TOON, &"doos", {"acts": [1], "tide": EB, "velocity": 0.72, "length": 1.0, "loose": 8.0}),
		_part("I eb: harp", "harp", AKK, [["1 ~ 3", "1 2 3"], [0.4]], {"acts": [1], "tide": EB, "axis": DRUK, "octave": 3, "velocity": 0.48, "length": 1.8, "loose": 10.0}),
		_part("I eb: klokkenspel", "klokkenspel", TOON, &"glans", {"acts": [1], "tide": EB, "octave": 5, "velocity": 0.4, "length": 2.0}),
		_part("I eb, onrust: tremolo", "tremolo", VLAK, "x _ _", {"acts": [1], "tide": EB, "phrases": ["onrust"], "octave": 4, "chord_notes": 2, "velocity": 0.3, "length": 1.0}),
		_part("I eb, onrust: cello", "cello", AKK, "1 _ _", {"acts": [1], "tide": EB, "phrases": ["onrust"], "octave": 2, "velocity": 0.4, "length": 1.0}),
		_part("I golf geslagen: speeldoos", "speeldoos", TOON, &"doos", {"acts": [1], "phrases": ["cadens"], "velocity": 0.72, "length": 1.0}),
		_part("I golf geslagen: harp", "harp", VLAK, "x ~ ~", {"acts": [1], "phrases": ["cadens"], "octave": 4, "chord_notes": 5, "velocity": 0.6, "roll": 38.0, "length": 2.5}),
		_part("I golf geslagen: strijkers", "strijkers", VLAK, "x _ _", {"acts": [1], "phrases": ["cadens"], "octave": 4, "velocity": 0.4, "length": 1.0}),
		_part("I golf geslagen: cello", "cello", AKK, "1 _ _", {"acts": [1], "phrases": ["cadens"], "octave": 2, "velocity": 0.5, "length": 1.0}),
		_part("I opmaat: harp", "harp", AKK, "1 2 3 | [1 2] [3 4] [5 6]", {"acts": [1], "phrases": ["opmaat"], "octave": 3, "velocity": 0.55, "length": 2.0}),
		_part("I opmaat: strijkers", "strijkers", VLAK, "x _ _", {"acts": [1], "phrases": ["opmaat"], "octave": 4, "velocity": 0.4, "length": 1.0}),
		_part("I opmaat: pauken", "pauken", AKK, "~ | r ~ [r r]", {"acts": [1], "phrases": ["opmaat"], "octave": 2, "velocity": 0.4}),

		# --- II, between the waves
		_part("II eb: hobo", "hobo", TOON, &"klacht", {"acts": [2], "tide": EB, "velocity": 0.6, "length": 0.95}),
		_part("II eb: klavecimbel", "klavecimbel", AKK, "1 3 2 3", {"acts": [2], "tide": EB, "octave": 3, "velocity": 0.38, "length": 0.9, "loose": 5.0}),
		_part("II eb: cello", "cello", AKK, "1 _ _ _", {"acts": [2], "tide": EB, "octave": 2, "velocity": 0.42, "length": 1.0}),
		_part("II eb: tik, het uurwerk", "tik", SLAG, "X ~ ~ ~ o ~ ~ ~", {"acts": [2], "tide": EB, "velocity": 0.3}),
		_part("II eb, onrust: tremolo", "tremolo", VLAK, "x _ _ _", {"acts": [2], "tide": EB, "phrases": ["onrust"], "octave": 5, "chord_notes": 2, "velocity": 0.28, "length": 1.0}),
		_part("II eb, onrust: dreun in de verte", "dreun", SLAG, "x ~ ~ ~ | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [2], "tide": EB, "phrases": ["onrust"], "velocity": 0.4}),
		_part("II golf geslagen: hobo", "hobo", TOON, &"klacht", {"acts": [2], "phrases": ["cadens"], "velocity": 0.62, "length": 0.95}),
		_part("II golf geslagen: strijkers", "strijkers", VLAK, "x _ _ _", {"acts": [2], "phrases": ["cadens"], "octave": 4, "chord_notes": 4, "velocity": 0.5, "length": 1.0}),
		_part("II golf geslagen: klavecimbel", "klavecimbel", VLAK, "x ~ ~ ~", {"acts": [2], "phrases": ["cadens"], "octave": 4, "chord_notes": 4, "velocity": 0.5, "roll": 25.0, "length": 2.0}),
		_part("II golf geslagen: pauken", "pauken", AKK, "r ~ ~ ~", {"acts": [2], "phrases": ["cadens"], "octave": 2, "velocity": 0.55}),
		_part("II opmaat: pauken", "pauken", AKK, "r ~ r ~ | r r [r r] [r r r r]", {"acts": [2], "phrases": ["opmaat"], "octave": 2, "velocity": 0.6}),
		_part("II opmaat: tremolo", "tremolo", VLAK, "x _ _ _", {"acts": [2], "phrases": ["opmaat"], "octave": 4, "velocity": 0.4, "length": 1.0}),
		_part("II opmaat: klavecimbel", "klavecimbel", AKK, "1 2 3 4 | [1 2] [3 4] [5 6] [7 8]", {"acts": [2], "phrases": ["opmaat"], "octave": 3, "velocity": 0.5, "length": 0.9}),

		# --- III, between the waves
		_part("III eb: speeldoos", "speeldoos", TOON, &"doos", {"acts": [3], "tide": EB, "velocity": 0.75, "length": 1.0}),
		_part("III eb: onderbas", "sub", AKK, "r", {"acts": [3], "tide": EB, "octave": 1, "velocity": 0.42, "length": 0.95, "wander": 0.0}),
		_part("III eb: tik, het uurwerk loopt leeg", "tik", SLAG, [["x(3,8)", "x(5,8)"], [0.5]], {"acts": [3], "tide": EB, "axis": DRUK, "velocity": 0.38, "wander": 0.15}),
		_part("III eb: zuiger", "zuiger", SLAG, "~ ~ ~ ~ ~ ~ x ~", {"acts": [3], "tide": EB, "velocity": 0.3}),
		_part("III eb, onrust: ketel", "ketel", SLAG, "~ | ~ ~ ~ ~ ~ ~ x ~", {"acts": [3], "tide": EB, "phrases": ["onrust"], "velocity": 0.4}),
		_part("III eb, onrust: tremolo", "tremolo", VLAK, "x _ _ _", {"acts": [3], "tide": EB, "phrases": ["onrust"], "octave": 4, "chord_notes": 2, "velocity": 0.3, "length": 1.0}),
		_part("III golf geslagen: ruis omlaag", "ruis_neer", SLAG, "x ~ ~ ~ | ~", {"acts": [3], "phrases": ["cadens"], "velocity": 0.6}),
		_part("III golf geslagen: stamp", "stamp", SLAG, "x ~ ~ ~ x ~ ~ ~ | x ~ ~ ~ ~ ~ ~ ~", {"acts": [3], "phrases": ["cadens"], "velocity": 0.8, "wander": 0.0}),
		_part("III golf geslagen: zaagstapel", "zaagstapel", VLAK, "x ~ ~ ~ | x _ _ _", {"acts": [3], "phrases": ["cadens"], "octave": 4, "chord_notes": 4, "velocity": 0.6, "length": 0.9}),
		_part("III golf geslagen: klavecimbel", "klavecimbel", TOON, &"doos", {"acts": [3], "phrases": ["cadens"], "velocity": 0.8, "length": 0.8}),
		_part("III golf geslagen: dreun", "dreun", SLAG, "~ | x ~ ~ ~", {"acts": [3], "phrases": ["cadens"], "velocity": 0.7}),
		_part("III opmaat: ruis omhoog", "ruis_op", SLAG, "x ~ ~ ~ | ~", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.75}),
		_part("III opmaat: stamp", "stamp", SLAG, "x ~ ~ ~ | x ~ x ~", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.8, "wander": 0.0}),
		_part("III opmaat: klap", "klap", SLAG, "~ ~ ~ ~ | x x [x x] [x x x x]", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.7}),
		_part("III opmaat: tik", "tik", SLAG, "x*8 | x*16", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.5}),
	])
	parts.append_array(_ending_parts())
	stuk.parts = _typed_parts(parts)

	stuk.controls = _typed_controls([
		# The echo keeps to the beat as the tempo moves.
		_ctl("", "delay_beats", DRUK, 0.0, 1.0, 0.75, 0.75),
		# II: the machine gets into the wood.
		_ctl("klavecimbel", "crush_depth", WAAN, 0.3, 1.0, 0.0, 0.45, [2]),
		_ctl("klavecimbel", "crush_rate", WAAN, 0.3, 1.0, 0.0, 0.35, [2]),
		_ctl("strijkers", "distortion", WAAN, 0.5, 1.0, 0.0, 0.5, [2]),
		_ctl("strijkers", "drive", WAAN, 0.5, 1.0, 0.0, 0.5, [2]),
		_ctl("bas", "cutoff", WAAN, 0.5, 1.0, 0.16, 0.4, [2]),
		_ctl("", "reverb_mix", WAAN, 0.0, 1.0, 0.4, 0.24, [2]),
		_ctl("", "sidechain_ratio", WAAN, 0.6, 1.0, 0.0, 0.7, [2]),
		# III: colder, drier, harder.
		_ctl("", "reverb_mix", WAAN, 0.55, 1.0, 0.22, 0.14, [3]),
		_ctl("", "sidechain_ratio", WAAN, 0.55, 1.0, 0.55, 0.9, [3]),
		_ctl("", "delay_feedback", WAAN, 0.55, 1.0, 0.35, 0.55, [3]),
		_ctl("bas", "cutoff", WAAN, 0.55, 1.0, 0.3, 0.7, [3]),
		_ctl("bas", "drive", WAAN, 0.55, 1.0, 0.45, 0.8, [3]),
		_ctl("zaagstapel", "cutoff", WAAN, 0.6, 1.0, 0.4, 0.85, [3]),
		_ctl("klavecimbel", "crush_depth", WAAN, 0.55, 1.0, 0.25, 0.6, [3]),
		_ctl("klavecimbel", "crush_rate", WAAN, 0.55, 1.0, 0.2, 0.5, [3]),
		_ctl("klavecimbel", "distortion", WAAN, 0.55, 1.0, 0.2, 0.6, [3]),
		_ctl("klavecimbel", "drive", WAAN, 0.55, 1.0, 0.3, 0.6, [3]),
		_ctl("strijkers", "distortion", WAAN, 0.55, 1.0, 0.3, 0.8, [3]),
		_ctl("strijkers", "drive", WAAN, 0.55, 1.0, 0.4, 0.8, [3]),
		_ctl("cello", "distortion", WAAN, 0.55, 1.0, 0.4, 0.9, [3]),
		_ctl("cello", "drive", WAAN, 0.55, 1.0, 0.5, 0.9, [3]),
		_ctl("speeldoos", "crush_depth", WAAN, 0.55, 1.0, 0.15, 0.5, [3]),
		_ctl("speeldoos", "delay", WAAN, 0.55, 1.0, 0.3, 0.45, [3]),
		_ctl("klokkenspel", "crush_rate", WAAN, 0.55, 1.0, 0.1, 0.45, [3]),
		# Between the waves the room opens, in every act.
		_ctl("", "reverb_mix", RUST, 0.5, 1.0, 0.4, 0.52, [], 1.0, EB),
	])
	stuk.stingers = _typed_stingers(_stingers())
	return stuk


# --- 2. Dwaallicht -------------------------------------------------------------

func _dwaallicht() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"dwaallicht"
	stuk.title = "Dwaallichten bij het hunebed"
	stuk.note = "Een siciliano in d dorisch voor vedel boven een dalende bas, zoals in de fantasieën van Sweelinck, met buisklokken, glas en orgelpositief. In het tweede bedrijf wordt het een dans in zes achtsten die steeds sneller gaat. In het derde wordt het een zware dans op 105, met het lied van het begin op de klokken."
	stuk.seed = 1621
	stuk.instruments = _instruments(["viool", "cello", "contrabas", "harp", "buisklokken", "klokkenspel", "glas", "koor", "orgel",
		"fagot", "fluit", "klavecimbel", "pizzicato", "strijkers", "tremolo", "hoorn", "pauken", "speeldoos",
		"stamp", "stamp_hard", "klap", "tik", "sis", "ketel", "zuiger", "dreun", "ruis_op", "ruis_neer",
		"bas", "sub", "zaagstapel", "zoemer"])
	stuk.engine[&"reverb_mix"] = 0.5
	stuk.engine[&"reverb_room_size"] = 0.85
	stuk.engine[&"reverb_damping"] = 0.35
	stuk.engine[&"delay_mix"] = 0.6
	stuk.engine[&"delay_feedback"] = 0.45
	stuk.engine[&"delay_beats"] = 0.6667
	stuk.engine[&"sidechain_threshold"] = 0.12
	stuk.engine[&"sidechain_release"] = 0.16

	# I. At the stones: a siciliano, D dorian, two slow beats of three.
	var p := _zin("P", 8, "i | i | bVII | i | IV | bIII | v | i", {
		"melodie": "5@3 6 5@2 8@6 | 10@3 9 8@2 5@6 | 7@3 8 7@2 9@6 | 8@6 5@4 ~@2 | 6@3 7 6@2 8@6 | 7@3 8 7@2 5@6 | 9@3 8 7@2 5@6 | 8@9 ~@3",
	})
	var q := _zin("Q", 8, "i | V^1 | bVII | IV^1 | bVI | V | i | i", {
		"melodie": "10@6 8@6 | 9@6 #7@6 | 9@3 10 9@2 7@6 | 8@6 6@6 | 8@3 9 8@2 b6@6 | 5@6 #7@6 | 8@3 9 10@2 8@6 | 5@9 ~@3",
	})
	var r := _zin("R", 8, "i | bII | i | bII | iv | bVI | V | V", {
		"melodie": "5@3 b6 5@2 8@6 | b9@3 8 b6@2 4@6 | 5@3 b6 5@2 10@6 | 11@3 10 b9@2 b6@6 | 8@3 b6 4@2 8@6 | 10@3 8 b6@2 8@6 | 9@6 #7@6 | 5@9 ~@3",
	}, 0.5, 1.0)
	var brug1 := _zin("brug1", 2, "V | V")
	var one := _act("Bij de stenen", "D", "dorisch", 50.0, 2, [p, q, r], ["P", "Q", "P", "R", "Q"], {
		"tempo_rise": 6.0, "bridge": brug1,
		"force_low": 0.05, "force_high": 0.72, "madness_low": 0.0, "madness_high": 0.1,
	})

	# II. The dance of the lights: a jig in D minor that goes round faster.
	var s := _zin("S", 16, "i | i | V7 | i | iv | i | V7 | i", {
		"melodie": "8 5 8 10 8 5 | 10 9 8 9 8 5 | 9 7 9 11 9 7 | 10@2 8 5@3 | 11 8 11 13 11 8 | 12 10 8 10 8 5 | 9 11 9 7 5 7 | 8@3 ~@3",
	})
	var t := _zin("T", 16, "bIII | bIII | bVII | bIII | iv | i | V7 | i", {
		"melodie": "10 12 10 b7 10 12 | 12 11 10 11 10 b7 | 11 9 b7 9 11 9 | 10@2 12 10@3 | 11 10 11 13 11 8 | 12 10 8 10 8 5 | 9 7 9 11 9 7 | 8@3 ~@3",
	})
	var u := _zin("U", 8, "i | vii°7 | i | vii°7 | iv | bII^1 | V7 | V7", {
		"melodie": "8 10 12 10 8 5 | 7 9 11 13 11 9 | 12 10 8 10 8 5 | 13 11 9 7 9 11 | 11 13 11 8 11 13 | b9 11 13 11 b9 6 | 9 7 9 11 9 7 | 5 7 9 11 12 _",
	}, 0.45, 1.0)
	var brug2 := _zin("brug2", 4, "V7 | V7 | V7 | V7")
	var two := _act("De dans van de lichten", "D", "harmonisch", 84.0, 2, [s, t, u], ["S", "T", "S", "U", "T"], {
		"tempo_rise": 8.0, "tempo_build": 13.0, "bridge": brug2,
		"force_low": 0.25, "force_high": 0.95, "madness_low": 0.0, "madness_high": 0.45,
		"madness_build": 0.5, "build_from": 0.55,
	})

	# III. The stones dance along: the same pulse as a shuffling machine, in
	# a scale that bends the fiddle's thirds and seconds.
	var v := _zin("stamp", 8, "I | I | bII | I | I | I | bvii | bII", {
		"melodie": "8 5 8 10 8 5 10 9 8 9 8 5 | 8 10 12 10 8 5 8@3 ~@3 | 9 11 13 11 9 6 9 11 9 6 9 11 | 10@2 8 5@3 8@3 ~@3 | 8 5 8 10 8 5 10 9 8 9 8 5 | 12 10 8 10 8 5 8 10 12 10 8 5 | 7 9 11 9 7 4 7 9 11 14 11 9 | 13 11 9 11 9 6 9@3 ~@3",
	})
	var w := _zin("lied", 8, "I | I | bvii | I | iv | I7 | v° | I", {
		"melodie": "5@3 6 5@2 8@6 | 10@3 9 8@2 5@6 | 7@3 8 7@2 9@6 | 8@6 5@4 ~@2 | 6@3 7 6@2 8@6 | 7@3 8 7@2 5@6 | 9@3 8 7@2 5@6 | 8@9 ~@3",
	})
	var x := _zin("storing", 8, "I | I | I | I | bII | bII | bvii | bII", {
		"melodie": "8*3 ~ 5*3 ~ | ~ 10*3 ~ 8 | 8*3 ~ 5*3 ~ | 12 ~ 12*6 ~ | 9*3 ~ 6*3 ~ | ~ 11*3 ~ 9 | 7*3 ~ 11*3 ~ | 13 11 9 6*3",
	}, 0.5, 1.0)
	var three := _act("De stenen dansen mee", "D", "frygisch_dominant", 105.0, 4, [v, w, x], ["stamp", "lied", "storing"], {
		"force_low": 0.5, "force_high": 1.0, "madness_low": 0.55, "madness_high": 1.0,
	})
	stuk.acts = _typed_acts([one, two, three])
	_endings(stuk)

	# Between the waves. I: a drone, glass and a far bell, and the fiddle sighs
	# a note at a time. II: the flute keeps the dance going by itself, slowly,
	# over the harp. III: the stones stand still; the bells toll the song over
	# a machine that ticks on, and the cadence is the Phrygian one.
	_lull(one, [
		_zin("rust", 8, "i | i | bVII | i | IV | i | v | i", {
			"zucht": "5@9 ~@3 | ~ | 4@6 2@6 | ~ | 6@9 ~@3 | ~ | 5@6 2@6 | 1@9 ~@3",
		}, 0.0, 0.45),
		_zin("onrust", 8, "i | bII | i | bII | iv | bVI | V | V", {
			"zucht": "5@9 ~@3 | b6@9 ~@3 | 5@6 3@6 | b2@9 ~@3 | 4@6 b6@6 | 8@9 ~@3 | 9@6 #7@6 | 5@9 ~@3",
		}, 0.4, 1.0),
	], _zin("cadens", 2, "V | i", {"zucht": "9@6 #7@6 | 8@9 ~@3"}), _zin("opmaat", 2, "iv | V"))
	_lull(two, [
		_zin("rust", 8, "i | iv | i | V | i | bVI | iv V | i", {
			"zucht": "5@3 8@3 | 6@3 4@3 | 5 3 1 5@3 | 2@3 ~@3 | 5@3 8@3 | 10@3 8@3 | 6@2 4 5@2 7 | 8@3 ~@3",
		}, 0.0, 0.45),
		_zin("onrust", 8, "i | vii°7 | i | vii°7 | iv | bII^1 | V7 | V7", {
			"zucht": "8@3 5@3 | 7@3 9@3 | 8@3 10@3 | 11@3 9@3 | 11@3 8@3 | b9@3 6@3 | 9@3 7@3 | 5@3 ~@3",
		}, 0.4, 1.0),
	], _zin("cadens", 2, "V7 | i", {"zucht": "9@3 7@3 | 8@3 ~@3"}), _zin("opmaat", 2, "iv | V7"))
	_lull(three, [
		_zin("rust", 8, "I | bII | I | bvii | I | bII | bvii | I", {
			"gelui": "5@6 8@6 | 9@6 6@6 | 5@6 3@6 | 4@6 7-@6 | 5@6 8@6 | 9@6 11@6 | 7@6 4@6 | 8@9 ~@3",
		}, 0.0, 0.5),
		_zin("onrust", 8, "I | I | bII | bII | I | I | bvii | bII", {
			"gelui": "8@6 ~@6 | ~ | 9@6 ~@6 | ~ | 8@6 ~@6 | ~ | 7@6 ~@6 | 9@6 ~@6",
			"hapering": "8*3 ~ 5*3 ~ | ~ | 9*3 ~ 6*3 ~ | ~ | 8*3 ~ 5*3 ~ | ~ 10*3 ~ 8 | 7*3 ~ 4*3 ~ | 9 ~ 6 ~",
		}, 0.45, 1.0),
	], _zin("cadens", 2, "bII | I"), _zin("opmaat", 2, "bvii | bII"))

	var parts: Array = [
		# --- I
		_part("I vedel: de wijs", "viool", TOON, &"melodie", {"acts": [1], "velocity": 0.62, "velocity_rise": 0.2, "length": 0.95, "loose": 10.0}),
		_part("I fagot: de wijs een octaaf lager", "fagot", TOON, &"melodie", {"acts": [1], "from": 0.5, "fade": 0.1, "velocity": 0.45, "transpose": -12, "enter_every": 4}),
		_part("I cello: de bas", "cello", AKK, "1", {"acts": [1], "octave": 2, "velocity": 0.55, "velocity_rise": 0.15, "length": 1.0}),
		_part("I contrabas", "contrabas", AKK, "1", {"acts": [1], "octave": 1, "from": 0.5, "velocity": 0.65, "length": 1.0, "enter_every": 2}),
		_part("I harp: tokkel", "harp", AKK, [["1 ~ ~ 2 ~ ~", "1 ~ 3 2 ~ 3", "1 2 3 4 3 2"], [0.3, 0.55]], {"acts": [1], "octave": 3, "velocity": 0.55, "velocity_rise": 0.15, "length": 2.0, "loose": 10.0}),
		_part("I buisklokken: galm", "buisklokken", AKK, "1 ~ ~ ~ ~ ~ | ~ | ~ | ~ | 3 ~ ~ ~ ~ ~ | ~ | ~ | ~", {"acts": [1], "octave": 3, "velocity": 0.55, "length": 6.0}),
		_part("I klokkenspel: dwaallicht", "klokkenspel", AKK, "3?0.6 ~ 5?0.7 ~ 4?0.6 6?0.8", {"acts": [1], "octave": 5, "from": 0.2, "velocity": 0.42, "velocity_rise": 0.15, "length": 3.0, "wander": 0.25, "loose": 20.0}),
		_part("I glas: zweem", "glas", VLAK, "x", {"acts": [1], "octave": 5, "chord_notes": 2, "from": 0.25, "fade": 0.15, "velocity": 0.5, "length": 1.0, "enter_every": 2}),
		_part("I koor: zucht", "koor", VLAK, "x", {"acts": [1], "octave": 4, "chord_notes": 2, "from": 0.45, "fade": 0.15, "velocity": 0.4, "length": 1.0, "enter_every": 4}),
		_part("I orgel: positief", "orgel", VLAK, "x", {"acts": [1], "octave": 4, "from": 0.55, "fade": 0.1, "velocity": 0.35, "length": 1.0, "enter_every": 2}),
		_part("I brug: pauken", "pauken", AKK, "r ~ ~ r ~ ~ | r ~ r r r r", {"acts": [1], "phrases": ["brug1"], "octave": 2, "velocity": 0.6}),
		_part("I brug: tremolo", "tremolo", VLAK, "x", {"acts": [1], "phrases": ["brug1"], "octave": 4, "velocity": 0.45, "length": 1.0}),

		# --- II
		_part("II vedel: de wijs", "viool", TOON, &"melodie", {"acts": [2], "velocity": 0.7, "velocity_rise": 0.15, "length": 0.85, "loose": 6.0}),
		_part("II fluit: de wijs mee", "fluit", TOON, &"melodie", {"acts": [2], "from": 0.55, "fade": 0.1, "velocity": 0.55, "length": 0.85, "enter_every": 4}),
		_part("II fagot: de wijs een octaaf lager", "fagot", TOON, &"melodie", {"acts": [2], "from": 0.5, "fade": 0.1, "velocity": 0.45, "transpose": -12, "length": 0.7, "enter_every": 4}),
		_part("II klavecimbel", "klavecimbel", AKK, [["1 ~ 3 2 ~ 3", "1 2 3 4 3 2"], [0.5]], {"acts": [2], "octave": 3, "velocity": 0.55, "velocity_rise": 0.2, "length": 0.9, "loose": 5.0}),
		_part("II pizzicato: na de tel", "pizzicato", VLAK, "~ x x ~ x x", {"acts": [2], "octave": 4, "from": 0.35, "velocity": 0.42, "loose": 6.0, "enter_every": 2}),
		_part("II strijkers", "strijkers", VLAK, [["x _ _ _ _ _", "x _ _ x _ _", "x x x x x x"], [0.55, 0.8]], {"acts": [2], "octave": 4, "from": 0.3, "fade": 0.1, "velocity": 0.5, "velocity_rise": 0.3, "length": 0.9, "enter_every": 2}),
		_part("II tremolo", "tremolo", VLAK, "x", {"acts": [2], "octave": 5, "chord_notes": 2, "from": 0.7, "fade": 0.1, "velocity": 0.4, "length": 1.0, "enter_every": 2}),
		_part("II cello: bas", "cello", AKK, [["1 _ _ 1 _ _", "1 _ 1 1 _ 1"], [0.7]], {"acts": [2], "octave": 2, "velocity": 0.65, "velocity_rise": 0.15, "length": 0.85}),
		_part("II contrabas", "contrabas", AKK, "1", {"acts": [2], "octave": 1, "from": 0.4, "velocity": 0.7, "length": 1.0, "enter_every": 2}),
		_part("II hoorn: liggende tonen", "hoorn", VLAK, "x", {"acts": [2], "octave": 3, "chord_notes": 2, "from": 0.55, "fade": 0.1, "velocity": 0.5, "length": 1.0, "enter_every": 2}),
		_part("II pauken", "pauken", AKK, [["r ~ ~ ~ ~ ~", "r ~ ~ r ~ r"], [0.8]], {"acts": [2], "octave": 2, "from": 0.6, "velocity": 0.6, "velocity_rise": 0.2, "enter_every": 2}),
		_part("II koor", "koor", VLAK, "x", {"acts": [2], "octave": 4, "from": 0.8, "fade": 0.1, "velocity": 0.5, "length": 1.0, "enter_every": 4}),
		_part("II buisklokken", "buisklokken", AKK, "r ~ ~ ~ ~ ~ | ~ | ~ | ~", {"acts": [2], "octave": 3, "velocity": 0.5, "length": 6.0}),
		_part("II klokkenspel: dwaallicht", "klokkenspel", AKK, "3?0.5 ~ 5?0.6 4?0.5 ~ 6?0.7", {"acts": [2], "octave": 5, "velocity": 0.42, "length": 3.0, "wander": 0.25, "loose": 14.0}),
		_part("II tik: het uurwerk", "tik", SLAG, [["x ~ ~ x ~ ~", "x ~ x x ~ x", "X o o X o o"], [0.4, 0.65]], {"acts": [2], "axis": WAAN, "from": 0.18, "fade": 0.15, "velocity": 0.5, "velocity_rise": 0.25}),
		_part("II sis", "sis", SLAG, "~ ~ x ~ ~ x", {"acts": [2], "axis": WAAN, "from": 0.35, "fade": 0.1, "velocity": 0.5, "enter_every": 2}),
		_part("II zuiger", "zuiger", SLAG, "~ ~ ~ x ~ ~", {"acts": [2], "axis": WAAN, "from": 0.45, "velocity": 0.6, "enter_every": 2}),
		_part("II dreun", "dreun", SLAG, "x ~ ~ ~ ~ ~ | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [2], "axis": WAAN, "from": 0.3, "velocity": 0.7, "enter_every": 8}),
		_part("II zaagbas: pols", "bas", AKK, [["r ~ ~ ~ ~ ~", "r ~ r r ~ r"], [0.75]], {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.5, "fade": 0.1, "velocity": 0.7, "length": 0.6, "enter_every": 2}),
		_part("II stamp", "stamp", SLAG, [["x ~ ~ ~ ~ ~", "x ~ ~ x ~ ~"], [0.86]], {"acts": [2], "axis": WAAN, "from": 0.72, "velocity": 0.85, "enter_every": 2}),
		_part("II klap", "klap", SLAG, "~ ~ ~ x ~ ~", {"acts": [2], "axis": WAAN, "from": 0.8, "velocity": 0.7, "enter_every": 2}),
		_part("II brug: ruis omhoog", "ruis_op", SLAG, "x | ~ | ~ | ~", {"acts": [2], "phrases": ["brug2"], "velocity": 0.8}),
		_part("II brug: roffel", "klap", SLAG, "~ | ~ | x ~ ~ x ~ ~ | x x x x*2 x*2 x*2", {"acts": [2], "phrases": ["brug2"], "velocity": 0.7}),
		_part("II brug: pauken", "pauken", AKK, "r ~ ~ r ~ ~ | r ~ ~ r ~ ~ | r ~ r r ~ r | r*6", {"acts": [2], "phrases": ["brug2"], "octave": 2, "velocity": 0.8}),

		# --- III (twelve to the bar)
		_part("III stamp", "stamp", SLAG, [["x ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~", "x ~ ~ x ~ ~ x ~ ~ x ~ ~", "x ~ ~ x ~ ~ x ~ ~ x ~ ~ | x ~ ~ x ~ ~ x ~ ~ x ~ ~ | x ~ ~ x ~ ~ x ~ ~ x ~ ~ | x ~ ~ x ~ ~ x ~ ~ x ~ x"], [0.66, 0.9]], {"acts": [3], "axis": WAAN, "velocity": 0.9, "wander": 0.0}),
		_part("III stamp, hard", "stamp_hard", SLAG, [["x ~ ~ ~ ~ ~ ~ ~ ~ ~ ~ ~", "x ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~"], [0.85]], {"acts": [3], "axis": WAAN, "from": 0.7, "velocity": 0.8, "wander": 0.0, "enter_every": 4}),
		_part("III klap", "klap", SLAG, [["~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~", "~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~ | ~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~ | ~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~ | ~ ~ ~ x ~ ~ ~ ~ ~ x x x"], [0.88]], {"acts": [3], "axis": WAAN, "velocity": 0.85}),
		_part("III sis: schuifel", "sis", SLAG, [["~ ~ x ~ ~ x ~ ~ x ~ ~ x", "X ~ o X ~ o X ~ o X ~ o"], [0.78]], {"acts": [3], "axis": WAAN, "velocity": 0.7}),
		_part("III tik: het uurwerk", "tik", SLAG, [["x(7,12)", "x(9,12,1)", "x(9,12,1) | x*12?0.15"], [0.7, 0.9]], {"acts": [3], "axis": WAAN, "velocity": 0.65, "wander": 0.15}),
		_part("III ketel", "ketel", SLAG, [["~ | ~ ~ ~ ~ ~ ~ ~ ~ ~ x ~ ~", "~ ~ x ~ ~ ~ ~ ~ x ~ ~ ~", "~ ~ x ~ ~ x ~ ~ x ~ ~ ~"], [0.75, 0.92]], {"acts": [3], "axis": WAAN, "from": 0.6, "velocity": 0.7, "enter_every": 2}),
		_part("III zuiger", "zuiger", SLAG, "x(5,12,2)", {"acts": [3], "axis": WAAN, "from": 0.72, "velocity": 0.6, "enter_every": 2}),
		_part("III dreun", "dreun", SLAG, "x | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [3], "velocity": 0.65}),
		_part("III ruis omlaag", "ruis_neer", SLAG, "x | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [3], "velocity": 0.5}),
		_part("III zaagbas: schuifel", "bas", AKK, [["r ~ ~ ~ ~ r r ~ ~ ~ ~ r", "r ~ r r ~ r r ~ r r ~ r", "r ~ r+ r ~ r r ~ r+ r ~ r"], [0.68, 0.9]], {"acts": [3], "axis": WAAN, "octave": 2, "velocity": 0.75, "length": 0.7, "wander": 0.0}),
		_part("III onderbas", "sub", AKK, "r", {"acts": [3], "axis": WAAN, "octave": 1, "from": 0.6, "velocity": 0.55, "length": 0.95, "wander": 0.0}),
		_part("III zaagstapel: stoten", "zaagstapel", VLAK, "x ~ ~ ~ ~ x ~ ~ x ~ ~ ~", {"acts": [3], "axis": WAAN, "octave": 4, "chord_notes": 4, "from": 0.62, "velocity": 0.7, "length": 0.5, "enter_every": 2}),
		_part("III zoemer: loopje", "zoemer", AKK, "1 2 3 4? 3 2 1 2? 3 4 3? 2", {"acts": [3], "axis": WAAN, "octave": 4, "from": 0.78, "velocity": 0.6, "length": 0.5, "enter_every": 4}),
		_part("III klavecimbel: de dans", "klavecimbel", TOON, &"melodie", {"acts": [3], "phrases": ["stamp", "storing"], "velocity": 0.9, "length": 0.8}),
		_part("III vedel: de dans", "viool", TOON, &"melodie", {"acts": [3], "phrases": ["stamp"], "from": 0.65, "velocity": 0.6, "length": 0.85, "enter_every": 4}),
		_part("III buisklokken: het lied", "buisklokken", TOON, &"melodie", {"acts": [3], "phrases": ["lied"], "velocity": 0.8, "length": 2.0}),
		_part("III vedel: het lied", "viool", TOON, &"melodie", {"acts": [3], "phrases": ["lied"], "velocity": 0.6, "transpose": 12, "length": 0.95}),
		_part("III speeldoos: het lied", "speeldoos", TOON, &"melodie", {"acts": [3], "phrases": ["lied"], "from": 0.65, "velocity": 0.6, "transpose": 12, "length": 1.5}),
		_part("III strijkers: stoten", "strijkers", VLAK, "x ~ x x ~ x x ~ x x ~ x", {"acts": [3], "octave": 3, "from": 0.6, "velocity": 0.55, "length": 0.45, "enter_every": 2}),
		_part("III cello: galop", "cello", AKK, [["1 ~ 1 1 ~ 1 1 ~ 1 1 ~ 1", "1*12"], [0.85]], {"acts": [3], "octave": 2, "from": 0.55, "velocity": 0.7, "length": 0.5, "enter_every": 2}),
		_part("III orgel", "orgel", VLAK, "x", {"acts": [3], "octave": 4, "chord_notes": 4, "from": 0.55, "velocity": 0.45, "length": 1.0, "enter_every": 2}),
		_part("III koor: koud", "koor", VLAK, "x", {"acts": [3], "octave": 4, "from": 0.75, "fade": 0.1, "velocity": 0.5, "length": 1.0, "enter_every": 4}),
		_part("III buisklokken: slag", "buisklokken", AKK, "r | ~ | ~ | ~", {"acts": [3], "phrases": ["stamp", "storing"], "octave": 3, "velocity": 0.6, "length": 4.0}),
		_part("III klokkenspel: dwaallicht", "klokkenspel", AKK, "3?0.5 ~ 5?0.6 ~ ~ 4?0.6 ~ 6?0.7 ~ ~ 5?0.6 ~", {"acts": [3], "octave": 5, "velocity": 0.45, "length": 2.0, "wander": 0.25}),
		_part("III pauken", "pauken", AKK, "r ~ ~ ~ ~ ~ ~ ~ ~ r ~ r", {"acts": [3], "octave": 2, "from": 0.8, "velocity": 0.7, "enter_every": 2}),
	]
	_lift(parts, 1, 1.41)
	_lift(parts, 2, 1.26)
	_keep_to_flood(parts)
	parts.append_array([
		# --- I, between the waves
		_part("I eb: vedel, een zucht", "viool", TOON, &"zucht", {"acts": [1], "tide": EB, "velocity": 0.5, "length": 0.95, "loose": 10.0}),
		_part("I eb: cello, bourdon", "cello", AKK, "1", {"acts": [1], "tide": EB, "octave": 2, "velocity": 0.42, "length": 1.0}),
		_part("I eb: glas", "glas", VLAK, "x", {"acts": [1], "tide": EB, "octave": 5, "chord_notes": 2, "velocity": 0.42, "length": 1.0}),
		_part("I eb: buisklokken, ver weg", "buisklokken", AKK, "r ~ ~ ~ ~ ~ | ~ | ~ | ~", {"acts": [1], "tide": EB, "octave": 3, "velocity": 0.42, "length": 6.0}),
		_part("I eb: klokkenspel, dwaallicht", "klokkenspel", AKK, "3?0.4 ~ 5?0.5 ~ 4?0.4 6?0.5", {"acts": [1], "tide": EB, "octave": 5, "velocity": 0.34, "length": 3.0, "wander": 0.25, "loose": 20.0}),
		_part("I eb, onrust: tremolo", "tremolo", VLAK, "x", {"acts": [1], "tide": EB, "phrases": ["onrust"], "octave": 4, "chord_notes": 2, "velocity": 0.28, "length": 1.0}),
		_part("I eb, onrust: contrabas", "contrabas", AKK, "1", {"acts": [1], "tide": EB, "phrases": ["onrust"], "octave": 1, "velocity": 0.5, "length": 1.0}),
		_part("I golf geslagen: vedel", "viool", TOON, &"zucht", {"acts": [1], "phrases": ["cadens"], "velocity": 0.55, "length": 0.95}),
		_part("I golf geslagen: harp", "harp", VLAK, "x ~ ~ ~ ~ ~", {"acts": [1], "phrases": ["cadens"], "octave": 4, "chord_notes": 5, "velocity": 0.6, "roll": 40.0, "length": 3.0}),
		_part("I golf geslagen: cello", "cello", AKK, "1", {"acts": [1], "phrases": ["cadens"], "octave": 2, "velocity": 0.5, "length": 1.0}),
		_part("I golf geslagen: buisklokken", "buisklokken", AKK, "~ | r ~ ~ ~ ~ ~", {"acts": [1], "phrases": ["cadens"], "octave": 3, "velocity": 0.55, "length": 6.0}),
		_part("I opmaat: harp", "harp", AKK, "1 ~ 2 ~ 3 ~ | 1 2 3 4 5 6", {"acts": [1], "phrases": ["opmaat"], "octave": 3, "velocity": 0.5, "length": 2.0}),
		_part("I opmaat: tremolo", "tremolo", VLAK, "x", {"acts": [1], "phrases": ["opmaat"], "octave": 4, "velocity": 0.38, "length": 1.0}),
		_part("I opmaat: pauken", "pauken", AKK, "~ ~ ~ r ~ ~ | r ~ r r r r", {"acts": [1], "phrases": ["opmaat"], "octave": 2, "velocity": 0.45}),

		# --- II, between the waves
		_part("II eb: fluit", "fluit", TOON, &"zucht", {"acts": [2], "tide": EB, "velocity": 0.55, "length": 0.9}),
		_part("II eb: harp", "harp", AKK, "1 ~ 3 2 ~ 3", {"acts": [2], "tide": EB, "octave": 3, "velocity": 0.45, "length": 2.0, "loose": 8.0}),
		_part("II eb: pizzicato", "pizzicato", AKK, "1 ~ ~ ~ ~ ~", {"acts": [2], "tide": EB, "octave": 2, "velocity": 0.45}),
		_part("II eb: cello", "cello", AKK, "1", {"acts": [2], "tide": EB, "octave": 2, "velocity": 0.38, "length": 1.0}),
		_part("II eb, onrust: tremolo", "tremolo", VLAK, "x", {"acts": [2], "tide": EB, "phrases": ["onrust"], "octave": 5, "chord_notes": 2, "velocity": 0.28, "length": 1.0}),
		_part("II eb, onrust: tik", "tik", SLAG, "x ~ ~ o ~ ~", {"acts": [2], "tide": EB, "phrases": ["onrust"], "velocity": 0.3}),
		_part("II golf geslagen: vedel", "viool", TOON, &"zucht", {"acts": [2], "phrases": ["cadens"], "velocity": 0.55, "length": 0.95}),
		_part("II golf geslagen: harp", "harp", VLAK, "x ~ ~ ~ ~ ~", {"acts": [2], "phrases": ["cadens"], "octave": 4, "chord_notes": 5, "velocity": 0.6, "roll": 30.0, "length": 3.0}),
		_part("II golf geslagen: strijkers", "strijkers", VLAK, "x", {"acts": [2], "phrases": ["cadens"], "octave": 4, "velocity": 0.45, "length": 1.0}),
		_part("II golf geslagen: pauken", "pauken", AKK, "r ~ ~ ~ ~ ~", {"acts": [2], "phrases": ["cadens"], "octave": 2, "velocity": 0.5}),
		_part("II opmaat: klavecimbel", "klavecimbel", AKK, "1 2 3 4 3 2 | 1 2 3 4 5 6", {"acts": [2], "phrases": ["opmaat"], "octave": 3, "velocity": 0.5, "length": 0.9}),
		_part("II opmaat: tremolo", "tremolo", VLAK, "x", {"acts": [2], "phrases": ["opmaat"], "octave": 4, "velocity": 0.38, "length": 1.0}),
		_part("II opmaat: pauken", "pauken", AKK, "r ~ ~ r ~ ~ | r ~ r r r r", {"acts": [2], "phrases": ["opmaat"], "octave": 2, "velocity": 0.55}),

		# --- III, between the waves
		_part("III eb: buisklokken, het lied", "buisklokken", TOON, &"gelui", {"acts": [3], "tide": EB, "velocity": 0.6, "length": 2.0}),
		_part("III eb: speeldoos, hapert", "speeldoos", TOON, &"hapering", {"acts": [3], "tide": EB, "transpose": 12, "velocity": 0.55, "length": 1.0}),
		_part("III eb: onderbas", "sub", AKK, "r", {"acts": [3], "tide": EB, "octave": 1, "velocity": 0.42, "length": 0.95, "wander": 0.0}),
		_part("III eb: orgel", "orgel", VLAK, "x", {"acts": [3], "tide": EB, "octave": 4, "velocity": 0.3, "length": 1.0}),
		_part("III eb: tik, het uurwerk", "tik", SLAG, [["x(3,12)", "x(5,12,1)"], [0.5]], {"acts": [3], "tide": EB, "axis": DRUK, "velocity": 0.36, "wander": 0.15}),
		_part("III eb: glas", "glas", VLAK, "x", {"acts": [3], "tide": EB, "phrases": ["rust"], "octave": 5, "chord_notes": 2, "velocity": 0.36, "length": 1.0}),
		_part("III eb, onrust: ketel", "ketel", SLAG, "~ | ~ ~ ~ ~ ~ ~ ~ ~ ~ x ~ ~", {"acts": [3], "tide": EB, "phrases": ["onrust"], "velocity": 0.4}),
		_part("III eb, onrust: zuiger", "zuiger", SLAG, "~ ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~", {"acts": [3], "tide": EB, "phrases": ["onrust"], "velocity": 0.3}),
		_part("III golf geslagen: ruis omlaag", "ruis_neer", SLAG, "x | ~", {"acts": [3], "phrases": ["cadens"], "velocity": 0.6}),
		_part("III golf geslagen: stamp", "stamp", SLAG, "x ~ ~ x ~ ~ x ~ ~ ~ ~ ~ | x ~ ~ ~ ~ ~ ~ ~ ~ ~ ~ ~", {"acts": [3], "phrases": ["cadens"], "velocity": 0.8, "wander": 0.0}),
		_part("III golf geslagen: zaagstapel", "zaagstapel", VLAK, "x ~ ~ ~ | x _ _ _", {"acts": [3], "phrases": ["cadens"], "octave": 4, "chord_notes": 4, "velocity": 0.6, "length": 0.9}),
		_part("III golf geslagen: buisklokken", "buisklokken", AKK, "~ | r", {"acts": [3], "phrases": ["cadens"], "octave": 3, "velocity": 0.7, "length": 1.0}),
		_part("III golf geslagen: dreun", "dreun", SLAG, "~ | x", {"acts": [3], "phrases": ["cadens"], "velocity": 0.7}),
		_part("III opmaat: ruis omhoog", "ruis_op", SLAG, "x | ~", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.75}),
		_part("III opmaat: stamp", "stamp", SLAG, "x ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~ | x ~ ~ x ~ ~ x ~ ~ x ~ x", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.8, "wander": 0.0}),
		_part("III opmaat: klap", "klap", SLAG, "~ | x ~ ~ x ~ ~ x ~ x x x x", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.7}),
		_part("III opmaat: tik", "tik", SLAG, "x*12", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.45}),
	])
	parts.append_array(_ending_parts())
	stuk.parts = _typed_parts(parts)

	stuk.controls = _typed_controls([
		# The echo keeps to the beat as the tempo moves: two eighths of a beat of three.
		_ctl("", "delay_beats", DRUK, 0.0, 1.0, 0.6667, 0.6667),
		# I: the fiddle a little dark and far away, the more so the calmer it is.
		_ctl("viool", "tone", KRACHT, 0.05, 0.7, -0.35, 0.0, [1]),
		_ctl("viool", "reverb", KRACHT, 0.05, 0.7, 0.8, 0.45, [1]),
		# II: the machine gets into the wood.
		_ctl("klavecimbel", "crush_depth", WAAN, 0.3, 1.0, 0.0, 0.45, [2]),
		_ctl("klavecimbel", "crush_rate", WAAN, 0.3, 1.0, 0.0, 0.35, [2]),
		_ctl("strijkers", "distortion", WAAN, 0.5, 1.0, 0.0, 0.5, [2]),
		_ctl("strijkers", "drive", WAAN, 0.5, 1.0, 0.0, 0.5, [2]),
		_ctl("bas", "cutoff", WAAN, 0.5, 1.0, 0.16, 0.4, [2]),
		_ctl("", "reverb_mix", WAAN, 0.0, 1.0, 0.5, 0.28, [2]),
		_ctl("", "sidechain_ratio", WAAN, 0.6, 1.0, 0.0, 0.7, [2]),
		# III: colder, drier, harder.
		_ctl("", "reverb_mix", WAAN, 0.55, 1.0, 0.26, 0.16, [3]),
		_ctl("", "sidechain_ratio", WAAN, 0.55, 1.0, 0.55, 0.9, [3]),
		_ctl("", "delay_feedback", WAAN, 0.55, 1.0, 0.45, 0.6, [3]),
		_ctl("bas", "cutoff", WAAN, 0.55, 1.0, 0.3, 0.7, [3]),
		_ctl("bas", "drive", WAAN, 0.55, 1.0, 0.45, 0.8, [3]),
		_ctl("zaagstapel", "cutoff", WAAN, 0.6, 1.0, 0.4, 0.85, [3]),
		_ctl("klavecimbel", "crush_depth", WAAN, 0.55, 1.0, 0.25, 0.6, [3]),
		_ctl("klavecimbel", "crush_rate", WAAN, 0.55, 1.0, 0.2, 0.5, [3]),
		_ctl("klavecimbel", "distortion", WAAN, 0.55, 1.0, 0.2, 0.6, [3]),
		_ctl("klavecimbel", "drive", WAAN, 0.55, 1.0, 0.3, 0.6, [3]),
		_ctl("strijkers", "distortion", WAAN, 0.55, 1.0, 0.3, 0.8, [3]),
		_ctl("strijkers", "drive", WAAN, 0.55, 1.0, 0.4, 0.8, [3]),
		_ctl("cello", "distortion", WAAN, 0.55, 1.0, 0.4, 0.9, [3]),
		_ctl("cello", "drive", WAAN, 0.55, 1.0, 0.5, 0.9, [3]),
		_ctl("orgel", "distortion", WAAN, 0.55, 1.0, 0.25, 0.7, [3]),
		_ctl("orgel", "drive", WAAN, 0.55, 1.0, 0.3, 0.7, [3]),
		_ctl("viool", "distortion", WAAN, 0.55, 1.0, 0.1, 0.45, [3]),
		_ctl("klokkenspel", "crush_rate", WAAN, 0.55, 1.0, 0.1, 0.45, [3]),
		_ctl("klokkenspel", "delay", WAAN, 0.55, 1.0, 0.3, 0.45, [3]),
		# Between the waves the room opens, in every act.
		_ctl("", "reverb_mix", RUST, 0.5, 1.0, 0.5, 0.6, [], 1.0, EB),
	])
	stuk.stingers = _typed_stingers(_stingers())
	return stuk


# --- 3. Windeken ----------------------------------------------------------------

## Bar by bar one of the texts per round, in turn: a strain first as it
## stands, the next time round with its runs.
func _in_turn(texts: Array) -> String:
	var split: Array = []
	for text: String in texts:
		split.append(text.split("|"))
	var out := PackedStringArray()
	for bar in (split[0] as PackedStringArray).size():
		var options := PackedStringArray()
		for of: PackedStringArray in split:
			options.append("[%s]" % of[bar].strip_edges())
		out.append("<%s>" % " ".join(options))
	return " | ".join(out)


## A line so many steps of the scale higher: the second of two guitars in
## thirds. Only for a line of plain degrees; a raised or lowered note comes
## out as the scale has it.
func _steps_higher(line: String, steps: int) -> String:
	var regex := RegEx.create_from_string("[#b]*(\\d+)([+-]*)")
	var out := ""
	var at := 0
	for found: RegExMatch in regex.search_all(line):
		out += line.substr(at, found.get_start() - at)
		var marks := found.get_string(2)
		var index := int(found.get_string(1)) - 1 + 7 * (marks.count("+") - marks.count("-")) + steps
		var octaves := int(floor(index / 7.0))
		out += str(posmod(index, 7) + 1) + ("+" if octaves > 0 else "-").repeat(absi(octaves))
		at = found.get_end()
	return out + line.substr(at)


func _windeken() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"windeken"
	stuk.title = "Windeken"
	stuk.note = "Het luitstuk Windeken, toegeschreven aan Joachim van den Hove (1567-1620), zoals het in tabulatuur staat: drie strofen in F groot, elk met zijn herhaling. In het tweede bedrijf wordt het een dans met klavecimbel, cister, blokfluit en tamboerijn. In het derde speelt een metalband het in d klein, op 168."
	stuk.seed = 1616
	stuk.instruments = _instruments(["luit", "cister", "blokfluit", "klavecimbel", "cello", "contrabas", "viool", "strijkers", "koor",
		"tamboerijn", "tom", "bastrom", "snaartrom", "hihat", "hihat_open", "bekken", "china", "ride",
		"hakgitaar_links", "hakgitaar_rechts", "scheurgitaar_links", "scheurgitaar_rechts", "sologitaar", "basgitaar", "buisklokken"])
	stuk.engine[&"reverb_mix"] = 0.38
	stuk.engine[&"reverb_room_size"] = 0.62
	stuk.engine[&"reverb_damping"] = 0.5
	stuk.engine[&"delay_mix"] = 0.5
	stuk.engine[&"delay_feedback"] = 0.3
	stuk.engine[&"delay_beats"] = 0.75

	# The piece as it stands in the tablature, in F: six strains of four bars
	# (A, B, C and the varied repeat of each), every one with
	#   chords   what the lute's chords are
	#   zang     the top voice, the tune
	#   bas      its lowest voice
	#   midden   what it plucks in between
	# and two sets of runs on the tune that are not Van den Hove's, except the
	# quavers of the last strain, which are: d1 in quavers, d2 in semiquavers.
	var strains := {
		"A": {
			"chords": "I | V vi | V | I",
			"zang": "3 _ 2 1 | 2 _ 1 _ | 2 1 2 3 | 1 _ _ _",
			"d1": "3 4 5 4 3 2 1 7- | 2 3 2 7- 1 7- 6- 1 | 2 1 7- 1 2 1 2 3 | 1 _ _ _ _ _ 1 2",
			"d2": "[3 4 5 4] [3 2 1 2] [3 2] [1 7-] | [2 3 2 1] [7- 1 2 7-] [1 7-] [6- 1] | [2 1 7- 1] [2 3 4 3] [2 1 2 3] [4 3 2 3] | 1 [5- 3-] [1- 3- 5- 1] 2",
			"bas": "1 _ _ _ | 5- _ 6- _ | 5- _ _ _ | 1 _ 1- _",
			"midden": "[5-,1] _ _ _ | [5-,7-] _ [1-,3-] _ | [5-,7-] _ _ _ | 5- _ _ _",
		},
		"A2": {
			"chords": "I vi | V I^1 | Vsus4 V7 | I",
			"zang": "3 _ 2 1 | 7- _ 1 _ | ~ 1 7- 4 | 3 _ _ _",
			"d1": "3 5 4 3 2 3 2 1 | 7- 5- 6- 7- 1 2 1 7- | 1 7- 1 2 7- 5- 7- 4 | 3 _ _ _ 1 _ 5- _",
			"d2": "[3 5 4 3] [2 3 4 3] [2 3] [2 1] | [7- 5- 6- 7-] [1 7- 6- 7-] [1 2] [1 7-] | [1 7- 1 2] [1 7- 6- 5-] [7- 5- 7- 2] 4 | 3 [1 5-] [3- 5- 1 3] [2 7-]",
			"bas": "1 _ 6- _ | 5- _ 3- 4- | 5- _ _ _ | 1 _ 1- _",
			"midden": "~ 1 ~ ~ | ~ 5- 3- _ | ~ ~ 5- _ | [5-,1] _ _ _",
		},
		"B": {
			"chords": "I V | I V | vi V | II V",
			"zang": "1 _ 2 _ | 3 _ 2 _ | 1 _ 7- _ | 6- _ 5- _",
			"d1": "1 7- 1 3 2 3 4 2 | 3 4 5 3 2 3 2 7- | 1 2 1 6- 7- 1 7- 5- | 6- 7- 6- #4- 5- _ _ _",
			"d2": "[1 7- 1 2] [3 2 1 3] [2 1 7- 1] [2 3 4 2] | [3 4 5 4] [3 2 1 3] [2 3 2 1] [7- 5- 7- 2] | [1 2 1 6-] [1 7- 6- 1] [7- 1 7- 6-] [5- 6- 7- 5-] | [6- 7- 6- #4-] [5- #4- 5- 6-] 5- _",
			"bas": "1 _ 5- _ | 1 _ 5- _ | 6- _ 5- _ | 2- _ 5- _",
			"midden": "5- _ [5-,7-] _ | [5-,1] _ [5-,7-] _ | [1-,3-] _ [2-,5-] _ | [2-,#4-] _ 2- _",
		},
		"B2": {
			"chords": "I V | II V | I V | II V",
			"zang": "1 _ 7- _ | 6- _ 5- _ | 1 2 7- 1 | 6- _ 5- _",
			"d1": "1 5- 1 2 7- 1 7- 5- | 6- 7- 6- #4- 5- 6- 7- 5- | 1 7- 1 2 7- 6- 7- 1 | 6- 5- 6- #4- 5- _ _ _",
			"d2": "[1 5- 1 2] [3 2 1 2] [7- 5- 7- 1] [2 1 7- 5-] | [6- 7- 6- #4-] [2- #4- 6- 7-] [5- 6- 7- 5-] [1 7- 6- 7-] | [1 7- 1 2] [3 2 1 2] [7- 6- 7- 1] [2 1 7- 1] | [6- 5- 6- #4-] [5- #4- 5- 6-] 5- _",
			"bas": "1- _ 5- _ | 2- _ 5- _ | 1- _ 5- _ | 2- _ 5- _",
			"midden": "[1-,5-] _ [2-,5-] _ | [2-,#4-] _ 2- _ | [1-,5-] _ [2-,5-] _ | [2-,#4-] _ 2- _",
		},
		"C": {
			"chords": "I | I vi | IV | I",
			"zang": "1 7- 1 2 | 3 _ 3 _ | 4 _ 4 _ | 3 _ _ _",
			"d1": "1 2 1 7- 1 2 3 4 | 3 4 5 4 3 1 3 5 | 4 5 6 5 4 3 2 4 | 3 _ _ _ 1 _ 5- _",
			"d2": "[1 2 1 7-] [1 2 3 4] [5 4 3 2] [3 2 1 2] | [3 4 5 4] [3 2 1 2] [3 1 3 5] [6 5 4 5] | [4 5 6 5] [4 3 2 3] [4 2 4 6] [5 4 3 4] | 3 [1 5-] [3- 5- 1 3] 5",
			"bas": "1- _ _ _ | 1 b7- 6- 5- | 4- 5- 6- 7- | 1 _ 1- _",
			"midden": "5- _ _ _ | [5-,1] _ [3-,1] _ | [4-,6-] _ 6- _ | [5-,1] _ _ _",
		},
		"C2": {
			"chords": "I ii | V I^1 | IV V | I",
			"zang": "3 _ 2 1 | 7- _ 6- 7- 1 7- 6- 5- | 6- 7- 1 6- 7- 1 2 7- | 3 _ _ _",
			"d1": "3 1 3 4 2 6- 2 1 | 7- _ 6- 7- 1 7- 6- 5- | 6- 7- 1 6- 7- 1 2 7- | 3 _ _ _ 1 _ 5- _",
			"d2": "[3 1 3 4] [5 4 3 4] [2 6- 2 3] [4 3 2 1] | [7- 6- 7- 1] [2 1 7- 6-] [1 7- 6- 5-] [6- 5- 3- 5-] | [6- 7- 1 2] [1 7- 6- 1] [7- 1 2 3] [2 1 7- 2] | 3 [1 5-] [3- 5- 1 3] 1",
			"bas": "1 _ 2 _ | 5- _ 3- _ | 4- _ 5- _ | 1 _ 1- _",
			"midden": "~ 1 6- ~ | 5- _ 3- _ | ~ | [5-,1] _ _ _",
		},
	}
	# Two strains as one phrase of eight bars: a field of each, end to end.
	var pair := func(first: String, second: String, field: String) -> String:
		return "%s | %s" % [strains[first][field], strains[second][field]]

	# I. The lute alone, as written. Each strain plain the first time round and
	# with quavers the next; under pressure quavers and semiquavers.
	var first_act: Array = []
	for id: String in strains:
		var strain: Dictionary = strains[id]
		first_act.append(_zin(id, 4, strain["chords"], {
			"zang": strain["zang"],
			"wijs": _in_turn([strain["zang"], strain["d1"]]),
			"loop": _in_turn([strain["d1"], strain["d2"]]),
			"bas": strain["bas"],
			"midden": strain["midden"],
		}))
	var brug1 := _zin("brug1", 2, "Vsus4 | V7", {
		"wijs": "5- 6- 7- 1 2 3 4 5 | 5 4 3 2 1 7- 6- 7-",
		"loop": "5- 6- 7- 1 2 3 4 5 | [5 4 3 2] [1 7- 6- 5-] [7- 1 2 3] [4 2 7- 2]",
		"bas": "5- _ _ _ | 5- _ _ _",
	})
	var one := _act("Op de luit", "F", "majeur", 126.0, 4, first_act, strains.keys(), {
		"tempo_rise": 8.0, "bridge": brug1,
		"force_low": 0.05, "force_high": 0.8, "madness_low": 0.0, "madness_high": 0.1,
	})

	# II. The same as a dance, the harpsichord with it: the strains two by two,
	# and under pressure two phrases in D minor that are made of the tune's
	# first three notes.
	var second_act: Array = []
	for ids: Array in [["A", "A2"], ["B", "B2"], ["C", "C2"]]:
		second_act.append(_zin(ids[0], 8, pair.call(ids[0], ids[1], "chords"), {
			"zang": pair.call(ids[0], ids[1], "zang"),
			"wijs": _in_turn([pair.call(ids[0], ids[1], "d1"), pair.call(ids[0], ids[1], "d2")]),
			"bas": pair.call(ids[0], ids[1], "bas"),
		}))
	second_act.append(_zin("storm", 8, "vi | V7/vi | vi | V | I | V | vi V7/vi | vi", {
		"zang": "3 _ 2 1 | 2 _ 7- _ | 1 7- 1 3 | 2 _ 1 7- | 5 _ 4 3 | 4 _ 3 2 | 3 2 1 7- | 6- _ _ _",
		"wijs": _in_turn([
			"3 4 3 2 1 2 1 6- | 2 3 2 1 7- 1 7- #5- | 1 7- 1 2 3 2 3 5 | 2 3 2 1 7- 5- 6- 7- | 5 6 5 4 3 4 3 1 | 4 5 4 3 2 3 2 7- | 3 5 3 2 1 2 7- #5- | 6- 3- 6- 1 3 1 6- _",
			"[3 1 6- 1] [3 1 6- 1] [2 1 6- 1] [1 6- 3- 6-] | [2 7- #5- 7-] [2 7- #5- 7-] [7- #5- 3- #5-] [7- 2 7- #5-] | [1 6- 1 3] [1 6- 1 3] [1 3 5 3] [6 5 3 1] | [2 7- 5- 7-] [2 7- 5- 7-] [1 7- 5- 7-] [7- 5- 2- 5-] | [5 3 1 3] [5 3 1 3] [4 3 1 3] [3 1 5- 1] | [4 2 7- 2] [4 2 7- 2] [3 2 7- 2] [2 7- 5- 7-] | [3 1 6- 1] [2 1 6- 1] [1 7- #5- 7-] [7- #5- 3- #5-] | [6- 3- 6- 1] [3 1 6- 1] 6- _",
		]),
		"bas": "6- _ _ _ | 3- _ _ _ | 6- _ _ _ | 5- _ _ _ | 1 _ _ _ | 5- _ _ _ | 6- _ 3- _ | 6- _ 6-- _",
	}, 0.4, 1.0))
	second_act.append(_zin("jacht", 8, "vi ii | V I | IV viiø7 | V7/vi vi | vi ii | V I | IV viiø7 | V7/vi", {
		"zang": "3 _ 4 _ | 2 _ 3 _ | 1 _ 2 _ | 7- _ 6- _ | 3 _ 4 _ | 2 _ 3 _ | 1 _ 2 _ | 7- _ #5- _",
		"wijs": _in_turn([
			"3 2 1 6- 4 3 2 6- | 2 1 7- 5- 3 2 1 5- | 1 7- 6- 4- 2 1 7- 4- | 7- 6- #5- 3- 6- 7- 1 3 | 3 2 1 6- 4 3 2 6- | 2 1 7- 5- 3 2 1 5- | 1 7- 6- 4- 2 1 7- 4- | 7- 6- #5- 3- #5- 7- 2 3",
			"[3 1 6- 1] [3 1 6- 1] [4 2 6- 2] [4 2 6- 2] | [2 7- 5- 7-] [2 7- 5- 7-] [3 1 5- 1] [3 1 5- 1] | [1 6- 4- 6-] [1 6- 4- 6-] [2 7- 4- 7-] [2 7- 4- 7-] | [7- #5- 3- #5-] [2 7- #5- 7-] [1 6- 3- 6-] [3 1 6- 1] | [3 1 6- 1] [3 1 6- 1] [4 2 6- 2] [4 2 6- 2] | [2 7- 5- 7-] [2 7- 5- 7-] [3 1 5- 1] [3 1 5- 1] | [1 6- 4- 6-] [1 6- 4- 6-] [2 7- 4- 7-] [2 7- 4- 7-] | [7- #5- 3- #5-] [2 7- #5- 7-] [3 2 7- #5-] [3- #5- 7- 2]",
		]),
		"bas": "6- _ 2- _ | 5- _ 1 _ | 4- _ 7- _ | 3- _ 6- _ | 6- _ 2- _ | 5- _ 1 _ | 4- _ 7- _ | 3- _ _ _",
	}, 0.7, 1.0))
	# Four bars on the dominant of D minor, the last beat empty: then the band.
	var brug2 := _zin("brug2", 4, "V7/vi | V7/vi | V7/vi | V7/vi", {
		"wijs": "[3- #5- 7- 2] [3 2 7- #5-] [3- #5- 7- 2] [3 2 7- #5-] | [3- #5- 7- 2] [3 2 7- #5-] [3- #5- 7- 2] [3 2 7- #5-] | 3- 4- #5- 6- 7- 1 2 3 | 4 #5 6 7 8 9 10 ~",
		"bas": "3- _ _ _ | 3- _ _ _ | 3- _ 3- _ | 3- 3- 3- ~",
	})
	var two := _act("De wind steekt op", "F", "majeur", 152.0, 4, second_act, ["A", "storm", "B", "jacht", "C", "storm"], {
		"tempo_rise": 8.0, "tempo_build": 8.0, "bridge": brug2,
		"force_low": 0.25, "force_high": 0.95, "madness_low": 0.0, "madness_high": 0.4,
		"madness_build": 0.5, "build_from": 0.55,
	})

	# III. The band. The same degrees in D minor are the tune in minor: the
	# chords go along (I to i, vi to bVI, IV to iv), and where the lute had a
	# G major on its way to C, the band has G minor on its way to A. The runs
	# of the lute are the solo.
	var thema := _zin("thema", 8, "i | V bVI | V | i | i bVI | V i^1 | Vsus4 V7 | i", {
		"zang": pair.call("A", "A2", "zang"),
		"terts": _steps_higher(pair.call("A", "A2", "zang"), 2),
		"loop": pair.call("A", "A2", "d2"),
	})
	var ren := _zin("ren", 8, "i V | i V | bVI V | iv V | i V | iv V | i V | iv V", {
		"zang": pair.call("B", "B2", "zang"),
		"loop": "[1 7- 1 2] [3 2 1 3] [2 1 7- 1] [2 3 4 2] | [3 4 5 4] [3 2 1 3] [2 3 2 1] [7- 5- 7- 2] | [1 2 1 6-] [1 7- 6- 1] [7- 1 7- 6-] [5- 6- 7- 5-] | [6- 5- 6- 4-] [6- 1 6- 4-] [5- #4- 5- 7-] [5- 7- 2 3] | [1 5- 1 2] [3 2 1 2] [7- 5- 7- 1] [2 1 7- 5-] | [6- 5- 6- 4-] [6- 1 6- 4-] [5- 6- 7- 5-] [1 7- 6- 7-] | [1 7- 1 2] [3 2 1 2] [7- 6- 7- 1] [2 1 7- 1] | [6- 5- 6- 4-] [6- 1 6- 4-] [5- #4- 5- 7-] [2 7- 5- 7-]",
	}, 0.3, 1.0)
	var refrein := _zin("refrein", 8, "i | i bVI | iv | i | i bVII | V i^1 | iv V | i", {
		"zang": pair.call("C", "C2", "zang"),
		"terts": _steps_higher(pair.call("C", "C2", "zang"), 2),
		"loop": pair.call("C", "C2", "d2"),
	})
	var razernij := _zin("razernij", 8, "i | V bVI | V | i | i bVI | V i^1 | Vsus4 V7 | i", {
		"zang": pair.call("A", "A2", "zang"),
		"loop": pair.call("A", "A2", "d2"),
	}, 0.65, 1.0)
	var three := _act("Storm", "D", "harmonisch", 168.0, 4, [thema, ren, refrein, razernij],
		["thema", "ren", "refrein", "razernij", "thema", "refrein"], {
		"tempo_rise": 8.0,
		"force_low": 0.45, "force_high": 1.0, "madness_low": 0.35, "madness_high": 1.0,
	})
	stuk.acts = _typed_acts([one, two, three])
	stuk.ending_won = _zin("gewonnen", 4, "IV | V7 | I | I", {"melodie": "8 _ _ _ | 7 _ 5 _ | 8 _ _ _ | 8 _ _ ~"})
	stuk.ending_lost = _zin("verloren", 4, "iv | bII^1 | i | i")

	# Between the waves. I: a prelude for the lute by itself, broken chords
	# under a slow top voice (plain the first time round, with a turn or two
	# the next). II: the lute asks and the harpsichord answers, a bar each.
	# III: the band stops; the lute plays clean under long notes of the lead
	# guitar, with only the ride and a bass that waits.
	var close := {"loop": "5 4 3 2 1 7- 6- 7- | 1 _ _ _", "bas": "5- _ _ _ | 1- _ _ _"}
	_lull(one, [
		_zin("rust", 8, "I | IV | I^1 V | I | vi | IV | I^2 V7 | I", {
			"zang": _in_turn([
				"3 _ _ _ | 4 _ _ _ | 3 _ 2 _ | 1 _ _ ~ | 1 _ _ _ | 6- _ 1 _ | 3 _ 2 _ | 1 _ _ ~",
				"3 _ _ 5 | 4 _ 6 _ | 5 _ 4 2 | 1 _ _ ~ | 1 _ 3 _ | 4 _ 1 _ | 3 4 2 7- | 1 _ _ ~",
			]),
			"bas": "1 _ _ _ | 4- _ _ _ | 3- _ 5- _ | 1- _ _ _ | 6- _ _ _ | 4- _ _ _ | 5- _ 5- _ | 1- _ _ _",
		}, 0.0, 0.45),
		_zin("onrust", 8, "vi | ii | V7/vi | vi | IV | ii^1 | V7/vi | V7/vi", {
			"zang": "3 _ _ _ | 4 _ 2 _ | 7- _ #5- _ | 6- _ _ ~ | 1 _ 6- _ | 2 _ 4 _ | 3 _ 2 _ | #5- _ _ ~",
			"bas": "6- _ _ _ | 2- _ _ _ | 3- _ _ _ | 6- _ _ _ | 4- _ _ _ | 4- _ _ _ | 3- _ _ _ | 3- _ _ _",
		}, 0.4, 1.0),
	], _zin("cadens", 2, "V7 | I", close),
	_zin("opmaat", 2, "IV | V7", {"loop": "4- 5- 6- 7- 1 2 3 4 | 5 4 3 2 1 7- 1 2", "bas": "4- _ _ _ | 5- _ 5- _"}))
	_lull(two, [
		_zin("rust", 8, "I | vi | IV | V | I | vi | ii V7 | I", {
			"vraag": "3 4 5 3 1 _ _ _ | ~ | 6 5 4 6 4 _ _ _ | ~ | 5 4 3 5 8 _ _ _ | ~ | 4 3 2 4 2 1 7- 2 | ~",
			"antwoord": "~ | 8 7 6 8 6 _ _ _ | ~ | 7 6 5 7 5 _ _ _ | ~ | 6 5 6 8 10 _ _ _ | ~ | 3 2 1 3 1 _ _ _",
			"bas": "1 _ _ _ | 6- _ _ _ | 4- _ _ _ | 5- _ _ _ | 1 _ _ _ | 6- _ _ _ | 2- _ 5- _ | 1- _ _ _",
		}, 0.0, 0.45),
		_zin("onrust", 8, "vi | V7/vi | vi | V7/vi | IV | ii | V7/vi | V7/vi", {
			"vraag": "3 2 1 3 6- _ _ _ | ~ | 3 4 3 1 6- _ _ _ | ~ | 1 7- 6- 1 4- _ _ _ | ~ | 3 2 3 #5- 7- _ _ _ | ~",
			"antwoord": "~ | 7 #5 7 9 7 _ _ _ | ~ | 9 7 #5 7 3 _ _ _ | ~ | 4 2 4 6 9 _ _ _ | ~ | 7 9 #5 7 3 _ _ _",
			"bas": "6- _ _ _ | 3- _ _ _ | 6- _ _ _ | 3- _ _ _ | 4- _ _ _ | 2- _ _ _ | 3- _ _ _ | 3- _ _ _",
		}, 0.4, 1.0),
	], _zin("cadens", 2, "V7 | I", close),
	_zin("opmaat", 2, "ii | V7", {"loop": "2 3 4 5 6 5 4 2 | 5 4 3 2 1 7- 1 2", "bas": "2- _ _ _ | 5- _ 5- _"}))
	_lull(three, [
		_zin("rust", 8, "i | bVI | iv | V | i | bVI | iv V | i", {
			"klacht": "5 _ _ _ | 6 _ _ _ | 4 _ _ _ | 2 _ 7- _ | 5 _ _ 8 | 10 _ _ 8 | 4 _ 2 _ | 1 _ _ ~",
		}, 0.0, 0.5),
		_zin("onrust", 8, "i | V^1 | bVI | V7 | iv | i^2 | bII^1 | V7", {
			"klacht": "5 _ _ _ | 7 _ _ _ | 8 _ _ 6 | 7 _ 5 _ | 6 _ _ 4 | 5 _ _ 3 | b2 _ _ 4 | 2 _ 7- ~",
		}, 0.45, 1.0),
	], _zin("cadens", 2, "V7 | i"), _zin("opmaat", 2, "iv | V7"))

	var drive := ["thema", "ren"]
	var all_three := ["thema", "ren", "refrein", "razernij"]
	var backbeat := "~ ~ ~ ~ x ~ ~ ~ ~ ~ ~ ~ x ~ ~ ~"
	var half_time := "~ ~ ~ ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~ ~ ~"
	var parts: Array = [
		# --- I: one lute, three voices; the rest comes when there is cause.
		_part("I luit: de wijs", "luit", TOON, &"wijs", {"acts": [1], "to": 0.42, "velocity": 0.8, "length": 1.5, "loose": 6.0}),
		_part("I luit: de wijs met lopen", "luit", TOON, &"loop", {"acts": [1], "from": 0.42, "velocity": 0.76, "velocity_rise": 0.1, "length": 1.2, "loose": 5.0}),
		_part("I luit: bas", "luit", TOON, &"bas", {"acts": [1], "octave": 3, "velocity": 0.68, "length": 1.0, "loose": 4.0}),
		_part("I luit: wat ertussen ligt", "luit", TOON, &"midden", {"acts": [1], "velocity": 0.5, "length": 1.5, "roll": 18.0, "loose": 5.0}),
		_part("I cister: gebroken akkoorden", "cister", AKK, [["~ 2 3 2", "1 2 3 2 3 2 1 2"], [0.6]], {"acts": [1], "octave": 3, "from": 0.28, "fade": 0.12, "velocity": 0.36, "velocity_rise": 0.15, "length": 1.5, "loose": 8.0, "enter_every": 4}),
		_part("I cello: de bas mee", "cello", TOON, &"bas", {"acts": [1], "octave": 3, "from": 0.36, "fade": 0.1, "velocity": 0.48, "length": 1.0, "enter_every": 4}),
		_part("I blokfluit: de wijs", "blokfluit", TOON, &"zang", {"acts": [1], "transpose": 12, "from": 0.5, "fade": 0.12, "velocity": 0.5, "velocity_rise": 0.15, "length": 0.92, "enter_every": 4}),
		_part("I strijkers: bed", "strijkers", VLAK, "x _ _ _", {"acts": [1], "octave": 4, "from": 0.64, "fade": 0.12, "velocity": 0.34, "length": 1.0, "enter_every": 4}),
		_part("I brug: klavecimbel", "klavecimbel", AKK, "~ | 1 2 3 4 5 6 7 8", {"acts": [1], "phrases": ["brug1"], "octave": 3, "velocity": 0.6, "length": 0.9}),

		# --- II: the dance.
		_part("II luit: de wijs met lopen", "luit", TOON, &"wijs", {"acts": [2], "velocity": 0.76, "velocity_rise": 0.1, "length": 1.1, "loose": 4.0}),
		_part("II luit: bas", "luit", TOON, &"bas", {"acts": [2], "octave": 3, "velocity": 0.62, "length": 1.0, "loose": 4.0}),
		_part("II klavecimbel: continuo", "klavecimbel", AKK, [["1 3 2 3 1 3 2 3", "1 2 3 2 4 3 2 3 1 2 3 2 4 3 2 3"], [0.6]], {"acts": [2], "octave": 3, "velocity": 0.5, "velocity_rise": 0.2, "length": 0.9, "loose": 4.0}),
		_part("II klavecimbel: de wijs mee", "klavecimbel", TOON, &"wijs", {"acts": [2], "transpose": 12, "from": 0.5, "fade": 0.1, "velocity": 0.5, "velocity_rise": 0.15, "length": 0.85, "enter_every": 2}),
		_part("II cister: slag", "cister", VLAK, [["x ~ ~ x ~ ~ x ~", "x ~ x x ~ x x x"], [0.6]], {"acts": [2], "octave": 4, "chord_notes": 4, "velocity": 0.4, "velocity_rise": 0.2, "length": 0.6, "roll": 14.0, "loose": 5.0}),
		_part("II blokfluit: de wijs", "blokfluit", TOON, &"zang", {"acts": [2], "transpose": 12, "from": 0.38, "fade": 0.1, "velocity": 0.55, "velocity_rise": 0.15, "length": 0.92, "enter_every": 4}),
		_part("II viool: de wijs", "viool", TOON, &"zang", {"acts": [2], "from": 0.6, "fade": 0.1, "velocity": 0.5, "length": 0.92, "enter_every": 4}),
		_part("II cello: bas", "cello", AKK, [["1 _ _ _", "1 _ 1 _", "1 1 1 1 1 1 1 1"], [0.5, 0.8]], {"acts": [2], "octave": 2, "velocity": 0.58, "velocity_rise": 0.15, "length": 0.85}),
		_part("II contrabas", "contrabas", AKK, "1 _ _ _", {"acts": [2], "octave": 1, "from": 0.55, "velocity": 0.6, "length": 1.0, "enter_every": 2}),
		_part("II tamboerijn", "tamboerijn", SLAG, [["X ~ ~ x ~ ~ x ~", "X ~ x x ~ x x x", "X x x x X x x x X x x x X x x x"], [0.55, 0.85]], {"acts": [2], "from": 0.3, "velocity": 0.45, "velocity_rise": 0.2, "enter_every": 2}),
		_part("II tom: de grote trom", "tom", AKK, [["1 ~ ~ ~ ~ ~ 1 ~", "1 ~ ~ 1 ~ ~ 1 ~"], [0.78]], {"acts": [2], "octave": 2, "from": 0.52, "velocity": 0.55, "velocity_rise": 0.2, "enter_every": 2}),
		_part("II strijkers: stoten", "strijkers", VLAK, [["x _ _ _", "x ~ x ~"], [0.85]], {"acts": [2], "octave": 4, "from": 0.7, "fade": 0.1, "velocity": 0.42, "length": 0.8, "enter_every": 2}),
		# The band comes up from under it, the further the act and the harder the match.
		_part("II hakgitaar links: gegrom", "hakgitaar_links", AKK, "r r r r r r r r", {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.5, "fade": 0.2, "velocity": 0.4, "velocity_rise": 0.3, "length": 0.6, "loose": 3.0, "enter_every": 2}),
		_part("II hakgitaar rechts: gegrom", "hakgitaar_rechts", AKK, "r r r r r r r r", {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.5, "fade": 0.2, "velocity": 0.4, "velocity_rise": 0.3, "length": 0.6, "loose": 3.0, "enter_every": 2}),
		_part("II bastrom: pols", "bastrom", SLAG, [["x ~ ~ ~ x ~ ~ ~", "x ~ x ~ x ~ x ~"], [0.82]], {"acts": [2], "axis": WAAN, "from": 0.6, "velocity": 0.7, "enter_every": 2}),
		_part("II basgitaar", "basgitaar", AKK, "r r r r r r r r", {"acts": [2], "axis": WAAN, "octave": 1, "from": 0.62, "velocity": 0.55, "length": 0.7, "enter_every": 2}),
		_part("II hihat", "hihat", SLAG, "X x X x X x X x", {"acts": [2], "axis": WAAN, "from": 0.66, "velocity": 0.4, "enter_every": 2}),
		_part("II snaartrom", "snaartrom", SLAG, "~ ~ x ~ ~ ~ x ~", {"acts": [2], "axis": WAAN, "from": 0.75, "velocity": 0.6, "enter_every": 2}),
		_part("II scheurgitaar links: akkoorden", "scheurgitaar_links", AKK, "r _ r _", {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.82, "fade": 0.12, "velocity": 0.5, "length": 0.95, "enter_every": 4}),
		_part("II scheurgitaar rechts: akkoorden", "scheurgitaar_rechts", AKK, "r _ r _", {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.82, "fade": 0.12, "velocity": 0.5, "length": 0.95, "enter_every": 4}),
		_part("II brug: toms", "tom", AKK, "1 ~ 1 ~ | 1 1 1 1 | [1 1] [1 1] [1 1] [1 1] | [3 3 3 3] [2 2 2 2] [1 1 1 1] ~", {"acts": [2], "phrases": ["brug2"], "octave": 2, "velocity": 0.75}),
		_part("II brug: snaartrom", "snaartrom", SLAG, "~ | ~ | x x x x | [x x] [x x] [x x x x] ~", {"acts": [2], "phrases": ["brug2"], "velocity": 0.7}),
		_part("II brug: scheurgitaar links", "scheurgitaar_links", AKK, "~ | ~ | r | r _ _ ~", {"acts": [2], "phrases": ["brug2"], "octave": 2, "velocity": 0.65, "length": 0.98}),
		_part("II brug: scheurgitaar rechts", "scheurgitaar_rechts", AKK, "~ | ~ | r | r _ _ ~", {"acts": [2], "phrases": ["brug2"], "octave": 2, "velocity": 0.65, "length": 0.98}),

		# --- III: the band. Drums first.
		_part("III bastrom", "bastrom", SLAG, [["X ~ ~ ~ ~ ~ x ~ ~ ~ x ~ ~ ~ ~ ~", "X ~ x ~ ~ ~ x ~ X ~ x ~ ~ ~ x x", "X x x x X x x x X x x x X x x x"], [0.55, 0.8]], {"acts": [3], "axis": WAAN, "phrases": drive, "velocity": 0.5, "velocity_rise": 0.25, "wander": 0.04}),
		_part("III bastrom: refrein", "bastrom", SLAG, [["X ~ ~ ~ ~ ~ x ~ ~ ~ x ~ ~ ~ ~ ~", "X ~ ~ x ~ ~ x ~ ~ ~ x x ~ ~ x ~", "X x ~ x X x ~ x ~ x X x X x ~ x"], [0.6, 0.85]], {"acts": [3], "axis": WAAN, "phrases": ["refrein"], "velocity": 0.5, "velocity_rise": 0.25, "wander": 0.04}),
		_part("III bastrom: razernij", "bastrom", SLAG, "X x x x X x x x X x x x X x x x", {"acts": [3], "phrases": ["razernij"], "velocity": 0.72, "wander": 0.04}),
		_part("III snaartrom", "snaartrom", SLAG, [[half_time, backbeat, "%s | %s | %s | ~ ~ ~ ~ x ~ ~ ~ ~ ~ x ~ x x x x" % [backbeat, backbeat, backbeat]], [0.55, 0.85]], {"acts": [3], "axis": WAAN, "phrases": drive, "velocity": 0.62, "velocity_rise": 0.3}),
		_part("III snaartrom: refrein", "snaartrom", SLAG, [[half_time, "%s | %s | %s | ~ ~ ~ ~ ~ ~ ~ ~ x ~ ~ ~ x ~ x x" % [half_time, half_time, half_time]], [0.7]], {"acts": [3], "axis": WAAN, "phrases": ["refrein"], "velocity": 0.66, "velocity_rise": 0.3}),
		_part("III snaartrom: razernij", "snaartrom", SLAG, "~ ~ x ~ ~ ~ x ~ ~ ~ x ~ ~ ~ x ~", {"acts": [3], "phrases": ["razernij"], "velocity": 0.85}),
		_part("III hihat", "hihat", SLAG, "X x X x X x X x", {"acts": [3], "phrases": ["thema"], "velocity": 0.5}),
		_part("III hihat, open", "hihat_open", SLAG, "~ ~ ~ ~ ~ ~ ~ x", {"acts": [3], "axis": WAAN, "phrases": ["thema"], "from": 0.5, "velocity": 0.5}),
		_part("III ride", "ride", SLAG, "X x X x X x X x", {"acts": [3], "phrases": ["ren"], "velocity": 0.55}),
		_part("III china", "china", SLAG, "x ~ x ~ x ~ x ~", {"acts": [3], "phrases": ["razernij"], "velocity": 0.6}),
		_part("III bekken", "bekken", SLAG, "x ~ ~ ~ | ~ | ~ | ~", {"acts": [3], "phrases": ["thema", "ren", "razernij"], "velocity": 0.75}),
		_part("III hihat, open: refrein", "hihat_open", SLAG, "x ~ x ~ x ~ x ~", {"acts": [3], "phrases": ["refrein"], "velocity": 0.45}),
		_part("III bekken: refrein", "bekken", SLAG, [["x ~ ~ ~ | ~", "x ~ ~ ~"], [0.6]], {"acts": [3], "axis": WAAN, "phrases": ["refrein"], "velocity": 0.7}),
		_part("III toms: vulling", "tom", AKK, [["~ | ~ | ~ | ~ ~ ~ ~ ~ ~ ~ ~ ~ ~ ~ ~ 3 3 2 1", "~ | ~ | ~ | ~ ~ ~ ~ ~ ~ ~ ~ 4 4 3 3 2 2 1 1"], [0.7]], {"acts": [3], "axis": WAAN, "octave": 2, "velocity": 0.8}),
		# The guitars: the muted ones gallop, the open ones mark the chords.
		_part("III hakgitaar links", "hakgitaar_links", AKK, [["r r r r r r r r", "r! ~ r r r! ~ r r r! ~ r r r! ~ r r", "r! r r r r! r r r r! r r r r! r r r"], [0.55, 0.85]], {"acts": [3], "axis": WAAN, "phrases": ["thema", "ren", "razernij"], "octave": 2, "velocity": 0.48, "velocity_rise": 0.25, "length": 0.8, "loose": 3.0, "wander": 0.05}),
		_part("III hakgitaar rechts", "hakgitaar_rechts", AKK, [["r r r r r r r r", "r! ~ r r r! ~ r r r! ~ r r r! ~ r r", "r! r r r r! r r r r! r r r r! r r r"], [0.55, 0.85]], {"acts": [3], "axis": WAAN, "phrases": ["thema", "ren", "razernij"], "octave": 2, "velocity": 0.48, "velocity_rise": 0.25, "length": 0.8, "loose": 3.0, "wander": 0.05}),
		_part("III scheurgitaar links", "scheurgitaar_links", AKK, [["r _ _ _ r _ _ _", "r _ _ r _ _ r _"], [0.62]], {"acts": [3], "axis": WAAN, "phrases": ["thema", "ren", "razernij"], "octave": 2, "velocity": 0.4, "velocity_rise": 0.25, "length": 0.95, "loose": 3.0}),
		_part("III scheurgitaar rechts", "scheurgitaar_rechts", AKK, [["r _ _ _ r _ _ _", "r _ _ r _ _ r _"], [0.62]], {"acts": [3], "axis": WAAN, "phrases": ["thema", "ren", "razernij"], "octave": 2, "velocity": 0.4, "velocity_rise": 0.25, "length": 0.95, "loose": 3.0}),
		_part("III scheurgitaar links: refrein", "scheurgitaar_links", AKK, "r _ r _", {"acts": [3], "axis": WAAN, "phrases": ["refrein"], "octave": 2, "velocity": 0.5, "velocity_rise": 0.28, "length": 0.98, "loose": 3.0}),
		_part("III scheurgitaar rechts: refrein", "scheurgitaar_rechts", AKK, "r _ r _", {"acts": [3], "axis": WAAN, "phrases": ["refrein"], "octave": 2, "velocity": 0.5, "velocity_rise": 0.28, "length": 0.98, "loose": 3.0}),
		_part("III basgitaar", "basgitaar", AKK, [["r _ r _ r _ r _", "r r r r r r r r", "r ~ r r r ~ r r r ~ r r r ~ r r"], [0.55, 0.85]], {"acts": [3], "axis": WAAN, "octave": 1, "velocity": 0.6, "velocity_rise": 0.2, "length": 0.85, "wander": 0.04}),
		# The tune and the solo.
		_part("III sologitaar: de wijs", "sologitaar", TOON, &"zang", {"acts": [3], "phrases": ["thema", "refrein"], "transpose": 12, "velocity": 0.8, "length": 0.98}),
		_part("III sologitaar: een terts erboven", "sologitaar", TOON, &"terts", {"acts": [3], "phrases": ["thema", "refrein"], "transpose": 12, "from": 0.6, "velocity": 0.62, "length": 0.98, "enter_every": 4}),
		_part("III sologitaar: de lopen", "sologitaar", TOON, &"loop", {"acts": [3], "phrases": ["ren", "razernij"], "transpose": 12, "velocity": 0.78, "length": 0.9}),
		_part("III klavecimbel: de lopen mee", "klavecimbel", TOON, &"loop", {"acts": [3], "phrases": ["ren", "razernij"], "velocity": 0.72, "length": 0.8}),
		_part("III klavecimbel: gebroken akkoorden", "klavecimbel", AKK, "1 2 3 4 3 2 3 2 1 2 3 4 3 2 3 2", {"acts": [3], "phrases": ["thema", "refrein"], "octave": 4, "velocity": 0.5, "length": 0.8}),
		_part("III luit: de wijs", "luit", TOON, &"zang", {"acts": [3], "phrases": ["thema", "refrein"], "velocity": 0.75, "length": 1.2}),
		_part("III strijkers: de wijs eronder", "strijkers", TOON, &"zang", {"acts": [3], "phrases": ["ren", "razernij"], "velocity": 0.5, "length": 1.0}),
		_part("III strijkers: refrein", "strijkers", VLAK, "x _ _ _", {"acts": [3], "phrases": ["refrein"], "octave": 4, "velocity": 0.5, "length": 1.0}),
		_part("III koor: refrein", "koor", VLAK, "x _ _ _", {"acts": [3], "phrases": ["refrein"], "octave": 4, "from": 0.7, "fade": 0.1, "velocity": 0.45, "length": 1.0, "enter_every": 4}),
	]
	_keep_to_flood(parts)
	var around := ["cadens", "opmaat"]
	parts.append_array([
		# --- I, between the waves: the lute by itself.
		_part("I eb: luit, de bovenstem", "luit", TOON, &"zang", {"acts": [1], "tide": EB, "velocity": 0.7, "length": 1.5, "loose": 6.0}),
		_part("I eb: luit, gebroken akkoorden", "luit", AKK, [["~ 2 3 4", "~ 2 3 4 3 2 3 2"], [0.4]], {"acts": [1], "tide": EB, "axis": DRUK, "octave": 3, "velocity": 0.42, "length": 1.8, "loose": 7.0}),
		_part("I eb: luit, bas", "luit", TOON, &"bas", {"acts": [1], "tide": EB, "octave": 3, "velocity": 0.6, "length": 1.0, "loose": 4.0}),
		_part("I eb, onrust: cello", "cello", TOON, &"bas", {"acts": [1], "tide": EB, "phrases": ["onrust"], "octave": 3, "velocity": 0.4, "length": 1.0}),
		_part("I eb, onrust: tom, ver weg", "tom", AKK, "1 ~ ~ ~ ~ ~ ~ ~ | ~", {"acts": [1], "tide": EB, "phrases": ["onrust"], "octave": 2, "velocity": 0.3}),
		_part("I golf geslagen en opmaat: luit, loop", "luit", TOON, &"loop", {"acts": [1], "phrases": around, "velocity": 0.74, "length": 1.2, "loose": 4.0}),
		_part("I golf geslagen en opmaat: luit, bas", "luit", TOON, &"bas", {"acts": [1], "phrases": around, "octave": 3, "velocity": 0.64, "length": 1.0}),
		_part("I golf geslagen: luit, akkoord", "luit", VLAK, "~ | x ~ ~ ~", {"acts": [1], "phrases": ["cadens"], "octave": 3, "chord_notes": 4, "velocity": 0.7, "length": 3.0, "roll": 30.0}),

		# --- II, between the waves: the lute asks, the harpsichord answers.
		_part("II eb: luit, de vraag", "luit", TOON, &"vraag", {"acts": [2], "tide": EB, "velocity": 0.72, "length": 1.3, "loose": 5.0}),
		_part("II eb: klavecimbel, het antwoord", "klavecimbel", TOON, &"antwoord", {"acts": [2], "tide": EB, "velocity": 0.5, "length": 0.9, "loose": 4.0}),
		_part("II eb: luit, bas", "luit", TOON, &"bas", {"acts": [2], "tide": EB, "octave": 3, "velocity": 0.55, "length": 1.0, "loose": 4.0}),
		_part("II eb: cister", "cister", VLAK, "~ ~ x ~ ~ ~ x ~", {"acts": [2], "tide": EB, "octave": 4, "velocity": 0.26, "length": 0.8, "roll": 14.0, "loose": 5.0}),
		_part("II eb: tamboerijn", "tamboerijn", SLAG, "x ~ ~ ~ ~ ~ ~ ~", {"acts": [2], "tide": EB, "velocity": 0.22}),
		_part("II eb, onrust: tom", "tom", AKK, "1 ~ ~ ~ ~ ~ 1 ~", {"acts": [2], "tide": EB, "phrases": ["onrust"], "octave": 2, "velocity": 0.32}),
		_part("II eb, onrust: cello", "cello", TOON, &"bas", {"acts": [2], "tide": EB, "phrases": ["onrust"], "octave": 3, "velocity": 0.4, "length": 1.0}),
		_part("II golf geslagen en opmaat: luit, loop", "luit", TOON, &"loop", {"acts": [2], "phrases": around, "velocity": 0.74, "length": 1.2, "loose": 4.0}),
		_part("II golf geslagen en opmaat: luit, bas", "luit", TOON, &"bas", {"acts": [2], "phrases": around, "octave": 3, "velocity": 0.64, "length": 1.0}),
		_part("II golf geslagen: klavecimbel", "klavecimbel", VLAK, "~ | x ~ ~ ~", {"acts": [2], "phrases": ["cadens"], "octave": 4, "chord_notes": 4, "velocity": 0.5, "length": 3.0, "roll": 20.0}),
		_part("II golf geslagen: tamboerijn", "tamboerijn", SLAG, "x x x x x x x x | X ~ ~ ~ ~ ~ ~ ~", {"acts": [2], "phrases": ["cadens"], "velocity": 0.4}),
		_part("II opmaat: klavecimbel", "klavecimbel", AKK, "~ | 1 2 3 4 5 6 7 8", {"acts": [2], "phrases": ["opmaat"], "octave": 3, "velocity": 0.55, "length": 0.9}),
		_part("II opmaat: tamboerijn", "tamboerijn", SLAG, "x ~ x ~ x ~ x ~ | x x x x x x [x x] [x x]", {"acts": [2], "phrases": ["opmaat"], "velocity": 0.45}),
		_part("II opmaat: tom", "tom", AKK, "1 ~ ~ ~ 1 ~ ~ ~ | 1 ~ 1 ~ 1 1 1 1", {"acts": [2], "phrases": ["opmaat"], "octave": 2, "velocity": 0.5}),

		# --- III, between the waves: the band stops.
		_part("III eb: luit, zonder versterker", "luit", AKK, "1 2 3 4 3 2 3 2", {"acts": [3], "tide": EB, "octave": 3, "velocity": 0.6, "length": 1.5, "loose": 4.0}),
		_part("III eb: sologitaar, lange noten", "sologitaar", TOON, &"klacht", {"acts": [3], "tide": EB, "velocity": 0.6, "length": 0.98}),
		_part("III eb: ride", "ride", SLAG, "X ~ x ~ X ~ x ~", {"acts": [3], "tide": EB, "velocity": 0.3}),
		_part("III eb: basgitaar, wacht", "basgitaar", AKK, "r _ _ _ _ _ r _", {"acts": [3], "tide": EB, "octave": 1, "velocity": 0.45, "length": 0.95}),
		_part("III eb, onrust: hakgitaar links", "hakgitaar_links", AKK, "r ~ ~ ~ r ~ ~ ~", {"acts": [3], "tide": EB, "phrases": ["onrust"], "octave": 2, "velocity": 0.3, "length": 0.6}),
		_part("III eb, onrust: hakgitaar rechts", "hakgitaar_rechts", AKK, "r ~ ~ ~ r ~ ~ ~", {"acts": [3], "tide": EB, "phrases": ["onrust"], "octave": 2, "velocity": 0.3, "length": 0.6}),
		_part("III eb, onrust: bastrom", "bastrom", SLAG, "x ~ ~ ~ ~ ~ ~ ~", {"acts": [3], "tide": EB, "phrases": ["onrust"], "velocity": 0.45}),
		_part("III golf geslagen: scheurgitaar links", "scheurgitaar_links", AKK, "r", {"acts": [3], "phrases": ["cadens"], "octave": 2, "velocity": 0.6, "length": 0.98}),
		_part("III golf geslagen: scheurgitaar rechts", "scheurgitaar_rechts", AKK, "r", {"acts": [3], "phrases": ["cadens"], "octave": 2, "velocity": 0.6, "length": 0.98}),
		_part("III golf geslagen: basgitaar", "basgitaar", AKK, "r", {"acts": [3], "phrases": ["cadens"], "octave": 1, "velocity": 0.6, "length": 0.98}),
		_part("III golf geslagen: toms", "tom", AKK, "4 4 3 3 2 2 1 1 | ~", {"acts": [3], "phrases": ["cadens"], "octave": 2, "velocity": 0.75}),
		_part("III golf geslagen: bastrom", "bastrom", SLAG, "x ~ ~ ~ x ~ ~ ~ | X ~ ~ ~ ~ ~ ~ ~", {"acts": [3], "phrases": ["cadens"], "velocity": 0.7}),
		_part("III golf geslagen: bekken", "bekken", SLAG, "~ | x ~ ~ ~", {"acts": [3], "phrases": ["cadens"], "velocity": 0.75}),
		_part("III opmaat: snaartrom", "snaartrom", SLAG, "x ~ x ~ x ~ x ~ | x x x x x x x x x x x x X x X x", {"acts": [3], "phrases": ["opmaat"], "velocity": 0.6}),
		_part("III opmaat: toms", "tom", AKK, "~ | ~ ~ ~ ~ 3 3 2 1", {"acts": [3], "phrases": ["opmaat"], "octave": 2, "velocity": 0.7}),
		_part("III opmaat: basgitaar", "basgitaar", AKK, "r _ _ _ r _ _ _ | r r r r r r r r", {"acts": [3], "phrases": ["opmaat"], "octave": 1, "velocity": 0.6, "length": 0.85}),
		_part("III opmaat: scheurgitaar links", "scheurgitaar_links", AKK, "~ | r", {"acts": [3], "phrases": ["opmaat"], "octave": 2, "velocity": 0.6, "length": 0.98}),
		_part("III opmaat: scheurgitaar rechts", "scheurgitaar_rechts", AKK, "~ | r", {"acts": [3], "phrases": ["opmaat"], "octave": 2, "velocity": 0.6, "length": 0.98}),

		# --- The endings: the lute again, whatever came before.
		_part("slot: luit", "luit", VLAK, "x ~ x ~ | x ~ x ~ | x ~ ~ ~ | ~", {"phrases": ["gewonnen", "verloren"], "octave": 3, "chord_notes": 4, "velocity": 0.8, "length": 2.0, "roll": 30.0}),
		_part("slot: cello", "cello", AKK, "1", {"phrases": ["gewonnen", "verloren"], "octave": 2, "velocity": 0.62, "length": 1.0}),
		_part("slot gewonnen: blokfluit", "blokfluit", TOON, &"melodie", {"phrases": ["gewonnen"], "velocity": 0.6}),
		_part("slot gewonnen: cister", "cister", VLAK, "~ ~ x ~ | ~ ~ x ~ | x ~ ~ ~ | ~", {"phrases": ["gewonnen"], "octave": 4, "chord_notes": 4, "velocity": 0.55, "length": 2.0, "roll": 20.0}),
		_part("slot gewonnen: klavecimbel", "klavecimbel", AKK, "~ | ~ | [1 2 3 4] [5 6 7 8] ~ ~ | ~", {"phrases": ["gewonnen"], "octave": 3, "velocity": 0.6, "length": 2.0}),
		_part("slot verloren: toms", "tom", AKK, "1 ~ ~ ~ | ~ | 1 ~ ~ ~ | ~", {"phrases": ["verloren"], "octave": 2, "velocity": 0.7}),
		_part("slot verloren: contrabas", "contrabas", AKK, "1", {"phrases": ["verloren"], "octave": 1, "velocity": 0.7, "length": 1.0}),
	])
	stuk.parts = _typed_parts(parts)

	stuk.controls = _typed_controls([
		# The echo keeps to the beat as the tempo moves.
		_ctl("", "delay_beats", DRUK, 0.0, 1.0, 0.75, 0.75),
		# II: the lute begins to tear, and the room gets smaller.
		_ctl("luit", "distortion", WAAN, 0.5, 1.0, 0.0, 0.45, [2]),
		_ctl("luit", "drive", WAAN, 0.5, 1.0, 0.0, 0.5, [2]),
		_ctl("klavecimbel", "drive", WAAN, 0.5, 1.0, 0.0, 0.3, [2]),
		_ctl("klavecimbel", "distortion", WAAN, 0.5, 1.0, 0.0, 0.3, [2]),
		_ctl("", "reverb_mix", WAAN, 0.0, 1.0, 0.38, 0.26, [2]),
		# III: dry and close; lute and harpsichord go through the amplifier too.
		_ctl("", "reverb_mix", WAAN, 0.35, 1.0, 0.26, 0.16, [3]),
		_ctl("luit", "distortion", WAAN, 0.35, 1.0, 0.3, 0.6, [3]),
		_ctl("luit", "drive", WAAN, 0.35, 1.0, 0.4, 0.7, [3]),
		_ctl("klavecimbel", "distortion", WAAN, 0.35, 1.0, 0.2, 0.5, [3]),
		_ctl("klavecimbel", "drive", WAAN, 0.35, 1.0, 0.3, 0.6, [3]),
		_ctl("basgitaar", "drive", WAAN, 0.35, 1.0, 0.4, 0.7, [3]),
		_ctl("sologitaar", "delay", KRACHT, 0.45, 1.0, 0.2, 0.35, [3]),
		# Between the waves: the room opens, lute and harpsichord are taken off
		# the amplifier, and the long notes of the lead guitar get their echo.
		_ctl("", "reverb_mix", RUST, 0.5, 1.0, 0.38, 0.5, [], 1.0, EB),
		_ctl("luit", "distortion", RUST, 0.0, 1.0, 0.0, 0.0, [2, 3], 1.0, EB),
		_ctl("luit", "drive", RUST, 0.0, 1.0, 0.0, 0.0, [2, 3], 1.0, EB),
		_ctl("klavecimbel", "distortion", RUST, 0.0, 1.0, 0.0, 0.0, [2, 3], 1.0, EB),
		_ctl("klavecimbel", "drive", RUST, 0.0, 1.0, 0.0, 0.0, [2, 3], 1.0, EB),
		_ctl("sologitaar", "delay", RUST, 0.0, 1.0, 0.4, 0.4, [3], 1.0, EB),
	])
	stuk.stingers = _typed_stingers([
		_steek("vloed", "tom", AKK, "3 [3 2] 1 ~", {"octave": 2, "velocity": 0.8}),
		_steek("vloed", "cister", VLAK, "x ~ ~ ~", {"octave": 4, "chord_notes": 4, "velocity": 0.6, "length": 2.0}),
		_steek("eb", "luit", AKK, "[1 2 3 4] [5 6 7 8] ~ ~", {"octave": 3, "velocity": 0.65, "length": 3.0}),
		_steek("golf_klaar", "luit", AKK, "[1 2] [3 4] 5 ~", {"octave": 4, "velocity": 0.7, "length": 2.0}),
		_steek("golf_klaar", "klavecimbel", VLAK, "x ~ ~ ~", {"octave": 4, "chord_notes": 4, "velocity": 0.55, "length": 2.0}),
		_steek("lek", "tom", AKK, "1 ~ ~ ~", {"octave": 2, "velocity": 0.8}),
		_steek("lek", "luit", AKK, "r ~ ~ ~", {"octave": 2, "velocity": 0.8, "length": 3.0}),
		_steek("niveau", "klavecimbel", AKK, "[1 2 3 4] 5 ~ ~", {"octave": 5, "velocity": 0.7, "length": 2.0}),
		# A wave that let nothing through.
		_steek("foutloos", "luit", AKK, "[1 2 3 4] [5 6 5 4] 5 ~", {"octave": 3, "velocity": 0.7, "length": 2.0}),
		_steek("foutloos", "klavecimbel", AKK, "~ [1 2 3 4] 5 ~", {"octave": 4, "velocity": 0.6, "length": 2.0}),
		_steek("foutloos", "cister", VLAK, "x ~ x ~", {"octave": 4, "chord_notes": 4, "velocity": 0.55, "length": 2.0}),
		# What the players do in a lull: a note of the chord each, a step on every time.
		_steek("bouw", "luit", AKK, "<1 3 2 4 3 5> ~ ~ ~", {"octave": 4, "velocity": 0.6, "length": 3.0}),
		_steek("sloop", "luit", AKK, "[3 2] 1 ~ ~", {"octave": 3, "velocity": 0.55, "length": 2.0}),
		_steek("oogst", "cister", AKK, "<1 2 3 4 5 6 5 4 3 2> ~ ~ ~", {"octave": 4, "velocity": 0.42, "length": 2.0}),
		_steek("kanjer", "buisklokken", AKK, "[1 3] 4 ~ ~", {"octave": 4, "velocity": 0.75, "length": 3.0}),
		_steek("kanjer", "cister", VLAK, "x ~ ~ ~", {"octave": 4, "chord_notes": 4, "velocity": 0.6, "length": 2.0}),
		_steek("nest", "tom", AKK, "[3 3 2] 1 ~ ~", {"octave": 2, "velocity": 0.85}),
		_steek("nest", "buisklokken", AKK, "~ r ~ ~", {"octave": 3, "velocity": 0.75, "length": 3.0}),
	])
	return stuk


# --- 4. Het Korpshuis ------------------------------------------------------------

## The piece of the hub: no match, so one act and no ending. Its lull is what
## plays there, and its flood a dance for when somebody runs the race up the
## house, or spirits walk the range.
func _gildehof() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"gildehof"
	stuk.title = "Het Korpshuis"
	stuk.note = "Voor het korpshuis, tussen twee tochten door: een lange, stille ronde van ruim vijf minuten. Speeldoos en luit beginnen met een flard van de andere stukken. Dan komt een gitaar met veel echo op, in e klein, en zwelt langzaam aan met bas, strijkers en zachte trommels. Na de blokfluit wordt het vreemder: glas, koor en verre klokken boven één liggende toon. De luit haalt het weer naar huis. Lopen er geesten over de baan, dan wordt het een dansje op dezelfde wijsjes. Dit stuk heeft één bedrijf en geen slot: het hoort bij een plek, niet bij een wedstrijd."
	stuk.seed = 1650
	stuk.instruments = _instruments(["speeldoos", "luit", "blokfluit", "harp", "cello", "klokkenspel", "cister", "tamboerijn",
		"galmgitaar", "zweefgitaar", "basgitaar", "strijkers", "viool", "bastrom", "snaartrom", "ride", "bekken",
		"glas", "koor", "fluit", "buisklokken"])
	stuk.engine[&"reverb_mix"] = 0.45
	stuk.engine[&"reverb_room_size"] = 0.7
	stuk.engine[&"reverb_damping"] = 0.45
	stuk.engine[&"delay_mix"] = 0.5
	stuk.engine[&"delay_feedback"] = 0.3
	stuk.engine[&"delay_beats"] = 0.6667

	# The dance, for when there is something to hit: the jig of Dwaallicht in
	# major, and the tune of Windeken in the same six eighths.
	var dans := _zin("dans", 8, "I | I | V7 | I | IV | I | V7 | I", {
		"wijs": "8 5 8 10 8 5 | 10 9 8 9 8 5 | 9 7 9 11 9 7 | 10@2 8 5@3 | 11 8 11 13 11 8 | 12 10 8 10 8 5 | 9 11 9 7 5 7 | 8@3 ~@3",
	})
	var dans2 := _zin("dans2", 8, "I | V vi | V | I | I vi | V I^1 | IV V7 | I", {
		"wijs": "3 3 3 2 2 1 | 2 2 2 1@3 | 2 1 2 3 2 1 | 1@3 5-@3 | 3 3 3 2 2 1 | 7- 7- 7- 1@3 | 6 4 6 5 4 2 | 1@3 ~@3",
	})
	var hof := _act("Het Korpshuis", "G", "majeur", 56.0, 2, [dans, dans2], ["dans", "dans2"], {
		"tempo_rise": 14.0, "force_low": 0.15, "force_high": 0.8, "madness_low": 0.0, "madness_high": 0.0,
	})
	# What plays there, one round of 144 bars in two slow beats of three:
	#   avond wind             the music box, then the lute: a strain of
	#                          Zomeravond and the tune of Windeken
	#   nevel dijk vloedlijn   an echoing guitar in E minor, alone; with bass,
	#   wegeb                  strings and ride; with all; and alone again
	#   stenen                 the siciliano of Dwaallicht, to catch breath
	#   kwel klokken zeevonk   chords that share a G, or rub against it, over
	#                          a G that never moves: glass, bells, choir, flute
	#   terug wind             the lute takes over the figure of the guitar and
	#                          finds its tune again
	var tocht := "vi | vi | IV | IV | I | I | V | V | vi | vi | IV | IV | ii | ii | IV | V"
	var tocht_gitaar := "6- 3 5 8 5 3 | 6- 3 5 8 5 3 | 4- 1 3 8 3 1 | 4- 1 3 8 3 1 | 1 5 8 10 8 5 | 1 5 8 10 8 5 | 5- 2 4 8 4 2 | 5- 2 5 7 5 2 | 6- 3 5 8 5 3 | 6- 3 5 8 5 3 | 4- 1 3 8 3 1 | 4- 1 3 8 3 1 | 2- 6- 1 3 1 6- | 2- 6- 1 3 1 6- | 4- 1 3 8 3 1 | 5- 2 5 7 5 2"
	_lull(hof, [
		_zin("avond", 8, "I | I | IV | I | vi | ii | V7 | V", {
			"wijs": "3@4 5@2 | 8@4 5@2 | 6@2 8 6 4@2 | 5@6 | 3@4 8@2 | 6@2 5 4 2@2 | 2@2 3 2 7-@2 | 2@4 ~@2",
		}),
		_zin("wind", 8, "I | V vi | V | I | I vi | V I^1 | Vsus4 V7 | I", {
			"wijs": "3@3 2@2 1 | 2@3 1@3 | 2@2 1 2@2 3 | 1@6 | 3@3 2@2 1 | 7-@3 1@3 | ~@2 1 7-@2 4 | 3@6",
		}),
		_zin("stenen", 8, "I | I | V | I | IV | iii | V | I", {
			"wijs": "5@3 6 5@2 8@6 | 10@3 9 8@2 5@6 | 7@3 8 7@2 9@6 | 8@6 5@4 ~@2 | 6@3 7 6@2 8@6 | 7@3 8 7@2 5@6 | 9@3 8 7@2 5@6 | 8@9 ~@3",
		}),
		_zin("nevel", 16, tocht, {"gitaar": tocht_gitaar}),
		_zin("dijk", 16, tocht, {
			"gitaar": tocht_gitaar,
			"zang": "3@6 | 3@4 2@2 | 1@6 | ~ | 5@6 | 5@4 3@2 | 2@6 | ~ | 3@6 | 5@4 6@2 | 8@4 7@2 | 5@6 | 3@6 | 1@4 2@2 | 3@6 | 2@6",
		}),
		_zin("vloedlijn", 16, tocht, {
			"gitaar": tocht_gitaar,
			"zang": "3@3 5@3 | 6@4 5@2 | 8@6 | 7@4 5@2 | 5@3 8@3 | 10@4 9@2 | 9@6 | 7@3 5@3 | 10@6 | 9@4 8@2 | 8@6 | 7@4 5@2 | 6@3 8@3 | 10@4 9@2 | 8@6 | 7@3 9@3",
			"tril": "3*12 | 3*12 | 3*12 | 3*12 | 5*12 | 5*12 | 5*12 | 5*12 | 3*12 | 3*12 | 3*12 | 3*12 | 6*12 | 6*12 | 5*12 | 5*12",
		}),
		_zin("wegeb", 8, "vi | vi | IV | IV | I | I | V | V", {
			"gitaar": "6- 3 5 8 5 3 | 6- ~ 5 8 ~ ~ | 4- 1 3 8 3 1 | 4- ~ 3 8 ~ ~ | 1 5 8 10 8 5 | 1 ~ 8 10 ~ ~ | 5- ~ 4 8 ~ ~ | 5- ~ 5 ~ ~ ~",
		}),
		_zin("kwel", 16, "vi | vi | bVI | bVI | IV | IV | i | i | vi | vi | bVI | bVI | IV | iv | I | I", {"grond": "1"}),
		_zin("klokken", 16, "i | i | bVI | bVI | iv | iv | i | i | bVI | bVI | iv | iv | bII | bII | Vsus4 | V", {
			"grond": "1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 5- | 5-",
		}),
		_zin("zeevonk", 16, "vi | vi | bVI | bVI | IV | IV | i | i | vi | vi | bVI | bVI | IV | iv | I | I", {
			"grond": "1",
			"roep": "3@6 | 3@4 2@2 | 3@6 | 2@6 | 3@4 2@2 | 2@6 | 1@4 2@2 | 1@6 | 2@4 3@2 | 3@6 | 3@4 2@2 | 3@6 | 3@4 2@2 | 2@6 | 3-@6 | 1@6",
		}),
		_zin("terug", 8, "IV | V | IV | vi | IV | ii | Vsus4 | V7"),
	], _zin("cadens", 2, "V7 | I", {"wijs": "2@3 7-@3 | 1@6"}), null,
		["avond", "wind", "nevel", "dijk", "vloedlijn", "wegeb", "stenen", "kwel", "klokken", "zeevonk", "terug", "wind"])
	stuk.acts = _typed_acts([hof])

	var parts: Array = [
		_part("dans: luit", "luit", TOON, &"wijs", {"velocity": 0.75, "length": 1.2, "loose": 5.0}),
		_part("dans: blokfluit mee", "blokfluit", TOON, &"wijs", {"transpose": 12, "from": 0.35, "fade": 0.1, "velocity": 0.5, "length": 0.9, "enter_every": 4}),
		_part("dans: cister", "cister", VLAK, [["x ~ ~ x ~ ~", "x ~ x x ~ x"], [0.5]], {"octave": 4, "chord_notes": 4, "velocity": 0.38, "length": 0.6, "roll": 14.0, "loose": 5.0}),
		_part("dans: harp", "harp", AKK, "1 ~ 3 2 ~ 3", {"octave": 3, "velocity": 0.45, "length": 1.5, "loose": 6.0}),
		_part("dans: cello", "cello", AKK, "1 ~ ~ 1 ~ ~", {"octave": 2, "velocity": 0.5, "length": 0.9}),
		_part("dans: tamboerijn", "tamboerijn", SLAG, [["X ~ ~ x ~ ~", "X ~ x X ~ x"], [0.5]], {"from": 0.25, "velocity": 0.35, "enter_every": 2}),
	]
	_keep_to_flood(parts)
	parts.append_array([
		_part("hof: speeldoos, het wiegelied", "speeldoos", TOON, &"wijs", {"tide": EB, "phrases": ["avond"], "velocity": 0.7, "length": 1.0, "loose": 8.0}),
		_part("hof: luit, Windeken", "luit", TOON, &"wijs", {"tide": EB, "phrases": ["wind"], "velocity": 0.7, "length": 1.4, "loose": 6.0}),
		_part("hof: blokfluit, de siciliano", "blokfluit", TOON, &"wijs", {"tide": EB, "phrases": ["stenen"], "velocity": 0.5, "length": 0.95}),
		_part("hof: harp", "harp", AKK, "1 ~ 3 2 ~ 3", {"tide": EB, "phrases": ["avond", "wind"], "octave": 3, "velocity": 0.42, "length": 2.0, "loose": 10.0}),
		_part("hof: harp, spaarzaam", "harp", AKK, "1 ~ ~ 3 ~ ~", {"tide": EB, "phrases": ["stenen", "zeevonk"], "octave": 3, "velocity": 0.36, "length": 3.0, "loose": 12.0}),
		_part("hof: cello, bourdon", "cello", AKK, "1", {"tide": EB, "phrases": ["avond", "wind", "stenen", "dijk", "vloedlijn", "terug"], "octave": 2, "velocity": 0.34, "length": 1.0}),
		_part("hof: klokkenspel", "klokkenspel", AKK, "3?0.3 ~ 5?0.4 ~ 4?0.3 6?0.4", {"tide": EB, "phrases": ["avond", "stenen"], "octave": 5, "velocity": 0.3, "length": 3.0, "wander": 0.25, "loose": 20.0}),
		# The guitar and its echo, and what gathers round it.
		_part("tocht: gitaar", "galmgitaar", TOON, &"gitaar", {"tide": EB, "phrases": ["nevel", "dijk", "vloedlijn", "wegeb"], "octave": 3, "velocity": 0.5, "length": 2.5, "loose": 7.0, "wander": 0.12}),
		_part("tocht: glas", "glas", VLAK, "x | ~", {"tide": EB, "phrases": ["nevel", "wegeb"], "octave": 4, "chord_notes": 2, "velocity": 0.3, "length": 1.9}),
		_part("tocht: strijkers", "strijkers", VLAK, "x | ~", {"tide": EB, "phrases": ["dijk", "terug"], "octave": 3, "chord_notes": 3, "velocity": 0.22, "length": 1.0}),
		_part("tocht: strijkers, vol", "strijkers", VLAK, "x", {"tide": EB, "phrases": ["vloedlijn"], "octave": 4, "chord_notes": 4, "velocity": 0.38, "length": 1.0}),
		_part("tocht: zweefgitaar", "zweefgitaar", TOON, &"zang", {"tide": EB, "phrases": ["dijk", "vloedlijn"], "velocity": 0.55, "length": 1.1, "loose": 10.0}),
		_part("tocht: viool mee", "viool", TOON, &"zang", {"tide": EB, "phrases": ["vloedlijn"], "velocity": 0.3, "length": 1.0, "loose": 12.0}),
		_part("tocht: gitaar, tril", "galmgitaar", TOON, &"tril", {"tide": EB, "phrases": ["vloedlijn"], "velocity": 0.2, "length": 1.5, "loose": 5.0, "wander": 0.2}),
		_part("tocht: basgitaar", "basgitaar", AKK, "r@3 ~ ~ r", {"tide": EB, "phrases": ["dijk"], "octave": 2, "velocity": 0.42, "length": 1.0}),
		_part("tocht: basgitaar, vol", "basgitaar", AKK, "r@2 r r@2 r", {"tide": EB, "phrases": ["vloedlijn"], "octave": 2, "velocity": 0.45, "length": 0.95}),
		_part("tocht: ride", "ride", SLAG, "x ~ o x ~ o", {"tide": EB, "phrases": ["dijk", "vloedlijn"], "velocity": 0.24, "loose": 4.0, "wander": 0.15}),
		_part("tocht: bastrom", "bastrom", SLAG, "x ~ ~ ~ ~ o | x ~ ~ ~ ~ ~", {"tide": EB, "phrases": ["dijk", "vloedlijn"], "velocity": 0.4, "loose": 3.0}),
		_part("tocht: snaartrom", "snaartrom", SLAG, "~ ~ ~ x ~ ~ | ~ ~ ~ x ~ o", {"tide": EB, "phrases": ["vloedlijn"], "velocity": 0.24, "loose": 4.0, "wander": 0.12}),
		_part("tocht: bekken", "bekken", SLAG, "x | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"tide": EB, "phrases": ["vloedlijn"], "velocity": 0.24}),
		# The strange part: one low G, and what drifts over it.
		_part("kwel: grondtoon", "cello", TOON, &"grond", {"tide": EB, "phrases": ["kwel", "klokken", "zeevonk"], "octave": 2, "velocity": 0.32, "length": 1.02}),
		_part("kwel: glas", "glas", VLAK, "x | ~", {"tide": EB, "phrases": ["kwel", "zeevonk"], "octave": 4, "chord_notes": 3, "velocity": 0.36, "length": 1.9}),
		_part("kwel: harp, gestreken", "harp", VLAK, "x | ~ | ~ | ~", {"tide": EB, "phrases": ["kwel", "klokken"], "octave": 4, "chord_notes": 6, "velocity": 0.32, "length": 2.0, "roll": 75.0}),
		_part("kwel: verre klok", "buisklokken", TOON, "~ | ~ | 1 | ~", {"tide": EB, "phrases": ["kwel"], "velocity": 0.22, "length": 2.0}),
		_part("klokken: klok", "buisklokken", AKK, "~ | 1@4 3@2 | ~ | 2", {"tide": EB, "phrases": ["klokken"], "velocity": 0.36, "length": 2.0, "loose": 15.0}),
		_part("klokken: koor", "koor", VLAK, "x | ~", {"tide": EB, "phrases": ["klokken"], "octave": 3, "chord_notes": 3, "velocity": 0.42, "length": 1.9}),
		_part("zeevonk: koor", "koor", VLAK, "x", {"tide": EB, "phrases": ["zeevonk"], "octave": 4, "chord_notes": 3, "velocity": 0.24, "length": 1.0}),
		_part("zeevonk: fluit", "fluit", AKK, &"roep", {"tide": EB, "phrases": ["zeevonk"], "octave": 4, "velocity": 0.42, "length": 1.0, "loose": 12.0}),
		_part("zeevonk: vonken", "speeldoos", AKK, "3?0.6 ~ 5?0.6 ~ 4?0.7 6?0.6", {"tide": EB, "phrases": ["zeevonk"], "octave": 5, "velocity": 0.24, "length": 3.0, "wander": 0.25, "loose": 25.0}),
		# The lute with the figure of the guitar: the way home.
		_part("terug: luit", "luit", AKK, "1 3 4 5 4 3", {"tide": EB, "phrases": ["terug"], "octave": 3, "velocity": 0.44, "length": 2.0, "loose": 8.0}),
		_part("geesten weg: luit", "luit", TOON, &"wijs", {"phrases": ["cadens"], "velocity": 0.7, "length": 1.4}),
		_part("geesten weg: harp", "harp", VLAK, "x ~ ~ ~ ~ ~", {"phrases": ["cadens"], "octave": 4, "chord_notes": 5, "velocity": 0.55, "roll": 38.0, "length": 3.0}),
	])
	stuk.parts = _typed_parts(parts)

	stuk.controls = _typed_controls([
		_ctl("", "delay_beats", DRUK, 0.0, 1.0, 0.6667, 0.6667),
		_ctl("", "reverb_mix", RUST, 0.5, 1.0, 0.45, 0.55, [], 1.0, EB),
	])
	stuk.stingers = _typed_stingers([
		_steek("bouw", "luit", AKK, "<1 3 2 4 3 5> ~ ~ ~", {"octave": 4, "velocity": 0.6, "length": 3.0}),
		_steek("sloop", "luit", AKK, "[3 2] 1 ~ ~", {"octave": 3, "velocity": 0.55, "length": 2.0}),
		_steek("oogst", "klokkenspel", AKK, "<1 2 3 4 5 6 5 4 3 2> ~ ~ ~", {"octave": 5, "velocity": 0.42, "length": 2.0}),
		_steek("niveau", "speeldoos", AKK, "[1 2 3 4] 5 ~ ~", {"octave": 5, "velocity": 0.7, "length": 2.0}),
		# Somebody made it to the bell.
		_steek("gehaald", "klokkenspel", AKK, "[1 2 3] [4 5] 6 ~", {"octave": 5, "velocity": 0.55, "length": 2.0}),
		_steek("gehaald", "luit", AKK, "1 [3 4] 5 ~", {"octave": 3, "velocity": 0.7, "length": 2.0}),
	])
	return stuk


# --- 5. Springtij ------------------------------------------------------------

# Thoinot Arbeau, Belle qui tiens ma vie, Orchésographie (1589).
# Public-domain MIDI by Peter Chubb, Mutopia 1, kept in tools/muziek/belle.mid.
# https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=1
# Transcribed at 384 ticks per beat. Pair the 2/4 bars and bring D, Tr and T
# down an octave. B stays put except for the unison with Tr on the last repeat.
# The additional guitar line weaves between the sung notes, keeping D over
# the opening G minor and D major, and answering the E-F turn on the way home.
func _springtij() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"springtij"
	stuk.title = "Springtij"
	stuk.note = "Belle qui tiens ma vie, een liefdeslied uit de Orchésographie van Thoinot Arbeau. Het begint met één stem; drie andere vallen in, met een cister ertussen. In het tweede bedrijf komen er een gitaar en de trom van de pavane bij, in het derde een metalband. Het koor zingt er overheen."
	stuk.seed = 1589
	stuk.instruments = _instruments(["koor", "cister", "sologitaar", "basgitaar", "tom", "bastrom", "snaartrom",
		"ride", "bekken", "china", "scheurgitaar_links", "scheurgitaar_rechts", "hakgitaar_links", "hakgitaar_rechts", "buisklokken"])
	stuk.engine[&"delay_mix"] = 0.55
	stuk.engine[&"delay_beats"] = 0.75
	stuk.engine[&"delay_feedback"] = 0.32
	stuk.engine[&"reverb_room_size"] = 0.78

	var a := _zin("pavane", 4, "i _ i V | i bVII bIII _ | bIII _ IV bIII^1 | iv7^1 bVII bIII _", {
		"sopraan": "1 _ 1 #7- | 1 2 3 _ | 3 5 4 3 | 3 2 3 _",
		"alt": "5- _ 5- 5- | 5- 7- 7- _ | 7- 7- #6- 7- | 1 7- 7- _",
		"tenor": "3- _ 3- 2- | 3- 4- 5- _ | 5- 3- 1- 5- | 4- 4- 5- _",
		"bas": "1 _ 1 5- | 1 7- 3- _ | 3- 3- 4- 5- | 6- 7- 3- _",
		"tegenzang": "~ 5 _ 2 | 3 4 5 _ | 7 _ [#6 4] 5 | 1 4 5 _",
	})
	var b := _zin("antwoord", 4, "bIII _ bVII v | i iv V _ | bIII _ IV i | Vsus4 V I _", {
		"sopraan": "3 _ 2 2 | 1 1 #7- _ | 5- _ [#6- 7-] 1 | 1 #7- 1 _",
		"alt": "7- _ 7- 7- | 5- 6- 5- _ | 7- _ 4- 5- | 5- 5- #3- _",
		"tenor": "5- _ 4- 5- | 3- 4- 2- _ | 3- _ 1- 3- | 2- 2- 1- _",
		"bas": "3 _ 7- 5- | 1 4- 5- _ | 3- _ 4- 1- | 5- 5- 1- _",
		"tegenzang": "5 _ 4 5 | 3 4 2 _ | ~ [3 5] 4 3 | 2 _ 1 _",
	})
	# The repeat loses the major third at the close. Leave the space open
	# for the minor third of the next verse.
	var open := b.duplicate(true) as Zin
	open.id = &"weerklank"
	open.chords = "bIII _ bVII v | i iv V _ | bIII _ IV i | Vsus4 V i5 _"
	open.lines[&"alt"] = "3- _ 7- 7- | 5- 6- 5- _ | 7- _ #6- 5- | 5- 5- 5- _"
	open.lines[&"bas"] = "3- _ 7- 5- | 1 4- 5- _ | 3- _ 4- 1- | 5- 5- 1- _"
	open.lines[&"tegenzang"] = "7 _ 4 5 | 5 6 5 _ | [3 5] 7 [#6 7] 8 | 8 #7 8 _"

	var call := a.duplicate(true) as Zin
	call.id = &"roep"
	call.lines[&"alt"] = "~ | ~ | 7- 7- #6- 7- | 1 7- 7- _"
	call.lines[&"tenor"] = "~ | ~ | ~ | 4- 4- 5- _"
	call.lines[&"bas"] = "~ | 1 7- 3- _ | 3- 3- 4- 5- | 6- 7- 3- _"

	# The next act starts at the tempo and intensity the preceding one
	# reaches. The four-bar bridges turn the last suspension back towards G.
	var first := _act("De voorzang", "G", "mineur", 68, 4, [call, a, b, open], [], {
		"tempo_rise": 4.0, "tempo_build": 16.0, "build_from": 0.12,
		"force_low": 0.25, "force_high": 0.52, "madness_high": 0.16, "madness_build": 0.25})
	var order := ["pavane", "pavane", "antwoord", "weerklank"]
	var second := _act("De lange deining", "G", "mineur", 84, 4, [a, b, open], order, {
		"tempo_rise": 4.0, "tempo_build": 20.0, "build_from": 0.0,
		"force_low": 0.45, "force_high": 0.75, "madness_low": 0.25, "madness_high": 0.41, "madness_build": 0.25})
	var third := _act("De dijk breekt", "G", "mineur", 104, 4, [a, b, open], order, {
		"tempo_rise": 4.0, "tempo_build": 12.0, "build_from": 0.0,
		"force_low": 0.7, "force_high": 1.0, "madness_low": 0.5, "madness_high": 0.66, "madness_build": 0.34})
	first.bridge = _zin("deining", 4, "bIII | iv7 | i^2 | Vsus4 V", {
		"sopraan": "3 _ 2 3 | 4 _ 3 _ | 1 _ 1 _ | 1 _ #7- _",
		"alt": "7- | 6- | 5- | 5-",
		"tenor": "5- | 4- | 3- | 2-",
		"bas": "3- | 4- | 5- | 5-",
		"tegenzang": "~ ~ 5 _ | ~ 4 _ 6 | 5 _ 3 5 | 2 _ [1 2] 5",
	})
	second.bridge = _zin("overslag", 4, "i | bVI | iv7 | Vsus4 V", {
		"sopraan": "1 _ 1 2 | 3 _ 3 _ | 4 _ 3 _ | 1 _ #7- _",
		"alt": "5- | 6- | 6- | 5-",
		"tenor": "3- | 1- | 4- | 2-",
		"bas": "1- | 6- | 4- | 5-",
		"tegenzang": "5 _ 5 3 | 6 3 [6 8] 6 | 8 [6 4] 6 8 | [8 5] 8 [#7 5] #7",
	})
	stuk.acts = _typed_acts([first, second, third])

	# In the lull the outer voices stretch the opening and the reply.
	# Let the final fifth ring into the next wave, its third still undecided.
	for act in stuk.acts:
		_lull(act, [
			_zin("adem", 4, "i | V | i bVII | bIII", {"zang": "1 | 1 _ #7- _ | 1 _ 2 _ | 3 _ _ ~", "bodem": "1 | 5- | 1 7- | 3-"}, 0.0, 0.55),
			_zin("onderstroom", 4, "bIII | IV i | Vsus4 V | i5", {"zang": "5- | [#6- 7-] 1 _ _ | 1 #7- | 1 _ 5- ~", "bodem": "3- | 4- 1- | 5- | 1-"}, 0.45),
		], _zin("uitloop", 2, "Vsus4 V | i5"), _zin("aanloop", 2, "iv7 | Vsus4 V"))

	var parts := []
	for i in 3:
		var act := [i + 1]
		var prefix: String = ["I ", "II ", "III "][i]
		for voice: String in ["sopraan", "alt", "tenor", "bas"]:
			parts.append(_part(prefix + voice, "koor", TOON, StringName(voice), {"acts": act, "tide": VLOED,
				"octave": 3 if voice == "bas" else 4, "axis": WAAN, "velocity": 0.82 if voice == "sopraan" else 0.54,
				"length": 0.99, "loose": 5.0}))
		# The plucked steel strings and the guitar share the same dotted
		# echo. As the pick comes through, the cister recedes.
		parts.append_array([
			_part(prefix + "cister", "cister", AKK, [["~ 3 ~ 2", "1 3 4 3 2 3 4 3"], [0.29]], {"acts": act, "tide": VLOED, "axis": WAAN, "from": 0.11, "to": 0.74, "fade": 0.13, "octave": 3, "velocity": 0.48, "length": 1.35}),
			_part(prefix + "gitaar, tegenzang", "sologitaar", TOON, &"tegenzang", {"acts": act, "tide": VLOED, "axis": WAAN, "from": 0.19, "fade": 0.06, "velocity": 0.54, "length": 0.97}),
			_part(prefix + "eb, voorzang", "koor", TOON, &"zang", {"acts": act, "tide": EB, "velocity": 0.64, "length": 0.98}),
			_part(prefix + "eb, bas", "koor", TOON, &"bodem", {"acts": act, "tide": EB, "octave": 3, "velocity": 0.38, "length": 1.0}),
			_part(prefix + "uitloop", "koor", TOON, "[1,5-,2-] [#7-,5-,2-] | [1,5-,1-]", {"acts": act, "phrases": ["uitloop"], "velocity": 0.55, "length": 1.0}),
			_part(prefix + "aanloop", "koor", TOON, "[3,6-,4-] [1,6-,4-] | [1,5-,2-] [#7-,5-,2-]", {"acts": act, "phrases": ["aanloop"], "velocity": 0.62, "length": 1.0}),
		])
		if i == 0:
			parts.append(_part("I aanloop, snaren", "cister", AKK, "~ 3 ~ 2 | ~ 3 4 3", {"acts": act, "phrases": ["aanloop"], "axis": WAAN, "from": 0.1, "fade": 0.12, "octave": 3, "velocity": 0.4}))
			continue

		# The MIDI's tambour plays long-short-short twice per bar. First
		# the tom, then the kick and finally both muted guitars subdivide it.
		parts.append_array([
			_part(prefix + "trom van de pavane", "tom", SLAG, "x _ o o x _ o o", {"acts": act, "tide": VLOED, "note": 43, "axis": WAAN, "from": 0.29, "to": 0.79, "fade": 0.13, "velocity": 0.32}),
			_part(prefix + "basgitaar", "basgitaar", AKK, [["1 1 1 1", "1 _ 1 1 1 _ 1 1", "1! 1 1 1 1! 1 1 1"], [0.52, 0.76]], {"acts": act, "tide": VLOED, "axis": WAAN, "from": 0.32, "fade": 0.16, "octave": 1, "velocity": 0.38, "velocity_rise": 0.36, "length": 0.92}),
			_part(prefix + "bastrom", "bastrom", SLAG, [["x ~ ~ ~ x ~ ~ o", "X _ x x X _ x x", "X ~ x x x x x ~ X ~ x x x x x x", "X x x x X x x x X x x x X x x x"], [0.54, 0.74, 0.91]], {"acts": act, "tide": VLOED, "axis": WAAN, "from": 0.38, "fade": 0.14, "velocity": 0.38, "velocity_rise": 0.36}),
			_part(prefix + "snaartrom", "snaartrom", SLAG, [["~ ~ x ~", "~ x ~ x", "~ ~ ~ ~ X ~ o ~ ~ ~ ~ o X ~ <~ x> o"], [0.69, 0.87]], {"acts": act, "tide": VLOED, "axis": WAAN, "from": 0.41, "fade": 0.16, "velocity": 0.4, "velocity_rise": 0.33}),
			_part(prefix + "ride", "ride", SLAG, [["x o x o", "X o x o X o x o"], [0.64]], {"acts": act, "tide": VLOED, "axis": WAAN, "from": 0.42, "fade": 0.18, "velocity": 0.37, "velocity_rise": 0.22}),
			_part(prefix + "eb, boventoon", "sologitaar", AKK, "~ 3 | 3 ~ | ~ 3 | 3 ~", {"acts": act, "tide": EB, "velocity": 0.3, "length": 0.97}),
			_part(prefix + "uitloop, gitaar", "sologitaar", TOON, "5 _ 2 _ | 1", {"acts": act, "phrases": ["uitloop"], "velocity": 0.4}),
			_part(prefix + "aanloop, gitaar", "sologitaar", TOON, "~ 4 _ 6 | 5 _ 2 5", {"acts": act, "phrases": ["aanloop"], "velocity": 0.42}),
			_part(prefix + "aanloop, trom", "tom", SLAG, "x ~ ~ ~ | x _ o o x _ x x", {"acts": act, "phrases": ["aanloop"], "note": 43, "velocity": 0.38}),
		])
		# These samples already contain a fifth. Use the root even when
		# the bass follows the inversion under the choir.
		for side: String in ["links", "rechts"]:
			parts.append(_part(prefix + "scheurgitaar " + side, "scheurgitaar_" + side, AKK,
				[["r ~ r ~", "r r r r", "r _ r r r _ r r"], [0.56, 0.82]],
				{"acts": act, "tide": VLOED, "axis": WAAN, "octave": 2, "from": 0.43 if side == "links" else 0.46,
				"fade": 0.21, "velocity": 0.25, "velocity_rise": 0.29, "length": 0.94, "loose": 4.0}))
			if i == 1:
				parts.append(_part("II hakgitaar " + side, "hakgitaar_" + side, AKK, "r! ~ r r r! ~ r r",
					{"acts": act, "tide": VLOED, "axis": DRUK, "octave": 2, "from": 0.45, "fade": 0.38, "velocity": 0.24, "velocity_rise": 0.23, "length": 0.54, "loose": 3.0}))
			else:
				parts.append(_part("III hakgitaar " + side, "hakgitaar_" + side, AKK,
					[["r! ~ r r r! ~ r r", "r! ~ ~ r r ~ r r r! ~ ~ r r ~ r r", "r! r r r r! ~ r r r! r r r r! r ~ r"], [0.75, 0.88]],
					{"acts": act, "tide": VLOED, "axis": WAAN, "octave": 2, "from": 0.55, "fade": 0.16, "velocity": 0.29, "velocity_rise": 0.27, "length": 0.65, "loose": 3.0}))

	parts.append_array([
		# Pick out the soprano an octave higher. The final turn answers
		# the one in the choir.
		_part("III gitaar, tremolo", "sologitaar", TOON,
			"1*4 1*4 1*4 #7-*4 | 1*4 2*4 3*4 3*4 | 3*4 5*4 4*4 3*4 | 3*4 2*4 3 _",
			{"acts": [3], "phrases": ["pavane"], "transpose": 12, "axis": WAAN, "from": 0.74, "fade": 0.2, "velocity": 0.31, "velocity_rise": 0.14, "length": 0.82}),
		_part("III gitaar, omspeling", "sologitaar", TOON,
			"3*4 3*4 2*4 2*4 | 1*4 1*4 #7-*4 #7-*4 | 5-*4 [#6- 7- 1 2] 3*4 1*4 | 1 #7- 1 _",
			{"acts": [3], "phrases": ["antwoord"], "transpose": 12, "axis": WAAN, "from": 0.71, "fade": 0.21, "velocity": 0.35, "length": 0.85}),
		_part("III bekken", "bekken", SLAG, "X ~ ~ ~ | ~ | ~ | ~ ~ x ~", {"acts": [3], "tide": VLOED, "axis": WAAN, "from": 0.68, "fade": 0.2, "velocity": 0.55}),
		_part("III china", "china", SLAG, "~ | ~ ~ ~ x | ~ | x ~ ~ x", {"acts": [3], "tide": VLOED, "axis": WAAN, "from": 0.85, "fade": 0.14, "velocity": 0.51}),
		_part("III uitloop, bas", "basgitaar", AKK, "r r | r ~", {"acts": [3], "phrases": ["uitloop"], "octave": 1, "velocity": 0.57}),
		_part("III aanloop, bas", "basgitaar", AKK, "r r | r _ r r r _ r r", {"acts": [3], "phrases": ["aanloop"], "octave": 1, "velocity": 0.49}),
		_part("III aanloop, slag", "bastrom", SLAG, "~ ~ x ~ | X _ x x X x x x", {"acts": [3], "phrases": ["aanloop"], "velocity": 0.5}),
	])

	stuk.ending_won = _zin("gewonnen", 4, "bIII _ IV i | Vsus4 V I _ | I | I5", {"zang": "5- _ [#6- 7-] 1 | 1 #7- 1 _ | 5 | 1"})
	stuk.ending_lost = _zin("verloren", 4, "iv7 | Vsus4 V | i | i5", {"zang": "3 _ 1 _ | 1 #7- | 1 | 5-"})
	var both := ["gewonnen", "verloren"]
	parts.append_array([
		_part("slot, voorzang", "koor", TOON, &"zang", {"phrases": both, "velocity": 0.78, "length": 1.0}),
		_part("slot, onderstemmen", "koor", VLAK, "x _ x x | x x x _ | x | x", {"phrases": both, "octave": 3, "chord_notes": 2, "velocity": 0.53, "length": 1.0}),
		_part("slot, bas", "basgitaar", AKK, "r _ r r | r r r _ | r ~ | ~", {"phrases": both, "octave": 1, "axis": WAAN, "from": 0.32, "fade": 0.2, "velocity": 0.52}),
		_part("slot, gitaar", "sologitaar", AKK, "3 _ 3 3 | 3 _ 3 _ | 3 | ~", {"phrases": both, "axis": WAAN, "from": 0.19, "fade": 0.22, "velocity": 0.46}),
		_part("slot, laatste slag", "bekken", SLAG, "x ~ ~ ~ | ~ | x ~ ~ ~ | ~", {"phrases": both, "axis": WAAN, "from": 0.63, "fade": 0.2, "velocity": 0.48}),
		_part("gewonnen, cister", "cister", AKK, "1 3 4 3 | 2 3 4 _ | 1 3 5 6 | 3 ~", {"phrases": ["gewonnen"], "octave": 3, "velocity": 0.55, "length": 1.45}),
		_part("verloren, trom", "tom", SLAG, "x _ o o x _ o o | x ~ x ~ | x ~ ~ ~ | ~", {"phrases": ["verloren"], "note": 43, "velocity": 0.34}),
	])
	stuk.parts = _typed_parts(parts)
	stuk.controls = _typed_controls([
		_ctl("", "delay_beats", WAAN, 0.0, 1.0, 0.75, 0.75),
		_ctl("", "reverb_mix", WAAN, 0.12, 0.95, 0.43, 0.21),
		_ctl("koor", "attack", WAAN, 0.0, 0.9, 0.18, 0.055),
		_ctl("koor", "release", WAAN, 0.0, 0.9, 0.42, 0.14),
		_ctl("koor", "gain", WAAN, 0.3, 0.95, 0.75, 0.98),
		_ctl("cister", "delay", WAAN, 0.11, 0.36, 0.24, 0.5),
		_ctl("sologitaar", "gain", WAAN, 0.19, 0.79, 0.32, 0.78),
		_ctl("sologitaar", "delay", WAAN, 0.4, 0.89, 0.55, 0.14),
		_ctl("sologitaar", "attack", WAAN, 0.3, 0.72, 0.23, 0.003),
		_ctl("sologitaar", "cutoff", WAAN, 0.21, 0.84, 0.52, 0.96),
		_ctl("sologitaar", "release", WAAN, 0.4, 0.77, 0.46, 0.06),
		_ctl("basgitaar", "drive", WAAN, 0.4, 0.93, 0.1, 0.64),
		# Even under full pressure, let the tom lead into the muted riff.
		_ctl("hakgitaar_links", "gain", WAAN, 0.39, 0.52, 0.12, 0.9),
		_ctl("hakgitaar_rechts", "gain", WAAN, 0.39, 0.52, 0.12, 0.9),
		_ctl("", "reverb_mix", RUST, 0.5, 1.0, 0.35, 0.49, [], 1.0, EB),
		_ctl("sologitaar", "delay", RUST, 0.5, 1.0, 0.35, 0.55, [], 1.0, EB),
	])
	stuk.stingers = _typed_stingers([
		_steek("vloed", "tom", SLAG, "x _ o o", {"note": 43, "velocity": 0.5}),
		_steek("eb", "cister", AKK, "3 2 1 ~", {"octave": 3, "velocity": 0.45, "length": 2.0}),
		_steek("golf_klaar", "cister", AKK, "[1 3] 4 ~ ~", {"octave": 3, "velocity": 0.53, "length": 2.0}),
		_steek("foutloos", "cister", AKK, "[1 3 4] [6 5] 6 ~", {"octave": 3, "velocity": 0.6, "length": 2.0}),
		_steek("lek", "tom", AKK, "3 1 ~ ~", {"octave": 2, "velocity": 0.65}),
		_steek("niveau", "cister", AKK, "[1 2 3] 4 ~ ~", {"velocity": 0.58, "length": 2.0}),
		_steek("bouw", "cister", AKK, "<1 3 2 4 3 5> ~ ~ ~", {"velocity": 0.52, "length": 2.0}),
		_steek("sloop", "cister", AKK, "[3 2] 1 ~ ~", {"octave": 3, "velocity": 0.5}),
		_steek("oogst", "cister", AKK, "<1 2 3 4 3 2> ~ ~ ~", {"velocity": 0.4, "length": 2.0}),
		_steek("kanjer", "buisklokken", AKK, "[1 3] 4 ~ ~", {"octave": 4, "velocity": 0.6, "length": 3.0}),
		_steek("nest", "tom", SLAG, "[x x] x ~ ~", {"note": 43, "velocity": 0.6}),
		_steek("nest", "buisklokken", AKK, "~ r ~ ~", {"octave": 3, "velocity": 0.65, "length": 3.0}),
	])
	return stuk
