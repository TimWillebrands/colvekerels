extends "res://core/module.gd"
## Goes through the whole agenda of the dunes, as the ruleset has it: every
## point must come, be done by what it asks for and make room for the next. And
## what the first minutes lean on: skittles that sleep on the road without
## beginning the match, one nest awake and two asleep, towers that are empty
## until they are fed.
##
##   godot --headless --path . -- --solo --ruleset=duinen --with=test:res://tests/agenda_module.gd
##
## Prints AGENDA PASS or AGENDA FAIL and exits 0 or 1.

var _failed := false
var _over: Array[Dictionary] = []
var _lanes: Dictionary = {}

var _agenda: Object
var _mobs: Object
var _waves: Object
var _me := 0


func _module_setup() -> void:
	ctx.bus.on(&"agenda.point", func(data: Dictionary) -> void: _over.append(data))
	ctx.bus.on(&"mob.spawned", func(data: Dictionary) -> void: _lanes[_mobs.lane_of(int(data["id"]))] = true)


func _module_start() -> void:
	_agenda = ctx.service(&"agenda")
	_mobs = ctx.service(&"mobs")
	_waves = ctx.service(&"waves")
	_me = ctx.net.local_id()
	_run()


func _run() -> void:
	var kolvers := ctx.service(&"kolvers")
	var progress := ctx.service(&"progress")
	var treasury := ctx.service(&"treasury")
	var towers := ctx.service(&"towers")
	await _wait(0.6)

	# The skittles
	_expect_point("kegels")
	var skittles: Array = _mobs.ids().filter(func(id: int) -> bool: return not _is_nest(id))
	_check(skittles.size() == 6, "six spirits sleep on the road (%d)" % skittles.size())
	var where: Vector3 = _mobs.position_of(skittles[0])
	_check(_waves.targets().filter(func(t: Dictionary) -> bool: return t["asleep"]).size() == 2, "two nests sleep, one is awake")
	for id: int in skittles.slice(0, 5):
		_mobs.damage(id, 9999.0, _me, &"bal")
	await _wait(0.3)
	_check(int(_agenda.now()["have"]) == 5, "five of six count (%s)" % _agenda.now()["have"])
	_check((_mobs.position_of(skittles[5]) as Vector3).distance_to(where) < 6.0, "the last one sleeps on")
	var coins := int(treasury.coins())
	_mobs.damage(skittles[5], 9999.0, _me, &"bal")
	await _next("toren", "kegels")
	_check(int(treasury.coins()) >= coins + 30, "the point pays (%d, was %d)" % [treasury.coins(), coins])
	_check(_waves.phase() == &"wacht", "and nothing has begun: %s" % _waves.phase())

	# A tower, empty until it is fed
	_check(bool(towers.can_place("pijltoren", _ground(_agenda.now()["place"])).get("ok", false)) or _is_far(towers), "a tower may stand where the agenda says")
	towers.get("_set").spawn({
		"kind": "pijltoren", "pos": _agenda.now()["place"], "yaw": 0.0, "by": _me, "paid": 0, "total": 0.1, "left": 0.1, "ready": false})
	await _next("voeren", "toren")
	var tower: int = towers.ids()[0]
	_check(is_zero_approx(float(towers.info(tower)["load"])), "a new tower is empty (%s)" % towers.info(tower)["load"])
	var veins: Array = ctx.service(&"supply").veins().filter(func(v: Dictionary) -> bool: return v["stof"] == towers.info(tower)["stof"])
	_check(veins.any(func(v: Dictionary) -> bool: return (v["pos"] as Vector3).distance_to(_agenda.now()["place"]) < 6.0 and int(v["ready"]) > 0),
			"where the agenda sends you lies what it eats")
	ctx.bus.emit(&"tower.fed", {"id": tower, "by": _me, "call": &"raak"})
	await _next("aanvang", "voeren")

	# The first attack: only from the nest that is awake
	_lanes.clear()
	_waves.request_next()
	await _next("bezoek", "aanvang")
	await _wait(8.0)
	_check(_lanes.keys() == [0], "only the nest in the wood sends spirits: %s" % [_lanes.keys()])
	await _kill_until("bevordering", 40.0)
	_check(_agenda.now().get("id") == "bevordering", "five visitors down (%s)" % _agenda.now().get("id"))

	# The book
	for node: Dictionary in progress.web_nodes(_me):
		if node["available"]:
			progress.request_web_node(node["id"])
			break
	await _next("gilde", "bevordering")
	for node: Dictionary in progress.team_nodes():
		if node["available"]:
			progress.request_team_node(node["id"])
			break
	await _next("uitzicht", "gilde")

	# The lookout, and the nest under it
	var kolver: Node3D = kolvers.local_kolver()
	_check(kolver != null, "the kolver is there")
	if kolver != null:
		kolver.global_position = (_agenda.now()["place"] as Vector3) + Vector3.UP * 1.5
	await _next("huisvrede", "uitzicht")
	_mobs.damage(_nest(0), 99999.0, _me, &"bal")
	await _next("afstand", "huisvrede")
	_check(_waves.targets().filter(func(t: Dictionary) -> bool: return t["asleep"]).size() == 1, "a broken nest wakes the next")

	# Only a far ball will do
	ctx.bus.emit(&"tower.fed", {"id": tower, "by": _me, "call": &"raak"})
	await _wait(0.4)
	_check(_agenda.now().get("id") == "afstand", "a ball from near is not enough")
	ctx.bus.emit(&"tower.fed", {"id": tower, "by": _me, "call": &"kanjer"})
	await _next("boog", "afstand")

	# Skipped, and dropped by what happens meanwhile
	_agenda.request_skip()
	await _wait(0.3)
	_check(_agenda.now().get("id") == "molen" and _over.back()["passed"], "a point can be passed over (%s)" % _agenda.now().get("id"))
	_mobs.damage(_nest(1), 99999.0, _me, &"bal")
	await _wait(0.4)
	_waves.request_next()
	await _wait(0.4)
	_mobs.damage(_nest(2), 99999.0, _me, &"bal")
	await _wait(3.0)
	_check(_agenda.now().get("id") == "rondvraag", "three nests down: only the heart is left to speak of (%s)" % _agenda.now().get("id"))
	_waves.request_next()
	await _wait(0.4)
	_mobs.damage(_nest(3), 999999.0, _me, &"bal")
	await _wait(3.0)
	_check(_waves.phase() == &"gewonnen" and _agenda.now().is_empty(), "the meeting is closed (%s, %s)" % [_waves.phase(), _agenda.now().get("id")])

	# Over again, and closed by hand
	_waves.request_restart()
	await _wait(0.8)
	_expect_point("kegels")
	_check(_mobs.ids().filter(func(id: int) -> bool: return not _is_nest(id)).size() == 6, "the skittles stand again")
	_agenda.request_close()
	await _wait(0.3)
	_check(_agenda.now().is_empty(), "the agenda can be closed")
	print("AGENDA %s" % ("FAIL" if _failed else "PASS"))
	get_tree().quit(1 if _failed else 0)


