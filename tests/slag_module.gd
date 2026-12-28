extends "res://core/module.gd"
## Checks what the kinds of stroke are, through the services and the bus: the
## cooldown for the local player and on the host, how a rolled ball grows with
## the distance it really rolled and cools when it is slow, the drijfslag's
## distance bonus, and that only a stroke with an impact makes one, where
## stroke.predict() says it lands. On a floor and a straight road of its own,
## far above the level:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##     --level=res://tests/kaasmarkt_baan.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=test:res://tests/slag_module.gd
##
## Expectations follow the kinds' own numbers, so tuning does not break it.
## Prints SLAG PASS or SLAG FAIL and exits 0 or 1.

const Clock = preload("res://core/clock.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 300.0, 0.0)
const LANE := 7

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false}


## Stands in for the bouwmenu module.
class NepMenu extends RefCounted:
	var hand := "pijltoren"

	func selected() -> String:
		return hand

	func pick(id: String) -> bool:
		hand = id
		return true

	func wheel_open() -> bool:
		return false


var _brain := ScriptedBrain.new()
var _failed := false
var _struck: Array[Dictionary] = []
var _hits: Array[Dictionary] = []
var _denied := 0
var _impacts := 0
var _me := 1
var _stroke: Object
var _balls: Object
var _mobs: Object
var _mods: Object
var _kolver: Node3D


func _module_setup() -> void:
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _struck.append(data))
	ctx.bus.on(&"stroke.denied", func(_data: Dictionary) -> void: _denied += 1)
	ctx.bus.on(&"mob.struck", func(data: Dictionary) -> void: _hits.append(data))
	ctx.bus.on(&"mob.impact", func(_data: Dictionary) -> void: _impacts += 1)


func _module_start() -> void:
	_stroke = ctx.service(&"stroke")
	_balls = ctx.service(&"balls")
	_mobs = ctx.service(&"mobs")
	_mods = ctx.service(&"mods")
	_me = ctx.net.local_id()
	var kolvers := ctx.service(&"kolvers")
	var arena := ctx.service(&"arena")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null or arena.markers(&"pad").is_empty():
		await get_tree().physics_frame
	_kolver = kolvers.local_kolver()
	_build(arena)
	await _ticks(2)
	_contract()
	await _cooldown()
	await _host_refuses()
	await _roll_grows()
	await _slow_cools()
	await _crawl_stays_cold()
	await _never_cools()
	await _roll_passes()
	await _far_drive()
	await _who_impacts()
	await _ratel()
	print("SLAG FAIL" if _failed else "SLAG PASS")
	get_tree().quit(1 if _failed else 0)


# --- cases -------------------------------------------------------------------

func _contract() -> void:
	var kinds: Array = _stroke.kinds()
	var whole := kinds.size() == 3 and kinds.all(func(kind: Dictionary) -> bool:
		return kind.has_all(["id", "label", "hint", "icon", "cooldown"]) and float(kind["cooldown"]) > 0.0)
	_expect("kinds() lists three strokes, whole", whole, kinds.map(func(kind: Dictionary) -> String: return kind["id"]))
	var menu := NepMenu.new()
	ctx.provide(&"buildmenu", menu)
	_expect("select() takes a kind and puts away the building", _stroke.select("boog")
			and _stroke.current_kind() == "boog" and menu.hand == "", [_stroke.current_kind(), menu.hand])
	ctx.withdraw(&"buildmenu")
	_expect("select() refuses an unknown kind", not _stroke.select("hak") and _stroke.current_kind() == "boog", _stroke.current_kind())


