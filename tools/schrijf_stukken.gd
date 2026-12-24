extends SceneTree
## The two tracks as they were written: text that builds a Stuk and saves it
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


func _init() -> void:
	var known := {"zomeravond": _zomeravond, "dwaallicht": _dwaallicht}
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
	return part


func _ctl(instrument: String, parameter: String, axis: Partij.As, from: float, to: float, low: float, high: float, acts: Array = [], curve: float = 1.0) -> Sturing:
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


## The parts both tracks end with, the stingers both answer the game with.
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
		_part("slot verloren: dreun", "dreun", SLAG, "x ~ ~ ~ | ~ | ~ | ~", {"phrases": ["verloren"], "note": 36, "velocity": 0.7}),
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
		_steek("lek", "ketel", SLAG, "x ~ ~ ~", {"note": 60, "velocity": 0.6}),
		_steek("niveau", "speeldoos", AKK, "[1 2 3 4] 5 ~ ~", {"octave": 5, "velocity": 0.7, "length": 2.0}),
	]


# --- 1. Zomeravond ------------------------------------------------------------

func _zomeravond() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"zomeravond"
	stuk.title = "Zomeravond in het dorp"
	stuk.note = "Een wiegelied uit een speeldoos, in de trant van een romance uit de salon van Belle van Zuylen: fluit, harp, warme strijkers en een neuriënd koor in G groot. In het tweede bedrijf trekt het onweer over in e klein, met klavecimbel, pauken en een uurwerk dat begint mee te tikken. In het derde slaat dat uurwerk op hol: 105 tellen per minuut, stampen, zaagbas en ketelslagen, en daar dwars doorheen komt het speeldoosje terug met het wijsje in mineur."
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
		_part("II dreun", "dreun", SLAG, "x ~ ~ ~ | ~ | ~ | ~", {"acts": [2], "axis": WAAN, "from": 0.3, "note": 36, "velocity": 0.7, "enter_every": 4}),
		_part("II zaagbas: pols", "bas", AKK, [["r ~ ~ ~ r ~ ~ ~", "r ~ r ~ r ~ r ~", "~ r ~ r ~ r ~ r"], [0.7, 0.85]], {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.5, "fade": 0.1, "velocity": 0.7, "length": 0.6, "enter_every": 2}),
		_part("II stamp", "stamp", SLAG, [["x ~ ~ ~ x ~ ~ ~", "x ~ x ~ x ~ x ~"], [0.86]], {"acts": [2], "axis": WAAN, "from": 0.72, "note": 36, "velocity": 0.85, "enter_every": 2}),
		_part("II klap", "klap", SLAG, "~ ~ x ~ ~ ~ x ~", {"acts": [2], "axis": WAAN, "from": 0.8, "velocity": 0.7, "enter_every": 2}),
		_part("II brug: ruis omhoog", "ruis_op", SLAG, "x ~ ~ ~ | ~", {"acts": [2], "phrases": ["brug2"], "velocity": 0.8}),
		_part("II brug: roffel", "klap", SLAG, "~ ~ ~ ~ | x x [x x] [x x x x]", {"acts": [2], "phrases": ["brug2"], "velocity": 0.7}),
		_part("II brug: pauken", "pauken", AKK, "r ~ r ~ | r r [r r] [r r r r]", {"acts": [2], "phrases": ["brug2"], "octave": 2, "velocity": 0.8}),

		# --- III
		_part("III stamp", "stamp", SLAG, [["x ~ ~ ~ x ~ ~ ~", "x ~ x ~ x ~ x ~", "x ~ x ~ x ~ x ~ | x ~ x ~ x ~ x ~ | x ~ x ~ x ~ x ~ | x ~ x ~ x ~ [x x] x"], [0.66, 0.9]], {"acts": [3], "axis": WAAN, "note": 36, "velocity": 0.9, "wander": 0.0}),
		_part("III stamp, hard", "stamp_hard", SLAG, [["x ~ ~ ~ ~ ~ ~ ~", "x ~ ~ ~ x ~ ~ ~"], [0.85]], {"acts": [3], "axis": WAAN, "from": 0.7, "note": 36, "velocity": 0.8, "wander": 0.0, "enter_every": 4}),
		_part("III klap", "klap", SLAG, [["~ ~ x ~ ~ ~ x ~", "~ ~ x ~ ~ ~ x ~ | ~ ~ x ~ ~ ~ x ~ | ~ ~ x ~ ~ ~ x ~ | ~ ~ x ~ ~ x x [x x x x]"], [0.88]], {"acts": [3], "axis": WAAN, "velocity": 0.85}),
		_part("III sis", "sis", SLAG, [["~ x ~ x ~ x ~ x", "o o X o o o X o o o X o o o X o"], [0.8]], {"acts": [3], "axis": WAAN, "velocity": 0.7}),
		_part("III tik: het uurwerk", "tik", SLAG, [["x(7,16)", "x(11,16,2)", "x(11,16,2) | x*16?0.15"], [0.7, 0.9]], {"acts": [3], "axis": WAAN, "velocity": 0.65, "wander": 0.15}),
		_part("III ketel", "ketel", SLAG, [["~ | ~ ~ ~ ~ ~ ~ x ~", "~ ~ ~ x ~ ~ x ~", "x(3,8,1)"], [0.75, 0.92]], {"acts": [3], "axis": WAAN, "from": 0.6, "velocity": 0.7, "enter_every": 2}),
		_part("III zuiger", "zuiger", SLAG, "x(5,16,3)", {"acts": [3], "axis": WAAN, "from": 0.72, "velocity": 0.6, "enter_every": 2}),
		_part("III dreun", "dreun", SLAG, "x ~ ~ ~ | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [3], "note": 36, "velocity": 0.65}),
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
	])
	stuk.stingers = _typed_stingers(_stingers())
	return stuk


