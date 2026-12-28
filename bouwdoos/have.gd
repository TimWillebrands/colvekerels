@tool
class_name Have
extends Marker3D
## What the team must keep ("have en goed"): the barrels on the wagon, the
## people of a village, the lights of a town. Put it where the enemy's road
## ends. How many are left are the team's lives.
##
## What is shown of them are the children of the child node "Stukken", in tree
## order: one node for every life, wherever it should be. As they are lost the
## last ones disappear first. With fewer nodes than lives, the pile only
## starts to shrink when the count drops below it. A child with a method
## `keep(on: bool)` is told instead of hidden, for a lamp that goes out.
##
## Modules find it with arena.markers("have").

const GROUP := &"have"

## How many there are at the start.
@export_range(1, 200) var lives := 20
@export_group("Words")
## One of them, as the player reads it: "vat", "dorpeling", "licht".
@export var one := "vat"
## Several of them.
@export var many := "vaten"
## The picture beside the count on the HUD, 256 x 256. Empty: only the word.
@export_file("*.png") var icon := ""
@export_group("Taken")
## What a spirit is seen to carry off when it gets here. Empty: a small flame.
@export var taken: PackedScene
## How large it is in the spirit's arms, against its own size.
@export_range(0.1, 3.0, 0.05) var taken_scale := 0.8


func _enter_tree() -> void:
	add_to_group(GROUP)


## Show that this many are left.
func show_left(left: int) -> void:
	var pile := _pile()
	for index in pile.size():
		var on := index < left
		if pile[index].has_method(&"keep"):
			pile[index].call(&"keep", on)
		else:
			pile[index].visible = on


## Where number `index` is (0 is the last one to go), in world space. Without
## such a node: the marker itself.
func item_position(index: int) -> Vector3:
	var pile := _pile()
	if index >= 0 and index < pile.size():
		return pile[index].global_position
	return global_position


func _pile() -> Array[Node3D]:
	var pile: Array[Node3D] = []
	var holder := get_node_or_null("Stukken")
	if holder != null:
		for child in holder.get_children():
			if child is Node3D:
				pile.append(child)
	return pile
