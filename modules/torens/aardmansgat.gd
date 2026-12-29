extends "res://modules/torens/toren.gd"
## The hole of a bound aardman. He digs: the vein beside it gives faster (the
## aanvoer module reads its role "gat", relay_range and vein_haste). It eats
## nothing.
##
## Nodes, besides Vorm and Basis:
##   Gast   optional Node3D: the aardman, who bobs up and down in his hole

@export_group("Look")
@export_range(0.0, 2.0, 0.05) var bob_metres := 0.25
@export_range(0.1, 10.0, 0.1) var bob_speed := 2.2

var _time := 0.0

@onready var _guest: Node3D = get_node_or_null(^"Gast")
@onready var _rest_y: float = _guest.position.y if _guest != null else 0.0


func _work(_heading: float, _wound: float, delta: float) -> void:
	if _guest == null:
		return
	_time += delta * bob_speed
	_guest.position.y = _rest_y - bob_metres * maxf(sin(_time), 0.0)
	_guest.rotation.z = sin(_time * 0.5) * 0.12
