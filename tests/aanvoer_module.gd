extends "res://core/module.gd"
## Checks the supply: veins, feeding by hand and what distance is worth,
## towers that stop when empty and when asleep, mills that find their way to a
## hungry tower over other mills, and the barn.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/aanvoer_baan.tscn --with=torens:res://modules/torens/torens.tscn \
##       --with=aanvoer:res://modules/aanvoer/aanvoer.tscn --with=test:res://tests/aanvoer_module.gd
##
## Prints AANVOER PASS or AANVOER FAIL and exits 0 or 1.

const NepGeesten = preload("res://tests/torens_nep_geesten.gd")

var _failed := false
var _fed: Array[Dictionary] = []
var _hungry: Array[int] = []
var _relayed: Array[Dictionary] = []
var _towers: Object
var _balls: Object
var _me := 1


func _module_setup() -> void:
	ctx.bus.on(&"tower.fed", func(data: Dictionary) -> void: _fed.append(data))
	ctx.bus.on(&"tower.hungry", func(data: Dictionary) -> void: _hungry.append(int(data["id"])))
	ctx.bus.on(&"relay.struck", func(data: Dictionary) -> void: _relayed.append(data))


func _module_start() -> void:
	_run()


func _run() -> void:
	_towers = ctx.service(&"towers")
	_balls = ctx.service(&"balls")
	var supply := ctx.service(&"supply")
	var mods := ctx.service(&"mods")
	if _towers == null or _balls == null or supply == null or mods == null:
		_check(false, "a service is missing")
		_finish()
		return
	_me = ctx.net.local_id()
	await _wait(1.0)

	# Veins
	var iron := _lying("ijzer")
	_check(iron >= 3, "the iron vein starts with balls (%d)" % iron)
	await _wait(3.5)
	_check(_lying("ijzer") == 4, "it stops at ready_max (%d)" % _lying("ijzer"))
	_check(_lying("turf") == 2, "the peat vein has its two (%d)" % _lying("turf"))
	_check((supply.veins() as Array).size() == 2, "veins() knows both")

	# A tower starts half full and runs empty
	var near := await _build("pijltoren", Vector3(-10, 0, -45))
	var info: Dictionary = _towers.info(near)
	_check(is_equal_approx(float(info["load"]), 60.0), "it starts with 60 shots (%s)" % info["load"])
	_check(is_equal_approx(float(info["load_max"]), 120.0), "it holds 120 (%s)" % info["load_max"])

	# By hand: raak, verre raak, kanjer
	_drain(near)
	_check(bool(_towers.info(near)["awake"]) == false, "empty means stopped")
	_check((_towers.hungry() as Array).has(near), "hungry() names it")
	await _strike("ijzer", Vector3(0, 0.3, -45), near)
	_expect_call(&"raak", 40.0)
	_check(bool(_towers.info(near)["awake"]), "fed means at work")
	_drain(near)
	await _strike("ijzer", Vector3(25, 0.3, -45), near)
	_expect_call(&"verre", 80.0)
	_drain(near)
	await _strike("ijzer", Vector3(52, 0.3, -45), near)
	_expect_call(&"kanjer", 120.0)
	var before := _fed.size()
	await _strike("ijzer", Vector3(0, 0.3, -45), near)
	_check(_fed.size() == before, "a full tower takes nothing")
	await _strike("turf", Vector3(0, 0.3, -45), near)
	_check(_fed.size() == before, "nor what it does not eat")

	# Worth more, further, shared
	_drain(near)
	mods.set_source(_me, &"test", {"voer.waarde": 0.5, "voer.ver": 1.0})
	await _strike("ijzer", Vector3(6, 0.3, -45), near)
	_expect_call(&"verre", 120.0)
	mods.set_source(_me, &"test", {})
	_drain(near)
	mods.set_source(_me, &"test", {"toren.nood": 0.25})
	_check(bool(_towers.info(near)["awake"]), "toren.nood keeps an empty tower at work")
	mods.set_source(_me, &"test", {})

	# Asleep
	_towers.feed(near, "ijzer", 1.0, _me)
	_towers.sleep(near, 0.6)
	_check(not bool(_towers.info(near)["awake"]), "asleep it does nothing")
	await _wait(0.8)
	_check(bool(_towers.info(near)["awake"]), "and it wakes up")

	# Mills: one by the vein, one halfway, a hungry tower beyond the first's reach
	_clear_balls("ijzer")
	_drain(near)
	_fed.clear()
	var first := await _build("kolfmolen", Vector3(42.5, 0, -45))
	var second := await _build("kolfmolen", Vector3(18, 0, -48))
	await _until(func() -> bool: return _fed.size() >= 2, 25.0)
	_check(_fed.size() >= 2, "two mills in a row feed the far tower (%d)" % _fed.size())
	_check(_relayed.any(func(data: Dictionary) -> bool: return int(data["id"]) == first)
			and _relayed.any(func(data: Dictionary) -> bool: return int(data["id"]) == second), "both struck")
	if not _fed.is_empty():
		_check(_fed.all(func(data: Dictionary) -> bool: return data["call"] == &"raak"), "a mill's ball counts once")
	await _until(func() -> bool: return float(_towers.info(near)["load"]) >= 100.0, 20.0)
	await _wait(6.0)
	_check(int(supply.held(first)) + int(supply.held(second)) >= 6, "with everyone full they keep what they have (%d, %d)" % [supply.held(first), supply.held(second)])

	# The barn takes what nobody needs, and gives it back
	var barn := await _build("voorraadschuur", Vector3(30, 0, -56))
	await _until(func() -> bool: return int(supply.held(barn)) >= 4, 25.0)
	_check(int(supply.held(barn)) >= 4, "the barn fills (%d)" % supply.held(barn))

	# A soul for a tower
	_drain(near)
	mods.set_source(_me, &"test", {"ziel.voer": 5.0})
	await _wait(0.4)
	_fed.clear()
	ctx.bus.emit(&"mob.died", {"id": 99, "kind": "nekker", "pos": Vector3(-10, 0, -40), "by": _me, "source": &"bal", "reward": 0})
	await _wait(0.1)
	_check(_fed.any(func(data: Dictionary) -> bool: return is_equal_approx(float(data["shots"]), 5.0)), "ziel.voer puts five shots in it")
	mods.set_source(_me, &"test", {})

	# Starting over
	ctx.bus.emit(&"match.reset", {})
	await _wait(0.6)
	_check(_towers.count() == 0, "a new match has no towers")
	_check(_lying("ijzer") == 3, "and fresh veins (%d)" % _lying("ijzer"))
	_finish()