## A stroke that needs a bonus and goes on for as long as the button is held.
func _ratel() -> void:
	await _ticks(240)
	_struck.clear()
	_ask("ratel")
	await _ticks(3)
	_expect("the host refuses a stroke the player does not have", _struck.is_empty(), _struck.size())
	_stroke.select("rol")
	_mods.set_source(_me, &"test", {"slag.ratel": 1.0})
	await _ticks(2)
	_expect("its bonus brings it and takes it up", _stroke.current_kind() == "ratel" and _stroke.kinds().size() == 4, _stroke.kind_ids())
	var lying: int = _balls.spawn_ball(_kolver.global_position + Vector3(0, 0.3, -0.6), Vector3.ZERO)
	var ways: Array[Vector3] = []
	var seen := 0
	for tick in 120:
		if float(_stroke.cooldown()["left"]) <= 0.0:
			_stroke.request_strike("ratel", 0.05)
		await _ticks(1)
		if _struck.size() > seen:
			seen = _struck.size()
			var velocity: Variant = _balls.ball_velocity(int(_struck[-1]["ball"]))
			if velocity is Vector3:
				ways.append((velocity as Vector3).normalized())
	var wanted := 2.0 / _of("ratel", "cooldown")
	_expect("it strikes once every cooldown", absf(_struck.size() - wanted) <= 2.0, "%d, wanted about %.0f" % [_struck.size(), wanted])
	_expect("always in full, and never the ball that lies there", _struck.all(func(told: Dictionary) -> bool:
		return float(told["power"]) == 1.0 and int(told["ball"]) != lying), "")
	var widest := 0.0
	for a in ways:
		for b in ways:
			widest = maxf(widest, rad_to_deg(a.angle_to(b)))
	var most := 2.0 * _of("ratel", "spread_deg") + 1.0
	_expect("its balls stray, within the spread", widest > 0.3 and widest <= most, "%.1f degrees, at most %.1f" % [widest, most])
	_expect("nobody can play them", _struck.all(func(told: Dictionary) -> bool:
		return _balls.ball_position(int(told["ball"])) == null or _balls.is_loose(int(told["ball"]))), "")
	var before: int = _balls.ball_count()
	await _ticks(180)
	_expect("they go by themselves, the ball that lay there stays", _balls.ball_count() < before
			and _struck.all(func(told: Dictionary) -> bool: return _balls.ball_position(int(told["ball"])) == null)
			and _balls.ball_position(lying) != null, _balls.ball_count())
	_mods.set_source(_me, &"test", {})
	await _ticks(2)
	_expect("without its bonus the first stroke is in hand", _stroke.current_kind() == "drijf", _stroke.current_kind())
	_balls.remove_ball(lying)


func _cooldown() -> void:
	await _stand()
	var total := _of("rol", "cooldown")
	_expect("ready at first", float(_stroke.cooldown()["left"]) == 0.0, _stroke.cooldown())
	_struck.clear()
	_expect("the first stroke goes", _stroke.request_strike("rol", 0.5), "")
	await _ticks(2)
	_near("its cooldown runs", float(_stroke.cooldown()["left"]), total, 0.1)
	_near("out of its total", float(_stroke.cooldown()["total"]), total, 0.001)
	_expect("a second one is refused", not _stroke.request_strike("rol", 0.5), "")
	_expect("another kind too", not _stroke.request_strike("drijf", 0.5), "")
	await _ticks(2)
	_expect("one ball was struck, two tries denied", _struck.size() == 1 and _denied == 2, "%d struck, %d denied" % [_struck.size(), _denied])
	var began := Clock.now()
	while float(_stroke.cooldown()["left"]) > 0.0:
		await _ticks(1)
	_near("it ends in time", Clock.now() - began, total, 0.15)
	_mods.set_source(_me, &"test", {"slag.herstel": 1.0})
	_stroke.request_strike("rol", 0.5)
	_near("slag.herstel 1.0 halves it", float(_stroke.cooldown()["total"]), total * 0.5, 0.001)
	_mods.set_source(_me, &"test", {})
	await _ticks(2)
	_expect("the next stroke goes", _struck.size() == 2, _struck.size())
	await _ready_again()


