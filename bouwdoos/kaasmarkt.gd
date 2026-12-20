@tool
class_name Kaasmarkt
extends Marker3D
## What the enemy is after: the cheese market. Put it where the road ends.
## The cheeses on it are the team's lives.
##
## The cheeses that are shown are the children of the child node "Kazen", in
## tree order: put one node there for every cheese, wherever it should lie.
## As cheeses are stolen the last ones disappear first. With fewer nodes than
## cheeses, the pile only starts to shrink when the count drops below it.
##
## Modules find it with arena.markers("kaasmarkt").

const GROUP := &"kaasmarkt"

## How many cheeses the market starts with.
@export_range(1, 200) var cheeses := 20


func _enter_tree() -> void:
	add_to_group(GROUP)


## Show this many cheeses.
func show_cheeses(left: int) -> void:
	var pile := _pile()
	for index in pile.size():
		pile[index].visible = index < left


## Where cheese number `index` lies (0 is the last one to go), in world space.
## Without such a node: the market itself.
func cheese_position(index: int) -> Vector3:
	var pile := _pile()
	if index >= 0 and index < pile.size():
		return pile[index].global_position
	return global_position


func _pile() -> Array[Node3D]:
	var pile: Array[Node3D] = []
	var holder := get_node_or_null("Kazen")
	if holder != null:
		for child in holder.get_children():
			if child is Node3D:
				pile.append(child)
	return pile
