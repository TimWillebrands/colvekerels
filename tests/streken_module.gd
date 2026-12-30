extends "res://core/module.gd"
## Checks every kind of spirit and its trick (modules/streken), and what a
## player's bonuses put on a ball (modules/geesten). Solo:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=streken:res://modules/streken/streken.tscn \
##     --with=test:res://tests/streken_module.gd
##
## Prints STREKEN PASS or STREKEN FAIL and exits 0 or 1.
## Networked (tests/geesten_streken_net.slarp): --streken=host has a weerwolf leap
## at a client and an aardman steal a ball; --streken=client and --streken=late
## report what they saw of it.

const EVENTS: Array[StringName] = [&"mob.hit", &"mob.died", &"mob.blocked", &"mob.burning", &"mob.arc",
	&"mob.burst", &"mob.chained", &"kolver.dazed", &"mob.howl", &"mob.leapt", &"mob.landed", &"mob.stole",
	&"mob.dropped", &"mob.carried_off", &"mob.gaze", &"mob.gaze_end", &"mob.raised", &"mob.stamped",
	&"mob.phase", &"mob.called", &"mob.foiled"]
const ME := 5  # a striker nobody plays, for bonuses

var _failed := false
var _events: Array[Dictionary] = []
var _reports: Array[Dictionary] = []
var _mobs: Object
var _pad: Node
var _balls: Object
var _mods: Object


## Service "balls" with ball_kind(), whether or not the real one has it yet.
class KnowingBalls:
	extends RefCounted
	var real: Object
	var stof: Dictionary = {}

	func _init(balls: Object) -> void:
		real = balls

	func spawn_ball(at: Vector3, velocity: Vector3, kind: String = "", spin: float = 0.0) -> int:
		var id: int = real.spawn_ball(at, velocity, kind, spin)
		stof[id] = kind
		return id

	func ball_kind(id: int) -> String:
		return str(stof.get(id, ""))

	func ball_ids() -> Array:
		return real.ball_ids()

	func ball_position(id: int) -> Variant:
		return real.ball_position(id)

	func ball_velocity(id: int) -> Variant:
		return real.ball_velocity(id)

	func deflect_ball(id: int, velocity: Vector3) -> void:
		real.deflect_ball(id, velocity)

	func remove_ball(id: int) -> void:
		real.remove_ball(id)


## Service "towers" with two towers that can sleep.
class SleepyTowers:
	extends RefCounted
	var towers: Dictionary = {}
	var slept: Array = []

	func ids() -> Array[int]:
		var found: Array[int] = []
		found.assign(towers.keys())
		return found

	func info(id: int) -> Dictionary:
		return towers.get(id, {})

	func sleep(id: int, seconds: float) -> void:
		slept.append([id, seconds])
		towers[id]["asleep"] = true


func _module_setup() -> void:
	for event in EVENTS:
		ctx.bus.on(event, _record.bind(event))
	ctx.net.on_event(&"strekentest:report", func(_s: int, data: Variant) -> void: _reports.append(data))
	ctx.net.on_event(&"strekentest:done", func(_s: int, _d: Variant) -> void: get_tree().quit(0))
	ctx.net.on_event(&"strekentest:ask", func(_s: int, when: Variant) -> void: _report(str(when)))


func _module_start() -> void:
	match str(ctx.args.get("streken", "solo")):
		"host":
			_run_host()
		"client", "late":
			pass
		_:
			_run_solo()


func _record(data: Dictionary, event: StringName) -> void:
	var copy := data.duplicate()
	copy["event"] = event
	copy["tick"] = Engine.get_physics_frames()
	_events.append(copy)


# --- solo ------------------------------------------------------------------

func _run_solo() -> void:
	if not await _ready_to_go():
		return
	await _every_kind()
	await _wards_and_shields()
	await _ball_spirits()
	await _many()
	await _leap()
	await _steal()
	await _gaze()
	await _stamp()
	await _skipper()
	_finish()


func _ready_to_go() -> bool:
	_mobs = ctx.service(&"mobs")
	_balls = ctx.service(&"balls")
	_mods = ctx.service(&"mods")
	var arena := ctx.service(&"arena")
	if _mobs == null or arena == null or _balls == null or _mods == null:
		_expect("services", false, "missing")
		_finish()
		return false
	while arena.markers(&"pad").is_empty():
		await _ticks(1)
	_pad = arena.markers(&"pad")[0]
	await _ticks(5)
	return true


