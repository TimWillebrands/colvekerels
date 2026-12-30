extends "res://core/module.gd"
## Checks the plane on a sling (modules/vlieger), on a floor of its own far above the
## level and then at a spirit on its road:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn --with=torens:res://modules/torens/torens.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn --with=vlieger:res://modules/vlieger/vlieger.tscn \
##     --with=test:res://tests/vlieger_module.gd
##
## Only a ball of turf that a player struck launches it, not one that a mill passed on.
## The mind goes along and the body kneels; the plane goes where its pilot looks; hail
## goes one after another and is theirs; letting go bursts it; the sling winds back; it
## bursts on a spirit and hurts it; a daze calls the mind back and the plane flies on; it
## goes through the unseen walls round a level and bursts on the land behind them.
## Prints VLIEGER PASS or VLIEGER FAIL and exits 0 or 1. Two players:
## tests/vlieger_net.slarp.

const Layers = preload("res://core/layers.gd")
const Veld = preload("res://bouwdoos/veld.gd")
const BASE := Vector3(0.0, 300.0, 0.0)

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false}


## A floor that towers may stand on, as bouwdoos/bouwdak.gd.
class Floor extends StaticBody3D:
	func covers(at: Vector3) -> bool:
		return at.y > BASE.y - 5.0


var _failed := false
var _heard: Dictionary = {}   # event -> what it said, each time
var _kolvers: Object
var _balls: Object
var _towers: Object
var _planes: Object
var _kolver: Node3D


func _module_setup() -> void:
	for event: StringName in [&"plane.launched", &"plane.crashed", &"plane.ready", &"mind.left", &"mind.back", &"stroke.struck", &"mob.impact", &"mob.hit"]:
		_heard[event] = []
		ctx.bus.on(event, func(data: Dictionary) -> void: _heard[event].append(data))


func _module_start() -> void:
	_kolvers = ctx.service(&"kolvers")
	_balls = ctx.service(&"balls")
	_towers = ctx.service(&"towers")
	_planes = ctx.service(&"planes")
	_kolvers.set_local_brain(StillBrain.new())
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_kolver = _kolvers.local_kolver()
	var ground := Floor.new()
	ground.add_to_group(&"bouwdak")
	ground.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(500, 1, 500)
	shape.shape = box
	ground.add_child(shape)
	# In the level, for that is where the arena looks for such a floor.
	(ctx.markers(&"pad")[0] as Node).get_parent().add_child(ground)
	ground.global_position = BASE + Vector3(0, -0.5, 0)
	await _ticks(2)

	await _stand(BASE)
	var sling := await _build(BASE + Vector3(0, 0, -5))
	if sling >= 0:
		await _what_launches_nothing(sling)
		await _a_flight(sling)
		await _winding_back(sling)
		await _dazed(sling)
		await _without_fuel(sling)
		await _over_the_border(sling)
		await _at_a_spirit()
	print("VLIEGER FAIL" if _failed else "VLIEGER PASS")
	get_tree().quit(1 if _failed else 0)


func _what_launches_nothing(sling: int) -> void:
	await _feed(sling, "kluit", 1)
	_expect("a ball of clay launches nothing", _heard[&"plane.launched"].is_empty(), _heard[&"plane.launched"])
	await _feed(sling, "turf", 0)
	_expect("nor does turf that nobody struck", _heard[&"plane.launched"].is_empty(), _heard[&"plane.launched"])
	await _feed(sling, "turf", 1, true)
	_expect("nor what a mill passed on", _heard[&"plane.launched"].is_empty(), _heard[&"plane.launched"])


