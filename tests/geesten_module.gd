extends "res://core/module.gd"
## Checks the spirits module through its service and bus only. Solo:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=test:res://tests/geesten_module.gd
##
## Prints GEESTEN PASS or GEESTEN FAIL and exits 0 or 1.
## Networked (tests/geesten_net.slarp): --geesten=host waits for two reports and
## compares; --geesten=client and --geesten=late report what they see. Then
## the host drops three struck balls among the spirits and both must have
## seen the same three mob.impact events.

var _failed := false
var _events: Array[Dictionary] = []
var _reports: Array = []
var _impact_reports: Array = []


func _module_setup() -> void:
	for event: StringName in [&"mob.spawned", &"mob.hit", &"mob.died", &"mob.leaked", &"mob.pushed", &"mob.impact"]:
		ctx.bus.on(event, _record.bind(event))
	ctx.net.on_event(&"geestentest:report", _host_on_report)
	ctx.net.on_event(&"geestentest:impacts", func(_s: int, data: Variant) -> void: _impact_reports.append(data))


func _module_start() -> void:
	match str(ctx.args.get("geesten", "solo")):
		"host":
			_run_host()
		"client", "late":
			_run_client()
		_:
			_run_solo()


func _record(data: Dictionary, event: StringName) -> void:
	var copy := data.duplicate()
	copy["event"] = event
	_events.append(copy)


# --- solo ------------------------------------------------------------------