## Past the local check, as a peer that cheats or lags would.
func _host_refuses() -> void:
	await _ticks(240)
	_struck.clear()
	var total := _of("rol", "cooldown")
	var early := float(_stroke.get(&"early_seconds"))
	_ask("rol")
	await _ticks(3)
	_denied = 0
	_ask("drijf")
	await _ticks(1)
	_near("a refused player is told how long the club still rests", float(_stroke.cooldown()["left"]), total - 4.0 / 60.0, 0.05)
	_expect("and hears it as a refusal", _denied == 1, _denied)
	await _ticks(int((total - early) * 60.0) - 11)
	_ask("rol")
	await _ticks(3)
	_expect("the host refuses strokes that come too soon", _struck.size() == 1, _struck.size())
	await _ticks(12)
	_ask("rol")
	await _ticks(3)
	_expect("and lets one through that is a little early", _struck.size() == 2, _struck.size())
	await _ticks(240)
	_struck.clear()
	var seconds := 10.0
	for tick in int(seconds * 60.0):
		_ask("rol")
		await _ticks(1)
	var most := int((seconds + early) / total) + 1
	_expect("asking every tick is no faster than the cooldown", _struck.size() > 1 and _struck.size() <= most, "%d in %d s, at most %d" % [_struck.size(), seconds, most])
	await _clean()


func _roll_grows() -> void:
	await _ticks(240)  # the host still counts the strokes above
	var ball := await _strike("rol", 1.0, 0.0)
	var start: Vector3 = _balls.ball_position(ball)
	var last := 0.0
	var steady := true
	var stages := {}
	var worst := 0.0
	var full := {}
	while _balls.ball_in_play(ball) and _stroke.boost(ball)["heat"] < 3.0:
		await _ticks(1)
		var now: Dictionary = _stroke.boost(ball)
		var really := (_balls.ball_position(ball) as Vector3).distance_to(start)
		worst = maxf(worst, absf(float(now["rolled"]) + float(now["flown"]) - really))
		steady = steady and float(now["damage"]) >= last
		last = float(now["damage"])
		stages[ceili(float(now["heat"]))] = float(now["rolled"])
		full = now
	_expect("the rolled distance is the real one", worst < 1.0, "at most %.2f m off" % worst)
	_expect("damage never drops on the way", steady, "")
	_expect("it passes the three stages", stages.has(1) and stages.has(2) and stages.has(3), stages)
	_near("fully hot at", float(full["rolled"]), _of("rol", "blazing_at"), 1.0)
	_near("then its damage is", float(full["damage"]), _of("rol", "damage") * _of("rol", "rolled_damage"), 0.01)
	_expect("still fast enough to hurt", (_balls.ball_velocity(ball) as Vector3).length() > 8.0, "%.1f m/s" % (_balls.ball_velocity(ball) as Vector3).length())
	_balls.deflect_ball(ball, Vector3.ZERO)
	var waited := 0
	while _balls.ball_in_play(ball) and waited < 1800:
		await _ticks(1)
		waited += 1
	_expect("at rest it is nobody's stroke", _stroke.boost(ball)["kind"] == "" and not _balls.ball_in_play(ball), _stroke.boost(ball))
	await _clean()


