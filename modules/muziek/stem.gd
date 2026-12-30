class_name Stem
extends Resource
## A voice: an instrument of the orchestra that talks. Its vowels are notes
## of `klank` with a mouth in front of them (see mond.gd), its consonants
## short hits of the percussion. Make one in modules/muziek/stemmen/ and add
## it to `stems` of the node Babbel in muziek.tscn.

## The name a talker calls it by.
@export var id: StringName = &""
## What the music room shows.
@export var label := ""
## Who talks like this.
@export_multiline var note := ""

@export_group("Instrument")
## The instrument that is the voice.
@export var klank: Klank
## A second one for the front of the mouth, where an ie differs from an oe.
## Empty: the same instrument.
@export var front_klank: Klank
## How loud against the other voices. The engine squares it, so 0.5 is a
## quarter of the level.
@export_range(0.0, 1.0, 0.01) var gain := 0.7
## Seconds a vowel takes to begin and to die away.
@export_range(0.0, 0.3, 0.001, "suffix:s") var attack := 0.008
@export_range(0.005, 0.6, 0.001, "suffix:s") var release := 0.05
## A reed in the throat: a sawtooth beside the samples, or the wave of a voice
## without samples made sharper. An instrument with few overtones (a choir, a
## glass, a flute) has nothing for the mouth to shape without it.
@export_range(0.0, 1.0, 0.01) var reed := 0.0
## How much of it goes to the reverb of the track that plays.
@export_range(0.0, 2.0, 0.01) var reverb := 0.12
## How hard it is blown: louder and with more overtones, up to a rasp. The
## samples are soft, so all but the oscillators need some.
@export_range(0.0, 1.0, 0.01) var push := 0.2

@export_group("Mouth")
## How far the mouth shapes the sound: 0 plays the bare instrument, 1 speaks.
@export_range(0.0, 1.0, 0.01) var mouth := 1.0
## The size of the hollows of the mouth: below 1 a large head, above 1 a small one.
@export_range(0.5, 2.0, 0.01) var hollow := 1.0
## How sharply those hollows ring. High is nasal and clear, low is dull.
@export_range(0.3, 1.0, 0.01) var ring := 0.76
## How loud the front of the mouth is against the throat.
@export_range(0.0, 1.0, 0.01) var front_gain := 0.7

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

@export_group("Consonants")
## How loud they are against the vowels. 0: none.
@export_range(0.0, 1.0, 0.01) var consonants := 0.5
## p, t and k.
@export var hard: Klank = preload("res://modules/muziek/klanken/tik.tres")
## b and d.
@export var soft: Klank = preload("res://modules/muziek/klanken/bastrom.tres")
## s, z, f and v; and lower and darker g, ch and h.
@export var hiss: Klank = preload("res://modules/muziek/klanken/sis.tres")
## All of them higher or lower than their samples.
@export_range(-24.0, 24.0, 0.5, "suffix:st") var consonant_pitch := 0.0
