@tool
class_name Bouwdak
extends Marker3D
## A roof, a landing or a wall top where towers may stand, though it lies high
## above the road. Its origin is the middle of the place, on the floor of it.
##
## In group "bouwdak": the towers ask covers(point).

const GROUP := &"bouwdak"

## Width and depth of the place, in metres, along this marker's x and z.
@export var size := Vector2(4.0, 4.0)


func _enter_tree() -> void:
	add_to_group(GROUP)


func covers(point: Vector3) -> bool:
	var here := global_transform.affine_inverse() * point
	return absf(here.x) <= size.x * 0.5 and absf(here.z) <= size.y * 0.5 and absf(here.y) < 1.0