func _a_flight(sling: int) -> void:
	var me := ctx.net.local_id()
	var ball := await _feed(sling, "turf", 1)
	_expect("turf that you struck does", _heard[&"plane.launched"].size() == 1 and _heard[&"plane.launched"][0]["peer"] == me and _heard[&"plane.launched"][0]["tower"] == sling, _heard[&"plane.launched"])
	_expect("and is used up", _balls.ball_position(ball) == null, _balls.ball_position(ball))
	_expect("the mind goes along", _heard[&"mind.left"].size() == 1 and _heard[&"mind.left"][0]["what"] == "vlieger" and _kolvers.mind_away(), _heard[&"mind.left"])
	var berth: Vector3 = _towers.info(sling)["berth"].origin
	var before: Dictionary = _planes.state()
	_expect("it still lies there for a moment", before["pos"].distance_to(berth) < 0.01 and not _planes.shoot(), before)
	await _ticks(60)
	var up: Dictionary = _planes.state()
	_expect("then it is thrown up", up["pos"].distance_to(berth) > 5.0 and up["pos"].y > berth.y + 1.0 and up["speed"] > 12.0, up)
	await _ticks(2)
	_expect("the body kneels", _kolvers.crouched_of(me), _kolver.global_position)
	var behind: Transform3D = _planes.gaze()
	_expect("the view hangs behind it", behind.origin.distance_to(_planes.state()["pos"]) < 7.0 and (behind.origin - _planes.state()["pos"]).dot(behind.basis.z) > 3.0, behind)

	_planes.steer(PI / 2.0, 0.2)
	await _ticks(120)
	var turned: Dictionary = _planes.state()
	_expect("it goes where its pilot looks", absf(angle_difference(turned["yaw"], PI / 2.0)) < 0.1 and absf(turned["pitch"] - 0.2) < 0.1 and turned["pos"].x < up["pos"].x - 5.0, turned)

	var shots: int = turned["shots"]
	_heard[&"stroke.struck"].clear()
	var began := Engine.get_physics_frames()
	while _planes.state()["shots"] > shots - 10:
		_planes.shoot()
		await _ticks(1)
	var seconds := float(Engine.get_physics_frames() - began) / 60.0
	await _ticks(2)
	var hail: Array = _heard[&"stroke.struck"].filter(func(data: Dictionary) -> bool: return data["kind"] == "hagel" and data["peer"] == me and data["by_mind"])
	_expect("ten pellets, one after another", hail.size() == 10 and seconds > 0.9 and seconds < 1.6, "%d in %.2f s" % [hail.size(), seconds])
	var way: Vector3 = _balls.ball_velocity(hail[9]["ball"])
	_expect("they fly ahead of it", way.length() > 70.0 and way.normalized().dot(Vector3(-1, 0.2, 0).normalized()) > 0.95, way)
	while _planes.state().get("shots", 0) > 0:
		_planes.shoot()
		await _ticks(1)
	_expect("and then there are none left", not _planes.shoot(), _planes.state())

	_heard[&"mob.impact"].clear()
	var at: Vector3 = _planes.state()["pos"]
	_planes.let_go()
	await _ticks(2)
	_expect("letting go bursts it", _heard[&"plane.crashed"].size() == 1 and _heard[&"plane.crashed"][0]["pos"].distance_to(at) < 1.0 and _planes.state().is_empty(), _heard[&"plane.crashed"])
	_expect("with a bang", _heard[&"mob.impact"].size() == 1 and _heard[&"mob.impact"][0]["radius"] > 4.0, _heard[&"mob.impact"])
	_expect("which you stay to see", _kolvers.mind_away(), _kolvers.mind_away())
	await _ticks(90)
	_expect("and then the mind is back", not _kolvers.mind_away() and _heard[&"mind.back"].size() == 1, _heard[&"mind.back"])


func _winding_back(sling: int) -> void:
	_expect("the sling winds back", _planes.wait(sling) > 10.0, _planes.wait(sling))
	await _feed(sling, "turf", 1)
	_expect("and takes no ball meanwhile", _heard[&"plane.launched"].is_empty(), _heard[&"plane.launched"])
	await _until(&"plane.ready", 1500)
	_expect("then there is a plane again", _heard[&"plane.ready"].size() == 1 and _planes.wait(sling) == 0.0, _heard[&"plane.ready"])


