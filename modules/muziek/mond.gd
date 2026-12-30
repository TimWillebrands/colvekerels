extends RefCounted
## A mouth: turns the syllables of a text into notes, filters and hits on the
## orchestra. babbel.gd has as many as may talk at once.
##
## The instrument and two resonant copies share one note and one breath.
## Only the copies get the reed and the rasp. The throat and the front of the
## mouth move independently, so that aa can turn into ie over a held note.

const Orkest = preload("res://modules/muziek/orkest.gd")
const VOWEL: Array[String] = ["klank", "keel", "mond"]

## Classes of consonants, as slarp/babbel names them by number.
enum Klasse { GEEN, HARD, ZACHT, SIS, SCHRAAP, NEUS, VLOEIEND, ADEM }

## Seconds a consonant takes before or after its vowel.
const LONG: Array[float] = [0.0, 0.045, 0.04, 0.075, 0.075, 0.075, 0.06, 0.055]
## At most this share of the syllable, so that a vowel is left.
const MOST := 0.35
## How loud the voice itself is during one.
const VOICED: Array[float] = [1.0, 0.0, 0.18, 0.06, 0.05, 0.4, 0.6, 0.12]
## The hollows in hertz: the throat of a closed and of an open mouth, the front
## of a dark and of a bright vowel with the mouth closed and open.
const THROAT := [290.0, 780.0]
const FRONT_CLOSED := [720.0, 2350.0]
const FRONT_OPEN := [1080.0, 1750.0]
## A nose has one low hollow and hardly a front.
const NOSE := [250.0, 900.0]
## The lowest frequency of the engine's filter, and the highest at a mix rate
## of one hertz.
const FILTER_LOW := 20.0
const FILTER_HIGH := 0.49
## A tremble: turns a second, semitones up and down and how much of the loudness.
const TREMBLE := 6.2
const TREMBLE_PITCH := 0.85
const TREMBLE_LOUD := 0.42
## Faster, uneven pulses in a growl, still below half the speech clock rate.
const GROWL := 29.0
## Silence longer than this ends the note; shorter only closes the mouth.
const BREATH := 0.09
## Hits: midi against the instrument's home note, velocity, cutoff, resonance.
const HITS := {
	Klasse.HARD: [0.0, 0.55, 0.9, 0.5],
	Klasse.ZACHT: [7.0, 0.75, 0.9, 0.5],
	Klasse.SIS: [0.0, 0.62, 0.97, 0.5],
	Klasse.SCHRAAP: [-9.0, 0.85, 0.63, 0.72],
	Klasse.ADEM: [-7.0, 0.42, 0.66, 0.5],
}

var stem: Stem
var praat: Praat
## Where and how the talker is heard, kept by babbel.gd: loudness 0..1,
## -1..1 from left to right, and how much the distance dulls it.
var near := 1.0
var pan := 0.0
var dull := 0.0

var _orkest: Orkest
var _name := ""
var _rows: Array[Dictionary] = []
var _gemoederen: Array[Gemoed] = []
var _row := 0
var _hit_row := -1       # the syllable whose onset has been struck
var _coda_row := -1
var _struck := -1        # the syllable that began the held note, -1 in silence
var _note := 48.0        # the key the note is held by; the glide is a shift from it
var _nyquist := 0.0
var _plucked := false
var _source_level := 1.0
var _hands: Array[StringName] = []   # the guests of the consonants
var _said: Dictionary = {}   # guest.property -> the value it stands at


func _init(orkest: Orkest, called: String) -> void:
	_orkest = orkest
	_name = called
	_nyquist = FILTER_HIGH * AudioServer.get_mix_rate()


## Takes a text to say. The instruments stay when the same voice talks on.
func take(next: Praat, gemoederen: Array[Gemoed]) -> void:
	stop()
	if stem != next.voice:
		_dress(next.voice)
	praat = next
	_rows = next.rows
	_gemoederen = gemoederen
	_row = 0
	_hit_row = -1
	_coda_row = -1


## Lets go of the note and of the text.
func stop() -> void:
	_silence()
	praat = null
	_rows = []
	_gemoederen = []


