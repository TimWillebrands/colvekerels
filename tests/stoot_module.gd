extends "res://core/module.gd"
## Checks friendly fire (modules/stoot) on a floor of its own far above the level:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn --with=torens:res://modules/torens/torens.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=stoot:res://modules/stoot/stoot.tscn --with=test:res://tests/stoot_module.gd
##
## A friend's ball throws a kolver who stands, further than who has his footing would
## go, and goes off with the speed that is left. A slow one does nothing, nor does your
## own right after the stroke, though it does when it comes back. The dart of a real
## tower pushes who stands in its way and still hits its spirit. An impact and a gust
## push away from their middle. Who is hit loses nothing else.
## Prints STOOT PASS or STOOT FAIL and exits 0 or 1. Two players: tests/stoot_net.slarp.

const Layers = preload("res://core/layers.gd")
const BASE := Vector3(0.0, 300.0, 0.0)
const FRIEND := 99

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": false, "crouch": false, "sprint": false}


## Holds the kolver where it is, as a ladder does.
class Holder extends RefCounted:
	func carry(state: Dictionary, _delta: float) -> Dictionary:
		return {"pos": state["pos"], "vel": Vector3.ZERO, "done": false}


var _brain := StillBrain.new()
var _failed := false
var _pushed: Array[Dictionary] = []
var _hits: Array[Dictionary] = []
var _kolvers: Object
var _balls: Object
var _kolver: Node3D


func _module_setup() -> void:
	ctx.bus.on(&"kolver.pushed", func(data: Dictionary) -> void: _pushed.append(data))
	ctx.bus.on(&"mob.hit", func(data: Dictionary) -> void: _hits.append(data))


func _module_start() -> void:
	_kolvers = ctx.service(&"kolvers")
	_balls = ctx.service(&"balls")
	_kolvers.set_local_brain(_brain)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_kolver = _kolvers.local_kolver()
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.WORLD
	ground.position = BASE + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	ground.add_child(shape)
	add_child(ground)
	await _ticks(2)

	await _a_friends_ball()
	await _what_does_nothing()
	await _your_own_ball()
	await _bursts()
	await _on_a_ladder()
	await _a_tower()
	print("STOOT FAIL" if _failed else "STOOT PASS")
	get_tree().quit(1 if _failed else 0)


func _a_friends_ball() -> void:
	await _stand(BASE)
	var ball := _shoot(BASE + Vector3(0, 0.9, 6.0), Vector3(0, 0, -45), FRIEND)
	while _pushed.is_empty() and _balls.ball_position(ball) != null and _balls.ball_position(ball).z > BASE.z - 5.0:
		await _ticks(1)
	await _ticks(1)
	_expect("a ball in the back pushes", _pushed.size() == 1 and _pushed[0]["by"] == FRIEND and _pushed[0]["source"] == &"bal", _pushed)
	var fast: float = -_kolver.velocity.z
	_expect("by its weight, not by a wish", fast > 3.0 and fast < 7.0, "%.2f m/s of 45" % fast)
	_expect("off the ground", not _kolver.on_floor(), _kolver.velocity)
	var left: Vector3 = _balls.ball_velocity(ball)
	_expect("and the ball comes off it", left.length() < 25.0, left)
	await _ticks(120)
	var far: float = BASE.z - _kolver.global_position.z
	_expect("a few metres on it stands still again", far > 1.5 and far < 9.0 and _kolver.velocity.length() < 0.1, "%.2f m" % far)
	_expect("in one push", _pushed.size() == 1, _pushed.size())


func _what_does_nothing() -> void:
	await _stand(BASE)
	_shoot(BASE + Vector3(0, 0.2, 2.0), Vector3(0, 0, -5), FRIEND)
	await _ticks(60)
	_expect("a ball that rolls slowly does nothing", _pushed.is_empty() and _kolver.global_position.distance_to(BASE) < 0.1, _pushed)
	# A ball that lies there is not kicked away.
	await _stand(BASE)
	var ball: int = _balls.spawn_ball(BASE + Vector3(0, 0.2, -2.0), Vector3.ZERO)
	await _ticks(20)
	var lay: Vector3 = _balls.ball_position(ball)
	_brain.move = Vector2(0, 1)
	await _ticks(60)
	_brain.move = Vector2.ZERO
	_expect("who runs over a ball leaves it there", _kolver.global_position.z < lay.z - 1.0 and _balls.ball_position(ball).distance_to(lay) < 0.1, _balls.ball_position(ball))
	_balls.remove_ball(ball)


func _your_own_ball() -> void:
	var me := ctx.net.local_id()
	await _stand(BASE)
	var ball := _shoot(BASE + Vector3(0, 0.3, 1.5), Vector3(0, 0, -45), me)
	await _ticks(15)
	_expect("your own ball from behind you goes past", _pushed.is_empty() and _balls.ball_position(ball).z < BASE.z - 3.0, _pushed)
	await _ticks(20)
	_balls.deflect_ball(ball, Vector3(0, 6, 40))
	for tick in 90:
		await _ticks(1)
	_balls.remove_ball(ball)
	await _stand(BASE)
	ball = _shoot(BASE + Vector3(0, 0.9, 30.0), Vector3(0, 2.5, -45), me)
	await _ticks(60)
	_expect("but not when it had time to come back", _pushed.size() == 1 and _pushed[0]["by"] == me, _pushed)
	_balls.remove_ball(ball)


