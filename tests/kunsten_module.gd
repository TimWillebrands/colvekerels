extends "res://core/module.gd"
## Checks the arts of getting about (modules/kunsten), and what a player's
## nodes and a daze do to stroke and jump, on a floor and a wall of its own far
## above the level:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn \
##     --with=kunsten:res://modules/kunsten/kunsten.tscn \
##     --with=test:res://tests/kunsten_module.gd
##
## The pole: how far and high from standing, up a wall of three metres and not
## one of five, a run kept and turned into height, the rest after it, no ground
## in reach, "loop.polsstok", and that it chains with a hop. "loop.luchtsprong":
## one jump in the air and no more. Balrijden: only with the node and crouched,
## the ball under the feet, steering, the jump off with its speed. A daze: no
## stroke, no ride, seen on the doll, over in time. "slag.drieling": the balls
## beside. The meeslag needs two players: tests/kunsten_net.slarp.
## Prints KUNSTEN PASS or KUNSTEN FAIL and exits 0 or 1.

const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 300.0, 0.0)
## Where the walls begin, north of BASE, and their heights by their x.
const WALL_Z := -10.0
const WALLS := {40.0: 3.0, 80.0: 5.0}

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false
	var crouch := false
	var sprint := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": crouch, "sprint": sprint}


var _brain := ScriptedBrain.new()
var _failed := false
var _me := 1
var _arts: Object
var _stroke: Object
var _balls: Object
var _mods: Object
var _kolvers: Object
var _kolver: Node3D
var _told := {}
var _struck: Array[Dictionary] = []


func _module_setup() -> void:
	for event: StringName in [&"arts.vault", &"arts.ride", &"arts.denied", &"kolver.airjumped", &"stroke.denied"]:
		ctx.bus.on(event, func(_data: Dictionary) -> void: _told[event] = int(_told.get(event, 0)) + 1)
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _struck.append(data))


func _module_start() -> void:
	_arts = ctx.service(&"arts")
	_stroke = ctx.service(&"stroke")
	_balls = ctx.service(&"balls")
	_mods = ctx.service(&"mods")
	_kolvers = ctx.service(&"kolvers")
	_me = ctx.net.local_id()
	_kolvers.set_local_brain(_brain)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_kolver = _kolvers.local_kolver()
	_box(BASE + Vector3(0, -0.5, 0), Vector3(300, 1, 300))
	for x: float in WALLS:
		_box(BASE + Vector3(x, WALLS[x] * 0.5, WALL_Z - 10.0), Vector3(12, WALLS[x], 20))
	await _ticks(2)

	await _vault_from_standing()
	await _vault_up_a_wall()
	await _vault_from_a_run()
	await _vault_better()
	await _vault_without_ground()
	await _jump_in_the_air()
	await _ride()
	await _daze()
	await _three_balls()
	print("KUNSTEN FAIL" if _failed else "KUNSTEN PASS")
	get_tree().quit(1 if _failed else 0)


# --- cases -------------------------------------------------------------------

func _vault_from_standing() -> void:
	await _stand(BASE)
	_expect("the pole is ready", float(_arts.state()["pole_left"]) == 0.0, _arts.state())
	_expect("a vault goes", _arts.vault(), "")
	var from: Vector3 = _kolver.global_position
	await _ticks(2)
	_expect("at once, not a wait for anybody", _kolver.velocity.y > 9.0, _kolver.velocity)
	var flight := await _fly(from)
	_expect("about six metres far", flight["far"] > 5.0 and flight["far"] < 8.0, "%.2f m" % flight["far"])
	_expect("straight on", absf(flight["side"]) < 0.1, "%.2f m" % flight["side"])
	_near("as high as vault_height", flight["high"], _arts.get(&"vault_height"), 0.25)
	_expect("arts.vault was told", _told.get(&"arts.vault", 0) == 1, _told)
	_expect("the pole rests", not _arts.vault() and float(_arts.state()["pole_left"]) > 1.0 and _told.get(&"arts.denied", 0) == 1, _arts.state())
	var waited := 0
	while float(_arts.state()["pole_left"]) > 0.0 and waited < 1200:
		await _ticks(1)
		waited += 1
	_expect("and is ready again in time", waited < int(float(_arts.get(&"vault_seconds")) * 60.0) + 2, "%d ticks" % waited)


func _vault_up_a_wall() -> void:
	for x: float in WALLS:
		for from: float in [0.7, 1.5]:
			await _stand(BASE + Vector3(x, 0, WALL_Z + from))
			_arts.vault()
			await _fly()
			var up: float = _kolver.global_position.y - BASE.y
			var wall: float = WALLS[x]
			if wall < 4.0:
				_expect("standing %.1f m from a wall of %.0f m, the pole brings it up" % [from, wall], absf(up - wall) < 0.1, "%.2f m up" % up)
			else:
				_expect("standing %.1f m from a wall of %.0f m, it does not" % [from, wall], up < 0.1, "%.2f m up" % up)


