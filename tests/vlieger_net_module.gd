extends "res://core/module.gd"
## A client's ball of turf launches a plane that the host built a sling for. Run by
## tests/vlieger_net.slarp, on a floor of its own above the level. The client flies it,
## shoots all its hail as fast as it can and bursts it on the floor; the host and the
## client hear the same launch, the same pellets and the same crash; the client's body
## kneels on the host. A third who comes while it flies hears that the sling is empty,
## and then the crash, and when there is a plane again.
## Prints VLIEGER NET PASS or VLIEGER NET FAIL and exits 0 or 1.
##
##   --vlieger-net=host|client|late

const Layers = preload("res://core/layers.gd")
const BASE := Vector3(0.0, 300.0, 0.0)

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


## A floor that towers may stand on, as bouwdoos/bouwdak.gd.
class Floor extends StaticBody3D:
	func covers(at: Vector3) -> bool:
		return at.y > BASE.y - 5.0


var _failed := false
var _role := ""
var _said := {}      # what -> what came with it
var _heard := {}     # event -> what it said, each time
var _kolvers: Object
var _planes: Object


func _module_setup() -> void:
	_role = str(ctx.args.get("vlieger-net", ""))
	for event: StringName in [&"plane.launched", &"plane.crashed", &"plane.ready", &"plane.out", &"mind.left", &"mind.back", &"stroke.struck", &"mob.impact"]:
		_heard[event] = []
		ctx.bus.on(event, func(data: Dictionary) -> void: _heard[event].append(data))
	# Whoever says something says it to everybody, by way of the host.
	ctx.net.on_event(&"vliegnet:say", func(_sender: int, data: Variant) -> void: ctx.net.broadcast(&"vliegnet:said", data))
	ctx.net.on_host_event(&"vliegnet:said", func(_sender: int, data: Variant) -> void: _said[data[0]] = data[1])


func _module_start() -> void:
	_kolvers = ctx.service(&"kolvers")
	_planes = ctx.service(&"planes")
	_kolvers.set_local_brain(StillBrain.new())
	var ground := Floor.new()
	ground.add_to_group(&"bouwdak")
	ground.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(500, 1, 500)
	shape.shape = box
	ground.add_child(shape)
	while ctx.markers(&"pad").is_empty():
		await get_tree().physics_frame
	(ctx.markers(&"pad")[0] as Node).get_parent().add_child(ground)
	ground.global_position = BASE + Vector3(0, -0.5, 0)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	match _role:
		"host": await _as_host()
		"client": await _as_client()
		"late": await _as_late()
	print("VLIEGER NET FAIL" if _failed else "VLIEGER NET PASS")
	get_tree().quit(1 if _failed else 0)


func _as_host() -> void:
	await _stand(BASE)
	var towers := ctx.service(&"towers")
	towers.request_build("vlieger", BASE + Vector3(0, 0, -5), 0.0)
	await _hear("client")
	var client: int = _said["client"]
	while towers.ids().is_empty() or not towers.info(towers.ids()[0])["ready"]:
		await _ticks(1)
	var sling: int = towers.ids()[0]
	var behind: Vector3 = -(towers.info(sling)["berth"] as Transform3D).basis.z * Vector3(1, 0, 1)
	var ball: int = ctx.service(&"balls").spawn_ball(towers.info(sling)["pos"] + behind.normalized() * 4.0 + Vector3.UP * 0.3, -behind.normalized() * 9.0, "turf")
	ctx.bus.emit(&"stroke.struck", {"peer": client, "ball": ball, "kind": "drijf", "power": 0.5, "share": 1.0})
	var knelt := false
	while not _said.has("crashed"):
		knelt = knelt or (_heard[&"plane.crashed"].is_empty() and _kolvers.crouched_of(client))
		await _ticks(1)
	_same_flight(client, sling)
	_check(knelt, "the body of its pilot kneels")
	_check(not _kolvers.mind_away() and _planes.state().is_empty(), "the host flies nothing itself")
	_check(_heard[&"mob.impact"].size() >= 1 and _heard[&"mob.impact"][-1]["by"] == client, "the crash is the client's (%s)" % [_heard[&"mob.impact"].slice(-1)])
	await _hear("late done")
	_say("over")
	for tick in 120:
		if ctx.net.ready_peers().size() <= 1:
			break
		await _ticks(1)


