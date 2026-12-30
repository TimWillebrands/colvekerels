extends "res://modules/streken/streek.gd"
## The aardman's theft. A ball of stof that lies still near its road is a ball
## meant for a tower. It leaves its road for it, picks it up, runs on with it,
## and takes it along when it gets to the end. Beat it first and the ball falls
## where it stood.
##
## The ball itself is gone from service "balls" while it is carried, so nobody
## strikes it and no tower eats it; the spirit's body shows it. Off when
## "balls" cannot say what kind a ball is (ball_kind).

## It takes balls within this many metres of where it walks.
@export var reach := 6.0
## Balls more than this above or below it stay where they are.
@export var rise := 1.5
## How fast it runs to a ball and back, in m/s.
@export var run_speed := 5.0
## Near enough to pick it up, in metres.
@export var grab_reach := 0.45
## Seconds it bends over the ball.
@export var grab_seconds := 0.35
## Its pace with a ball on its shoulder, against its own.
@export var loot_pace := 1.2
## A ball that moves faster than this, in m/s, is let go by.
@export var still_speed := 1.0
## Seconds between two looks around.
@export var look_seconds := 0.3
## It gives up on a ball after this many seconds.
@export var patience := 4.0


func rule() -> String:
	return "Buit"


func told(what: StringName, place: Vector3, a: float, _b: float) -> Dictionary:
	var data := {"stof": streken.mobs().STOFFEN[int(a)]}
	if what != &"stole":
		data["pos"] = place
	return data


func hear(what: StringName, data: Dictionary) -> void:
	match what:
		&"stole":
			emit(&"mob.stole", data)
		&"dropped":
			emit(&"mob.dropped", data)
		&"lost":
			emit(&"mob.carried_off", data)
