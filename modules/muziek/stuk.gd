class_name Stuk
extends Resource
## A track: its instruments, its acts with their phrases, the parts that
## play them, and what the game may do to the sound. The conductor
## (dirigent.gd) turns it into notes, a bar at a time, from two numbers:
## how far the match is and how hard it goes.

@export var id: StringName = &""
@export var title := ""
## What it is meant to be; the music room shows it.
@export_multiline var note := ""
## The same seed plays the same notes for the same game.
@export var seed := 1
@export var instruments: Array[Klank] = []
## Normally three: mellow, hairy, and the rest.
@export var acts: Array[Bedrijf] = []
@export var parts: Array[Partij] = []
@export var controls: Array[Sturing] = []
@export var stingers: Array[Steek] = []

@export_group("Endings")
## Played once when the match is won, then silence.
@export var ending_won: Zin
## Played once when it is lost.
@export var ending_lost: Zin

@export_group("Engine")
## Where the engine's own effects stand before any control moves them. The
## names are those of Sturing's engine parameters.
@export var engine: Dictionary[StringName, float] = {}