# --- 2. Dwaallicht -------------------------------------------------------------

func _dwaallicht() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = &"dwaallicht"
	stuk.title = "Dwaallichten bij het hunebed"
	stuk.note = "Een siciliano in d dorisch voor een vedel boven een dalende chromatische bas, zoals in de fantasieën van Sweelinck, met buisklokken, glas en een orgelpositief: weinig noten, veel galm. In het tweede bedrijf wordt het een dans in zes achtsten die steeds sneller rondgaat. In het derde stampen de stenen mee: dezelfde dans als een schuifelende machine op 105, in een toonladder waar de vedel vals van lijkt te worden, en de klokken luiden er het lied van het begin overheen."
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
		_part("II dreun", "dreun", SLAG, "x ~ ~ ~ ~ ~ | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [2], "axis": WAAN, "from": 0.3, "note": 36, "velocity": 0.7, "enter_every": 8}),
		_part("II zaagbas: pols", "bas", AKK, [["r ~ ~ ~ ~ ~", "r ~ r r ~ r"], [0.75]], {"acts": [2], "axis": WAAN, "octave": 2, "from": 0.5, "fade": 0.1, "velocity": 0.7, "length": 0.6, "enter_every": 2}),
		_part("II stamp", "stamp", SLAG, [["x ~ ~ ~ ~ ~", "x ~ ~ x ~ ~"], [0.86]], {"acts": [2], "axis": WAAN, "from": 0.72, "note": 36, "velocity": 0.85, "enter_every": 2}),
		_part("II klap", "klap", SLAG, "~ ~ ~ x ~ ~", {"acts": [2], "axis": WAAN, "from": 0.8, "velocity": 0.7, "enter_every": 2}),
		_part("II brug: ruis omhoog", "ruis_op", SLAG, "x | ~ | ~ | ~", {"acts": [2], "phrases": ["brug2"], "velocity": 0.8}),
		_part("II brug: roffel", "klap", SLAG, "~ | ~ | x ~ ~ x ~ ~ | x x x x*2 x*2 x*2", {"acts": [2], "phrases": ["brug2"], "velocity": 0.7}),
		_part("II brug: pauken", "pauken", AKK, "r ~ ~ r ~ ~ | r ~ ~ r ~ ~ | r ~ r r ~ r | r*6", {"acts": [2], "phrases": ["brug2"], "octave": 2, "velocity": 0.8}),

		# --- III (twelve to the bar)
		_part("III stamp", "stamp", SLAG, [["x ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~", "x ~ ~ x ~ ~ x ~ ~ x ~ ~", "x ~ ~ x ~ ~ x ~ ~ x ~ ~ | x ~ ~ x ~ ~ x ~ ~ x ~ ~ | x ~ ~ x ~ ~ x ~ ~ x ~ ~ | x ~ ~ x ~ ~ x ~ ~ x ~ x"], [0.66, 0.9]], {"acts": [3], "axis": WAAN, "note": 36, "velocity": 0.9, "wander": 0.0}),
		_part("III stamp, hard", "stamp_hard", SLAG, [["x ~ ~ ~ ~ ~ ~ ~ ~ ~ ~ ~", "x ~ ~ ~ ~ ~ x ~ ~ ~ ~ ~"], [0.85]], {"acts": [3], "axis": WAAN, "from": 0.7, "note": 36, "velocity": 0.8, "wander": 0.0, "enter_every": 4}),
		_part("III klap", "klap", SLAG, [["~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~", "~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~ | ~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~ | ~ ~ ~ x ~ ~ ~ ~ ~ x ~ ~ | ~ ~ ~ x ~ ~ ~ ~ ~ x x x"], [0.88]], {"acts": [3], "axis": WAAN, "velocity": 0.85}),
		_part("III sis: schuifel", "sis", SLAG, [["~ ~ x ~ ~ x ~ ~ x ~ ~ x", "X ~ o X ~ o X ~ o X ~ o"], [0.78]], {"acts": [3], "axis": WAAN, "velocity": 0.7}),
		_part("III tik: het uurwerk", "tik", SLAG, [["x(7,12)", "x(9,12,1)", "x(9,12,1) | x*12?0.15"], [0.7, 0.9]], {"acts": [3], "axis": WAAN, "velocity": 0.65, "wander": 0.15}),
		_part("III ketel", "ketel", SLAG, [["~ | ~ ~ ~ ~ ~ ~ ~ ~ ~ x ~ ~", "~ ~ x ~ ~ ~ ~ ~ x ~ ~ ~", "~ ~ x ~ ~ x ~ ~ x ~ ~ ~"], [0.75, 0.92]], {"acts": [3], "axis": WAAN, "from": 0.6, "velocity": 0.7, "enter_every": 2}),
		_part("III zuiger", "zuiger", SLAG, "x(5,12,2)", {"acts": [3], "axis": WAAN, "from": 0.72, "velocity": 0.6, "enter_every": 2}),
		_part("III dreun", "dreun", SLAG, "x | ~ | ~ | ~ | ~ | ~ | ~ | ~", {"acts": [3], "note": 36, "velocity": 0.65}),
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
	])
	stuk.stingers = _typed_stingers(_stingers())
	return stuk
