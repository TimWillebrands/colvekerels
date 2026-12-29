extends RefCounted
## A mouth: turns the syllables of a text into notes, filters and hits on the
## orchestra. babbel.gd has as many as may talk at once.
##
## A vowel is two notes of the same instrument at the same pitch, each through
## its own low-pass filter that rings where it closes. The one is the throat,
## the other the front of the mouth: the two hollows by which an ear tells an
## aa from an ie. The note goes on under a phrase; what makes syllables of it is
## how loud it is and where the two filters stand, set anew at every step of
## the clock of speech. A plucked instrument is struck again for every vowel.

const Orkest = preload("res://modules/muziek/orkest.gd")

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
const TREMBLE_PITCH := 0.55
const TREMBLE_LOUD := 0.3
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
var _struck := -1        # the syllable a plucked note was struck for
var _sounding := false
var _note := 48.0        # the key the note is held by; the glide is a shift from it
var _nyquist := 0.0
var _plucked := false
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
	_struck = -1
	_note = roundf(stem.pitch)


## Lets go of the note and of the text.
func stop() -> void:
	_silence()
	praat = null
	_rows = []


func close() -> void:
	stop()
	for guest: StringName in [_part("keel"), _part("mond")] + _hands:
		_orkest.dismiss(guest)
	_hands.clear()
	stem = null


## The numbers of a voice may change in the inspector while the game runs.
func _dress(next: Stem) -> void:
	close()
	stem = next
	_said.clear()
	_plucked = stem.klank != null and stem.klank.sample_mode != Klank.Wijze.LUS and not stem.klank.samples.is_empty()
	_orkest.hire(_part("keel"), stem.klank)
	_orkest.hire(_part("mond"), stem.front_klank if stem.front_klank != null else stem.klank)
	for part: StringName in [_part("keel"), _part("mond")]:
		_orkest.set_guest(part, &"attack", stem.attack)
		_orkest.set_guest(part, &"release", stem.release)
		_orkest.set_guest(part, &"decay", 0.0)
		_orkest.set_guest(part, &"sustain", 1.0)
		_orkest.set_guest(part, &"gain", 0.0)
		_orkest.set_guest(part, &"voices", 4)
		_orkest.set_guest(part, &"delay", 0.0)
		_orkest.set_guest(part, &"distortion", 1.0)
		_give_reed(part, stem.front_klank if part == _part("mond") and stem.front_klank != null else stem.klank)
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
	if klank.samples.is_empty():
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
	var vowel := clampf((into - before) / maxf(length - before - after, 0.001), 0.0, 1.0)
	var voiced := 1.0
	var nose := 0.0
	var open := lerpf(row["open"], row["to_open"], smoothstep(0.25, 0.85, vowel))
	var front := lerpf(row["front"], row["to_front"], smoothstep(0.25, 0.85, vowel))
	if into < before:
		voiced = VOICED[onset]
		nose = 1.0 if onset == Klasse.NEUS else 0.0
		open *= 0.35
	elif into > length - after:
		voiced = VOICED[coda] * 0.8
		nose = 1.0 if coda == Klasse.NEUS else 0.0
		open *= 0.35
	else:
		# The mouth opens and closes over the vowel; tied syllables less.
		var gemoed := _gemoed(row)
		var tied := gemoed.legato if gemoed != null else 0.4
		voiced = lerpf(1.0, 0.55, vowel * vowel * (1.0 - tied))
		if coda == Klasse.GEEN and (length - into) < 0.02 and tied < 0.7:
			voiced *= lerpf(0.25, 1.0, tied)
	if voiced > 0.0 and (not _sounding or (_plucked and _struck != _row and into >= before)):
		_strike(row, into, length)
	_sing(row, into / length, open, front, voiced, nose, at)


## After a syllable: a short gap closes the mouth, a long one ends the note.
func _between(at: float) -> void:
	if not _sounding:
		return
	var next := float(_rows[_row + 1]["at"]) if _row + 1 < _rows.size() else INF
	if next - at > BREATH or _plucked:
		_silence()
	else:
		_tell("keel", &"gain", 0.0)
		_tell("mond", &"gain", 0.0)


