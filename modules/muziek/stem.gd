class_name Stem
extends Resource
## A Babbel voice: an instrument in a throat. The core makes its sound
## (slarp/babbel/keel.slarp), from vocal folds, the instrument and breath, through
## the hollows of a mouth. Save it in modules/muziek/stemmen/ and add it to
## Babbel.stems in muziek.tscn. A Partij sings with one too.

## The name a talker calls it by.
@export var id: StringName = &""
## What the music room shows.
@export var label := ""
## Who talks like this.
@export_multiline var note := ""

@export_group("Throat")
## The instrument that sounds in the throat, beside the vocal folds. An
## instrument without samples leaves everything to the folds.
@export var klank: Klank
## How much of the tone the folds make: 0 only the instrument, 1 only the folds.
## Raise it when "aa" and "ie" sound alike on glass, choir or flute.
@export_range(0.0, 1.0, 0.01) var reed := 0.3
## Breath beside the tone. Soft syllables get more of it, and growls turn raspy.
@export_range(0.0, 1.0, 0.01) var air := 0.2
## Overdrives the throat for a raspier voice.
@export_range(0.0, 1.0, 0.01) var push := 0.2
## Semitones a held note sways up and down, once it has stood for a moment.
@export_range(0.0, 2.0, 0.01, "suffix:st") var vibrato := 0.0
## How loud the voice is against the others. The engine squares it, so 0.5 is a
## quarter of the level.
@export_range(0.0, 1.0, 0.01) var gain := 0.7
## How much of the voice goes to the track's reverb.
@export_range(0.0, 2.0, 0.01) var reverb := 0.12

@export_group("Mouth")
## At 0 the instrument sounds bare, at 1 everything goes through the mouth.
@export_range(0.0, 1.0, 0.01) var mouth := 0.7
## The size of the hollows of the mouth: below 1 a large head, above 1 a small one.
@export_range(0.5, 2.0, 0.01) var hollow := 1.0
## How sharply those hollows ring. High is nasal and clear, low is dull.
@export_range(0.3, 1.0, 0.01) var ring := 0.76

@export_group("Crowd")
## How many sing or talk along: each has a head, a pitch and a moment of its own.
@export_range(1, 8) var crowd := 1
## How far they stand apart, and how far they differ.
@export_range(0.0, 1.0, 0.01) var spread := 0.5

@export_group("Speech")
## The MIDI note it sits on (60 is middle C).
@export_range(24.0, 96.0, 0.5) var pitch := 48.0
## Semitones between a dull and a stressed syllable.
@export_range(0.0, 24.0, 0.1, "suffix:st") var range := 5.0
## Syllables a second.
@export_range(1.0, 14.0, 0.1) var speed := 5.0
## How far its notes are drawn to the chord of the music: 0 speaks, 1 sings.
@export_range(0.0, 1.0, 0.01) var melody := 0.3
## How far its stressed syllables are drawn to the beat: 0 free, 1 raps.
@export_range(0.0, 1.0, 0.01) var beat := 0.0
## How much of a tune of its own it has, by which you know who talks.
@export_range(0.0, 1.0, 0.01) var lilt := 0.4
## How much longer a stressed syllable is.
@export_range(0.0, 1.0, 0.01) var drawl := 0.3
## How much of what stands ~between tildes~ in a text is gibberish: 0 every word as
## it is written, 1 only the sound of a language. The melody and the beat stay, and
## the reader still sees the words.
@export_range(0.0, 1.0, 0.01) var slur := 0.4
## How loud it draws breath after a rest.
@export_range(0.0, 1.0, 0.01) var inhale := 0.3

@export_group("Consonants")
## How loud they are against the vowels. 0: only those that have a tone.
@export_range(0.0, 1.0, 0.01) var consonants := 0.6
## How loud the drums of the orchestra strike along with them. 0: not.
@export_range(0.0, 1.0, 0.01) var knock := 0.3
## p, t and k.
@export var hard: Klank = preload("res://modules/muziek/klanken/tik.tres")
## b and d.
@export var soft: Klank = preload("res://modules/muziek/klanken/bastrom.tres")
## s, z, f and v; and lower and darker g, ch and h.
@export var hiss: Klank = preload("res://modules/muziek/klanken/sis.tres")
## All of those drums higher or lower than their samples.
@export_range(-24.0, 24.0, 0.5, "suffix:st") var consonant_pitch := 0.0