## A blazing ball that slows down loses its power while it still rolls, and
## gets it back when it is fast again.
func _slow_cools() -> void:
	var limit := _of("rol", "cools_below")
	_expect("the Rolslag cools below a speed", limit > 0.0, limit)
	var ball := await _strike("rol", 1.0, 100.0)
	await _roll_at(ball, limit * 3.0, func() -> bool: return _stroke.boost(ball)["heat"] >= 3.0)
	# On for as far again: a longer run does not make it cool any later.
	var far := float(_balls.ball_rolled(ball)) * 2.0
	await _roll_at(ball, limit * 3.0, func() -> bool: return _balls.ball_rolled(ball) >= far)
	_near("ball_speed() is how fast it rolls", _balls.ball_speed(ball), limit * 3.0, 0.2)
	_near("a fast ball blazes", _balls.ball_heat(ball), 3.0, 0.001)
	var from := float(_balls.ball_rolled(ball))
	var whole := _of("rol", "blazing_at") / _of("rol", "cooling_rate")
	var last := {"heat": 3.0, "damage": INF, "pass": 0.0}
	var falls := [true]
	var took := await _roll_at(ball, limit * 0.8, func() -> bool:
		var now: Dictionary = _stroke.boost(ball)
		falls[0] = falls[0] and now["heat"] <= last["heat"] and now["damage"] <= last["damage"] and now["pass"] >= last["pass"]
		last = now
		return now["heat"] <= 0.0)
	_near("a slow one is cold after blazing_at / cooling_rate seconds", took, whole, 0.1)
	_expect("its power only falls on the way", falls[0], "")
	var cold: Dictionary = _stroke.boost(ball)
	_near("then its damage is the kind's own", float(cold["damage"]), _of("rol", "damage"), 0.001)
	_near("and so is its pass", float(cold["pass"]), _of("rol", "pass_resistance"), 0.001)
	_expect("it still rolls, in the same stroke", _balls.ball_in_play(ball) and cold["kind"] == "rol", cold)
	_near("rolled counts the slow metres too", float(cold["rolled"]) - from, limit * 0.8 * took, 0.5)
	await _roll_at(ball, limit * 0.8, func() -> bool: return _balls.ball_heat(ball) <= 0.0)
	_near("and it looks cold", _balls.ball_heat(ball), 0.0, 0.001)
	from = float(_balls.ball_rolled(ball))
	await _roll_at(ball, limit * 1.2, func() -> bool: return _balls.ball_rolled(ball) >= from + _of("rol", "coloured_at"))
	_near("just above that speed it grows again", float(_stroke.boost(ball)["heat"]), 1.0, 0.1)
	await _clean()


func _crawl_stays_cold() -> void:
	var ball := await _strike("rol", 0.0, 0.0)
	var hottest := [0.0]
	await _roll_at(ball, _of("rol", "cools_below") * 0.9, func() -> bool:
		hottest[0] = maxf(hottest[0], _stroke.boost(ball)["heat"])
		return _balls.ball_rolled(ball) >= _of("rol", "blazing_at"))
	# The stroke itself is a little faster for a tick or two.
	_expect("a ball that crawls all the way to blazing_at stays cold", hottest[0] < 0.1 and _balls.ball_rolled(ball) >= _of("rol", "blazing_at"),
			"heat %.2f after %.0f m" % [hottest[0], _balls.ball_rolled(ball)])
	await _clean()


## With no such speed a ball keeps what it grew, as long as it is in play.
func _never_cools() -> void:
	var soort := _soort("rol")
	var limit := _of("rol", "cools_below")
	soort.set(&"cools_below", 0.0)
	var ball := await _strike("rol", 0.0, 0.0)
	await _roll_at(ball, limit * 0.5, func() -> bool: return _balls.ball_rolled(ball) >= _of("rol", "coloured_at"))
	_near("with cools_below 0 a crawl heats it as well", float(_stroke.boost(ball)["heat"]), 1.0, 0.1)
	await _roll_at(ball, limit * 3.0, func() -> bool: return _stroke.boost(ball)["heat"] >= 3.0)
	_balls.deflect_ball(ball, Vector3.ZERO)
	var kept := true
	while _balls.ball_in_play(ball):
		kept = kept and _stroke.boost(ball)["heat"] == 3.0
		await _ticks(1)
	_expect("and it blazes until it lies still", kept, "")
	soort.set(&"cools_below", limit)
	await _clean()


