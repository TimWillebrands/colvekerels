@tool
class_name Slaper
extends Marker3D
## Spirits that stand asleep on a road from the first minute, in a triangle
## like skittles, its point toward the players. They do not walk and do not
## wake: the first thing to strike a ball at. The bestorming module (group
## "slaper") puts them there; this marker only says where, and its own place in
## the scene is for the editor.

const GROUP := &"slaper"

## The road they stand on.
@export var lane := 0
## Metres from the beginning of that road to the spirit in front.
@export_range(0.0, 300.0, 0.5) var distance := 60.0
@export var kind := "nekker"
## Rows of the triangle: 1, 3, 6 or 10 spirits.
@export_range(1, 4) var rows := 3
## Metres between two that stand next to each other.
@export_range(0.5, 4.0, 0.05) var spacing := 1.15
## How tough they are, against the kind's own health.
@export_range(0.05, 5.0, 0.05) var hp_scale := 0.5


func _enter_tree() -> void:
	add_to_group(GROUP)


## Where each stands: x metres to the side of the road's middle, y metres
## along the road.
func spots() -> Array[Vector2]:
	var found: Array[Vector2] = []
	for row in rows:
		for index in row + 1:
			found.append(Vector2((index - row * 0.5) * spacing, distance - row * spacing * 0.87))
	return found