## Far from the kolver, so no trick goes off: every kind is born, goes its way
## and dies.
func _every_kind() -> void:
	_away()
	for kind: String in _mobs.kinds():
		var known: Dictionary = _mobs.info(kind)
		var id: int = _mobs.spawn(kind, 0, 1.0, 5.0)
		await _ticks(20)
		var from: float = _mobs.progress_of(id)
		await _ticks(120)
		var pace: float = (_mobs.progress_of(id) - from) / 2.0
		var speed := float(known["speed"])
		_check("%s goes its pace" % kind, pace, speed, 0.05 + speed * 0.45)
		_expect("%s is itself" % kind, _mobs.kind_of(id) == kind and _mobs.position_of(id) is Vector3, _mobs.kind_of(id))
		_mobs.damage(id, 99999.0, 1, &"test")
		_expect("%s dies" % kind, _last(&"mob.died").get("id") == id and _mobs.alive_count() == 0, _mobs.alive_count())
		_clear()
	_expect("unknown spirit", _mobs.kind_of(9999) == "", "")


func _wards_and_shields() -> void:
	var id: int = _mobs.stand("nekker", 0, 20.0, 0.0, 10.0)
	_mobs.ward(id, 0.5, 1.0)
	_mobs.ward(id, 0.9, 5.0)  # weaker: ignored
	_expect("a veil halves a tower", is_equal_approx(_hurt(id, 40.0, &"toren.pijltoren"), 20.0), "")
	_expect("a veil does not stop a ball", is_equal_approx(_hurt(id, 40.0, &"bal"), 40.0), "")
	_expect("nor an impact", is_equal_approx(_hurt(id, 40.0, &"slag.inslag"), 40.0), "")
	await _ticks(70)
	_expect("a veil wears off", is_equal_approx(_hurt(id, 40.0, &"toren.pijltoren"), 40.0), "")
	_clear()

	# The wit wief does it to who is near her, and to herself.
	var wief: int = _mobs.stand("witwief", 0, 20.0, 0.0, 10.0)
	var near: int = _mobs.stand("nekker", 0, 23.0, 0.0, 10.0)
	var far: int = _mobs.stand("nekker", 0, 34.0, 0.0, 10.0)
	await _ticks(30)
	_expect("her veil covers who is near", is_equal_approx(_hurt(near, 40.0, &"toren.pijltoren"), 20.0), "")
	_expect("and herself", is_equal_approx(_hurt(wief, 40.0, &"toren.pijltoren"), 20.0), "")
	_expect("and nobody far off", is_equal_approx(_hurt(far, 40.0, &"toren.pijltoren"), 40.0), "")
	_expect("a ball does not care", is_equal_approx(_hurt(near, 40.0, &"bal"), 40.0), "")
	_mobs.damage(wief, 99999.0, 1, &"test")
	await _ticks(70)
	_expect("the veil goes with her", is_equal_approx(_hurt(near, 40.0, &"toren.pijltoren"), 40.0), "")
	_clear()

	# The drenkeling's board.
	id = _mobs.stand("drenkeling", 0, 20.0, 0.0, 20.0)
	await _ticks(5)
	var at: Vector3 = _mobs.position_of(id)
	var ahead: Vector3 = _pad.forward_at(20.0)
	var side: Vector3 = _pad.side_at(20.0)
	var share := 0.15
	_check("from the front the board takes it", _hurt(id, 100.0, &"bal", at + ahead * 5.0), 100.0 * share, 0.1)
	_expect("mob.blocked", _last(&"mob.blocked").get("id") == id, _last(&"mob.blocked"))
	_check("a tower in front meets it too", _hurt(id, 100.0, &"toren.pijltoren", at + ahead * 8.0 + Vector3.UP * 3.0), 100.0 * share, 0.1)
	_check("from behind", _hurt(id, 100.0, &"bal", at - ahead * 5.0), 100.0, 0.1)
	_check("from the side", _hurt(id, 100.0, &"bal", at + side * 5.0), 100.0, 0.1)
	_check("from above", _hurt(id, 100.0, &"bal", at + ahead * 3.0 + Vector3.UP * 6.0), 100.0, 0.1)
	_check("an impact", _hurt(id, 100.0, &"slag.inslag"), 100.0, 0.1)
	# And with a real ball.
	var before := _count(&"mob.blocked")
	var ball := await _shoot(id, ahead * 3.0, 30.0)
	_expect("a ball against the board", _count(&"mob.blocked") == before + 1, _count(&"mob.blocked") - before)
	_expect("comes back", (_balls.ball_velocity(ball) as Vector3).dot(ahead) > 0.0, _balls.ball_velocity(ball))
	_balls.remove_ball(ball)
	before = _count(&"mob.blocked")
	ball = await _shoot(id, -ahead * 3.0, 30.0)
	_expect("a ball in its back", _count(&"mob.blocked") == before and _last(&"mob.hit").get("id") == id, "")
	_balls.remove_ball(ball)
	_clear()


