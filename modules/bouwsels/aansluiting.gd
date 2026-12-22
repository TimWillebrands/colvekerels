@tool
extends Marker3D
## A socket: a place where a piece may join. Put it as a child of anything
## that should offer a join: a piece scene (bouwstuk.gd), a tower scene, a
## scenery scene or a node in a level. Its +Z axis points out of its owner (its
## parent); a joining piece puts one of its own sockets here with its +Z
## pointing back in. For an edge, keep +Y up: the two then agree on up.
##
## Every socket in the scene tree offers a join: it is in group "aansluiting",
## and `revision` changes whenever one enters or leaves the tree, so whoever
## gathers them (the bouwsels module) knows to look again. A ghost shown while
## placing drops its sockets (strip()); a template that never enters the tree
## offers none.
##
## Moving or turning a socket in the editor changes how pieces join.

const Aansluiting = preload("res://modules/bouwsels/aansluiting.gd")
const GROUP := &"aansluiting"

## What this socket is, such as "rand" (an edge), "top" or "voet" (a foot).
@export var kind: StringName = &"rand"
## The kinds of socket that may join this one.
@export var fits: Array[StringName] = [&"rand"]
## On: a piece joined here may turn in quarter turns around this socket's
## axis (R while placing). Off: the join fixes how the piece stands.
@export var twists := false
## For an edge: how long it is, in metres. A look that crosses out over the
## edge anywhere along this length joins it, so it should match its owner.
@export_range(0.0, 20.0, 0.05) var width := 2.0

## Goes up by one each time a socket enters or leaves the scene tree.
static var revision := 0


func _enter_tree() -> void:
	add_to_group(GROUP)
	revision += 1


func _exit_tree() -> void:
	revision += 1


## This socket as plain data {kind, fits, xf, twists, width} (see passen.gd),
## standing at `xf`.
func describe(xf: Transform3D) -> Dictionary:
	return {"kind": kind, "fits": fits.duplicate(), "xf": xf, "twists": twists, "width": width}


## The sockets among the children of `node`, in the node's space, in its order.
static func of(node: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for child in node.get_children():
		if child is Aansluiting:
			out.append((child as Aansluiting).describe((child as Aansluiting).transform))
	return out


## Frees every socket under `node`, so a ghost (a see-through preview) never
## offers a join.
static func strip(node: Node) -> void:
	for child in node.get_children():
		if child is Aansluiting:
			node.remove_child(child)
			child.free()
		else:
			strip(child)
