extends "res://core/module.gd"
## The first level played by a host and a client, and a third who comes in
## halfway. Run by tests/duinen_net.sh. Everybody must see the same agenda, the
## same sleeping spirits and nests, and the same food in a tower; a client can
## pass over a point, knock on the nest, build, and strike the ball that feeds.
## Prints DUINEN NET PASS or DUINEN NET FAIL and exits 0 or 1.
##
##   --duinen-net=host|client|late

const TOWER_AT := Vector3(49.2, 0.9, -6.7)

var _failed := false
var _heard: Dictionary[String, bool] = {}
var _over: Array[String] = []
var _fed: Array[Dictionary] = []
var _broken := 0

var _agenda: Object
var _mobs: Object
var _waves: Object
var _towers: Object
var _balls: Object


func _module_setup() -> void:
	ctx.net.on_event(&"duinennet:say", func(_sender: int, what: Variant) -> void: _heard[str(what)] = true)
	ctx.net.on_event(&"duinennet:relay", func(_sender: int, what: Variant) -> void:
		ctx.net.broadcast(&"duinennet:say", what))
	ctx.bus.on(&"agenda.point", func(data: Dictionary) -> void: _over.append("%s%s" % [data["id"], " passed" if data["passed"] else ""]))
	ctx.bus.on(&"tower.fed", func(data: Dictionary) -> void: _fed.append(data))
	ctx.bus.on(&"nest.broken", func(_data: Dictionary) -> void: _broken += 1)


func _module_start() -> void:
	_agenda = ctx.service(&"agenda")
	_mobs = ctx.service(&"mobs")
	_waves = ctx.service(&"waves")
	_towers = ctx.service(&"towers")
	_balls = ctx.service(&"balls")
	match str(ctx.args.get("duinen-net", "")):
		"host": await _as_host()
		"client": await _as_client()
		"late": await _as_late()
	print("DUINEN NET FAIL" if _failed else "DUINEN NET PASS")
	get_tree().quit(1 if _failed else 0)


func _as_host() -> void:
	var me := ctx.net.local_id()
	await _hear("looked")
	for id: int in _mobs.ids().filter(func(mob: int) -> bool: return not _is_nest(mob)):
		_mobs.damage(id, 9999.0, me, &"bal")
	await _until(func() -> bool: return _towers.count() == 1, "the client's tower stands here too")
	var tower: int = _towers.ids()[0]
	_check(is_zero_approx(float(_towers.info(tower)["load"])), "and it is empty")
	await _until(func() -> bool: return _towers.info(tower)["ready"], "it is finished")
	# A ball of iron at the client's feet, on open ground before the tower.
	_say_all("ball")
	await _until(func() -> bool: return not _fed.is_empty(), "the client's ball goes in")
	_check(int(_fed[0]["by"]) != me and int(_fed[0]["by"]) != 0, "and counts as the client's (%s)" % _fed[0]["by"])
	await _until(func() -> bool: return _waves.phase() == &"vloed", "the client knocks and it begins")
	await _until(func() -> bool: return _over.has("bezoek passed"), "the client passes over a point")
	_mobs.damage(_nest(0), 99999.0, me, &"bal")
	await _ticks(20)
	_say_all("broken")
	await _hear("late here")
	_say_all("look")
	await _hear("late done")
	await _ticks(30)


