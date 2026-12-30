extends "res://core/module.gd"
## Host and client play the arts of getting about with each other. Run by
## tests/kunsten_net.slarp. On a floor of its own above the level:
##
## The client vaults: its own kolver flies within two ticks, without waiting
## for the host; the host hears of the pole, sees it fly as high and agrees
## where it lands. A vault it asks for too soon after is shown to nobody.
## Then it rides a ball: the host keeps that ball under it. Then the meeslag:
## the client stands and the host's stroke plays a ball; it crouches and the
## same stroke sends it flying, which both hear of, with no ball struck.
## Prints KUNSTEN NET PASS or KUNSTEN NET FAIL and exits 0 or 1.
##
##   --kunsten-net=host|client

const Layers = preload("res://core/layers.gd")
const BASE := Vector3(0.0, 300.0, 0.0)

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var crouch := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false, "crouch": crouch, "sprint": false}


var _brain := ScriptedBrain.new()
var _failed := false
var _kolvers: Object
var _stroke: Object
var _balls: Object
var _arts: Object
var _heard: Dictionary[String, Variant] = {}
var _vaults: Array[int] = []
var _launched: Array[Dictionary] = []
var _struck: Array[Dictionary] = []
var _other := 0


func _module_setup() -> void:
	ctx.net.on_event(&"kunstennet:say", func(sender: int, data: Variant) -> void:
		_other = sender
		_heard[data[0]] = data[1])
	ctx.bus.on(&"arts.vault", func(data: Dictionary) -> void: _vaults.append(int(data["peer"])))
	ctx.bus.on(&"arts.launched", func(data: Dictionary) -> void: _launched.append(data))
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _struck.append(data))


func _module_start() -> void:
	_kolvers = ctx.service(&"kolvers")
	_stroke = ctx.service(&"stroke")
	_balls = ctx.service(&"balls")
	_arts = ctx.service(&"arts")
	_kolvers.set_local_brain(_brain)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	floor_body.position = BASE + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	floor_body.add_child(shape)
	add_child(floor_body)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	if ctx.net.is_host():
		await _as_host()
	else:
		await _as_client()


func _as_client() -> void:
	var mods := ctx.service(&"mods")
	var me := ctx.net.local_id()
	await _stand(BASE + Vector3(20, 0, 0))
	_say("ready")
	await _hear("go")

	# The pole.
	_check(_arts.vault(), "the client's vault goes")
	await _ticks(2)
	_check(_kolvers.velocity_of(me).y > 8.0, "and its kolver flies two ticks later (%s)" % _kolvers.velocity_of(me))
	ctx.net.send_to_host(&"kunsten:vault", [BASE, Vector3.FORWARD])
	await _land()
	_say("landed", _kolvers.position_of(me))
	await _hear("ride")

	# The ball.
	while mods.total(me, &"kunst.balrijden") < 1.0:
		await _ticks(1)
	await _stand(BASE + Vector3(20, 0, 100))
	_brain.crouch = true
	await _ticks(20)
	_stroke.request_strike("drijf", 0.6)
	_check(_arts.state()["riding"], "the client rides at once")
	await _ticks(50)
	_check(_arts.state()["riding"], "and still does, now that the host has heard of it")
	_say("riding")
	await _hear("rode")
	while _arts.state()["riding"]:
		await _ticks(1)
	_brain.crouch = false

	# The meeslag.
	await _stand(BASE + Vector3(0, 0, -1.4))
	await _ticks(20)
	_say("standing")
	await _hear("struck")
	_check(_kolvers.position_of(me).distance_to(BASE + Vector3(0, 0, -1.4)) < 0.6, "who stands is left standing (%s)" % _kolvers.position_of(me))
	await _stand(BASE + Vector3(0, 0, -1.4))
	_brain.crouch = true
	await _ticks(30)
	_say("crouched")
	while _kolvers.velocity_of(me).y < 3.0 and _heard.get("launched") == null:
		await _ticks(1)
	await _ticks(2)
	_check(_kolvers.velocity_of(me).length() > 8.0, "who crouches flies (%s)" % _kolvers.velocity_of(me))
	_brain.crouch = false
	await _hear("launched")
	_check(_launched.size() == 1 and _launched[0]["peer"] == me, "and hears of it (%s)" % [_launched])
	await _land()
	_say("done", _failed)
	await _hear("over")
	print("KUNSTEN NET FAIL" if _failed else "KUNSTEN NET PASS")
	get_tree().quit(1 if _failed else 0)