func _run_solo() -> void:
	var mobs := await _wait_for_mobs()
	if mobs == null:
		return
	_expect("kinds", mobs.kinds().slice(0, 3) == ["kaasdief", "dwaallicht", "bullebak"] and mobs.kinds().size() == 11, mobs.kinds())
	var dief: Dictionary = mobs.info("kaasdief")
	var bak: Dictionary = mobs.info("bullebak")
	_expect("info", dief.get("id") == "kaasdief" and dief.has("toughness") and bak.has("push_resistance"), bak)
	_expect("unknown kind", mobs.spawn("spook") == -1, "")

	# Spawning and walking.
	var a: int = mobs.spawn("kaasdief")
	_expect("spawned", a >= 0 and mobs.alive_count() == 1, a)
	_expect("mob.spawned", _last(&"mob.spawned").get("id", -1) == a, _last(&"mob.spawned"))
	await _ticks(30)
	var before: float = mobs.progress_of(a)
	await _ticks(120)
	var pace: float = (mobs.progress_of(a) - before) / 2.0
	_check("kaasdief walks", pace, float(dief["speed"]), float(dief["speed"]) * 0.15)
	var at: Variant = mobs.position_of(a)
	_expect("floats above the road", at is Vector3 and (at as Vector3).y > 0.6 and (at as Vector3).y < 1.4, at)

	# Damage and death.
	var full: float = mobs.max_hp_of(a)
	_check("starts at its kind's hp", full, float(dief["hp"]), 0.01)
	mobs.damage(a, full * 0.3, 7, &"toren.pijltoren")
	var hit := _last(&"mob.hit")
	_expect("mob.hit", hit.get("id") == a and is_equal_approx(float(hit.get("left", 0)), full * 0.7) and hit.get("by") == 7, hit)
	_check("hp after a hit", mobs.hp_of(a), full * 0.7, 0.01)
	mobs.damage(a, full, 7, &"toren.pijltoren")
	var died := _last(&"mob.died")
	_expect("mob.died", died.get("id") == a and died.get("by") == 7 and died.get("source") == &"toren.pijltoren" and died.get("reward") == dief["reward"], died)
	_expect("gone after dying", mobs.alive_count() == 0 and mobs.position_of(a) == null, mobs.alive_count())
	var deaths := _count(&"mob.died")
	mobs.damage(a, 25.0, 7)
	_expect("no second death", _count(&"mob.died") == deaths, _count(&"mob.died"))

	# Reaching the market. A negative push pulls it forward, to save waiting.
	var leaker: int = mobs.spawn("bullebak")
	await _ticks(2)
	mobs.push(leaker, -400.0)
	await _ticks(120)
	var leak := _last(&"mob.leaked")
	_expect("mob.leaked", leak.get("id") == leaker and leak.get("steals") == bak["steals"], leak)
	_expect("gone after leaking", mobs.alive_count() == 0, mobs.alive_count())

	# Pushes slide back smoothly. A push takes back at most push_share of the
	# road walked since the last one, after the kind's push resistance.
	var share := float(mobs.get("push_share")) if mobs.get("push_share") != null else 1.0
	for kind: String in ["kaasdief", "bullebak"]:
		var resist := float(mobs.info(kind)["push_resistance"])
		var metres := 2.0
		# Far enough along that the walked-road cap does not bite: a full push.
		var pushed: int = mobs.spawn(kind)
		var twin: int = mobs.spawn(kind)
		var need := metres * (1.0 - resist) / share + 1.0
		while mobs.progress_of(pushed) < need:
			await _ticks(10)
		var gap_before: float = mobs.progress_of(twin) - mobs.progress_of(pushed)
		mobs.push(pushed, metres, 3)
		await _ticks(1)
		var first_tick: float = mobs.progress_of(twin) - mobs.progress_of(pushed) - gap_before
		mobs.push(pushed, metres, 3)  # right after: there is no new road to take back
		await _ticks(90)
		var gap: float = mobs.progress_of(twin) - mobs.progress_of(pushed) - gap_before
		var wanted := metres * (1.0 - resist)
		_check("%s takes a full push, two in a row move it as one" % kind, gap, wanted, 0.25 + wanted * 0.1)
		_expect("%s slides, not teleports" % kind, first_tick < wanted * 0.4, first_tick)
		_expect("mob.pushed", _last(&"mob.pushed").get("id") == pushed, _last(&"mob.pushed"))
		mobs.clear()
		await _ticks(2)
	# Just out of the gate: only a share of the little it walked comes back.
	var fresh: int = mobs.spawn("kaasdief")
	var fresh_twin: int = mobs.spawn("kaasdief")
	await _ticks(40)
	var walked: float = mobs.progress_of(fresh)
	var gap_fresh: float = mobs.progress_of(fresh_twin) - walked
	mobs.push(fresh, 4.0, 3)
	await _ticks(90)
	var capped: float = mobs.progress_of(fresh_twin) - mobs.progress_of(fresh) - gap_fresh
	_check("a fresh spirit's push is capped", capped, minf(4.0, walked * share), 0.25)
	mobs.clear()

	# Slows: the strongest wins and does not stack.
	var cold: int = mobs.spawn("kaasdief")
	var warm: int = mobs.spawn("kaasdief")
	await _ticks(30)
	var gap0: float = mobs.progress_of(warm) - mobs.progress_of(cold)
	mobs.slow(cold, 0.5, 2.0)
	mobs.slow(cold, 0.8, 5.0)  # weaker: ignored
	await _ticks(120)
	var slowed: float = mobs.progress_of(warm) - mobs.progress_of(cold) - gap0
	_check("slowed to half for 2 s", slowed, float(dief["speed"]), 0.6)
	await _ticks(60)
	var after: float = mobs.progress_of(warm) - mobs.progress_of(cold) - gap0
	_check("slow wears off", after - slowed, 0.0, 0.5)

	# Range queries.
	var where: Vector3 = mobs.position_of(cold)
	_expect("in_range finds it", mobs.in_range(where, 0.3).has(cold), mobs.in_range(where, 0.3))
	_expect("in_range misses far", not mobs.in_range(where + Vector3(30, 0, 0), 5.0).has(cold), "")
	_expect("first_in_range is the leader", mobs.first_in_range(where, 50.0) == warm, mobs.first_in_range(where, 50.0))
	_expect("first_in_range none", mobs.first_in_range(Vector3(0, 0, 500), 5.0) == -1, "")
	mobs.clear()
	await _ticks(2)

	await _ball_hits(mobs)

	# Clear: nothing left, no events.
	var count_before := _events.size()
	for i in 3:
		mobs.spawn("dwaallicht")
	await _ticks(10)
	var spawned := _events.size() - count_before
	mobs.clear()
	await _ticks(5)
	_expect("clear", mobs.alive_count() == 0 and _events.size() - count_before == spawned, _events.size() - count_before)

	_finish()


