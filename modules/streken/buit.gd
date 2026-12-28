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


func fresh() -> Dictionary:
	return {"doing": &"", "left": look_seconds, "ball": -1, "stof": "", "kind": ""}


func host_step(spirit: int, mine: Dictionary, mobs: Object, delta: float) -> void:
	var balls := streken.ctx.service(&"balls")
	var home: Variant = mobs.road_position_of(spirit)
	if home == null or balls == null or not balls.has_method("ball_kind"):
		return
	mine["left"] = float(mine["left"]) - delta
	var over := float(mine["left"]) <= 0.0
	match mine["doing"]:
		&"":
			if over:
				mine["left"] = look_seconds
				var ball := _find(balls, home, mobs)
				if ball >= 0:
					mine["ball"] = ball
					mine["doing"] = &"heen"
					mine["left"] = patience
		&"heen":
			mobs.pace(spirit, 0.0, 0.2)
			var found: Variant = balls.ball_position(mine["ball"])
			if found == null or over or not _still(balls, mine["ball"]):
				mine["doing"] = &"terug"
				return
			var at: Vector3 = (home as Vector3) + mobs.stray_of(spirit)
			if Vector2(at.x - found.x, at.z - found.z).length() > grab_reach:
				step_to(spirit, mobs, found, run_speed, delta)
				return
			mine["stof"] = str(balls.ball_kind(mine["ball"]))
			mine["kind"] = mobs.kind_of(spirit)
			balls.remove_ball(mine["ball"])
			mobs.carry(spirit, mine["stof"])
			mobs.act(spirit, &"grijp")
			mine["doing"] = &"grijp"
			mine["left"] = grab_seconds
			tell(&"stole", spirit, {"stof": mine["stof"]})
		&"grijp":
			mobs.pace(spirit, 0.0, 0.2)
			if over:
				mobs.act(spirit, &"draag")
				mine["doing"] = &"terug"
		&"terug":
			mobs.pace(spirit, 0.0, 0.2)
			if step_home(spirit, mobs, run_speed, delta):
				mine["ball"] = -1
				mine["left"] = look_seconds
				mine["doing"] = &"" if mine["stof"] == "" else &"weg"
		&"weg":
			mobs.pace(spirit, loot_pace, 0.2)


func _find(balls: Object, at: Vector3, mobs: Object) -> int:
	var best := -1
	var best_far := reach
	for ball: int in balls.ball_ids():
		var pos: Vector3 = balls.ball_position(ball)
		var far := Vector2(pos.x - at.x, pos.z - at.z).length()
		if far >= best_far or absf(pos.y - at.y) > rise or _claimed(ball):
			continue
		if not mobs.STOFFEN.has(str(balls.ball_kind(ball))) or str(balls.ball_kind(ball)) == "" or not _still(balls, ball):
			continue
		if not streken.clear_between(at + Vector3.UP * 0.5, pos + Vector3.UP * 0.3):
			continue
		best = ball
		best_far = far
	return best


func _claimed(ball: int) -> bool:
	for mine: Dictionary in mind.values():
		if mine["ball"] == ball:
			return true
	return false


func _still(balls: Object, ball: int) -> bool:
	var velocity: Variant = balls.ball_velocity(ball)
	return velocity is Vector3 and (velocity as Vector3).length() <= still_speed


func host_gone(spirit: int, at: Vector3, beaten: bool) -> void:
	var mine: Dictionary = mind.get(spirit, {})
	var stof := str(mine.get("stof", ""))
	mind.erase(spirit)
	if stof == "":
		return
	var data := {"id": spirit, "kind": mine["kind"], "pos": at, "stof": stof}
	if beaten:
		var balls := streken.ctx.service(&"balls")
		if balls != null:
			balls.spawn_ball(at + Vector3.UP * 0.2, Vector3.ZERO, stof)
	streken.tell(self, &"dropped" if beaten else &"lost", data)


func hear(what: StringName, data: Dictionary) -> void:
	match what:
		&"stole":
			emit(&"mob.stole", data)
		&"dropped":
			emit(&"mob.dropped", data)
		&"lost":
			emit(&"mob.carried_off", data)
