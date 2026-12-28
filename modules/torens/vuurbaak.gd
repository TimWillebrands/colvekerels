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

var _cooldown := 0.5

@onready var _basket: Node3D = get_node_or_null(^"Korf")


func _work(delta: float) -> void:
	if _basket != null and not headless():
		_basket.scale = _basket.scale.lerp(Vector3.ONE, 1.0 - exp(-settle * delta))
	if not is_host():
		return
	_cooldown = maxf(_cooldown - delta * stat("tempo", 1.0), -delta)
	var service := mobs()
	if _cooldown > 0.0 or service == null:
		return
	if (service.in_range(ground_point(), reach()) as Array).is_empty():
		return
	_cooldown += interval
	torens.host_act(self, -1, 0.0)


func play_act(_target: int, _target_pos: Vector3, _delay: float) -> void:
	if _basket != null and not headless():
		_basket.scale = Vector3(1.0, flare, 1.0)
	torens.announce_fired(self, ground_point())
	var service := mobs()
	if not is_host() or service == null:
		return
	var dps := stat("schade", burn_dps)
	var seconds := burn_seconds * maxf(1.0 + torens.kind_bonus(self, "kracht"), 0.1)
	for id: int in service.in_range(ground_point(), reach()):
		if service.has_method("burn"):
			service.burn(id, dps, seconds, builder, StringName("toren." + self.id))
		else:
			torens.host_damage(self, id, dps * interval)