## The spirits' own rules, with a ball that is in no kind of stroke (kind ""):
## what each stroke makes of them is for tests/slag_module.gd.
func _ball_hits(mobs: Object) -> void:
	var balls := ctx.service(&"balls")
	var mods := ctx.service(&"mods")
	if balls == null or mods == null:
		_expect("balls and mods services", false, "missing")
		return
	mods.set_source(5, &"test", {"slag.schade": 0.5})
	await _ticks(1)

	var dief: Dictionary = mobs.info("kaasdief")
	var per_smak := float(mobs.get("damage_per_smak"))
	var pass_cost := float(mobs.get("pass_cost"))
	var toughness := float(dief["toughness"])

	# A ball through a kaasdief: fast enough that its smak beats the toughness.
	var target: int = mobs.spawn("kaasdief", 0, 3.0)
	await _ticks(60)
	var ball := await _shoot_at(mobs, balls, target, 30.0, 5)
	var hit := _last(&"mob.hit")
	var amount := float(hit.get("amount", 0.0))
	# The smak it hit with, and so the ball's mass (it left at 30 m/s).
	var smak := amount / (per_smak * 1.5)
	var mass := smak / 30.0
	_expect("ball hit the striker's spirit", hit.get("id") == target and hit.get("source") == &"bal" and hit.get("by") == 5, hit)
	_expect("ball damage with slag.schade", smak > toughness and mass > 1.0 and mass < 20.0, "smak %.1f, mass %.2f" % [smak, mass])
	var velocity: Vector3 = balls.ball_velocity(ball)
	var after := (smak - toughness * pass_cost) / mass
	_check("went through, slower by the toughness it paid", velocity.length(), after, 2.0)
	_expect("one pass is one hit", _count_hits(target) == 1, _count_hits(target))
	balls.remove_ball(ball)  # still flying: it would hit the next case's spirit
	mobs.clear()

	# A slow ball bounces off: its smak is under the toughness.
	target = mobs.spawn("kaasdief", 0, 3.0)
	await _ticks(60)
	ball = await _shoot_at(mobs, balls, target, 0.6 * toughness / mass, 5)
	velocity = balls.ball_velocity(ball)
	_expect("bounced off", _count_hits(target) == 1 and velocity.dot(_last_shot_dir) < 0.0, "%d hit(s), velocity %s" % [_count_hits(target), velocity])
	balls.remove_ball(ball)
	mobs.clear()

	# Low balls bowl: rolling along the road (centre 0.16 m up), and for the
	# hovering dwaallicht also flying at 0.5 and 1.5 m.
	var low := [["kaasdief", 0.17], ["dwaallicht", 0.17], ["dwaallicht", 0.5], ["dwaallicht", 1.5], ["bullebak", 0.17]]
	for case: Array in low:
		target = mobs.spawn(case[0], 0, 5.0)
		await _ticks(90)
		ball = await _roll_at(mobs, balls, target, case[1], 20.0, 5)
		_expect("a ball at %.2f m hits a %s" % [case[1], case[0]], _count_hits(target) == 1, _count_hits(target))
		balls.remove_ball(ball)
		mobs.clear()
		await _ticks(2)

	# A full drive along a file of kaasdieven ploughs through several.
	var file: Array[int] = []
	for i in 6:
		file.append(mobs.spawn("kaasdief"))
		await _ticks(24)
	await _ticks(10)
	var deaths := _count(&"mob.died")
	await _shoot_along_file(mobs, balls, file, 48.0, 5)
	await _ticks(60)
	var hits := 0
	for id in file:
		hits += 1 if _count_hits(id) > 0 else 0
	print("[geesten] a full drive hit %d of 6 kaasdieven and beat %d" % [hits, _count(&"mob.died") - deaths])
	var expected := _file_hits(smak / 30.0 * 48.0, toughness, pass_cost, 6)
	_expect("a full drive ploughs through several (%d expected)" % expected, hits >= maxi(expected - 1, 2), hits)
	mobs.clear()

	# The same with a ball rolled along the ground into the file.
	file.clear()
	for i in 6:
		file.append(mobs.spawn("kaasdief"))
		await _ticks(24)
	await _ticks(10)
	deaths = _count(&"mob.died")
	await _shoot_along_file(mobs, balls, file, 30.0, 5, 0.17)
	await _ticks(60)
	hits = 0
	for id in file:
		hits += 1 if _count_hits(id) > 0 else 0
	print("[geesten] a rolled ball hit %d of 6 kaasdieven and beat %d" % [hits, _count(&"mob.died") - deaths])
	expected = _file_hits(smak, toughness, pass_cost, 6)
	_expect("a rolled ball bowls its share (%d expected)" % expected, hits >= maxi(expected - 1, 1), hits)
	mobs.clear()
	mods.set_source(5, &"test", {})


var _last_shot_dir := Vector3.ZERO

## How many spirits in a file a ball with this smak should touch: it goes
## through while its smak beats the toughness, paying toughness * pass_cost each
## time, and touches one more that it bounces off.
func _file_hits(smak: float, toughness: float, pass_cost: float, count: int) -> int:
	var hits := 0
	while hits < count:
		hits += 1
		if smak <= toughness:
			break
		smak -= toughness * pass_cost
	return hits

