@tool
extends Marker3D
## A socket: a place where another piece may join this one. Put it as a child
## of a piece scene (bouwstuk.gd). Its +Z axis points out of the piece; a
## joining piece puts one of its own sockets here with its +Z pointing back
## in. For an edge, keep +Y up: the two pieces then agree on up.
##
## Moving or turning a socket in the editor changes how pieces join.

## What this socket is, such as "rand" (an edge), "top" or "voet" (a foot).
@export var kind: StringName = &"rand"
## The kinds of socket that may join this one.
@export var fits: Array[StringName] = [&"rand"]
## On: a piece joined here may turn in quarter turns around this socket's
## axis (R while placing). Off: the join fixes how the piece stands.
@export var twists := false
## For an edge: how long it is, in metres. A look that crosses out over the
## edge anywhere along this length joins it, so it should match the piece.
@export_range(0.0, 20.0, 0.05) var width := 2.0
