extends "res://core/module.gd"
## The host drives a ball into the back of a client. Run by tests/stoot_net.slarp. On a
## floor of its own above the level: the client flies off, on its own peer, which moves
## it; both hear who did it; and a moment later the host has the client where the client
## says it is. The ball does not go on as if nobody stood there.
## Prints STOOT NET PASS or STOOT NET FAIL and exits 0 or 1.
##
##   --stoot-net=host|client

const Layers = preload("res://core/layers.gd")
const BASE := Vector3(0.0, 300.0, 0.0)
const THERE := Vector3(0.0, 300.0, -8.0)

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


var _failed := false
var _other := 0
var _heard := {}
var _pushed: Array[Dictionary] = []
var _kolvers: Object


func _module_setup() -> void:
	ctx.net.on_event(&"stootnet:say", func(sender: int, data: Variant) -> void:
		_other = sender
		_heard[data[0]] = data[1])
	ctx.bus.on(&"kolver.pushed", func(data: Dictionary) -> void: _pushed.append(data))


func _module_start() -> void:
	_kolvers = ctx.service(&"kolvers")
	_kolvers.set_local_brain(StillBrain.new())
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.WORLD
	ground.position = BASE + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	ground.add_child(shape)
	add_child(ground)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	if ctx.net.is_host():
		await _as_host()
	else:
		await _as_client()
	print("STOOT NET FAIL" if _failed else "STOOT NET PASS")
	get_tree().quit(1 if _failed else 0)


func _as_client() -> void:
	var me := ctx.net.local_id()
	await _stand(THERE)
	_say("ready")
	for tick in 600:
		await _ticks(1)
		if not _pushed.is_empty():
			break
	_check(_pushed.size() == 1 and _pushed[0]["peer"] == me and _pushed[0]["by"] != me, "the client is pushed, and hears by whom (%s)" % [_pushed])
	await _ticks(1)
	_check(_kolvers.velocity_of(me).z < -2.0, "it flies the way of the ball (%s)" % _kolvers.velocity_of(me))
	await _ticks(150)
	_say("lies", _kolvers.position_of(me))
	await _hear("over")


func _as_host() -> void:
	var stroke := ctx.service(&"stroke")
	var balls := ctx.service(&"balls")
	await _stand(BASE)
	await _hear("ready")
	await _ticks(20)
	var struck: Array[int] = []
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: struck.append(int(data["ball"])))
	stroke.request_strike("drijf", 1.0)
	await _hear("lies")
	await _ticks(20)
	var lies: Vector3 = _heard["lies"]
	_check(lies.z < THERE.z - 1.0, "metres on (%s)" % lies)
	_check(_kolvers.position_of(_other).distance_to(lies) < 0.1, "the host has it there too (%s)" % _kolvers.position_of(_other))
	_check(_pushed.size() == 1 and _pushed[0]["peer"] == _other and _pushed[0]["by"] == ctx.net.local_id(), "and heard it once (%s)" % [_pushed])
	var ball: Variant = balls.ball_position(struck[0]) if not struck.is_empty() else null
	_check(ball is Vector3 and (ball as Vector3).z > -40.0, "the ball lost its way on them (%s)" % ball)
	_say("over")
	for tick in 120:
		if not ctx.net.ready_peers().has(_other):
			break
		await _ticks(1)


func _say(what: String, data: Variant = true) -> void:
	if ctx.net.is_host():
		ctx.net.send_to(_other, &"stootnet:say", [what, data])
	else:
		ctx.net.send_to_host(&"stootnet:say", [what, data])


func _hear(what: String) -> void:
	while not _heard.has(what):
		await get_tree().physics_frame


func _stand(at: Vector3) -> void:
	var kolver: Node3D = _kolvers.local_kolver()
	kolver.set(&"velocity", Vector3.ZERO)
	kolver.call(&"teleport", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.05, 0)))
	await _ticks(20)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _check(ok: bool, what: String) -> void:
	print("[stootnet] %s %s" % ["ok" if ok else "FAIL", what])
	_failed = _failed or not ok