# --- helpers -------------------------------------------------------------------

func _expect_point(id: String) -> void:
	_check(_agenda.now().get("id") == id, "the agenda stands at %s (%s)" % [id, _agenda.now().get("id")])


## Waits for the next point; the one before must have been done, not dropped.
func _next(id: String, before: String) -> void:
	for tick in 60 * 6:
		if _agenda.now().get("id") == id:
			break
		await get_tree().physics_frame
	_expect_point(id)
	_check(not _over.is_empty() and _over.back()["id"] == before and not _over.back()["passed"], "%s was done" % before)
	await _wait(2.4)  # the closing words


func _kill_until(id: String, seconds: float) -> void:
	for tick in int(seconds * 2.0):
		if _agenda.now().get("id") == id:
			return
		for mob: int in _mobs.ids():
			if not _is_nest(mob):
				_mobs.damage(mob, 9999.0, _me, &"bal")
		await _wait(0.5)


func _nest(index: int) -> int:
	return int((_waves.get("_nests") as Array)[index].mob)


func _is_nest(id: int) -> bool:
	return (_waves.get("_nests") as Array).any(func(nest: Object) -> bool: return int(nest.get("mob")) == id)


func _is_far(towers: Object) -> bool:
	return str(towers.can_place("pijltoren", _ground(_agenda.now()["place"])).get("reason", "")) == "Te ver weg"


func _ground(at: Vector3) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(at + Vector3(0.011, 3.0, 0.007), at + Vector3(0.011, -6.0, 0.007), 1))
	return hit.get("position", at)


func _wait(seconds: float) -> void:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _check(good: bool, what: String) -> void:
	print("[agenda] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed = true