# --- helpers -------------------------------------------------------------------

func _build(kind: String, at: Vector3) -> int:
	# Straight into the set: where a tower may stand is torens_module's to check.
	var id: int = _towers.get("_set").spawn({
		"kind": kind, "pos": at, "yaw": 0.0, "by": _me, "paid": 0, "total": 0.1, "left": 0.1, "ready": false})
	await _wait(0.4)
	return id


func _drain(id: int) -> void:
	((_towers.get("_towers") as Dictionary)[id] as Node).set("food", 0.0)


## Puts a ball down, strikes it as a kolver would and waits for it to arrive.
func _strike(stof: String, from: Vector3, tower: int) -> void:
	var ball := int(_balls.spawn_ball(from, Vector3.ZERO, stof))
	await get_tree().physics_frame
	ctx.bus.emit(&"stroke.struck", {"peer": _me, "ball": ball, "kind": "drijfslag", "power": 1.0})
	var way: Vector3 = (_towers.info(tower)["pos"] as Vector3) - from
	_balls.strike_ball(ball, Vector3(way.x, 0.0, way.z).normalized() * 34.0 + Vector3.UP * 4.0, 1.0)
	await _wait(3.2)
	_balls.remove_ball(ball)
	await get_tree().physics_frame


func _expect_call(call: StringName, shots: float) -> void:
	var last: Dictionary = _fed.back() if not _fed.is_empty() else {}
	_check(last.get("call", &"") == call and is_equal_approx(float(last.get("shots", 0.0)), shots),
			"%s gives %d shots (%s, %s from %.0f m)" % [call, int(shots), last.get("call"), last.get("shots"), float(last.get("metres", 0.0))])


func _lying(stof: String) -> int:
	var count := 0
	for ball: int in _balls.ball_ids():
		if _balls.ball_kind(ball) == stof:
			count += 1
	return count


func _clear_balls(stof: String) -> void:
	for ball: int in _balls.ball_ids():
		if _balls.ball_kind(ball) == stof:
			_balls.remove_ball(ball)


func _wait(seconds: float) -> void:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _until(done: Callable, seconds: float) -> void:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return
		await get_tree().physics_frame


func _check(good: bool, what: String) -> void:
	print("[aanvoer] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed = true


func _finish() -> void:
	print("AANVOER %s" % ("FAIL" if _failed else "PASS"))
	get_tree().quit(1 if _failed else 0)