func close() -> void:
	stop()
	for part in VOWEL:
		_orkest.dismiss(_part(part))
	for guest in _hands:
		_orkest.dismiss(guest)
	_hands.clear()
	stem = null


func _dress(next: Stem) -> void:
	close()
	stem = next
	_said.clear()
	_plucked = stem.klank != null and stem.klank.sample_mode != Klank.Wijze.LUS and stem.klank.sampled()
	# Match the bank (loops at -20 dB RMS, hits at -3 dB peak, see
	# maak_klanken.py) to an oscillator before blending with the mouth.
	_source_level = 1.0
	if stem.klank != null and stem.klank.sampled():
		_source_level = 1.0 / lerpf(0.32 if _plucked else 0.14, 1.0, stem.klank.osc_mix)
	for part in VOWEL:
		var klank := stem.front_klank if part == "mond" and stem.front_klank != null else stem.klank
		var guest := _part(part)
		if not _orkest.hire(guest, klank):
			continue
		_orkest.set_guest(guest, &"attack", stem.attack)
		_orkest.set_guest(guest, &"release", stem.release)
		_orkest.set_guest(guest, &"gain", 0.0)
		_orkest.set_guest(guest, &"voices", 4)
		_orkest.set_guest(guest, &"delay", 0.0)
		_orkest.set_guest(guest, &"pump", 0.0)
		if klank.sample_mode == Klank.Wijze.EENMAAL:
			_orkest.set_guest(guest, &"sample_mode", Klank.Wijze.AANGEHOUDEN)
		if part != "klank":
			_orkest.set_guest(guest, &"decay", 0.0)
			_orkest.set_guest(guest, &"sustain", 1.0)
			_orkest.set_guest(guest, &"distortion", 1.0)
			_give_reed(guest, klank)
	for klasse: int in HITS:
		var klank := _hitter(klasse)
		if klank == null or stem.consonants <= 0.0:
			continue
		var hand := _part("hand%d" % klasse)
		_hands.append(hand)
		_orkest.hire(hand, klank)
		_orkest.set_guest(hand, &"cutoff", HITS[klasse][2])
		_orkest.set_guest(hand, &"resonance", HITS[klasse][3])
		_orkest.set_guest(hand, &"voices", 2)
		_orkest.set_guest(hand, &"sample_mode", Klank.Wijze.EENMAAL)


func _give_reed(part: StringName, klank: Klank) -> void:
	if klank == null or stem.reed <= 0.0:
		return
	if not klank.sampled():
		_orkest.set_guest(part, &"osc_shape", lerpf(klank.osc_shape, 1.0, stem.reed))
	else:
		_orkest.set_guest(part, &"osc_shape", 1.0)
		_orkest.set_guest(part, &"osc_mix", maxf(klank.osc_mix, stem.reed))


func _part(which: String) -> StringName:
	return StringName("%s/%s" % [_name, which])


func _hitter(klasse: int) -> Klank:
	match klasse:
		Klasse.HARD:
			return stem.hard
		Klasse.ZACHT:
			return stem.soft
	return stem.hiss


# --- a step of the clock -----------------------------------------------------

## Sets everything as it stands `at` seconds into the text.
func step(at: float) -> void:
	if praat == null or stem == null:
		return
	while _row + 1 < _rows.size() and float(_rows[_row + 1]["at"]) <= at:
		_row += 1
	if _rows.is_empty():
		return
	var row := _rows[_row]
	var into := at - float(row["at"])
	var length := float(row["seconds"])
	if into < 0.0:
		return
	if into >= length:
		_between(at)
		return
	var onset := int(row["onset"])
	var coda := int(row["coda"])
	var before := minf(LONG[onset], MOST * length)
	var after := minf(LONG[coda], MOST * length)
	if _hit_row != _row:
		_hit_row = _row
		_hit(onset, row)
	if coda != Klasse.GEEN and _coda_row != _row and into >= length - after:
		_coda_row = _row
		_hit(coda, row, 0.7)
	if _plucked and _struck != _row:
		_silence()
		if into < before:
			return
	var duration := length - before - after
	var vowel := clampf((into - before) / duration, 0.0, 1.0)
	# Blend into the vowel across the consonant boundary. Even the shortest
	# syllable gets its full vowel, and a stop closes the voice completely.
	var edge := minf(0.022, duration * 0.4)
	var closing := vowel > 0.5
	var consonant := coda if closing else onset
	var left := length - after - into if closing else into - before
	var closure := 0.0 if consonant == Klasse.GEEN else 1.0 - smoothstep(-edge, edge, left)
	var release := 1.0 - smoothstep(0.0, edge, length - into) if coda == Klasse.GEEN else 0.0
	var strike := _struck < 0
	if strike:
		if consonant == Klasse.HARD and closure == 1.0:
			return
		# Choose the bank sample for this register and keep its key through the glide.
		_note = roundf(row["middle"])
		_struck = _row
	_sing(row, at, vowel, consonant, closure, release)
	if strike:
		for part in VOWEL:
			_orkest.note_on(_part(part), _note, 1.0)


