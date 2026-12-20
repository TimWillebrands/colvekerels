@tool
class_name Startplek
extends Marker3D
## Where a kolver appears. Put up to six in a level, on the ground or a
## little above it; they are handed out in the order of the scene tree.

const GROUP := &"startplek"


func _enter_tree() -> void:
	add_to_group(GROUP)