func _ball_spirits() -> void:
	# Fire: so much a second, once, credited to who lit it.
	var id: int = _mobs.stand("nekker", 0, 20.0, 0.0, 10.0)
	var full: float = _mobs.hp_of(id)
	_mobs.burn(id, 10.0, 2.0, ME)
	_mobs.burn(id, 5.0, 9.0, 1)  # weaker: ignored
	await _ticks(150)
	_check("burn", full - _mobs.hp_of(id), 20.0, 1.0)
	_expect("credited", _last(&"mob.hit").get("by") == ME and _last(&"mob.hit").get("source") == &"bal.vuur", _last(&"mob.hit"))
	_clear()

	# On a ball: fire, frost and lightning.
	await _bonus({"bal.vuur": 0.5, "bal.vorst": 0.4, "bal.barn": 2.0})
	id = _mobs.stand("bullebak", 0, 20.0, 0.0, 10.0)
	var others: Array[int] = []
	for index in 3:
		others.append(_mobs.stand("nekker", 0, 23.0 + 3.0 * index, 0.0, 10.0))
	await _ticks(5)
	full = _mobs.hp_of(id)
	var ball := await _shoot(id, (_pad.side_at(20.0) as Vector3) * 3.0, 30.0)
	_balls.remove_ball(ball)
	var hit := _first_hit(id, &"bal")
	var arcs := _all(&"mob.arc")
	_expect("lightning jumps twice, to the nearest first", arcs.size() == 2 and arcs[0]["id"] == others[0] and arcs[1]["id"] == others[1], arcs.map(func(a: Dictionary) -> int: return a["id"]))
	if arcs.size() == 2:
		_check("half", arcs[0]["amount"], hit * 0.5, 0.1)
		_check("and half of that", arcs[1]["amount"], hit * 0.25, 0.1)
	await _ticks(270)
	_check("the fire took half the hit again", full - _mobs.hp_of(id), hit * 1.5, hit * 0.03 + 0.1)
	_clear()
	id = _mobs.spawn("bullebak", 0, 10.0, 10.0)
	await _ticks(5)
	ball = await _shoot(id, (_pad.side_at(10.0) as Vector3) * 3.0, 30.0)
	_balls.remove_ball(ball)
	await _ticks(40)
	var from: float = _mobs.progress_of(id)
	await _ticks(60)
	_check("frost slows by its share", _mobs.progress_of(id) - from, 1.5 * 0.6, 0.15)
	_clear()

	# The chain: a kill sends the ball on, twice and no further.
	await _bonus({"slag.ketting": 2.0})
	var file: Array[int] = []
	for index in 5:
		file.append(_mobs.stand("dwaallicht", 0, 20.0 + 6.0 * index))
	await _ticks(5)
	ball = await _shoot(file[0], -(_pad.forward_at(20.0) as Vector3) * 3.0, 30.0)
	await _ticks(100)
	_expect("the ball turned twice", _count(&"mob.chained") == 2, _count(&"mob.chained"))
	_expect("and beat at least three", _count(&"mob.died") >= 3, _count(&"mob.died"))
	_balls.remove_ball(ball)
	_clear()

	# The hunt: a kill bursts, a tower's does not.
	await _bonus({"slag.jacht": 1.0})
	var prey: int = _mobs.stand("nekker", 0, 20.0)
	var beside: int = _mobs.stand("nekker", 0, 22.0, 0.0, 10.0)
	_mobs.damage(prey, 999.0, ME, &"toren.pijltoren")
	await _ticks(20)
	_expect("a tower's kill does not burst", _count(&"mob.burst") == 0, _count(&"mob.burst"))
	prey = _mobs.stand("nekker", 0, 20.0)
	full = _mobs.hp_of(beside)
	_mobs.damage(prey, 999.0, ME, &"bal")
	await _ticks(20)
	_expect("a player's kill bursts once", _count(&"mob.burst") == 1, _count(&"mob.burst"))
	_check("for its health", full - _mobs.hp_of(beside), 30.0, 0.1)
	_clear()


