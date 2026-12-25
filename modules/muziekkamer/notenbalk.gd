class_name Notenbalk
extends Resource
## One staff of the score (partituur.gd): which instruments are written on it,
## and in what clef and ink.

enum Sleutel { SOL, ALT, BAS, SLAGWERK }

## What the margin calls it.
@export var label := ""
@export var clef := Sleutel.SOL
@export var ink := Color.BLACK
## The ids of the instruments (Klank) that are written here.
@export var instruments: PackedStringArray = []
## Octaves an instrument is written above how it sounds, as is the custom for
## a lute, a guitar and a double bass (1); below 0 for one that is written
## lower, as a glockenspiel is.
@export var written_up: Dictionary[String, int] = {}
## An instrument whose bar lies lower than this on average (a MIDI note,
## with what written_up adds) moves to the first staff with a bass clef for that bar. 0: never.
@export_range(0, 127) var sinks_under := 0
## SLAGWERK: where on the staff each of them stands, in the same order: 0 the
## bottom line, 1 the space above it, 8 the top line.
@export var places: PackedInt32Array = []
## SLAGWERK: the ones that get a cross for a head, as cymbals do.
@export var crosses: PackedStringArray = []