## After a syllable: a short gap closes the mouth, a long one ends the note.
func _between(at: float) -> void:
	if _struck < 0:
		return
	var next := float(_rows[_row + 1]["at"]) if _row + 1 < _rows.size() else INF
	if next - at > BREATH or _plucked:
		_silence()
	else:
		for part in VOWEL:
			_tell(part, &"gain", 0.0)


func _silence() -> void:
	if _struck >= 0:
		for part in VOWEL:
			_orkest.note_off(_part(part), _note)
		_struck = -1


func _pitch(row: Dictionary, share: float) -> float:
	if share < 0.5:
		return lerpf(row["from"], row["middle"], smoothstep(0.0, 0.5, share))
	return lerpf(row["middle"], row["to"], smoothstep(0.5, 1.0, share))


func _sing(row: Dictionary, at: float, vowel: float, consonant: int, closure: float, release: float) -> void:
	var mood := _gemoed(row)
	var tied := mood.legato if mood != null else 0.4
	var nose := closure if consonant == Klasse.NEUS else 0.0
	var bite := (1.0 - tied) * (1.0 - smoothstep(0.0, 0.38, vowel))
	var voiced := lerpf(1.0, VOICED[consonant], closure)
	voiced *= 1.0 - (1.0 - tied) * smoothstep(0.42, 1.0, vowel) * 0.65
	voiced *= lerpf(1.0, 0.2 + 0.65 * tied, release)
	var glide := smoothstep(0.18, 0.82, vowel)
	var open := lerpf(row["open"], row["to_open"], glide) * (1.0 - 0.65 * closure)
	var front := lerpf(row["front"], row["to_front"], glide)
	var shake := float(row["shake"])
	var tremble := shake * sin(TAU * TREMBLE * at + 0.5 * sin(TAU * 1.7 * at))
	voiced *= 1.0 - TREMBLE_LOUD * 0.5 * (shake - tremble)
	# Land the last pitch before a stop swallows it.
	var midi := _pitch(row, vowel) + tremble * TREMBLE_PITCH
	var shout := 1.0 if float(row["stress"]) >= 3.0 else 0.0
	var bright := (mood.bright if mood != null else 0.0) + 0.35 * shout
	var rough := mood.rough if mood != null else 0.0
	var growl := rough * sin(TAU * GROWL * at + sin(TAU * 4.7 * at))
	midi += 1.6 * growl
	voiced *= 1.0 + 0.5 * growl - 0.12 * rough
	var push := stem.push + rough * (0.25 + 0.35 * bite) + 0.1 * shout
	for part in VOWEL:
		_tell(part, &"tune", (midi - _note) / 12.0)
		_tell(part, &"pan", pan)
		_tell(part, &"reverb", clampf(stem.reverb + 0.4 * dull, 0.0, 2.0))
		if part != "klank":
			_tell(part, &"drive", clampf(push, 0.0, 1.0))

	_filter(midi, open, front, bright, nose)
	# Let the instrument speak first, then lean into the vowel. A nasal
	# closure favours the throat. Keep the two ends of the dial exact.
	var mouth := stem.mouth
	mouth += mouth * (1.0 - mouth) * (0.55 * nose + 0.45 * rough - 0.9 * bite)
	var loud := voiced * pow(float(row["loud"]), 1.2) * near * (1.0 + 0.2 * shout)
	# Ease the piercing top of a high shout without flattening its pitch.
	var level := stem.gain * stem.gain * loud * (1.0 - 0.3 * smoothstep(76.0, 94.0, midi))
	_gain("klank", level * (1.0 - mouth) * _source_level)
	_gain("keel", level * mouth * lerpf(1.0, 0.5, front * (1.0 - open)))
	_gain("mond", level * mouth * stem.front_gain * lerpf(0.5, 1.6, front) * (1.0 - 0.8 * nose))


