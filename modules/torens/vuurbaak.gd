extends "res://modules/torens/toren.gd"
## The fire beacon. A basket of burning peat on a pole: every spirit near it
## burns. It does not aim and does not miss; it asks to stand where they must
## pass, and it eats all the while there is somebody to burn.
##
## Nodes, besides Vorm and Basis:
##   Korf   Node3D: the basket; it flares when it burns somebody

@export_group("Fire")
## Seconds between two waves of heat, before bonuses (tempo). Each costs a shot.
@export_range(0.1, 10.0, 0.1) var interval := 1.0
## Damage per second to a spirit that burns, before bonuses (schade).
@export var burn_dps := 9.0
## Seconds a spirit burns on after one wave of heat. The kind's .kracht bonus
## makes it longer.
@export_range(0.1, 20.0, 0.1) var burn_seconds := 2.5
## How much brighter it flares, and how quickly that settles (per second).
@export_range(1.0, 5.0, 0.1) var flare := 1.35
@export_range(0.1, 20.0, 0.1) var settle := 4.0

@onready var _basket: Node3D = get_node_or_null(^"Korf")


func craft() -> Craft:
	return Craft.BURNS


func _work(_heading: float, _wound: float, delta: float) -> void:
	if _basket != null:
		_basket.scale = _basket.scale.lerp(Vector3.ONE, 1.0 - exp(-settle * delta))


func play_effect(_reach: float) -> void:
	if _basket != null and not headless():
		_basket.scale = Vector3(1.0, flare, 1.0)
