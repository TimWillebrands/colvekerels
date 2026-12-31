extends "res://modules/torens/toren.gd"
## The sling that throws up a plane. By itself it does nothing: the vlieger module
## sees a ball of turf roll against it, and who struck that ball flies the plane until
## it crashes. Then the windlass winds back and there is a plane again.
##
## Nodes, besides Vorm and Basis, somewhere under Basis:
##   Ligplaats   Marker3D: where the plane lies, its nose along +Z
##   Toestel     the plane that lies there, gone while it flies

@export_group("Look")
## Seconds in which the next plane is put on the rail.
@export_range(0.0, 5.0, 0.05) var settle_seconds := 0.5

@onready var _berth := find_child("Ligplaats", true, false) as Node3D
@onready var _plane := find_child("Toestel", true, false) as Node3D


func berth() -> Variant:
	return _berth.global_transform if _berth != null else null


func show_plane(here: bool) -> void:
	if _plane == null or headless() or _plane.visible == here:
		return
	_plane.visible = here
	if here:
		var rest := _plane.position
		_plane.position = rest + _plane.basis.y * 0.9
		create_tween().tween_property(_plane, "position", rest, settle_seconds).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
