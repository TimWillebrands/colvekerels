class_name Steek
extends Resource
## A stinger: a bar of music laid over the track when something happens.
## It starts on the next beat, in the key and on the chord of that moment.
## Several with the same id sound together. An id counts how often it has
## sounded, and that is the round of its pattern: "<1 3 5> ~ ~ ~" plays the
## next of the three every time.

## What sets it off. The module names its own: see `stings` there.
@export var id: StringName = &""
@export var instrument: StringName = &""
@export var kind := Partij.Soort.TOONLADDER
## One bar; see partij.gd for the words.
@export var pattern := ""
@export_range(0, 8) var octave := 4
@export_range(0, 127) var note := 60
## SLAG, for a drum that has a pitch: see partij.gd.
@export var follow_key := false
@export_range(1, 8) var chord_notes := 3
@export_range(0.0, 1.0, 0.01) var velocity := 0.8
@export_range(0.02, 4.0, 0.01) var length := 0.95
