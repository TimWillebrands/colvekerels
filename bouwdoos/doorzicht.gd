class_name Doorzicht
extends Node
## Put one in a level of rooms: while the level stands, the renderer skips what
## is hidden behind its walls (every `Muur` without holes hides what is behind
## it). An open level is better off without: the test costs time too.

@export var hides_behind_walls := true

var _before := false


func _enter_tree() -> void:
	_before = get_viewport().use_occlusion_culling
	get_viewport().use_occlusion_culling = hides_behind_walls


func _exit_tree() -> void:
	get_viewport().use_occlusion_culling = _before