func _as_client() -> void:
	await _until(func() -> bool: return _mobs.ids().size() == 10, "six sleepers, three nests and the heart")
	_check(_agenda.now().get("id") == "kegels", "the agenda opens (%s)" % _agenda.now().get("id"))
	_check(_asleep() == 2, "two nests sleep (%d)" % _asleep())
	_say("looked")
	await _until(func() -> bool: return _agenda.now().get("id") == "toren", "the skittles are down for the client too")
	_check(_over == ["kegels"], "and it hears the point is done (%s)" % [_over])
	var kolver: Node3D = ctx.service(&"kolvers").local_kolver()
	kolver.call(&"teleport", Transform3D(Basis.IDENTITY, Vector3(44.5, 1.2, 3.2)))
	await _ticks(60)
	_towers.request_build("pijltoren", TOWER_AT, 0.0)
	await _hear("ball")
	# From near, on the flat: the vein's own balls lie too far for a blind stroke.
	var from := TOWER_AT + Vector3(0.0, 0.0, 9.0)
	kolver.call(&"teleport", Transform3D(Basis.IDENTITY, from + Vector3(0.0, 0.3, 0.0)))
	await _ticks(40)
	_say("feet")
	await _until(func() -> bool: return not _fed.is_empty(), "the tower eats", 20.0)
	var tower: int = _towers.ids()[0]
	await _until(func() -> bool: return float(_towers.info(tower)["load"]) > 1.0, "and the client sees what is in it")
	await _until(func() -> bool: return _agenda.now().get("id") == "aanvang", "the next point comes")
	_waves.request_next()
	await _until(func() -> bool: return _waves.phase() == &"vloed", "it has begun")
	await _until(func() -> bool: return _agenda.now().get("id") == "bezoek", "and the agenda knows")
	_agenda.request_skip()
	await _until(func() -> bool: return _over.has("bezoek passed"), "a client can pass over a point")
	await _hear("broken")
	await _until(func() -> bool: return _broken == 1 and _asleep() == 1, "a broken nest wakes the next one here too")
	await _hear("late done")


func _as_late() -> void:
	_say_all("late here")
	await _until(func() -> bool: return not _agenda.now().is_empty(), "who comes in later has the agenda")
	await _hear("look")
	await _ticks(20)
	_check(_agenda.now().get("id") == "bevordering", "at the same point as the others (%s)" % _agenda.now().get("id"))
	_check(_waves.targets()[0]["down"] and _asleep() == 1, "with the same nest down and one asleep (%d)" % _asleep())
	_check(_towers.count() == 1 and float(_towers.info(_towers.ids()[0])["load"]) > 0.0, "and the tower with its food")
	_say_all("late done")
	await _ticks(20)


# --- helpers -------------------------------------------------------------------

## The host lays iron at the client's feet and strikes for it: whose stroke it
## is, is what counts here. How well a stroke aims is slag_module's to check.
func _physics_process(_delta: float) -> void:
	if ctx == null or not ctx.net.is_host() or not _heard.get("feet", false):
		return
	_heard.erase("feet")
	var client := 0
	for peer: int in ctx.service(&"kolvers").peer_ids():
		if peer != ctx.net.local_id() and client == 0:
			client = peer
	var from := TOWER_AT + Vector3(0.0, 0.6, 9.0)
	var ball := int(_balls.spawn_ball(from, Vector3.ZERO, "ijzer"))
	await get_tree().physics_frame
	ctx.bus.emit(&"stroke.struck", {"peer": client, "ball": ball, "kind": "drijf", "power": 1.0, "share": 1.0})
	_balls.strike_ball(ball, Vector3(0.0, 4.0, -30.0), 1.0)


func _asleep() -> int:
	return _waves.targets().filter(func(nest: Dictionary) -> bool: return nest["asleep"]).size()


func _nest(index: int) -> int:
	return int((_waves.get("_nests") as Array)[index].mob)


func _is_nest(id: int) -> bool:
	return (_waves.get("_nests") as Array).any(func(nest: Object) -> bool: return int(nest.get("mob")) == id)


func _say(what: String) -> void:
	ctx.net.send_to_host(&"duinennet:say", what)


func _say_all(what: String) -> void:
	if ctx.net.is_host():
		ctx.net.broadcast(&"duinennet:say", what)
		return
	ctx.net.send_to_host(&"duinennet:relay", what)


func _hear(what: String, seconds := 60.0) -> void:
	await _until(func() -> bool: return _heard.has(what), "", seconds)
	if not _heard.has(what):
		_check(false, "never heard '%s'" % what)


func _until(done: Callable, what: String, seconds := 15.0) -> void:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		if done.call():
			break
		await get_tree().physics_frame
	if what != "":
		_check(done.call(), what)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _check(good: bool, what: String) -> void:
	print("[duinennet] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed = true
