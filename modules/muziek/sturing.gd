class_name Sturing
extends Resource
## Ties one number of the sound to how the game goes: the filter of the
## bass opens with the madness, the strings distort, the reverb dries up.
## Read again at every beat.

## The id of the instrument. Empty: the engine itself.
@export var instrument: StringName = &""
## A property of Klank (cutoff, distortion, crush_depth, gain, ...) or, for
## the engine: reverb_mix, reverb_room_size, reverb_damping, delay_mix,
## delay_beats, delay_feedback, delay_ping_pong, sidechain_mix,
## sidechain_ratio, sidechain_threshold, sidechain_attack, sidechain_release,
## comp_mix, comp_ratio, comp_threshold, gain.
@export var parameter: StringName = &""
@export var axis := Partij.As.WAAN
## The stretch of the axis over which the number moves.
@export_range(0.0, 1.0, 0.01) var from := 0.0
@export_range(0.0, 1.0, 0.01) var to := 1.0
## Its value at and below `from`, and at and above `to`.
@export var low := 0.0
@export var high := 1.0
## Above 1 it moves late, below 1 early.
@export_range(0.1, 8.0, 0.05) var curve := 1.0
## The acts it works in, counted from 1. Empty: all.
@export var acts: PackedInt32Array = []
## Whether it works in the flood, in the lull between the waves, or in both.
## Of two controls on the same number the later in the track's list wins, so
## one for the lull goes after the one it takes over from.
@export var tide := Partij.Tij.ALTIJD