func _strike(row: Dictionary, into: float, length: float) -> void:
	_silence()
	_sounding = true
	_struck = _row
	if not _plucked:
		# From nothing: a note begins as loud as its instrument stands.
		_tell("keel", &"gain", 0.0)
		_tell("mond", &"gain", 0.0)
	_bend(_pitch(row, into / length))
	_orkest.note_on(_part("keel"), _note, 1.0)
	_orkest.note_on(_part("mond"), _note, 1.0)


func _silence() -> void:
	if _sounding:
		_orkest.note_off(_part("keel"), _note)
		_orkest.note_off(_part("mond"), _note)
	_sounding = false


func _pitch(row: Dictionary, share: float) -> float:
	if share < 0.5:
		return lerpf(row["from"], row["middle"], smoothstep(0.0, 0.5, share))
	return lerpf(row["middle"], row["to"], smoothstep(0.5, 1.0, share))


func _bend(midi: float) -> void:
	for part: String in ["keel", "mond"]:
		_tell(part, &"tune", (midi - _note) / 12.0)


func _sing(row: Dictionary, share: float, open: float, front: float, voiced: float, nose: float, at: float) -> void:
	var gemoed := _gemoed(row)
	var shout := 1.0 if float(row["stress"]) >= 3.0 else 0.0
	var bright := (gemoed.bright if gemoed != null else 0.0) + 0.35 * shout
	var rough := gemoed.rough if gemoed != null else 0.0
	var tremble := float(row["shake"]) * sin(TAU * TREMBLE * at)
	var midi := _pitch(row, share) + tremble * TREMBLE_PITCH
	_bend(midi)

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
	_tell("keel", &"cutoff", lerpf(1.0, _cutoff(throat * far), stem.mouth))
	_tell("mond", &"cutoff", lerpf(1.0, _cutoff(fore * far), stem.mouth))
	var ring := lerpf(0.5, stem.ring, stem.mouth) * lerpf(1.0, 0.75, maxf(nose, dull))
	_tell("keel", &"resonance", ring * 0.92)
	_tell("mond", &"resonance", ring)
	_tell("keel", &"tone", clampf(lerpf(-0.3, 0.7, open) + 0.3 * bright - 0.5 * dull, -1.0, 1.0))
	_tell("mond", &"tone", clampf(lerpf(-0.3, 1.0, front) + 0.35 * bright - 0.8 * dull, -1.0, 1.0))
	for part: String in ["keel", "mond"]:
		_tell(part, &"drive", clampf(stem.push + 0.4 * rough + 0.1 * shout, 0.0, 1.0))
		_tell(part, &"pan", pan)
		_tell(part, &"reverb", clampf(stem.reverb + 0.4 * dull, 0.0, 2.0))

	# From here loudness is amplitude; the engine squares what it is given.
	var loud := voiced * pow(clampf(row["loud"], 0.0, 1.0), 1.2) * near * (1.0 + 0.25 * shout)
	loud *= 1.0 - TREMBLE_LOUD * absf(tremble)
	var level := stem.gain * stem.gain
	_tell("keel", &"gain", sqrt(clampf(loud * level * lerpf(1.0, 0.5, front * (1.0 - open)), 0.0, 1.0)))
	var fore_loud := stem.front_gain * lerpf(0.5, 1.6, front) * (1.0 - 0.8 * nose)
	_tell("mond", &"gain", sqrt(clampf(loud * level * fore_loud, 0.0, 1.0)))


func _hit(klasse: int, row: Dictionary, share := 1.0) -> void:
	if not HITS.has(klasse):
		return
	var klank := _hitter(klasse)
	var hand := _part("hand%d" % klasse)
	if klank == null or not _hands.has(hand):
		return
	var midi: float = klank.home_note() + HITS[klasse][0] + stem.consonant_pitch
	_orkest.set_guest(hand, &"pan", pan)
	_orkest.set_guest(hand, &"tone", -0.5 * dull)
	# The velocity is squared too.
	var loud: float = HITS[klasse][1] * share * stem.consonants * lerpf(0.55, 1.0, row["loud"]) * near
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
