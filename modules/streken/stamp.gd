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


func fresh() -> Dictionary:
	return {"doing": &"", "left": first_seconds}


func host_step(spirit: int, mine: Dictionary, mobs: Object, delta: float) -> void:
	var home: Variant = mobs.road_position_of(spirit)
	if home == null:
		return
	mine["left"] = float(mine["left"]) - delta
	var over := float(mine["left"]) <= 0.0
	match mine["doing"]:
		&"":
			if over:
				mine["left"] = 0.15
				if not streken.kolvers_near(home, trigger, 2.0).is_empty():
					mine["doing"] = &"op"
					mine["left"] = warn_seconds
					mobs.act(spirit, act)
					tell(&"raised", spirit, {"pos": home, "radius": radius, "seconds": warn_seconds})
		&"op":
			mobs.pace(spirit, 0.0, 0.2)
			if over:
				_bring_down(spirit, mobs, home)
				mine["doing"] = &"neer"
				mine["left"] = rest_seconds
		&"neer":
			mobs.pace(spirit, 0.0, 0.2)
			if over:
				mobs.act(spirit, &"")
				mine["doing"] = &""
				mine["left"] = pause_of(spirit, mobs)


## Seconds until the next one.
func pause_of(_spirit: int, _mobs: Object) -> float:
	return every_seconds


func _bring_down(spirit: int, mobs: Object, at: Vector3) -> void:
	for near in streken.kolvers_near(at, radius, 2.0):
		var pos: Vector3 = near["pos"]
		# Over it is over the ground they are on, not over its feet: a slope
		# is no way out.
		if pos.y - streken.ground_at(pos, 0.3, 4.0).y > clear_height:
			continue
		var away := Vector3(pos.x - at.x, 0.0, pos.z - at.z)
		away = away.normalized() if away.length() > 0.05 else Vector3.BACK
		streken.throw_kolver(near["peer"], away * throw_away + Vector3.UP * throw_up, daze_seconds, mobs.kind_of(spirit))
	tell(&"stamped", spirit, {"pos": at, "radius": radius})


func hear(what: StringName, data: Dictionary) -> void:
	match what:
		&"raised":
			streken.ring(data["pos"], data["radius"], data["seconds"])
			emit(&"mob.raised", data)
		&"stamped":
			streken.wave(data["pos"], data["radius"])
			emit(&"mob.stamped", data)
