extends "res://core/module.gd"
## Two people in the workshop: each sees where the other looks and what they chose, and a
## change of the one moves the ground of the other. The host has a world too, though it is
## headless. Run by tests/werkbank_samen.slarp.

const World = preload("res://modules/werkplaats/wereld.gd")
const Blikken = preload("res://modules/werkplaats/wereld_samen.gd")
const Kit = preload("res://bouwdoos/kit.gd")

const FILE := "veldtochten/wiron/stroe"
const HILL := FILE + ":place/Land/Westdonk"

var _workshop: Object
var _world: World
var _together: Blikken
var _over := false


func _module_setup() -> void:
	ctx.net.on_event(&"samen:end", func(_from: int, _said: Variant) -> void: _over = true)


func _module_start() -> void:
	Kit.workshop = true
	_workshop = ctx.service(&"workshop")
	_together = Blikken.new(ctx, _workshop)
	_run()


func _run() -> void:
	var host: bool = ctx.net.is_host()
	await _until(_workshop.is_open)
	_world = World.new(ctx, _workshop, _together)
	add_child(_world)
	ctx.bus.on(&"workshop.changed", func(_data: Dictionary) -> void: _world.follow())
	_world.open(FILE)
	var got: Array = []
	_workshop.ask(JSON.stringify({"do": "look", "at": HILL, "deep": 0}), func(text: String) -> void: got.append(JSON.parse_string(text)))
	var hill := int(got[0]["thing"]["id"])
	_world.choose([hill])
	_world.eye.look(Vector3(1.0 if host else 2.0, 20.0, 30.0), Vector3.ZERO)
	var good := await _until(func() -> bool:
		var others: Array = _together.others()
		return others.size() == 1 and others[0]["chosen"] == [hill] and others[0]["file"] == FILE \
				and (others[0]["eye"] as Vector3).is_equal_approx(Vector3(2.0 if host else 1.0, 20.0, 30.0)))
	print("[samen] %s sees %s" % ["host" if host else "client", _together.others()])
	var there := Vector3(-44.0, 0.0, -44.0)
	if not host:
		# A drag of the client: the host's world follows.
		_world._change([{"op": "set", "at": hill, "key": "at", "value": [there.x, 0, there.z]}], "Move")
	good = await _until(func() -> bool: return _world.follower.ground_at(there) > 1.5) and good
	var hit: Dictionary = ctx.physics.ray(there + Vector3.UP * 50.0, there - Vector3.UP * 20.0)
	good = good and hit["position"].y > 1.5
	print("[samen] %s: ground %.2f, ray %.2f" % ["host" if host else "client", _world.follower.ground_at(there), hit["position"].y])
	if host:
		await _until(func() -> bool: return _over)
		await _until(func() -> bool: return ctx.net.ready_peers().is_empty(), 300)
	else:
		ctx.net.send_to_host(&"samen:end", [])
		await _until(func() -> bool: return false, 10)
	print("SAMEN %s" % ("PASS" if good else "FAIL"))
	get_tree().quit(0 if good else 1)


func _until(what: Callable, frames := 1200) -> bool:
	for _frame in frames:
		if what.call():
			return true
		await get_tree().process_frame
	return false
