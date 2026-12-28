@tool
class_name Agendaplek
extends Marker3D
## A place that a point of the agenda (Agendapunt.place) speaks of: the sign on
## the screen points at it, and some points are done by getting there. Move it
## in the editor.

const GROUP := &"agendaplek"

## The name the points know it by.
@export var id := ""
## Whoever comes this near is there, in metres.
@export_range(0.5, 40.0, 0.5) var radius := 5.0


func _enter_tree() -> void:
	add_to_group(GROUP)


func covers(point: Vector3) -> bool:
	return global_position.distance_to(point) <= radius