func _vault_from_a_run() -> void:
	await _stand(BASE + Vector3(0, 0, 60))
	_brain.move = Vector2(0, 1)
	_brain.sprint = true
	await _ticks(90)
	var speed: float = _level(_kolver.velocity)
	var from: Vector3 = _kolver.global_position
	_arts.vault()
	await _ticks(2)
	_near("a run keeps its speed", _level(_kolver.velocity), speed, 0.6)
	var flight := await _fly(from)
	_expect("and comes further and higher than from standing", flight["far"] > 8.0 and flight["high"] > float(_arts.get(&"vault_height")) + 0.5, "%.1f m far, %.1f m high at %.1f m/s" % [flight["far"], flight["high"], speed])
	# Out of a hop: the pole is planted from the air.
	await _stand(BASE + Vector3(0, 0, 60))
	_brain.move = Vector2(0, 1)
	_brain.sprint = true
	await _ticks(60)
	_brain.jump = true
	await _ticks(12)
	_brain.jump = false
	_expect("it chains with a hop", not _kolver.on_floor() and _arts.vault(), "%.1f m/s" % _level(_kolver.velocity))
	await _ticks(2)
	_expect("which it carries on up", _kolver.velocity.y > 8.0, _kolver.velocity)
	await _fly()


func _vault_better() -> void:
	_mods.set_source(_me, &"test", {"loop.polsstok": 0.5})
	await _stand(BASE)
	_arts.vault()
	var total := float(_arts.state()["pole_total"])
	var flight := await _fly()
	_near("loop.polsstok 0.5: half as high again", flight["high"], float(_arts.get(&"vault_height")) * 1.5, 0.35)
	_near("and sooner ready", total, float(_arts.get(&"vault_seconds")) / 1.5, 0.01)
	_mods.set_source(_me, &"test", {})


func _vault_without_ground() -> void:
	await _stand(BASE + Vector3(0, 8, 0), 0)
	_expect("high in the air there is nothing to plant it in", not _arts.vault() and float(_arts.state()["pole_left"]) == 0.0, _arts.state())
	await _fly()


func _jump_in_the_air() -> void:
	for jumps: int in [0, 1]:
		_mods.set_source(_me, &"test", {"loop.luchtsprong": float(jumps)})
		_told.erase(&"kolver.airjumped")
		await _stand(BASE)
		await _press_jump(12)
		var rising: float = _kolver.velocity.y
		await _press_jump(2)
		var after: float = _kolver.velocity.y
		await _press_jump(2)
		_expect("%d jumps in the air" % jumps, int(_told.get(&"kolver.airjumped", 0)) == jumps and (after > rising) == (jumps > 0), "%.1f to %.1f m/s, %s" % [rising, after, _told.get(&"kolver.airjumped", 0)])
		await _fly()
	_mods.set_source(_me, &"test", {})


func _ride() -> void:
	# Crouched without the node: a stroke like any other.
	await _stand(BASE + Vector3(0, 0, 100))
	_brain.crouch = true
	await _ticks(10)
	_strike()
	await _ticks(10)
	_expect("without the node nobody rides", not _arts.state()["riding"] and _struck.size() == 1, _struck.size())

	_mods.set_source(_me, &"test", {"kunst.balrijden": 1.0})
	await _stand(BASE + Vector3(0, 0, 100))
	_strike()
	await _ticks(10)
	_expect("standing up nobody rides", not _arts.state()["riding"], _struck.size())

	await _stand(BASE + Vector3(0, 0, 100))
	_brain.crouch = true
	await _ticks(10)
	var from: Vector3 = _kolver.global_position
	_strike()
	_expect("crouched with the node, a Drijfslag takes the kolver along at once", _arts.state()["riding"], _arts.state())
	await _ticks(60)
	var ball := int(_struck[0]["ball"]) if not _struck.is_empty() else -1
	var under: Variant = _balls.ball_position(ball)
	_expect("after a second the ball is under the feet", under is Vector3 and (under as Vector3).distance_to(_kolver.global_position) < 0.8, "%s and %s" % [under, _kolver.global_position])
	_expect("and has come a good way", from.distance_to(_kolver.global_position) > 9.0, "%.1f m" % from.distance_to(_kolver.global_position))
	_expect("arts.ride was told", _told.get(&"arts.ride", 0) == 1, _told)
	var before: Vector3 = _kolver.velocity
	_brain.move = Vector2(1, 0)
	await _ticks(30)
	_brain.move = Vector2.ZERO
	var bent := rad_to_deg(Vector2(before.x, before.z).angle_to(Vector2(_kolver.velocity.x, _kolver.velocity.z)))
	_expect("a sideways key bends the way to that side, lightly", bent > 10.0 and bent < 60.0, "%.0f degrees" % bent)
	var speed: float = _level(_kolver.velocity)
	_brain.jump = true
	await _ticks(2)
	_expect("a jump ends the ride with its speed", not _arts.state()["riding"] and absf(_level(_kolver.velocity) - speed) < 1.5 and _kolver.velocity.y > 4.0, "%.1f, then %s m/s" % [speed, _kolver.velocity])
	_brain.jump = false
	await _fly()