func _dazed(sling: int) -> void:
	await _feed(sling, "turf", 1)
	await _ticks(60)
	ctx.bus.emit(&"kolver.dazed", {"peer": ctx.net.local_id(), "seconds": 0.3, "by": 0})
	await _ticks(3)
	_expect("a daze calls the mind back", not _kolvers.mind_away() and not _planes.shoot(), _planes.state())
	_expect("and the plane flies on", not _planes.state().is_empty() and _heard[&"plane.crashed"].is_empty(), _planes.state())
	await _until(&"plane.crashed", 1500)
	_expect("until it comes down", _heard[&"plane.crashed"].size() == 1 and absf(_heard[&"plane.crashed"][0]["pos"].y - BASE.y) < 1.0, _heard[&"plane.crashed"])
	await _until(&"plane.ready", 1500)


func _without_fuel(sling: int) -> void:
	await _feed(sling, "turf", 1)
	await _ticks(40)
	var seconds := 0.0
	var turn := 0.0
	while not _planes.state().is_empty() and seconds < 40.0:
		turn += 0.02
		_planes.steer(turn, 0.25 if _planes.state()["pos"].y < BASE.y + 25.0 else 0.0)
		seconds += 1.0 / 60.0
		await _ticks(1)
	_expect("it falls when the turf has burnt", seconds > 12.0 and seconds < 25.0, "%.1f s" % seconds)
	await _until(&"plane.ready", 1500)


## A wall in a map named Rand, and behind it land that is not solid.
func _over_the_border(sling: int) -> void:
	var foot: Vector3 = _towers.info(sling)["pos"]
	var ahead: Vector3 = ((_towers.info(sling)["berth"] as Transform3D).basis.z * Vector3(1, 0, 1)).normalized()
	var level := (ctx.markers(&"pad")[0] as Node).get_parent()
	var edge := Node3D.new()
	edge.name = "Rand"
	level.add_child(edge)
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 120, 1)
	shape.shape = box
	wall.add_child(shape)
	edge.add_child(wall)
	wall.look_at_from_position(foot + ahead * 35.0, foot + ahead * 70.0)
	var land := Veld.new()
	land.size = Vector2i(300, 300)
	land.cell = 4.0
	land.hole = Vector2(60, 60)
	land.solid = false
	level.add_child(land)
	land.global_position = foot + Vector3(0, 3, 0)
	await _ticks(3)
	await _feed(sling, "turf", 1)
	var way := Vector3.ZERO
	for tick in 200:
		await _ticks(1)
		if _planes.state().is_empty():
			break
		way = _planes.state()["pos"] - foot
		if way.dot(ahead) > 45.0:
			break
	_expect("it flies through the border of the level", way.dot(ahead) > 45.0 and _heard[&"plane.crashed"].is_empty(), way)
	_planes.steer(atan2(-ahead.x, -ahead.z), -0.6)
	await _until(&"plane.crashed", 300)
	var burst: Vector3 = _heard[&"plane.crashed"][0]["pos"] - foot if not _heard[&"plane.crashed"].is_empty() else Vector3.INF
	_expect("and bursts on the land behind it", absf(burst.y - 3.0) < 1.2, burst)
	edge.queue_free()
	land.queue_free()
	await _until(&"plane.ready", 1500)