func _gain(part: String, amplitude: float) -> void:
	_tell(part, &"gain", sqrt(clampf(amplitude, 0.0, 1.0)))


func _filter(midi: float, open: float, front: float, bright: float, nose: float) -> void:
	var size := stem.hollow * (1.0 + 0.16 * bright)
	var throat := lerpf(THROAT[0], THROAT[1], open)
	var fore := lerpf(lerpf(FRONT_CLOSED[0], FRONT_CLOSED[1], front), lerpf(FRONT_OPEN[0], FRONT_OPEN[1], front), open)
	throat = lerpf(throat, NOSE[0], nose) * size
	fore = lerpf(fore, NOSE[1], nose) * size
	# A singer opens the throat until it is above the note.
	var tone := 440.0 * pow(2.0, (midi - 69.0) / 12.0)
	throat = maxf(throat, tone * 1.05)
	fore = maxf(fore, throat * 1.25)
	var far := lerpf(1.0, 0.4, dull)
	if stem.klank != null:
		_tell("klank", &"cutoff", minf(stem.klank.cutoff, lerpf(1.0, _cutoff(1250.0), dull)))
	_tell("keel", &"cutoff", _cutoff(throat * far))
	_tell("mond", &"cutoff", _cutoff(fore * far))
	var ring := stem.ring * lerpf(1.0, 0.75, maxf(nose, dull))
	_tell("keel", &"resonance", ring * 0.92)
	_tell("mond", &"resonance", ring)
	_tell("keel", &"tone", clampf(lerpf(-0.3, 0.7, open) + 0.3 * bright - 0.5 * dull, -1.0, 1.0))
	_tell("mond", &"tone", clampf(lerpf(-0.3, 1.0, front) + 0.35 * bright - 0.8 * dull, -1.0, 1.0))


func _hit(klasse: int, row: Dictionary, share := 1.0) -> void:
	if not HITS.has(klasse):
		return
	var klank := _hitter(klasse)
	var hand := _part("hand%d" % klasse)
	if klank == null or not _hands.has(hand):
		return
	var mood := _gemoed(row)
	var colour := mood.bright if mood != null else 0.0
	var lift := clampf((float(row["middle"]) - stem.pitch) * 0.25, -3.0, 3.0)
	var midi: float = klank.home_note() + HITS[klasse][0] + stem.consonant_pitch + lift + 2.0 * colour
	_orkest.set_guest(hand, &"pan", pan)
	_orkest.set_guest(hand, &"tone", 0.35 * colour - 0.5 * dull)
	# The velocity is squared too.
	var loud: float = HITS[klasse][1] * share * stem.consonants * lerpf(0.28, 1.0, row["loud"]) * near
	# Struck and let go: a hit plays to its end all the same.
	_orkest.note_on(hand, midi, sqrt(clampf(loud, 0.0, 1.0)))
	_orkest.note_off(hand, midi)


func _gemoed(row: Dictionary) -> Gemoed:
	var index := int(row["mood"])
	return _gemoederen[index] if index >= 0 and index < _gemoederen.size() else null


## Where the engine's filter stands for a frequency.
func _cutoff(hertz: float) -> float:
	return clampf(log(maxf(hertz, FILTER_LOW) / FILTER_LOW) / log(_nyquist / FILTER_LOW), 0.0, 1.0)


## Only what changed goes to the engine.
func _tell(part: String, property: StringName, value: float) -> void:
	var key := part + property
	var stood: Variant = _said.get(key)
	if stood != null and absf(float(stood) - value) < 0.0004:
		return
	_said[key] = value
	_orkest.set_guest(_part(part), property, value)