func _daze() -> void:
	await _stand(BASE)
	_struck.clear()
	_told.erase(&"stroke.denied")
	ctx.bus.emit(&"kolver.dazed", {"peer": _me, "seconds": 1.0, "by": 0})
	await _ticks(2)
	_expect("a dazed kolver cannot strike", not _stroke.request_strike("rol", 0.5) and _told.get(&"stroke.denied", 0) == 1, _told)
	ctx.net.send_to_host(&"slag:strike", {"kind": "rol", "power": 0.5, "yaw": 0.0, "pitch": 0.0})
	await _ticks(3)
	_expect("and the host does not take one", _struck.is_empty(), _struck.size())
	var figure := _kolver.get_node_or_null("Rig/Lijf/Figuur")
	_expect("its doll shows it", figure != null and bool(figure.state()["dazed"]), figure)
	await _ticks(70)
	_expect("until it is over", not bool(figure.state()["dazed"]) and _kolvers.dazed_left(_me) == 0.0, _kolvers.dazed_left(_me))
	_strike()
	await _ticks(2)
	_expect("then it strikes again", _struck.size() == 1, _struck.size())


func _three_balls() -> void:
	_mods.set_source(_me, &"test", {"slag.drieling": 2.0})
	await _stand(BASE)
	_strike()
	await _ticks(2)
	var shares: Array = _struck.map(func(data: Dictionary) -> float: return data["share"])
	_expect("slag.drieling 2: three balls, two for a share", shares == [1.0, _stroke.get(&"extra_share"), _stroke.get(&"extra_share")], shares)
	if _struck.size() == 3:
		var first: Dictionary = _stroke.boost(_struck[0]["ball"])
		var beside: Dictionary = _stroke.boost(_struck[1]["ball"])
		_near("which their damage is", float(beside["damage"]) / float(first["damage"]), _stroke.get(&"extra_share"), 0.02)
		await _ticks(30)
		var at: Array = _struck.map(func(data: Dictionary) -> float: return (_balls.ball_position(data["ball"]) as Vector3).x)
		_expect("one to each side", at[1] * at[2] < 0.0 and absf(at[0]) < 0.3, at)
	# A ball that lies there is one ball.
	await _stand(BASE)
	_balls.spawn_ball(_kolver.global_position + Vector3(0.0, 0.3, -0.9), Vector3.ZERO, "klei")
	await _ticks(60)
	_strike()
	await _ticks(2)
	_expect("a ball that lay there goes alone", _struck.size() == 1, _struck.size())
	_mods.set_source(_me, &"test", {})


# --- helpers -----------------------------------------------------------------

func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)


## The kolver still at `at`, looking north, with pole and stroke ready and no
## balls about.
func _stand(at: Vector3, settle: int = 10) -> void:
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_brain.crouch = false
	_brain.sprint = false
	while float(_arts.state()["pole_left"]) > 0.0 or float(_stroke.cooldown()["left"]) > 0.0:
		await _ticks(1)
	for id: int in _balls.ball_ids():
		_balls.remove_ball(id)
	_struck.clear()
	_kolver.velocity = Vector3.ZERO
	_kolver.teleport(Transform3D(Basis.IDENTITY, at + Vector3(0, 0.05, 0)))
	await _ticks(settle)


func _strike() -> void:
	_struck.clear()
	_stroke.request_strike("drijf", 0.6)


## Until the kolver stands again: how far, how high and how far aside it came.
func _fly(from: Vector3 = Vector3.INF) -> Dictionary:
	var began := _kolver.global_position if from == Vector3.INF else from
	var high := 0.0
	await _ticks(4)
	for tick in 600:
		high = maxf(high, _kolver.global_position.y - began.y)
		if _kolver.on_floor():
			break
		await _ticks(1)
	var way := _kolver.global_position - began
	return {"far": -way.z, "side": way.x, "high": high}


func _press_jump(then_wait: int) -> void:
	_brain.jump = true
	await _ticks(3)
	_brain.jump = false
	await _ticks(then_wait)


func _level(velocity: Vector3) -> float:
	return Vector2(velocity.x, velocity.z).length()


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _near(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.3f, wanted %.3f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[kunsten] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true