func _bursts() -> void:
	for event: Array in [
		[&"mob.impact", {"pos": BASE + Vector3(1.2, 0.2, 0), "radius": 3.5, "by": FRIEND, "smak": 100.0}, &"inslag"],
		[&"tower.shoved", {"kind": "windmolen", "pos": BASE + Vector3(3.0, 0.2, 0), "radius": 9.0, "speed": 4.5}, &"toren.windmolen"],
	]:
		await _stand(BASE)
		ctx.bus.emit(event[0], event[1])
		await _ticks(2)
		_expect("%s throws you away from it" % event[2], _pushed.size() == 1 and _pushed[0]["source"] == event[2] and _kolver.velocity.x < -1.5 and _kolver.velocity.y > 0.0, _kolver.velocity)
		await _ticks(90)
	await _stand(BASE)
	ctx.bus.emit(&"mob.impact", {"pos": BASE + Vector3(5, 0, 0), "radius": 3.5, "by": FRIEND, "smak": 100.0})
	await _ticks(2)
	_expect("and not from further than it reaches", _pushed.is_empty(), _pushed)


## Who holds on to something is not pushed, and does not get it all when they let go.
func _on_a_ladder() -> void:
	await _stand(BASE + Vector3(0, 3, 0))
	var ladder := Holder.new()
	_kolvers.carry_local(ladder)
	for gust in 3:
		ctx.bus.emit(&"tower.shoved", {"kind": "windmolen", "pos": _kolver.global_position + Vector3(3.0, 0.2, 0), "radius": 9.0, "speed": 4.5})
		await _ticks(10)
	_kolvers.release_local(ladder)
	await _ticks(2)
	_expect("pushes are not saved up on a ladder", _pushed.size() == 3 and absf(_kolver.velocity.x) < 0.1, _kolver.velocity)
	await _ticks(60)


## A real tower at a real spirit, with the kolver between them.
func _a_tower() -> void:
	var mobs := ctx.service(&"mobs")
	var towers := ctx.service(&"towers")
	var spirit: int = mobs.stand(mobs.kinds()[0], 0, 12.0, 0.0, 50.0)
	await _ticks(2)
	var there: Vector3 = mobs.position_of(spirit)
	var spot := Vector3.INF
	for turn in 16:
		var beside := there + Vector3(6.5, 0, 0).rotated(Vector3.UP, TAU * turn / 16.0)
		_kolver.teleport(Transform3D(Basis.IDENTITY, beside + Vector3(0, 1, 0)))
		await _ticks(10)
		var placed: Dictionary = towers.can_place("pijltoren", beside)
		if placed["ok"] or placed["reason"] == "Er staat iemand in de weg":
			spot = Vector3(beside.x, there.y - 1.0, beside.z)
			break
	_expect("there is room for a tower", spot != Vector3.INF, spot)
	_kolver.teleport(Transform3D(Basis.IDENTITY, there + Vector3(0, 1, 0) + (spot - there).rotated(Vector3.UP, PI / 2.0) * 0.8))
	await _ticks(5)
	towers.request_build("pijltoren", spot, 0.0)
	await _ticks(5)
	_expect("a tower is built", towers.count() == 1, towers.count())
	var way := (spot - there) * Vector3(1, 0, 1)
	_pushed.clear()
	_hits.clear()
	for tick in 900:
		if tick % 40 == 0:
			_kolver.velocity = Vector3.ZERO
			_kolver.teleport(Transform3D(Basis.IDENTITY, Vector3(there.x, there.y - 0.9, there.z) + way.normalized() * 0.9 + Vector3(0, 0.3, 0)))
		await _ticks(1)
		if not _pushed.is_empty() and not _hits.is_empty():
			break
	_expect("a dart pushes who stands in its way", not _pushed.is_empty() and _pushed[0]["source"] == &"toren.pijltoren" and (_pushed[0]["push"] as Vector3).dot(-way) > 0.0, _pushed.slice(0, 1))
	_expect("and still hits its spirit", not _hits.is_empty(), _hits.size())


# --- help ----------------------------------------------------------------------

func _shoot(from: Vector3, velocity: Vector3, by: int) -> int:
	var ball: int = _balls.spawn_ball(from, velocity, "ijzer")
	ctx.bus.emit(&"stroke.struck", {"peer": by, "ball": ball, "kind": "drijf", "power": 1.0, "share": 1.0})
	return ball


func _stand(at: Vector3) -> void:
	_kolver.velocity = Vector3.ZERO
	_kolver.teleport(Transform3D(Basis.IDENTITY, at + Vector3(0, 0.05, 0)))
	await _ticks(20)
	_pushed.clear()


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, ok: bool, seen: Variant) -> void:
	print("[stoot] %s: %s (%s)" % ["ok" if ok else "FAIL", what, seen])
	_failed = _failed or not ok