## The same ball on the same file of spirits, after a short and a long roll.
func _roll_passes() -> void:
	var found: Array = []
	for run: float in [4.0, 32.0]:
		var file: Array[int] = []
		for i in 8:
			file.append(_mobs.stand("kaasdief", LANE, 60.0 + 1.5 * i, 0.0, 100.0))
		await _ticks(10)
		_hits.clear()
		# The road runs north, and so does the ball.
		await _strike("rol", 1.0, 50.5 + run)
		await _ticks(300)
		var through := _hits.size()
		var amount := float(_hits[0]["amount"]) if through > 0 else 0.0
		found.append([through, amount])
		print("[slag] after %.0f m: %d of 8 hit, the first for %.1f" % [run, through, amount])
		await _clean()
	_expect("a long roll goes through more spirits", found[1][0] > found[0][0] and found[1][0] >= 6, found)
	_expect("and hurts the first one more", found[1][1] > found[0][1] * 1.5, found)


## A target near and one far: the far one is hurt more, one spirit only.
func _far_drive() -> void:
	var amounts: Array[float] = []
	for away: float in [10.0, 45.0]:
		var target: int = _mobs.stand("bullebak", LANE, 60.0, 0.0, 100.0)
		var beside: int = _mobs.stand("kaasdief", LANE, 60.0, 1.8, 100.0)
		await _ticks(10)
		_hits.clear()
		_impacts = 0
		var full := float(_mobs.hp_of(beside))
		var middle: Vector3 = _mobs.position_of(target)
		await _strike("drijf", 1.0, 40.0 + away, middle)
		await _ticks(100)
		if _hits.is_empty():
			_expect("a drive hits a bullebak at %.0f m" % away, false, "missed")
			continue
		_expect("a drive at %.0f m hits one spirit, once" % away, _hits.size() == 1 and _hits[0]["id"] == target, _hits.size())
		_near("it flew about that far", float(_hits[0]["flown"]), away, 3.5)
		_expect("nothing around it is hurt", float(_mobs.hp_of(beside)) == full and _impacts == 0, "%d impacts" % _impacts)
		amounts.append(float(_hits[0]["amount"]))
		await _clean()
	print("[slag] a full drive does %s" % [amounts])
	_expect("a long shot hurts more", amounts.size() == 2 and amounts[1] > amounts[0] * 1.3, amounts)


func _who_impacts() -> void:
	for kind: String in _stroke.kind_ids():
		var target: int = _mobs.stand("bullebak", LANE, 60.0, 0.0, 100.0)
		await _ticks(10)
		_impacts = 0
		_hits.clear()
		var at: Vector3 = _mobs.position_of(target)
		var ball: int = _balls.spawn_ball(at + Vector3(0.0, 4.0, 0.0), Vector3.DOWN * 25.0, "klei")
		ctx.bus.emit(&"stroke.struck", {"peer": _me, "ball": ball, "kind": kind, "power": 1.0})
		await _ticks(60)
		var wanted := 1 if _of(kind, "impact") > 0.0 else 0
		_expect("%s makes %d impact(s)" % [kind, wanted], _impacts == wanted and not _hits.is_empty(), "%d, %d hit(s)" % [_impacts, _hits.size()])
		_expect("%s: the ball %s" % [kind, "is gone" if wanted == 1 else "stays"], (_balls.ball_position(ball) == null) == (wanted == 1), _balls.ball_position(ball))
		await _clean()
	await _explodes_where_it_lands()


## A boogslag struck by the player, from a new tee and from a ball that lies
## there, looking level, up and down, from the weakest to the full wind-up.
func _explodes_where_it_lands() -> void:
	var at: Array[Vector3] = []
	var note := func(data: Dictionary) -> void: at.append(data["pos"])
	ctx.bus.on(&"mob.impact", note)
	for lying: bool in [false, true]:
		for power: float in [0.05, 0.4, 1.0]:
			for pitch: float in [-1.2, 0.0, 1.2]:
				await _ready_again()
				_brain.pitch = pitch
				await _stand()
				var lies := -1
				if lying:
					lies = _balls.spawn_ball(_kolver.global_position + Vector3(0.0, 0.3, -0.9), Vector3.ZERO, "klei")
					await _ticks(180)
				at.clear()
				_struck.clear()
				var landing: Variant = _stroke.predict("boog", power)["landing"]
				_stroke.request_strike("boog", power)
				await _ticks(420)
				var what := "boog from %s, wind-up %.2f, looking %.1f" % ["a lying ball" if lying else "the tee", power, pitch]
				if _struck.size() != 1 or at.size() != 1 or not (landing is Vector3):
					_expect(what, false, "%d struck, %d impacts" % [_struck.size(), at.size()])
				else:
					var off := Vector2(at[0].x - landing.x, at[0].z - landing.z).length()
					_expect(what, off < 0.6 and _balls.ball_count() == 0 and (not lying or _struck[0]["ball"] == lies),
							"%.1f m away, %.2f m off, %d balls left" % [Vector2(at[0].x - _kolver.global_position.x, at[0].z - _kolver.global_position.z).length(), off, _balls.ball_count()])
				await _clean()
	_brain.pitch = 0.0
	ctx.bus.off(&"mob.impact", note)