## Eighty in a heap with every bonus at once: it ends, and quickly.
func _many() -> void:
	await _bonus({"slag.jacht": 3.0, "bal.barn": 20.0, "bal.vuur": 1.0, "slag.ketting": 50.0})
	for index in 80:
		_mobs.stand("nekker", 0, 12.0 + 0.25 * index, sin(index) * 1.2)
	await _ticks(5)
	var id: int = _mobs.ids()[40]
	var ball := await _shoot(id, (_pad.side_at(20.0) as Vector3) * 3.0, 40.0)
	var worst := 0
	for tick in 240:
		var start := Time.get_ticks_usec()
		await get_tree().physics_frame
		worst = maxi(worst, Time.get_ticks_usec() - start)
	_expect("a burst through eighty ends", _count(&"mob.died") > 20 and _count(&"mob.burst") <= 80, "%d died, %d bursts, %d turns, worst tick %.1f ms" % [
		_count(&"mob.died"), _count(&"mob.burst"), _count(&"mob.chained"), worst / 1000.0])
	var bursts := _count(&"mob.burst")
	await _ticks(60)
	_expect("and stays ended", _count(&"mob.burst") == bursts, _count(&"mob.burst"))
	_balls.remove_ball(ball)
	await _bonus({})
	_clear()


func _leap() -> void:
	# Beside the road, in the open.
	var at := _beside(20.0, 5.0)
	_put(at)
	await _ticks(10)
	var wolf: int = _mobs.spawn("weerwolf", 0, 1.0, 14.0)
	await _until(&"mob.howl", 300)
	var howl := _last(&"mob.howl")
	_expect("it howls first", howl.get("id") == wolf and _count(&"mob.leapt") == 0, howl)
	_expect("it crouches", _mobs.act_of(wolf) == &"loer", _mobs.act_of(wolf))
	await _until(&"mob.landed", 180)
	var leapt := _last(&"mob.leapt")
	_expect("a second to see it coming", int(leapt.get("tick", 0)) - int(howl.get("tick", 0)) >= 55, int(leapt.get("tick", 0)) - int(howl.get("tick", 0)))
	_expect("who stays is hit", _last(&"mob.landed").get("hit") == 1, _last(&"mob.landed"))
	var dazed := _last(&"kolver.dazed")
	_expect("kolver.dazed", dazed.get("peer") == 1 and float(dazed.get("seconds", 0.0)) > 0.5 and dazed.get("by") == "weerwolf", dazed)
	await _ticks(12)
	_expect("and thrown", _kolver_at().distance_to(at) > 1.0, _kolver_at().distance_to(at))
	_expect("it is off its road", (_mobs.stray_of(wolf) as Vector3).length() > 2.0, _mobs.stray_of(wolf))
	_away()
	await _ticks(240)
	_expect("and goes back to it", (_mobs.stray_of(wolf) as Vector3).is_zero_approx() and _mobs.act_of(wolf) == &"", _mobs.stray_of(wolf))
	var from: float = _mobs.progress_of(wolf)
	await _ticks(60)
	_expect("and on", _mobs.progress_of(wolf) > from + 2.0, _mobs.progress_of(wolf) - from)
	_clear()

	# Who moves in time is not there.
	_put(at)
	await _ticks(300)  # past the mercy after the first throw
	_put(at)
	wolf = _mobs.spawn("weerwolf", 0, 1.0, 14.0)
	await _until(&"mob.leapt", 400)
	_put(at + (at - (_pad.point_at(20.0) as Vector3)).normalized() * 4.0)
	await _until(&"mob.landed", 90)
	_expect("a dodge", _last(&"mob.landed").get("hit") == 0 and _count(&"kolver.dazed") == 0, _last(&"mob.landed"))
	_clear()

	# And who moves only just before it leaps is not there either.
	await _ticks(300)
	_put(at)
	wolf = _mobs.spawn("weerwolf", 0, 1.0, 14.0)
	await _until(&"mob.howl", 400)
	await _ticks(46)
	_expect("still on the ground", _count(&"mob.leapt") == 0, _count(&"mob.leapt"))
	_put(at + (at - (_pad.point_at(20.0) as Vector3)).normalized() * 4.0)
	await _until(&"mob.landed", 120)
	_expect("a late dodge", _last(&"mob.landed").get("hit") == 0 and _count(&"kolver.dazed") == 0, _last(&"mob.landed"))
	_clear()

	# A good ball while it crouches breaks it off.
	_put(at)
	wolf = _mobs.spawn("weerwolf", 0, 1.0, 14.0)
	await _until(&"mob.howl", 400)
	await _ticks(10)
	_mobs.damage(wolf, 40.0, 1, &"bal")
	await _ticks(90)
	_expect("foiled", _count(&"mob.foiled") == 1 and _count(&"mob.leapt") == 0, _count(&"mob.leapt"))
	_away()
	_clear()


