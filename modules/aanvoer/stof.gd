class_name Stof
extends Resource
## One thing towers eat. The aanvoer module holds a list of these. A stof goes
## about as a ball: its id is the name of a kind in the ballen module.

## The kind of ball it is.
@export var id := "ijzer"
## What the player reads.
@export var label := "IJzer"
## The colour of its signs and lines.
@export var colour := Color("8d8a80")
## A picture for the HUD, 64 x 64. Shown only when the file exists.
@export_file("*.png") var icon := ""