# --- helpers -----------------------------------------------------------------

## A floor, and a straight road north over it, 100 m long.
func _build(arena: Object) -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.WORLD
	ground.position = BASE + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	ground.add_child(shape)
	add_child(ground)
	var pad: Path3D = load("res://bouwdoos/pad.gd").new()
	pad.set(&"lane", LANE)
	pad.set(&"width", 8.0)
	pad.curve = Curve3D.new()
	pad.curve.add_point(BASE + Vector3(0, 0, -50))
	pad.curve.add_point(BASE + Vector3(0, 0, 50))
	(arena.markers(&"pad")[0] as Node).get_parent().add_child(pad)
	ctx.bus.emit(&"arena.loaded", {"path": ""})


func _soort(kind: String) -> Resource:
	for soort: Resource in _stroke.get(&"soorten"):
		if soort.get(&"id") == kind:
			return soort
	return null


## A property of a kind of stroke, from its resource.
func _of(kind: String, property: String) -> float:
	var soort := _soort(kind)
	return float(soort.get(property)) if soort != null else NAN


## Keeps a ball rolling north at this speed until `done` says so, 30 seconds at
## most. The seconds it took.
func _roll_at(ball: int, speed: float, done: Callable) -> float:
	var ticks := 0
	while ticks < 1800:
		var fall: float = (_balls.ball_velocity(ball) as Vector3).y
		_balls.deflect_ball(ball, Vector3(0.0, fall, -speed))
		await _ticks(1)
		ticks += 1
		if done.call():
			break
	return ticks / 60.0


## The kolver on the road's line, `along` metres south of z = -30, looking north.
func _stand(along: float = 0.0) -> void:
	_brain.yaw = 0.0
	_kolver.velocity = Vector3.ZERO
	_kolver.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(0, 0.05, -30.0 + along)))
	await _ticks(10)


## One stroke through the service, aimed at `target` when given. The ball.
func _strike(kind: String, power: float, along: float, target: Variant = null) -> int:
	await _ready_again()
	_brain.pitch = 0.0
	await _stand(along)
	if target is Vector3:
		var eye: Vector3 = ctx.service(&"kolvers").local_aim()["origin"]
		var way: Vector3 = target - eye
		_brain.pitch = atan2(way.y, Vector2(way.x, way.z).length())
		await _ticks(3)
	_struck.clear()
	if not _stroke.request_strike(kind, power):
		_expect("a %s stroke goes" % kind, false, _stroke.cooldown())
		return -1
	await _ticks(1)
	return int(_struck[0]["ball"]) if not _struck.is_empty() else -1


func _ask(kind: String) -> void:
	ctx.net.send_to_host(&"slag:strike", {"kind": kind, "power": 0.5, "yaw": 0.0, "pitch": 0.0})


func _ready_again() -> void:
	while float(_stroke.cooldown()["left"]) > 0.0:
		await _ticks(1)


func _clean() -> void:
	_mobs.clear()
	for id: int in _balls.ball_ids():
		_balls.remove_ball(id)
	await _ticks(5)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _near(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.3f, wanted %.3f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[slag] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true
