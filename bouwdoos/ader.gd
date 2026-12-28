@tool
class_name Ader
extends Marker3D
## A vein: a place where balls of one stof come out of the ground, for the
## towers to eat. Put it on open ground; put the model of the peat cutting, the
## iron bank or the amber beach under it as a child, or beside it.
##
## The aanvoer module (group "ader") puts the balls down around it. Without
## that module it does nothing.

const GROUP := &"ader"

## What comes out of it.
@export_enum("ijzer", "turf", "barnsteen") var stof := "ijzer":
	set(value):
		stof = value
		update_gizmos()
## Seconds between one ball and the next.
@export_range(0.5, 60.0, 0.1) var every_seconds := 4.0
## It waits while this many of its balls lie within `spread` of it.
@export_range(1, 20) var ready_max := 4
## Metres around it in which its balls lie.
@export_range(0.5, 6.0, 0.1) var spread := 1.6
## How many lie there when the level begins.
@export_range(0, 20) var ready_at_start := 3


func _enter_tree() -> void:
	add_to_group(GROUP)