func _steal() -> void:
	var real := _balls
	var knowing := KnowingBalls.new(real)
	ctx.provide(&"balls", knowing)
	_balls = knowing
	var lies := _beside(22.0, 3.5)
	var ball := knowing.spawn_ball(lies + Vector3.UP * 0.3, Vector3.ZERO, "turf")
	var clay := knowing.spawn_ball(_beside(20.0, 3.0) + Vector3.UP * 0.3, Vector3.ZERO, "klei")
	await _ticks(60)
	var thief: int = _mobs.spawn("aardman", 0, 1.0, 17.0)
	await _until(&"mob.stole", 400)
	_expect("it steals the turf", _last(&"mob.stole").get("stof") == "turf" and real.ball_position(ball) == null, _last(&"mob.stole"))
	_expect("and leaves clay alone", real.ball_position(clay) != null, "")
	_expect("you see it carry it", _mobs.carried_by(thief) == "turf", _mobs.carried_by(thief))
	await _ticks(180)
	var from: float = _mobs.progress_of(thief)
	await _ticks(60)
	_expect("it goes on with it", _mobs.progress_of(thief) > from + 2.0 and _mobs.act_of(thief) == &"draag", _mobs.act_of(thief))
	var count: int = real.ball_count()
	_mobs.damage(thief, 999.0, 1, &"bal")
	_expect("it drops it when beaten", _last(&"mob.dropped").get("stof") == "turf" and real.ball_count() == count + 1, _last(&"mob.dropped"))
	var newest: int = real.ball_ids()[-1]
	_expect("as the same stof", knowing.ball_kind(newest) == "turf", knowing.ball_kind(newest))
	real.remove_ball(newest)
	real.remove_ball(clay)
	_clear()
	ctx.provide(&"balls", real)
	_balls = real


func _gaze() -> void:
	var towers := SleepyTowers.new()
	towers.towers = {
		1: {"id": 1, "pos": _beside(20.0, 5.0), "ready": true, "asleep": false},
		2: {"id": 2, "pos": _beside(20.0, -8.0), "ready": true, "asleep": false},
	}
	var had := ctx.service(&"towers")
	ctx.provide(&"towers", towers)
	var mare: int = _mobs.spawn("mare", 0, 1.0, 14.0)
	await _until(&"mob.gaze", 200)
	_expect("she stares at the nearest", _last(&"mob.gaze").get("tower") == 1 and towers.slept.is_empty(), _last(&"mob.gaze"))
	await _until(&"mob.gaze_end", 300)
	_expect("it sleeps", towers.slept.size() == 1 and towers.slept[0][0] == 1, towers.slept)
	await _until(&"mob.gaze", 400)
	_expect("one at a time", _last(&"mob.gaze").get("tower") == 2 and towers.slept.size() == 1, _last(&"mob.gaze"))
	await _ticks(10)
	_mobs.damage(mare, 20.0, 1, &"bal")
	await _ticks(200)
	_expect("a ball breaks it off", _count(&"mob.foiled") == 1 and towers.slept.size() == 1, towers.slept)
	_clear()
	ctx.withdraw(&"towers")
	if had != null:
		ctx.provide(&"towers", had)
	mare = _mobs.spawn("mare", 0, 1.0, 14.0)
	await _ticks(120)
	_expect("without towers she just walks", _count(&"mob.gaze") == 0 and _mobs.progress_of(mare) > 16.0, _mobs.progress_of(mare))
	_clear()


