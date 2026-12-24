extends RefCounted
## Keys, scales and chords: from what a track writes ("G", "harmonisch",
## "V7^1", degree 5) to MIDI notes. Middle C is 60 and octave 4 runs from it
## up to the B above.
##
## A chord is written as a Roman numeral counted in the major scale of the
## key, whatever the scale of the music is:
##   I  V  IV        major triads on those degrees;  i  iv  vi   minor ones
##   bVI  #iv        the degree lowered or raised a semitone
##   vii°  III+      diminished (° or o), augmented
##   V7  ii7  IM7    with a seventh: a small one, or the large one with M7
##   vii°7  iiø7     fully and half diminished (ø or h)
##   I6  V9          an added sixth; a seventh and a ninth (the ninth lies
##                   between root and third, so the tones stay in rising order)
##   Isus4  Isus2    the third replaced;  i5  a bare fifth, no third
##   V7^1            that chord tone in the bass (^1 the third, ^2 the fifth)
##   V7/V            the chord as it stands in the key of that degree

const SCALES := {
	"majeur": [0, 2, 4, 5, 7, 9, 11],
	"mineur": [0, 2, 3, 5, 7, 8, 10],
	"harmonisch": [0, 2, 3, 5, 7, 8, 11],
	"melodisch": [0, 2, 3, 5, 7, 9, 11],
	"dorisch": [0, 2, 3, 5, 7, 9, 10],
	"frygisch": [0, 1, 3, 5, 7, 8, 10],
	"lydisch": [0, 2, 4, 6, 7, 9, 11],
	"mixolydisch": [0, 2, 4, 5, 7, 9, 10],
	"zigeuner": [0, 2, 3, 6, 7, 8, 11],
	"frygisch_dominant": [0, 1, 4, 5, 7, 8, 10],
}
const MAJOR := [0, 2, 4, 5, 7, 9, 11]
const NOTE_NAMES := ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
const NUMERALS := {"i": 0, "ii": 1, "iii": 2, "iv": 3, "v": 4, "vi": 5, "vii": 6}

static var _chords: Dictionary = {}  # "symbol@key" -> chord
static var _problems: Dictionary = {}  # symbol -> what is wrong with it


## The pitch class (0..11) of a key written as C, F#, Bb. C when it is unreadable.
static func key(text: String) -> int:
	var name := text.strip_edges()
	if name == "":
		return 0
	var pc := {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}.get(name[0].to_upper(), 0) as int
	for i in range(1, name.length()):
		if name[i] == "#":
			pc += 1
		elif name[i] == "b":
			pc -= 1
	return posmod(pc, 12)


static func scale(name: String) -> Array:
	return SCALES.get(name, MAJOR)


static func note_name(midi: int) -> String:
	return "%s%d" % [NOTE_NAMES[posmod(midi, 12)], int(floor(midi / 12.0)) - 1]


## Degree 1 is the key note in `octave`; 8 is the one above it, 0 the note
## below it. `alter` is in semitones.
static func degree(key_pc: int, steps: Array, number: int, octave: int, alter: int = 0) -> int:
	var count := steps.size()
	var index := number - 1
	var turns := int(floor(float(index) / count))
	return 12 * (octave + 1) + key_pc + int(steps[posmod(index, count)]) + 12 * turns + alter


## A chord: {"symbol", "root" (pitch class), "tones" (semitones above the
## root, rising), "bass" (which tone is lowest)}. An unreadable symbol gives
## the triad on the key note and is remembered in problem_in().
static func chord(symbol: String, key_pc: int) -> Dictionary:
	var cache_key := "%s@%d" % [symbol, key_pc]
	var found: Variant = _chords.get(cache_key)
	if found != null:
		return found
	var made := _read(symbol, key_pc)
	_chords[cache_key] = made
	return made


## "" when the symbol is a chord, otherwise what is wrong with it.
static func problem_in(symbol: String) -> String:
	chord(symbol, 0)
	return str(_problems.get(symbol, ""))


## Chord tone `number` counted from the bass note upward: 1 is the bass note
## in `octave`, 2 the next tone above it, and so on through the octaves; 0
## and below go down.
static func chord_tone(of: Dictionary, number: int, octave: int) -> int:
	var tones: Array = of["tones"]
	var count := tones.size()
	var lowest := int(of["bass"])
	var bass_pc := posmod(int(of["root"]) + int(tones[lowest]), 12)
	var index := number - 1
	var turns := int(floor(float(index) / count))
	var above := posmod(int(tones[posmod(lowest + posmod(index, count), count)]) - int(tones[lowest]), 12)
	return 12 * (octave + 1) + bass_pc + above + 12 * turns


