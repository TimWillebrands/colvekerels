class_name Bedrijf
extends Resource
## An act of a track: its key, tempo and metre, its phrases, and how far
## the pressure of the game may push the music here.
##
## Two numbers come out of an act and steer everything else:
##   force    how full and loud the classical playing is
##   madness  how much of the machine has got into it
## Both go from their `low` at no pressure to their `high` at full pressure.

@export var label := ""
## The key note: C, F#, Bb.
@export var key := "C"
@export_enum("majeur", "mineur", "harmonisch", "melodisch", "dorisch", "frygisch", "lydisch", "mixolydisch", "zigeuner", "frygisch_dominant") var scale := "majeur"
@export_range(30.0, 240.0, 0.5, "suffix:bpm") var tempo := 105.0
## Beats a minute added at full pressure.
@export_range(-40.0, 40.0, 0.5, "suffix:bpm") var tempo_rise := 0.0
## Beats a minute added toward the end of the act, along with the build
## below: the run-up to the tempo of the next act.
@export_range(-40.0, 40.0, 0.5, "suffix:bpm") var tempo_build := 0.0
## Beats in a bar.
@export_range(1, 12) var beats := 4
@export var phrases: Array[Zin] = []
## The ids of the phrases in the order they come round. Empty: as listed.
@export var order: PackedStringArray = []
## Played once on the way to the next act, in this act's key and tempo.
@export var bridge: Zin

@export_group("Between the waves")
## What plays in the lull between two waves, and before the first: phrases of
## their own, played by the parts whose tide is the ebb. Empty: the act plays
## on through the lull as it does in a flood.
@export var rest_phrases: Array[Zin] = []
## The ids of the rest phrases in the order they come round. Empty: as listed.
@export var rest_order: PackedStringArray = []
## Played once when a wave is beaten, before the rest: the close of the wave.
## Only the parts that name it play it.
@export var cadence: Zin
## Played once at the end of the lull, so that its last bar runs into the
## flood: the run-up. Only the parts that name it play it. When the flood
## brings the next act, the bridge is the run-up instead.
@export var pickup: Zin

@export_group("Intensity")
@export_range(0.0, 1.0, 0.01) var force_low := 0.2
@export_range(0.0, 1.0, 0.01) var force_high := 0.8
@export_range(0.0, 1.0, 0.01) var madness_low := 0.0
@export_range(0.0, 1.0, 0.01) var madness_high := 0.3
## Madness added toward the end of the act, whatever the pressure: the build
## into the next one.
@export_range(0.0, 1.0, 0.01) var madness_build := 0.0
## From which point of the act (0 its start, 1 its end) the build begins.
@export_range(0.0, 1.0, 0.01) var build_from := 0.6

@export_group("Singers")
## How far a voice of the score stands above the same voice when it talks. Below
## 0 it is one more instrument of the orchestra.
@export_range(-12.0, 6.0, 0.5, "suffix:dB") var sung_db := 0.0
## How far the instruments with a tone step back while somebody sings. The drums
## stay where they are, so a chorus keeps its blow.
@export_range(-12.0, 0.0, 0.5, "suffix:dB") var sung_room_db := 0.0