func _as_host() -> void:
	await _stand(BASE)
	await _hear("ready")
	var mods := ctx.service(&"mods")
	_say("go")
	var high := 0.0
	while not _heard.has("landed"):
		high = maxf(high, _kolvers.position_of(_other).y - BASE.y)
		await _ticks(1)
	await _ticks(30)
	var landed: Vector3 = _heard["landed"]
	_check(_kolvers.position_of(_other).distance_to(landed) < 0.1, "the host agrees where it landed (%s, %s)" % [_kolvers.position_of(_other), landed])
	_check(landed.z < -5.0 and landed.z > -8.5, "about six metres on (%.2f)" % -landed.z)
	_check(high > 3.0, "and saw it fly (%.2f m high)" % high)
	_check(_vaults == [_other], "one pole was shown, not the one too soon (%s)" % [_vaults])

	mods.set_source(_other, &"test", {"kunst.balrijden": 1.0})
	_say("ride")
	await _hear("riding")
	var ball: int = _struck[0]["ball"] if not _struck.is_empty() else -1
	var under: Variant = _balls.ball_position(ball)
	var rider: Vector3 = _kolvers.position_of(_other)
	_check(under is Vector3 and (under as Vector3).distance_to(rider) < 1.5, "the host has the ball under the rider (%s, %s)" % [under, rider])
	_say("rode")

	await _hear("standing")
	await _stroke_ready()
	_struck.clear()
	_stroke.request_strike("drijf", 0.5)
	await _ticks(20)
	_check(_struck.size() == 1 and _launched.is_empty(), "before a friend who stands the host strikes a ball (%d, %s)" % [_struck.size(), _launched])
	_say("struck")
	await _hear("crouched")
	await _stroke_ready()
	_struck.clear()
	_stroke.request_strike("drijf", 0.5)
	await _ticks(20)
	_check(_struck.is_empty() and _launched.size() == 1, "before a friend who crouches it strikes the friend (%d, %s)" % [_struck.size(), _launched])
	_say("launched")
	await _hear("done")
	_failed = _failed or bool(_heard["done"])
	_say("over")
	for tick in 120:
		if not ctx.net.ready_peers().has(_other):
			break
		await _ticks(1)
	print("KUNSTEN NET FAIL" if _failed else "KUNSTEN NET PASS")
	get_tree().quit(1 if _failed else 0)


func _say(what: String, data: Variant = true) -> void:
	if ctx.net.is_host():
		ctx.net.send_to(_other, &"kunstennet:say", [what, data])
	else:
		ctx.net.send_to_host(&"kunstennet:say", [what, data])


func _hear(what: String) -> void:
	while not _heard.has(what):
		await get_tree().physics_frame


func _stand(at: Vector3) -> void:
	var kolver: Node3D = _kolvers.local_kolver()
	kolver.set(&"velocity", Vector3.ZERO)
	kolver.call(&"teleport", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.05, 0)))
	await _ticks(20)


func _land() -> void:
	await _ticks(5)
	while not _kolvers.motion_local()["on_floor"]:
		await _ticks(1)
	await _ticks(20)


func _stroke_ready() -> void:
	while float(_stroke.cooldown()["left"]) > 0.0:
		await _ticks(1)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _check(good: bool, what: String) -> void:
	print("[kunstennet] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed = true