## Tees a ball three metres in front of a spirit, aimed at its middle.
func _shoot_at(mobs: Object, balls: Object, target: int, speed: float, striker: int) -> int:
	var centre: Vector3 = mobs.position_of(target)
	var lead := centre + Vector3.UP * 0.0
	var from := lead + Vector3(3.0, 0.0, 0.0)
	_last_shot_dir = (lead - from).normalized()
	var ball: int = balls.spawn_ball(from, _last_shot_dir * speed + Vector3.UP * 0.6, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": striker, "ball": ball, "kind": "", "power": 1.0})
	await _ticks(20)
	return ball


## A ball at a height, from two metres up the road, coming at the spirit
## head-on along its line. Flies flat: aimed up just enough to hold its height.
## Close, because the dwaallicht darts sideways quickly and would dodge a ball
## aimed where it was a fifth of a second earlier.
func _roll_at(mobs: Object, balls: Object, target: int, height: float, speed: float, striker: int) -> int:
	var pad: Node = ctx.service(&"arena").markers(&"pad")[0]
	var centre: Vector3 = mobs.position_of(target)
	var forward: Vector3 = pad.forward_at(mobs.progress_of(target))
	var from := Vector3(centre.x, height, centre.z) + forward * 2.0
	var lift := 0.0
	if height > 0.3:
		lift = 9.8 * (2.0 / speed) * 0.5
	var ball: int = balls.spawn_ball(from, -forward * speed + Vector3.UP * lift, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": striker, "ball": ball, "kind": "", "power": 0.5})
	await _ticks(30)
	return ball


## A drive from behind the last spirit of the file toward the first. With a
## height it starts that high and rolls or flies flat instead.
func _shoot_along_file(mobs: Object, balls: Object, file: Array[int], speed: float, striker: int, height: float = -1.0) -> void:
	var front: Vector3 = mobs.position_of(file[0])
	var back: Vector3 = mobs.position_of(file[file.size() - 1])
	var direction := (front - back)
	direction.y = 0.0
	direction = direction.normalized()
	var from := back - direction * 3.0
	var lift := Vector3.UP * 1.2
	if height >= 0.0:
		from.y = height
		lift = Vector3.ZERO
	var ball: int = balls.spawn_ball(from, direction * speed + lift, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": striker, "ball": ball, "kind": "", "power": 1.0})


# --- networked -------------------------------------------------------------

func _run_host() -> void:
	var mobs := await _wait_for_mobs()
	if mobs == null:
		return
	var kinds := ["kaasdief", "kaasdief", "dwaallicht", "bullebak"]
	for i in 40:
		mobs.spawn(kinds[i % kinds.size()])
		await _ticks(12)
		if i == 20:
			for id: int in mobs.ids().slice(0, 5):
				mobs.damage(id, 5.0, 1, &"test")
				mobs.push(id, 2.0)
	while _reports.size() < 2:
		await _ticks(6)
	for report: Dictionary in _reports:
		var theirs: Dictionary = report["spirits"]
		var mine: Dictionary = report["mine"]
		var missing := 0
		var far := 0
		var worst := 0.0
		var hp_off := 0
		for id: int in mine:
			if not theirs.has(id):
				missing += 1
				continue
			var gap := (mine[id][0] as Vector3).distance_to(theirs[id][0])
			worst = maxf(worst, gap)
			if gap > 1.5:
				far += 1
			if absf(float(mine[id][1]) - float(theirs[id][1])) > 0.01:
				hp_off += 1
		var extra := theirs.size() - (mine.size() - missing)
		print("[geesten] %s sees %d of %d, %d extra, worst gap %.2f m, %d far, %d hp off" % [
			report["role"], mine.size() - missing, mine.size(), extra, worst, far, hp_off])
		_expect("%s agrees" % report["role"], missing == 0 and extra == 0 and far == 0 and hp_off == 0 and mine.size() > 10, "")
	await _host_impacts(mobs)
	ctx.net.broadcast(&"geestentest:done", {}, false)
	_finish()


## Struck balls dropped on the road among the spirits; every peer must hear
## each impact with the same point, radius, striker and smak.
func _host_impacts(mobs: Object) -> void:
	var balls := ctx.service(&"balls")
	var pad: Node = ctx.service(&"arena").markers(&"pad")[0]
	var ids: Array[int] = mobs.ids()
	for i in 3:
		var at: Vector3 = pad.point_at(mobs.progress_of(ids[i * 3]) + 1.0)
		var ball: int = balls.spawn_ball(at + Vector3.UP * 2.0, Vector3.DOWN * 20.0, "klei")
		ctx.bus.emit(&"stroke.struck", {"peer": 1, "ball": ball, "kind": "boog", "power": 1.0})
		await _ticks(20)
	await _ticks(30)
	var mine := _impacts()
	ctx.net.broadcast(&"geestentest:impacts?", {}, false)
	var waited := 0
	while _impact_reports.size() < 2 and waited < 600:
		await _ticks(6)
		waited += 6
	_expect("the host made three impacts", mine.size() == 3, mine.size())
	_expect("both clients told what they saw", _impact_reports.size() == 2, _impact_reports.size())
	for report: Dictionary in _impact_reports:
		var theirs: Array = report["impacts"]
		var same := theirs.size() == mine.size()
		for index in mini(theirs.size(), mine.size()):
			same = same and (theirs[index][0] as Vector3).is_equal_approx(mine[index][0])
			same = same and is_equal_approx(float(theirs[index][1]), float(mine[index][1])) and theirs[index][2] == mine[index][2]
			same = same and is_equal_approx(float(theirs[index][3]), float(mine[index][3]))
		print("[geesten] %s saw %d impact(s): %s" % [report["role"], theirs.size(), theirs])
		_expect("%s sees the same impacts" % report["role"], same, "")


## [pos, radius, by, smak] of every mob.impact so far.
func _impacts() -> Array:
	var found := []
	for entry in _events:
		if entry["event"] == &"mob.impact":
			found.append([entry["pos"], entry["radius"], entry["by"], entry["smak"]])
	return found


func _run_client() -> void:
	ctx.net.on_event(&"geestentest:done", func(_s: int, _d: Variant) -> void: get_tree().quit(0))
	ctx.net.on_event(&"geestentest:impacts?", func(_s: int, _d: Variant) -> void:
		ctx.net.send_to_host(&"geestentest:impacts", {"role": str(ctx.args.get("geesten")), "impacts": _impacts()}))
	var mobs := await _wait_for_mobs()
	if mobs == null:
		return
	var wait := 6.0 if str(ctx.args.get("geesten")) == "client" else 2.0
	await get_tree().create_timer(wait).timeout
	var seen_hits := _count(&"mob.hit")
	ctx.net.send_to_host(&"geestentest:report", {
		"role": str(ctx.args.get("geesten")), "spirits": _snapshot(mobs), "hits": seen_hits,
	})
	print("[geesten] %s reported %d spirits, saw %d spawns and %d hits" % [
		ctx.args.get("geesten"), mobs.alive_count(), _count(&"mob.spawned"), seen_hits])


## id -> [middle of the body, hp], drawn on clients slightly in the past, so
## the host's is pushed back by the same delay.
func _snapshot(mobs: Object) -> Dictionary:
	var found := {}
	for id: int in mobs.ids():
		found[id] = [mobs.position_of(id), mobs.hp_of(id)]
	return found


## The host's own view is taken when a report arrives, so both describe the same moment.
func _host_on_report(_sender: int, data: Variant) -> void:
	var report: Dictionary = data
	var mobs := ctx.service(&"mobs")
	report["mine"] = _snapshot(mobs) if mobs != null else {}
	_reports.append(report)


# --- helpers ---------------------------------------------------------------

func _wait_for_mobs() -> Object:
	var mobs := ctx.service(&"mobs")
	var arena := ctx.service(&"arena")
	if mobs == null or arena == null:
		_expect("mobs and arena services", false, "missing")
		_finish()
		return null
	var waited := 0
	while arena.markers(&"pad").is_empty() and waited < 600:
		await _ticks(1)
		waited += 1
	await _ticks(2)
	return mobs


func _last(event: StringName) -> Dictionary:
	for index in range(_events.size() - 1, -1, -1):
		if _events[index]["event"] == event:
			return _events[index]
	return {}


func _count(event: StringName) -> int:
	var n := 0
	for entry in _events:
		if entry["event"] == event:
			n += 1
	return n


## Direct ball hits only: a struck ball's impact hurts too (tests/inslag_module.gd).
func _count_hits(id: int) -> int:
	var n := 0
	for entry in _events:
		if entry["event"] == &"mob.hit" and entry.get("id") == id and entry.get("source") == &"bal":
			n += 1
	return n


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[geesten] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("GEESTEN FAIL" if _failed else "GEESTEN PASS")
	get_tree().quit(1 if _failed else 0)
