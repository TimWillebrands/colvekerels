extends "res://core/module.gd"
## A client strikes a Boogslag that takes its mind along. Run by tests/uittreding_net.slarp,
## on a floor of its own above the level. Both peers hear that it left and came back, at
## the same place; the client may throw as fast as it can and gets its eight bolts, no
## more; every bolt is a ball of the host that bursts for both; the client's own body
## kneels on the host; and both count the same rest.
## Prints UITTREDING NET PASS or UITTREDING NET FAIL and exits 0 or 1.
##
##   --uittreding-net=host|client

const Layers = preload("res://core/layers.gd")
const BASE := Vector3(0.0, 300.0, 0.0)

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
var _left: Array[Dictionary] = []
var _back: Array[Dictionary] = []
var _bolts: Array[Dictionary] = []
var _impacts: Array[Dictionary] = []
var _knelt := false
var _kolvers: Object


func _module_setup() -> void:
	ctx.net.on_event(&"uitnet:say", func(sender: int, data: Variant) -> void:
		_other = sender
		_heard[data[0]] = data[1])
	ctx.bus.on(&"mind.left", func(data: Dictionary) -> void: _left.append(data))
	ctx.bus.on(&"mind.back", func(data: Dictionary) -> void: _back.append(data))
	ctx.bus.on(&"mob.impact", func(data: Dictionary) -> void: _impacts.append(data))
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void:
		if data["kind"] == "schicht":
			_bolts.append(data))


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
	print("UITTREDING NET FAIL" if _failed else "UITTREDING NET PASS")
	get_tree().quit(1 if _failed else 0)


func _as_client() -> void:
	var me := ctx.net.local_id()
	var ascent := ctx.service(&"ascent")
	await _stand(BASE + Vector3(4, 0, 0))
	_say("ready")
	await _hear("taught")
	await _ticks(20)
	ctx.service(&"stroke").request_strike("boog", 1.0)
	for tick in 600:
		await _ticks(1)
		if not _left.is_empty():
			break
	_check(_left.size() == 1 and _left[0]["peer"] == me and _kolvers.mind_away(), "the mind of the client leaves (%s)" % [_left])
	while _kolvers.mind_away():
		ascent.throw_bolt(Vector3.DOWN)
		await _ticks(1)
	await _ticks(90)
	_check(_bolts.size() == 8 and _bolts.all(func(data: Dictionary) -> bool: return data["peer"] == me), "eight bolts are its own (%d)" % _bolts.size())
	_check(_impacts.size() >= 9, "and it sees them burst (%d)" % _impacts.size())
	_check(_back.size() == 1, "it comes back once (%s)" % [_back])
	_say("done", [_left[0]["pos"], ascent.state()["left"]])
	await _hear("over")


func _as_host() -> void:
	await _stand(BASE)
	await _hear("ready")
	ctx.grant(_other, &"test", {"boog.uittreding": 1.0})
	await _ticks(20)
	_say("taught")
	while not _heard.has("done"):
		await _ticks(1)
		if not _left.is_empty() and _back.is_empty() and _kolvers.crouched_of(_other):
			_knelt = true
	_check(_left.size() == 1 and _left[0]["peer"] == _other and _left[0]["pos"] == _heard["done"][0], "the host sees it at the same place (%s)" % [_left])
	_check(_knelt, "with the body on its knees")
	_check(not _kolvers.mind_away(), "and keeps its own")
	_check(_bolts.size() == 8 and _impacts.size() >= 9, "it threw eight bolts (%d, %d impacts)" % [_bolts.size(), _impacts.size()])
	_check(_back.size() == 1, "and heard it come back (%s)" % [_back])
	_check(_heard["done"][1] > 5.0, "the client knows that it rests (%s)" % _heard["done"][1])
	_say("over")
	for tick in 120:
		if not ctx.net.ready_peers().has(_other):
			break
		await _ticks(1)


func _say(what: String, data: Variant = true) -> void:
	if ctx.net.is_host():
		ctx.net.send_to(_other, &"uitnet:say", [what, data])
	else:
		ctx.net.send_to_host(&"uitnet:say", [what, data])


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
	print("[uittredingnet] %s %s" % ["ok" if ok else "FAIL", what])
	_failed = _failed or not ok
