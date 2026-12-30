extends "res://modules/streken/streek.gd"
## The bullebak's stamp. A kolver comes near: it stops, rears up (a ring closes
## on how far it will reach), and brings its foot down. Whoever stands within
## the ring on the ground is thrown and dazed. Jump at the right moment, or be
## elsewhere.

## It stamps when a kolver is within this many metres.
@export var trigger := 4.5
## The stamp reaches this far, in metres.
@export var radius := 5.5
## Seconds it rears up first.
@export var warn_seconds := 1.1
## Kolvers with their feet higher than this above its own are over it.
@export var clear_height := 0.6
## Speed it gives a kolver, away from it and up, in m/s.
@export var throw_away := 10.0
@export var throw_up := 7.0
@export var daze_seconds := 1.3
## Seconds between two stamps, and before the first.
@export var every_seconds := 6.0
@export var first_seconds := 1.0
## Seconds it stands still after it.
@export var rest_seconds := 0.7
## What its body does meanwhile (geesten.gd, ACTS).
@export var act: StringName = &"stamp"


func rule() -> String:
	return "Stamp"


func number(key: String) -> float:
	return streken.act_number(act) if key == "act" else super(key)


func told(what: StringName, place: Vector3, a: float, b: float) -> Dictionary:
	match what:
		&"raised":
			return {"pos": place, "radius": a, "seconds": b}
		&"stamped":
			return {"pos": place, "radius": a}
	return {}


func hear(what: StringName, data: Dictionary) -> void:
	match what:
		&"raised":
			streken.ring(data["pos"], data["radius"], data["seconds"])
			emit(&"mob.raised", data)
		&"stamped":
			streken.wave(data["pos"], data["radius"])
			emit(&"mob.stamped", data)