func _stamp() -> void:
	var at := _beside(20.0, 3.0)
	_away()
	await _ticks(300)
	_put(at)
	var bak: int = _mobs.spawn("bullebak", 0, 1.0, 19.0)
	await _until(&"mob.raised", 300)
	_expect("it rears up", _last(&"mob.raised").get("id") == bak and _mobs.act_of(bak) == &"stamp", _mobs.act_of(bak))
	await _until(&"mob.stamped", 120)
	_expect("who stands near is thrown", _count(&"kolver.dazed") == 1, _count(&"kolver.dazed"))
	_away()
	_clear()
	await _ticks(300)
	_put(at)
	bak = _mobs.spawn("bullebak", 0, 1.0, 19.0)
	await _until(&"mob.raised", 300)
	await _ticks(54)
	_put(at + Vector3.UP * 1.6)
	await _until(&"mob.stamped", 60)
	_expect("who is in the air is not", _count(&"mob.stamped") == 1 and _count(&"kolver.dazed") == 0, _count(&"kolver.dazed"))
	_away()
	_clear()


func _skipper() -> void:
	_away()
	var skipper: int = _mobs.spawn("schipper", 0, 0.5, 25.0)
	await _ticks(60)
	_expect("alone at first", _mobs.alive_count() == 1 and _count(&"mob.phase") == 0, _mobs.alive_count())
	var full: float = _mobs.max_hp_of(skipper)
	_mobs.damage(skipper, full * 0.4, 1, &"bal")
	await _until(&"mob.called", 30)
	_expect("the second phase", _last(&"mob.phase").get("phase") == 2 and _last(&"mob.phase").get("of") == 3, _last(&"mob.phase"))
	await _ticks(5)
	_check("towers hardly hurt him while he calls", _hurt(skipper, 100.0, &"toren.pijltoren"), 25.0, 0.1)
	await _ticks(150)
	var crew := _of_kind("drenkeling")
	_expect("his crew comes", crew.size() == 5, crew.size())
	if not crew.is_empty():
		_check("as tough as he is", _mobs.max_hp_of(crew[0]), float(_mobs.info("drenkeling")["hp"]) * 0.5, 0.1)
	_mobs.damage(skipper, full * 0.3, 1, &"bal")
	await _until_count(&"mob.phase", 2, 60)
	_expect("the third phase", _last(&"mob.phase").get("phase") == 3, _last(&"mob.phase"))
	await _ticks(150)
	_expect("and more of them", _of_kind("drenkeling").size() == 12, _of_kind("drenkeling").size())
	# The anchor. His crew has walked on; it is him that throws.
	_put(_pad.point_at(_mobs.progress_of(skipper)) + (_pad.side_at(_mobs.progress_of(skipper)) as Vector3) * 4.0)
	await _until(&"mob.stamped", 600)
	_expect("the anchor goes round", _last(&"mob.stamped").get("kind") == "schipper" and _last(&"kolver.dazed").get("by") == "schipper", _last(&"kolver.dazed"))
	_away()
	_clear()


# --- networked -------------------------------------------------------------

func _run_host() -> void:
	if not await _ready_to_go():
		return
	var kolvers := ctx.service(&"kolvers")
	var waited := 0
	while kolvers.kolver_count() < 3 and waited < 2400:
		await _ticks(1)
		waited += 1
	await _ticks(60)
	var knowing := KnowingBalls.new(_balls)
	ctx.provide(&"balls", knowing)
	_put(_beside(20.0, 5.0))
	knowing.spawn_ball(_beside(42.0, 3.0) + Vector3.UP * 0.3, Vector3.ZERO, "barnsteen")
	await _ticks(30)
	var wolf: int = _mobs.spawn("weerwolf", 0, 20.0, 14.0)
	var thief: int = _mobs.spawn("aardman", 0, 20.0, 38.0)
	var ward: int = _mobs.stand("nekker", 0, 60.0)
	_mobs.stand("witwief", 0, 60.0)
	await _until(&"mob.leapt", 600)
	await _ticks(20)
	ctx.net.broadcast(&"strekentest:ask", "leap", false)
	await _until_count(&"mob.landed", 1, 200)
	await _until_count(&"mob.stole", 1, 400)
	await _ticks(90)
	ctx.net.broadcast(&"strekentest:ask", "after", false)
	waited = 0
	while _reports.size() < 4 and waited < 900:
		await _ticks(3)
		waited += 3
	_expect("both clients told twice", _reports.size() == 4, _reports.size())
	for report in _reports:
		var events: Array = report["events"]
		var last: bool = report["when"] == "after"
		print("[streken] %s: %s" % [report["role"], report])
		if not last:
			_expect("%s sees the wolf in the air" % report["role"], events.has("mob.howl") and events.has("mob.leapt") and (report["stray"].get(wolf, Vector3.ZERO) as Vector3).length() > 0.8, report["stray"])
			_expect("%s sees what it does" % report["role"], report["acts"].get(wolf) == "sprong", report["acts"])
		else:
			_expect("%s sees it land and daze" % report["role"], events.has("mob.landed") and events.has("kolver.dazed"), events)
			_expect("%s sees the theft" % report["role"], report["carried"].get(thief) == "barnsteen", report["carried"])
	_expect("the veiled nekker is there", _mobs.kind_of(ward) == "nekker", "")
	ctx.net.broadcast(&"strekentest:done", {}, false)
	await _ticks(10)
	_finish()


