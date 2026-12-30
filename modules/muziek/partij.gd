class_name Partij
extends Resource
## A part of a track: one instrument, what it plays and when it joins in.
##
## What it plays is a pattern (see patroon.gd), read by `kind`:
##   TOONLADDER  words are scale degrees: 1 the key note, 8 the one above
##   AKKOORD     words are chord tones counted from the bass note: 1 2 3 ...;
##               r is the root of the chord
##   VLAK        x strikes the whole chord, close around `octave`
##   SLAG        x is a hit on `note`
## A word may carry:  #4 b7  a semitone up or down;  5+ 5-  an octave up or
## down;  5!  louder;  5'  short.  X is a loud hit, o a soft one.

enum Soort { TOONLADDER, AKKOORD, VLAK, SLAG }
enum As {
	## How full the classical playing is.
	KRACHT,
	## How much of the machine has got in.
	WAAN,
	## The pressure of the game itself.
	DRUK,
	## How much of a lull it is: 1 between the waves, 0 in a flood.
	RUST,
}
## When in the tide of a match a part plays.
enum Tij {
	## In the flood and in the lull.
	ALTIJD,
	## Only while spirits are out: the phrases of the act and its bridge.
	VLOED,
	## Only in the lull between the waves: the act's rest phrases.
	EB,
}

@export var label := ""
## The id of the instrument (a Klank of the track).
@export var instrument: StringName = &""
## Sing bars with lyrics through Babbel. The instrument plays the other bars
## and covers the melody if the words do not fit the notes.
@export var singer: Stem
@export var kind := Soort.TOONLADDER
## The line of the phrase this part plays. Empty, or a phrase without that
## line: its own patterns.
@export var line: StringName = &""
## Its own patterns, the calmest first.
@export var patterns: PackedStringArray = []
## Where on the axis each next pattern takes over: one number fewer than
## there are patterns.
@export var thresholds: PackedFloat32Array = []
## The octave degree 1 or chord tone 1 lies in (4 holds middle C); for VLAK
## the octave the chord gathers round.
@export_range(0, 8) var octave := 4
## SLAG: the MIDI note a hit plays.
@export_range(0, 127) var note := 60
## SLAG, for a drum that has a pitch (a kick, a boom, a kettle): the hit moves
## to the nearest note that bears the name of the act's key, at most half an
## octave from `note`. So the drum is in tune in every act. Give `note` the
## note the drum's sample sounds at.
@export var follow_key := false
## VLAK: notes in the chord.
@export_range(1, 8) var chord_notes := 3
## Semitones up or down.
@export_range(-36, 36) var transpose := 0
@export_range(0.0, 1.0, 0.01) var velocity := 0.7
## Added at the top of the window below.
@export_range(-1.0, 1.0, 0.01) var velocity_rise := 0.0
## How much of its step a note sounds: 1 runs into the next, 0.5 is detached.
@export_range(0.02, 4.0, 0.01) var length := 0.95

@export_group("When")
## The acts it plays in, counted from 1. Empty: all.
@export var acts: PackedInt32Array = []
## The phrases it plays in, by id. Empty: all that its `tide` allows, but
## never an ending, a pickup or a cadence: those are played only by the parts
## that name them here (an ending whatever their acts).
@export var phrases: PackedStringArray = []
## Whether it plays in the flood, in the lull between the waves, or in both.
@export var tide := Tij.ALTIJD
## What it listens to.
@export var axis := As.KRACHT
## It plays while the axis lies between these.
@export_range(0.0, 1.0, 0.01) var from := 0.0
@export_range(0.0, 1.0, 0.01) var to := 1.0
## It comes in softly over this stretch above `from` (and goes out over as
## much below `to`, when that is under 1). 0: at once at full strength.
@export_range(0.0, 1.0, 0.01) var fade := 0.0
## It only comes in or drops out at a bar of the phrase that divides by this.
@export_range(1, 16) var enter_every := 1

@export_group("Feel")
## So much looser than its player is anyway (Klank.loose), in milliseconds.
@export_range(0.0, 30.0, 0.5, "suffix:ms") var loose := 0.0
## Notes struck together come this many milliseconds after each other, low to high.
@export_range(0.0, 80.0, 0.5, "suffix:ms") var roll := 0.0
## How much a note's loudness wanders, as a share of it, on top of its player's
## touch (Klank.touch). A player leans on the first beat with it, and lets a
## phrase swell and lie down; a machine (Klank.loose 0) only throws dice.
@export_range(0.0, 0.5, 0.01) var wander := 0.06
