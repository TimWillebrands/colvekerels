extends RefCounted
## How music is written down: which line a note stands on, its accidental, the
## signature of a key, the shape of a length. No drawing; see maatblad.gd.

const Harmonie = preload("res://modules/muziek/harmonie.gd")

## Semitones of C D E F G A B above C.
const LETTERS := [0, 2, 4, 5, 7, 9, 11]
## From the key note up to that of the major key with the same signature.
const TO_MAJOR := {
	"majeur": 0, "mineur": 3, "harmonisch": 3, "melodisch": 3, "zigeuner": 3,
	"dorisch": 10, "frygisch": 8, "frygisch_dominant": 8, "lydisch": 7, "mixolydisch": 5,
}
## Sharps (above 0) or flats (below) of the major key on each pitch class.
const FIFTHS := [0, -5, 2, -3, 4, -1, 6, 1, -4, 3, -2, 5]
## The letters in the order a signature takes them, sharps; flats go back.
const SIGNATURE := [3, 0, 4, 1, 5, 2, 6]
## The step of a letter's sign in a treble clef, 0 the bottom line.
const SHARP_STEPS := [8, 5, 9, 6, 3, 7, 4]
const FLAT_STEPS := [4, 7, 3, 6, 2, 5, 1]


## How many sharps (above 0) or flats (below) stand at the clef.
static func signature(key: String, scale: String) -> int:
	return FIFTHS[posmod(Harmonie.key(key) + int(TO_MAJOR.get(scale, 0)), 12)]


## What the signature does to a letter (0 is C): 1 sharp, -1 flat, 0 neither.
static func signed(letter: int, fifths: int) -> int:
	var at := SIGNATURE.find(letter)
	if fifths > 0:
		return 1 if at < fifths else 0
	return -1 if at >= 7 + fifths else 0


## A note as [step, sign]: the step counts letters from C0 (middle C is 28),
## the sign is 1 sharp, 0 natural, -1 flat. `leading` is the pitch class under
## the key note: written as the letter below it, so C sharp in D, never D flat.
static func spell(midi: int, fifths: int, key_pc: int) -> Vector2i:
	var pc := posmod(midi, 12)
	var letter := -1
	var alter := 0
	for l in 7:
		if posmod(LETTERS[l] + signed(l, fifths), 12) == pc:
			letter = l
			alter = signed(l, fifths)
	if letter == -1 and pc == posmod(key_pc - 1, 12):
		letter = posmod(_letter_of(key_pc, fifths) - 1, 7)
		alter = wrapi(pc - LETTERS[letter], -6, 6)
	if letter == -1:
		letter = LETTERS.find(pc)
	if letter == -1:
		alter = 1 if fifths > 0 else -1
		letter = LETTERS.find(posmod(pc - alter, 12))
	return Vector2i(roundi((midi - alter - LETTERS[letter]) / 12.0 - 1.0) * 7 + letter, alter)


static func _letter_of(pc: int, fifths: int) -> int:
	for l in 7:
		if posmod(LETTERS[l] + signed(l, fifths), 12) == pc:
			return l
	return 0


## The shape of a length in beats: {"head" 0 whole 1 half 2 black, "flags",
## "dot"}: the longest written length that fits.
static func shape(beats: float) -> Dictionary:
	for known: Array in [[4.0, 0, 0], [2.0, 1, 0], [1.0, 2, 0], [0.5, 2, 1], [0.25, 2, 2]]:
		if beats >= float(known[0]) * 1.45:
			return {"head": known[1], "flags": known[2], "dot": true}
		if beats >= float(known[0]) * 0.98:
			return {"head": known[1], "flags": known[2], "dot": false}
		# A third of the next length up: written as this one, under a 3.
		if beats >= float(known[0]) * 0.64 and in_three(beats):
			return {"head": known[1], "flags": known[2], "dot": false}
	return {"head": 2, "flags": 2, "dot": false}


## Whether a length comes from a division in three.
static func in_three(beats: float) -> bool:
	var thirds := beats * 3.0
	var quarters := beats * 8.0
	return absf(thirds * 2.0 - roundf(thirds * 2.0)) < 0.02 and absf(quarters - roundf(quarters)) > 0.02


## Octaves to write lower (above 0: 8va) so that these steps come near the
## staff: `low` and `high` are the furthest steps that need no help.
static func octaves_off(steps: Array, low: int, high: int) -> int:
	var off := 0
	while steps.max() - off * 7 > high and steps.min() - (off + 1) * 7 >= low - 4:
		off += 1
	while off <= 0 and steps.min() - off * 7 < low and steps.max() - (off - 1) * 7 <= high + 4:
		off -= 1
	return clampi(off, -2, 2)
