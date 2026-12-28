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


func fresh() -> Dictionary:
	return {"doing": &"", "left": first_seconds, "peer": 0, "from": Vector3.ZERO, "to": Vector3.ZERO, "locked": false}


func host_step(spirit: int, mine: Dictionary, mobs: Object, delta: float) -> void:
	var home: Variant = mobs.road_position_of(spirit)
	if home == null:
		return
	mine["left"] = float(mine["left"]) - delta
	var over := float(mine["left"]) <= 0.0
	if mine["doing"] != &"":
		mobs.pace(spirit, 0.0, 0.2)
	match mine["doing"]:
		&"":
			if over:
				mine["left"] = 0.2
				_look_for(spirit, mine, mobs, home)
		&"loer":
			if not mine["locked"]:
				_follow(mine, home)
				mobs.face(spirit, mine["to"])
				if float(mine["left"]) <= lock_seconds:
					mine["locked"] = true
					tell(&"aim", spirit, {"to": mine["to"], "seconds": lock_seconds + air_seconds})
			if over:
				mine["from"] = home + mobs.stray_of(spirit)
				mobs.act(spirit, &"sprong")
				_go(mine, &"sprong", air_seconds)
				tell(&"leap", spirit, {"to": mine["to"], "seconds": air_seconds})
		&"sprong":
			var share := clampf(1.0 - float(mine["left"]) / maxf(air_seconds, 0.05), 0.0, 1.0)
			var at := (mine["from"] as Vector3).lerp(mine["to"], share) + Vector3.UP * height * 4.0 * share * (1.0 - share)
			mobs.stray(spirit, at - home)
			if over:
				_land(spirit, mine, mobs)
		&"rust":
			if over:
				mobs.act(spirit, &"")
				mine["doing"] = &"terug"
		&"terug":
			if step_home(spirit, mobs, home_speed, delta):
				_go(mine, &"", every_seconds)


func _go(mine: Dictionary, doing: StringName, seconds: float) -> void:
	mine["doing"] = doing
	mine["left"] = seconds


func _look_for(spirit: int, mine: Dictionary, mobs: Object, home: Vector3) -> void:
	for near in streken.kolvers_near(home, reach, rise):
		if float(near["far"]) < too_near or streken.spared(near["peer"]):
			continue
		if not streken.clear_between(mobs.position_of(spirit), (near["pos"] as Vector3) + Vector3.UP):
			continue
		mine["peer"] = near["peer"]
		mine["to"] = streken.ground_at(near["pos"])
		mine["locked"] = false
		_go(mine, &"loer", warn_seconds)
		mobs.act(spirit, &"loer")
		tell(&"howl", spirit, {"to": mine["to"], "seconds": warn_seconds, "peer": near["peer"]})
		return


## The place it means to land follows its victim, as far as it can leap.
func _follow(mine: Dictionary, home: Vector3) -> void:
	for near in streken.kolvers_near(home, reach + 3.0, rise + 1.5):
		if near["peer"] == mine["peer"]:
			mine["to"] = streken.ground_at(near["pos"])


func _land(spirit: int, mine: Dictionary, mobs: Object) -> void:
	var at: Vector3 = mine["to"]
	var away: Vector3 = at - (mine["from"] as Vector3)
	away.y = 0.0
	away = away.normalized()
	var hit := 0
	for near in streken.kolvers_near(at, hit_radius, 1.6):
		if streken.throw_kolver(near["peer"], away * throw_away + Vector3.UP * throw_up, daze_seconds, mobs.kind_of(spirit)):
			hit += 1
	mobs.act(spirit, &"loer")
	_go(mine, &"rust", rest_seconds)
	tell(&"land", spirit, {"pos": at, "hit": hit})


func host_hit(spirit: int, amount: float, source: StringName) -> void:
	var mine := mind_of(spirit)
	var mobs := streken.mobs()
	if mine["doing"] != &"loer" or source != &"bal" or mobs == null or mobs.hp_of(spirit) <= 0.0:
		return
	if amount >= mobs.max_hp_of(spirit) * foil_share:
		mobs.act(spirit, &"")
		mobs.face(spirit, null)
		mine["doing"] = &"terug"
		tell(&"foiled", spirit)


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