func _report(when: String) -> void:
	var mobs := ctx.service(&"mobs")
	var said := {"when": when, "role": str(ctx.args.get("streken")), "events": [], "stray": {}, "acts": {}, "carried": {}}
	for entry in _events:
		if not said["events"].has(String(entry["event"])):
			said["events"].append(String(entry["event"]))
	for id: int in mobs.ids():
		said["stray"][id] = mobs.stray_of(id)
		said["acts"][id] = String(mobs.act_of(id))
		said["carried"][id] = mobs.carried_by(id)
	ctx.net.send_to_host(&"strekentest:report", said)


# --- helpers ---------------------------------------------------------------

func _beside(distance: float, aside: float) -> Vector3:
	return (_pad.point_at(distance) as Vector3) + (_pad.side_at(distance) as Vector3) * aside


## Puts the local kolver somewhere, standing still.
func _put(at: Vector3) -> void:
	var kolver: Node3D = ctx.service(&"kolvers").local_kolver()
	if kolver == null:
		return
	kolver.global_position = at + Vector3.UP * 0.05
	kolver.set("velocity", Vector3.ZERO)


## Far from every road.
func _away() -> void:
	_put((_pad.point_at(0.0) as Vector3) + Vector3(0.0, 40.0, 0.0) - (_pad.forward_at(0.0) as Vector3) * 60.0)


func _kolver_at() -> Vector3:
	return ctx.service(&"kolvers").position_of(ctx.net.local_id())


func _bonus(values: Dictionary) -> void:
	_mods.set_source(ME, &"test", values)
	await _ticks(1)


## What a hit takes off it.
func _hurt(id: int, amount: float, source: StringName, from: Variant = null) -> float:
	var before: float = _mobs.hp_of(id)
	_mobs.damage(id, amount, 1, source, from)
	return before - _mobs.hp_of(id)


## A struck ball from `off` metres beside a spirit at its middle.
func _shoot(id: int, off: Vector3, speed: float) -> int:
	var at: Vector3 = _mobs.position_of(id)
	var ball: int = _balls.spawn_ball(at + off, -off.normalized() * speed + Vector3.UP * 0.4, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": ME, "ball": ball, "kind": "", "power": 1.0})
	await _ticks(14)
	return ball


func _of_kind(kind: String) -> Array[int]:
	var found: Array[int] = []
	for id: int in _mobs.ids():
		if _mobs.kind_of(id) == kind:
			found.append(id)
	return found


func _clear() -> void:
	_mobs.clear()
	_events.clear()


func _until(event: StringName, most: int) -> void:
	await _until_count(event, _count(event) + 1, most)


func _until_count(event: StringName, count: int, most: int) -> void:
	var waited := 0
	while _count(event) < count and waited < most:
		await _ticks(1)
		waited += 1


func _first_hit(id: int, source: StringName) -> float:
	for entry in _events:
		if entry["event"] == &"mob.hit" and entry["id"] == id and entry["source"] == source:
			return entry["amount"]
	return 0.0


func _all(event: StringName) -> Array:
	return _events.filter(func(entry: Dictionary) -> bool: return entry["event"] == event)


func _count(event: StringName) -> int:
	return _all(event).size()


func _last(event: StringName) -> Dictionary:
	var found := _all(event)
	return found[-1] if not found.is_empty() else {}


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[streken] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("STREKEN FAIL" if _failed else "STREKEN PASS")
	get_tree().quit(1 if _failed else 0)
