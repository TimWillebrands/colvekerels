class_name Stuk
extends Resource
## A track: its instruments, its acts with their phrases, the parts that
## play them, and what the game may do to the sound. The conductor
## (dirigent.gd) turns it into notes, a bar at a time, from three numbers:
## how far the match is, how hard it goes and how much of a lull it is.

@export var id: StringName = &""
@export var title := ""
## What it is meant to be; the music room shows it.
@export_multiline var note := ""
## The same seed plays the same notes for the same game.
@export var seed := 1
@export var instruments: Array[Klank] = []
## Normally three: mellow, hairy, and the rest. The piece of a place that
## is no match has one.
@export var acts: Array[Bedrijf] = []
@export var parts: Array[Partij] = []
@export var controls: Array[Sturing] = []
@export var stingers: Array[Steek] = []

@export_group("Endings")
## Played once when the match is won. Then silence, or the rest phrases of
## the first act for as long as nothing new begins (see dirigent.gd, linger).
@export var ending_won: Zin
## Played once when it is lost.
@export var ending_lost: Zin

@export_group("Engine")
## Where the engine's own effects stand before any control moves them. The
## names are those of Sturing's engine parameters.
@export var engine: Dictionary[StringName, float] = {}
