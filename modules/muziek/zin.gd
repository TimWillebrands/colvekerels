class_name Zin
extends Resource
## A phrase of a track: a few bars with their chords and the lines written
## over them. Parts play these lines; which part plays which is up to the
## track.
##
## Chords and lines are patterns (see patroon.gd): a bar per segment,
## segments apart with |. A pattern shorter than the phrase starts over.

## The name an act's order calls this phrase by.
@export var id: StringName = &""
@export_range(1, 64) var bars := 4
## The chords, as Roman numerals (see harmonie.gd): "I | V^1 | vi | IV V7".
@export_multiline var chords := "I"
## The lines of the phrase by name: "melodie", "bas" and whatever else the
## parts of the track ask for. A line is written in scale degrees or chord
## tones, as its part reads them.
@export var lines: Dictionary[StringName, String] = {}

## Words for a named melody, one string per bar. Leave a bar empty for an
## instrumental passage. Each note takes one Babbel syllable.
@export var lyrics: Dictionary[StringName, PackedStringArray] = {}

@export_group("When")
## Only chosen while the pressure lies between these.
@export_range(0.0, 1.0, 0.01) var pressure_from := 0.0
@export_range(0.0, 1.0, 0.01) var pressure_to := 1.0
