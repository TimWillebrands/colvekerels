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

@export_group("Players")
## How human its players are: 1 as their instruments say (Klank, group Player), 0
## every note exactly as written, 2 twice as loose. Can be moved while it plays.
@export_range(0.0, 2.0, 0.05) var human := 1.0
## How far the tempo breathes, as a share of it: a phrase presses on a little
## and takes its time over the last bar, and a won match ends broadly. Not where
## the machine has taken over, and not while a clock runs to a flood.
@export_range(0.0, 0.05, 0.001) var breath := 0.02

@export_group("Singers")
## How far a voice of the score stands above the same voice when it talks.
@export_range(0.0, 6.0, 0.5, "suffix:dB") var sung_db := 0.0
## How far the instruments with a tone step back while somebody sings. The drums
## stay where they are, so a chorus keeps its blow.
@export_range(-12.0, 0.0, 0.5, "suffix:dB") var sung_room_db := 0.0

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
