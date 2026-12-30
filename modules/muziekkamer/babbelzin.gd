class_name Babbelzin
extends Resource
## A ready text on the babble side of the music room (babbelblad.gd).

## On its button.
@export var label := ""
## What is said. A tag as {boos} switches the mood, {} switches it back.
@export_multiline var text := ""
## A dialogue: every line of the text is a turn, of the first voice and the
## second by turns.
@export var together := false