## A second sling at a spirit on the road of the level.
func _at_a_spirit() -> void:
	var mobs := ctx.service(&"mobs")
	var spirit: int = mobs.stand(mobs.kinds()[0], 0, 12.0, 0.0, 900.0)
	await _ticks(2)
	var there: Vector3 = mobs.position_of(spirit)
	var spot := Vector3.INF
	for far: float in [14.0, 18.0, 22.0]:
		for turn in 16:
			var beside := there + Vector3(far, 0, 0).rotated(Vector3.UP, TAU * turn / 16.0)
			await _stand(beside + Vector3(0, 1, 0))
			var placed: Dictionary = _towers.can_place("vlieger", beside)
			if spot == Vector3.INF and (placed["ok"] or placed["reason"] == "Er staat iemand in de weg"):
				spot = _kolver.global_position
				break
		if spot != Vector3.INF:
			break
	_expect("there is room for a sling", spot != Vector3.INF, spot)
	if spot == Vector3.INF:
		return
	await _stand(spot + Vector3(4, 1, 0))
	var sling := await _build(spot)
	if sling < 0:
		return
	await _feed(sling, "turf", 1)
	await _ticks(40)
	_heard[&"mob.hit"].clear()
	# Away and up first, then round and down on it.
	for tick in 90:
		_planes.steer(_planes.state().get("yaw", 0.0), 0.5)
		await _ticks(1)
	for tick in 900:
		var state: Dictionary = _planes.state()
		if state.is_empty():
			break
		var way: Vector3 = (mobs.position_of(spirit) - state["pos"]).normalized()
		_planes.steer(atan2(-way.x, -way.z), asin(way.y))
		if absf(angle_difference(state["yaw"], atan2(-way.x, -way.z))) < 0.05:
			_planes.shoot()
		await _ticks(1)
	await _ticks(20)
	var hits: Array = _heard[&"mob.hit"].filter(func(data: Dictionary) -> bool: return data["id"] == spirit)
	var by_hail := 0.0
	var by_crash := 0.0
	for hit: Dictionary in hits:
		if hit.get("source", &"") == &"vlieger":
			by_crash += hit["amount"]
		else:
			by_hail += hit["amount"]
	_expect("hail hurts a spirit", by_hail > 50.0, "%.0f in %d hits" % [by_hail, hits.size()])
	_expect("the crash hurts it more", _heard[&"plane.crashed"].size() == 1 and by_crash > 150.0, "%.0f, %s" % [by_crash, _heard[&"plane.crashed"]])


# --- help ----------------------------------------------------------------------

func _build(at: Vector3) -> int:
	var known: Array = _towers.ids()
	_towers.request_build("vlieger", at, 0.0)
	await _ticks(5)
	for id: int in _towers.ids():
		if not known.has(id):
			for tick in 600:
				if _towers.info(id)["ready"]:
					break
				await _ticks(1)
			_expect("the sling is built", _towers.info(id)["ready"] and _towers.info(id)["role"] == "vlieger", _towers.info(id))
			return id
	_expect("the sling is built", false, _towers.can_place("vlieger", at))
	return -1


## Lets a ball roll against the trough of a sling: struck by this player, by nobody (0),
## or by them and then by a mill.
func _feed(sling: int, kind: String, by: int, milled := false) -> int:
	for event: StringName in _heard:
		_heard[event].clear()
	var foot: Vector3 = _towers.info(sling)["pos"]
	var behind: Vector3 = -(_towers.info(sling)["berth"] as Transform3D).basis.z * Vector3(1, 0, 1)
	var ball: int = _balls.spawn_ball(foot + behind.normalized() * 4.0 + Vector3.UP * 0.3, -behind.normalized() * 9.0, kind)
	if by != 0:
		ctx.bus.emit(&"stroke.struck", {"peer": ctx.net.local_id(), "ball": ball, "kind": "drijf", "power": 0.5, "share": 1.0})
	if milled:
		ctx.bus.emit(&"relay.struck", {"ball": ball})
	for tick in 60:
		await _ticks(1)
		if not _heard[&"plane.launched"].is_empty():
			return ball
	_balls.remove_ball(ball)
	return ball


func _until(event: StringName, ticks: int) -> void:
	for tick in ticks:
		if not _heard[event].is_empty():
			return
		await _ticks(1)


func _stand(at: Vector3) -> void:
	_kolver.set(&"velocity", Vector3.ZERO)
	_kolver.call(&"teleport", Transform3D(Basis.IDENTITY, at + Vector3(0, 0.05, 0)))
	await _ticks(20)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, ok: bool, seen: Variant) -> void:
	print("[vlieger] %s: %s (%s)" % ["ok" if ok else "FAIL", what, seen])
	_failed = _failed or not ok