## The root of the chord in `octave`, whatever tone is in the bass.
static func chord_root(of: Dictionary, octave: int) -> int:
	return 12 * (octave + 1) + int(of["root"])


## The chord as `count` notes close around `centre`: every tone where it lies
## nearest to it, so one chord leads into the next with small steps. More
## notes than the chord has go on with its tones outward, above and below
## in turn.
static func voicing(of: Dictionary, centre: int, count: int) -> Array:
	var tones: Array = of["tones"]
	var root := int(of["root"])
	var classes := {}
	var out: Array = []
	for i in tones.size():
		classes[posmod(root + int(tones[i]), 12)] = true
		if i < count:
			out.append(_nearest(posmod(root + int(tones[i]), 12), centre))
	out.sort()
	var above := true
	while out.size() < count:
		var note := int(out[-1]) + 1 if above else int(out[0]) - 1
		while not classes.has(posmod(note, 12)):
			note += 1 if above else -1
		if above:
			out.append(note)
		else:
			out.push_front(note)
		above = not above
	return out


static func _nearest(pc: int, centre: int) -> int:
	var note := centre - posmod(centre - pc, 12)
	return note + 12 if centre - note > 6 else note


static func _read(symbol: String, key_pc: int) -> Dictionary:
	var text := symbol.strip_edges()
	var target := ""
	var slash := text.find("/")
	if slash >= 0:
		target = text.substr(slash + 1)
		text = text.substr(0, slash)
	var bass := 0
	var hat := text.find("^")
	if hat >= 0:
		bass = int(text.substr(hat + 1))
		text = text.substr(0, hat)
	var read := _numeral(text)
	if read.is_empty():
		_problems[symbol] = "no chord: '%s'" % symbol
		return {"symbol": symbol, "root": key_pc, "tones": [0, 4, 7], "bass": 0}
	var root := key_pc + int(read["offset"])
	if target != "":
		var of := _numeral(target)
		if of.is_empty():
			_problems[symbol] = "no degree after the slash: '%s'" % symbol
		else:
			root += int(of["offset"])
	var tones: Array = _tones(bool(read["minor"]), str(read["rest"]))
	if tones.is_empty():
		_problems[symbol] = "unknown chord kind '%s' in '%s'" % [read["rest"], symbol]
		tones = [0, 3, 7] if read["minor"] else [0, 4, 7]
	if bass < 0 or bass >= tones.size():
		_problems[symbol] = "no tone %d to put in the bass of '%s'" % [bass, symbol]
		bass = 0
	return {"symbol": symbol, "root": posmod(root, 12), "tones": tones, "bass": bass}


## {"offset" (semitones above the key note), "minor", "rest" (what follows
## the numeral)}, or {} when the text does not start with a numeral.
static func _numeral(text: String) -> Dictionary:
	var at := 0
	var alter := 0
	while at < text.length() and text[at] in "b#":
		# A b before a numeral lowers it; inside "vii" there is none, so this is safe.
		alter += 1 if text[at] == "#" else -1
		at += 1
	var end := at
	while end < text.length() and text[end] in "ivIV":
		end += 1
	var letters := text.substr(at, end - at)
	if not NUMERALS.has(letters.to_lower()):
		return {}
	var minor := letters == letters.to_lower()
	return {"offset": int(MAJOR[NUMERALS[letters.to_lower()]]) + alter, "minor": minor, "rest": text.substr(end)}


static func _tones(minor: bool, kind: String) -> Array:
	var third := 3 if minor else 4
	match kind:
		"":
			return [0, third, 7]
		"°", "o":
			return [0, 3, 6]
		"+":
			return [0, 4, 8]
		"7":
			return [0, third, 7, 10]
		"M7":
			return [0, third, 7, 11]
		"°7", "o7":
			return [0, 3, 6, 9]
		"ø7", "h7":
			return [0, 3, 6, 10]
		"6":
			return [0, third, 7, 9]
		"9":
			return [0, 2, third, 7, 10]
		"sus4":
			return [0, 5, 7]
		"sus2":
			return [0, 2, 7]
		"5":
			return [0, 7]
	return []