func _as_client() -> void:
	var me := ctx.net.local_id()
	await _stand(BASE + Vector3(4, 0, 0))
	_say("client", me)
	while _planes.state().is_empty():
		await _ticks(1)
	_check(_kolvers.mind_away(), "its mind is in the plane")
	var turn := 0.0
	var ticks := 0
	while not _said.has("late") and ticks < 900:
		turn += 0.02
		ticks += 1
		_planes.steer(turn, 0.3 if _planes.state().get("pos", BASE).y < BASE.y + 30.0 else 0.0)
		_planes.shoot()
		await _ticks(1)
	_check(_said.has("late") and not _planes.state().is_empty(), "it still flies when the third comes (%s)" % [_planes.state()])
	_check(_planes.state().get("shots", -1) == 0, "all its hail is gone")
	var pos := Vector3.ZERO
	while not _planes.state().is_empty():
		pos = _planes.state()["pos"]
		_planes.steer(turn, -1.2)
		await _ticks(1)
	_check(absf(pos.y - BASE.y) < 2.0, "it bursts on the floor (%s)" % pos)
	await _ticks(90)
	_check(not _kolvers.mind_away() and _heard[&"mind.back"].size() == 1, "and the mind is back")
	_say("crashed", _heard[&"plane.crashed"][0]["pos"])
	await _hear("crashed")
	_same_flight(me, _heard[&"plane.launched"][0]["tower"])
	await _hear("over")


func _as_late() -> void:
	_check(_heard[&"plane.out"].size() == 1 and _heard[&"plane.launched"].is_empty(), "who comes late hears that the sling is empty (%s)" % [_heard[&"plane.out"]])
	_say("late")
	await _hear("crashed")
	_check(_heard[&"plane.crashed"].size() == 1 and _heard[&"plane.crashed"][0]["pos"] == _said["crashed"], "and where it bursts (%s)" % [_heard[&"plane.crashed"]])
	var sling: int = _heard[&"plane.out"][0]["tower"]
	_check(_planes.wait(sling) > 5.0, "and how long the sling winds back (%.1f)" % _planes.wait(sling))
	for tick in 1500:
		if not _heard[&"plane.ready"].is_empty():
			break
		await _ticks(1)
	_check(_heard[&"plane.ready"].size() == 1 and _heard[&"plane.ready"][0]["tower"] == sling, "until there is a plane again (%s)" % [_heard[&"plane.ready"]])
	_say("late done")
	await _hear("over")


func _same_flight(pilot: int, sling: int) -> void:
	_check(_heard[&"plane.launched"].size() == 1 and _heard[&"plane.launched"][0]["peer"] == pilot and _heard[&"plane.launched"][0]["tower"] == sling, "one launch (%s)" % [_heard[&"plane.launched"]])
	_check(_heard[&"mind.left"].size() == 1 and _heard[&"mind.left"][0]["peer"] == pilot, "one mind that leaves (%s)" % [_heard[&"mind.left"]])
	var hail: Array = _heard[&"stroke.struck"].filter(func(data: Dictionary) -> bool: return data["kind"] == "hagel" and data["peer"] == pilot)
	_check(hail.size() == 26, "every pellet of it (%d)" % hail.size())
	_check(_heard[&"plane.crashed"].size() == 1 and _heard[&"plane.crashed"][0]["pos"] == _said["crashed"], "one crash, at the same place (%s)" % [_heard[&"plane.crashed"]])


func _say(what: String, data: Variant = true) -> void:
	if ctx.net.is_host():
		ctx.net.broadcast(&"vliegnet:said", [what, data])
	else:
		ctx.net.send_to_host(&"vliegnet:say", [what, data])


func _hear(what: String) -> void:
	while not _said.has(what):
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
	print("[vliegernet] %s %s" % ["ok" if ok else "FAIL", what])
	_failed = _failed or not ok
