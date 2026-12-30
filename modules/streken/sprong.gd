extends "res://modules/streken/streek.gd"
## The weerwolf's leap. A kolver near its road, in sight and on about the same
## level: it stops, crouches and howls (act "loer", a ring at the place it means
## to land), then leaps there (act "sprong"). The place is fixed `lock_seconds`
## before it leaves the ground, so who moves in time is not there. Who is gets
## thrown and dazed. Then it runs back to its road and on.
##
## High ground is safe, and so is a good stroke: a ball that hurts it enough
## while it crouches breaks it off.

## It leaps at kolvers within this many metres.
@export var reach := 13.0
## Not at one nearer than this: it runs past.
@export var too_near := 2.0
## Kolvers more than this above or below it are safe.
@export var rise := 2.2
## Seconds it crouches and howls first.
@export var warn_seconds := 1.0
## It stops following its victim this long before it leaves the ground.
@export var lock_seconds := 0.35
## Seconds it is in the air.
@export var air_seconds := 0.55
## How high it leaps, in metres.
@export var height := 2.6
## Who is within this many metres of where it lands is hit.
@export var hit_radius := 1.8
## Speed it gives a kolver, away from it and up, in m/s.
@export var throw_away := 9.0
@export var throw_up := 6.5
@export var daze_seconds := 1.5
## Seconds it stands still after landing: the moment to hit it.
@export var rest_seconds := 0.8
## How fast it runs back to its road, in m/s.
@export var home_speed := 6.0
## Seconds between one leap and the next, and before the first.
@export var every_seconds := 7.0
@export var first_seconds := 1.5
## A ball that takes this share of its full health while it crouches stops it.
@export_range(0.0, 1.0, 0.05) var foil_share := 0.2


func rule() -> String:
	return "Sprong"


func told(what: StringName, place: Vector3, a: float, b: float) -> Dictionary:
	match what:
		&"howl":
			return {"to": place, "seconds": a, "peer": int(b)}
		&"aim", &"leap":
			return {"to": place, "seconds": a}
		&"land":
			return {"pos": place, "hit": int(a)}
	return {}


func hear(what: StringName, data: Dictionary) -> void:
	match what:
		&"howl":
			emit(&"mob.howl", data)
		&"aim":
			streken.ring(data["to"], hit_radius, data["seconds"])
		&"leap":
			emit(&"mob.leapt", data)
		&"land":
			streken.wave(data["pos"], hit_radius)
			emit(&"mob.landed", data)
		&"foiled":
			emit(&"mob.foiled", data)
