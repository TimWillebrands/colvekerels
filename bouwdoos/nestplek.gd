@tool
class_name Nestplek
extends Marker3D
## Where a nest stands in a level that is attacked. The nest itself is a spirit
## that does not walk (service "mobs", stand()), so balls and towers hurt it
## like any other. The bestorming module (group "nestplek") puts it there.
##
## A nest stands on a road (a Pad): `lane` and `distance` say where. This
## marker only says which; its own place in the scene is for the editor, and for
## the sign that points the way there.

const GROUP := &"nestplek"

## The road it stands on, and that its files walk.
@export var lane := 0
## Metres from the beginning of that road.
@export_range(0.0, 200.0, 0.5) var distance := 3.0
## What the players read.
@export var label := "Nest"
## The kind of spirit that is the nest.
@export var kind := "nest"
## How tough it is, against the kind's own health.
@export_range(0.1, 20.0, 0.1) var hp_scale := 1.0
## The heart of the camp: shut until every other nest is broken.
@export var heart := false


func _enter_tree() -> void:
	add_to_group(GROUP)
