class_name Klank
extends Resource
## One instrument of the music: its samples and how a voice of it sounds.
## Every number here can be changed in the inspector, also while the game
## runs: the orchestra reads them again at every bar.
##
## A voice is a sample (the one whose root lies nearest to the note, played
## faster or slower) mixed with an oscillator, then an envelope, a bit
## crusher, a distortion and a filter, in that order.

enum Wijze {
	## The sample plays once while the note is held and stops with it.
	AANGEHOUDEN,
	## The whole sample goes round for as long as the note is held.
	LUS,
	## The sample plays to its end, however short the note.
	EENMAAL,
}

enum Menging {
	## Sample and oscillator side by side, by `osc_mix`.
	NAAST_ELKAAR,
	## The oscillator makes the sample louder and softer.
	OSC_MAAL_MONSTER,
	## The oscillator bends the pitch of the sample.
	OSC_BUIGT_MONSTER,
	## The sample makes the oscillator louder and softer.
	MONSTER_MAAL_OSC,
	## The sample bends the pitch of the oscillator.
	MONSTER_BUIGT_OSC,
	## Ring modulation: the two multiplied.
	RING,
}

## The name parts and controls of a track call this instrument by.
@export var id: StringName = &""
## What the music room shows.
@export var label := ""

@export_group("Samples")
## The pressed samples it plays, a bank of tools/maak_klanken.slarp. Without a bank
## and without `samples` the instrument is its oscillator alone.
@export_file("*.klk") var bank := ""
## Samples of your own, which it plays instead of the bank: mono .wav files,
## imported with Compress Mode PCM (16 bits). Give `roots` as many notes.
@export var samples: Array[AudioStreamWAV] = []
## The MIDI note each sample sounds at, in the same order (60 is middle C).
@export var roots: PackedInt32Array = []
@export var sample_mode := Wijze.LUS

@export_group("Oscillator")
## 0: only the samples. 1: only the oscillator.
@export_range(0.0, 1.0, 0.01) var osc_mix := 0.0
@export var osc_mode := Menging.NAAST_ELKAAR
## 0 a sine, 0.33 a triangle, 0.67 a square, 1 a sawtooth, and everything between.
@export_range(0.0, 1.0, 0.01) var osc_shape := 0.0
## Pushes the wave to one side: thinner and more nasal away from 0.
@export_range(-1.0, 1.0, 0.01) var osc_skew := 0.0
## How much of the oscillator is noise.
@export_range(0.0, 1.0, 0.01) var osc_noise := 0.0
## The oscillator against the note, in octaves.
@export_range(-2.0, 2.0, 0.001) var osc_tune := 0.0

@export_group("Envelope")
@export_range(0.0, 8.0, 0.001, "suffix:s") var attack := 0.01
@export_range(0.0, 8.0, 0.001, "suffix:s") var decay := 0.0
@export_range(0.0, 1.0, 0.01) var sustain := 1.0
@export_range(0.0, 8.0, 0.001, "suffix:s") var release := 0.15

@export_group("Filter")
## Where the low-pass filter closes: 1 is open, 0 lets nothing through.
@export_range(0.0, 1.0, 0.001) var cutoff := 1.0
@export_range(0.0, 1.0, 0.01) var resonance := 0.5
## Tilts the sound: below 0 darker, above 0 brighter.
@export_range(-1.0, 1.0, 0.01) var tone := 0.0

@export_group("Dirt")
## How much of the voice goes through the distortion.
@export_range(0.0, 1.0, 0.01) var distortion := 0.0
@export_range(0.0, 1.0, 0.01) var drive := 0.0
## Fewer bits: 0 leaves the sound whole, 1 leaves one bit.
@export_range(0.0, 1.0, 0.01) var crush_depth := 0.0
## A lower sample rate: 0 leaves it whole.
@export_range(0.0, 1.0, 0.01) var crush_rate := 0.0

## The numbers below are read when a track starts, not at every bar. What
## they do is in slarp/muziek/speler.slarp.
@export_group("Player")
## How far off the beat its player lands, typically, in milliseconds. The player
## drifts, notices and comes back, and the loudness and length of the notes go
## with it. Good players keep within 5 to 10. 0 is a machine: dead on the beat.
@export_range(0.0, 30.0, 0.5, "suffix:ms") var loose := 0.0
## How far behind the beat the player sits; below 0 ahead of it. What speaks
## slowly (a choir, a section of strings) has to come in early to be on time.
@export_range(-35.0, 35.0, 0.5, "suffix:ms") var behind := 0.0
## How much of its velocity a note gains or loses by the hand that plays it, on
## top of what its part says (Partij.wander): the two together 0.1 is typically
## a decibel and a half. 0 for what cannot play softer.
@export_range(0.0, 0.2, 0.01) var touch := 0.0
## How far off the pitch a note is, typically, in hundredths of a semitone. For a
## drum it is the spot that is hit. 0 for what cannot be off: keys, pipes, bells.
@export_range(0.0, 30.0, 0.5, "suffix:cents") var cents := 0.0

@export_group("Mix")
## How loud. The engine squares it, so 0.5 is a quarter of the level.
@export_range(0.0, 1.0, 0.01) var gain := 0.5
@export_range(-1.0, 1.0, 0.01) var pan := 0.0
## To the reverb. Above 1 the dry sound gives way, at 2 only reverb is left.
@export_range(0.0, 2.0, 0.01) var reverb := 0.2
@export_range(0.0, 1.0, 0.01) var delay := 0.0
## Above 0 this instrument is what the others duck for (the kick). Below 0
## it ducks that much for those.
@export_range(-1.0, 1.0, 0.01) var pump := 0.0
## Notes at once; the oldest gives way after that.
@export_range(1, 16) var voices := 8
## A note struck again while it still rings starts over instead of taking a new voice.
@export var retrigger := false
## The whole instrument up or down, in octaves.
@export_range(-2.0, 2.0, 0.001) var tune := 0.0


## Whether it plays samples, its own or those of its bank, next to its oscillator.
func sampled() -> bool:
	return not samples.is_empty() or bank != ""


## The note to try this instrument at: the one a sample of it was made at,
## the nearest to middle C when there are more. Middle C without samples. So
## a kick is heard as a kick, not two octaves up.
func home_note() -> int:
	var home := 60
	for i in roots.size():
		if i == 0 or absi(roots[i] - 60) < absi(home - 60):
			home = roots[i]
	return home
