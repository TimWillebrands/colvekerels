extends "res://core/module.gd"
## Tests the match director (modules/golven) with a stand-in "mobs" service
## whose spirits die or reach the market after a scripted delay:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##       --level=res://tests/kaasmarkt_baan.tscn \
##       --with=schatkist:res://modules/schatkist/schatkist.tscn \
##       --with=golven:res://modules/golven/golven.tscn \
##       --with=test:res://tests/golven_module.gd
##
## Prints GOLVEN PASS or GOLVEN FAIL and exits 0 or 1.
##
##   --golven-real          use the real mobs service (modules/geesten) instead
##                          of the stand-in; spirits are killed through it
##   --golven-net=host|client|late   one side of tests/golven_net.sh

## A mobs service that needs no level: every spirit lives a scripted while,
## then dies or leaks, and the bus hears about it like from the real one.
class StandIn extends Node:
	var ctx: RefCounted
	## kind -> {fate: "die" | "leak", after, steals, reward}
	var fates: Dictionary = {
		"kaasdief": {"fate": "die", "after": 0.4, "steals": 1, "reward": 5},
		"dwaallicht": {"fate": "die", "after": 0.3, "steals": 1, "reward": 4},
		"bullebak": {"fate": "leak", "after": 0.6, "steals": 4, "reward": 30},
	}
	var alive: Dictionary = {}  # id -> {kind, left, hp}
	var spawned := 0
	var clears := 0
	var hp_scales: Array[float] = []
	var _next := 1

	func kinds() -> Array[String]:
		var out: Array[String] = []
		for kind: String in fates:
			out.append(kind)
		return out

	func info(kind: String) -> Dictionary:
		var fate: Dictionary = fates.get(kind, {})
		return {"id": kind, "label": kind, "hp": 10.0, "speed": 1.0,
			"reward": fate.get("reward", 0), "steals": fate.get("steals", 1), "icon": ""}

	func spawn(kind: String, _lane: int = 0, hp_scale: float = 1.0) -> int:
		if not fates.has(kind) or not ctx.net.is_host():
			return -1
		var id := _next
		_next += 1
		spawned += 1
		hp_scales.append(hp_scale)
		alive[id] = {"kind": kind, "left": float(fates[kind]["after"])}
		ctx.bus.emit(&"mob.spawned", {"id": id, "kind": kind, "pos": _where(id)})
		return id

	func ids() -> Array[int]:
		var out: Array[int] = []
		for id: int in alive:
			out.append(id)
		return out

	func alive_count() -> int:
		return alive.size()

	func clear() -> void:
		clears += 1
		alive.clear()

	func _process(delta: float) -> void:
		for id: int in alive.keys():
			if not alive.has(id):
				continue
			var mob: Dictionary = alive[id]
			mob["left"] -= delta
			if mob["left"] > 0.0:
				continue
			alive.erase(id)
			var fate: Dictionary = fates[mob["kind"]]
			if fate["fate"] == "die":
				ctx.bus.emit(&"mob.died", {"id": id, "kind": mob["kind"], "pos": _where(id),
					"by": 0, "source": &"", "reward": fate["reward"]})
			else:
				ctx.bus.emit(&"mob.leaked", {"id": id, "kind": mob["kind"], "pos": Vector3(42, 1, 20),
					"steals": fate["steals"]})

	## Far from the kolvers' start, so nobody picks the coins up by accident.
	func _where(id: int) -> Vector3:
		return Vector3(-40.0 + float(id % 3) * 0.5, 1.0, -30.0)


var _stand_in: StandIn
var _failed := false
var _phases: Array[Dictionary] = []
var _cleared: Array[Dictionary] = []
var _cheese_events: Array[Dictionary] = []
var _resets := 0


func _module_setup() -> void:
	if not ctx.args.has("golven-real"):
		_stand_in = StandIn.new()
		_stand_in.name = "StandIn"
		_stand_in.ctx = ctx
		add_child(_stand_in)
		ctx.provide(&"mobs", _stand_in)
	ctx.bus.on(&"waves.phase", func(data: Dictionary) -> void: _phases.append(data))
	ctx.bus.on(&"waves.cleared", func(data: Dictionary) -> void: _cleared.append(data))
	ctx.bus.on(&"waves.cheese", func(data: Dictionary) -> void: _cheese_events.append(data))
	ctx.bus.on(&"match.reset", func(_data: Dictionary) -> void: _resets += 1)


func _module_start() -> void:
	var mode := str(ctx.args.get("golven-net", ""))
	if mode == "host":
		_net_host()
	elif mode == "client" or mode == "late":
		_net_client(mode)
	elif ctx.args.has("golven-real"):
		_run_real()
	else:
		_run()


# --- solo, stand-in --------------------------------------------------------

func _run() -> void:
	var w := ctx.service(&"waves")
	var purse := ctx.service(&"treasury")
	_expect("waves service", w != null, w)
	if w == null:
		return _finish()
	w.waves = _test_waves()
	w.eb_seconds = 2.0
	w.early_bonus_per_second = 4.0
	await _seconds(0.3)

	_expect("starts waiting", w.phase() == &"wacht", w.phase())
	_expect("wave 1 next", w.wave() == 1 and w.wave_count() == 3, [w.wave(), w.wave_count()])
	_expect("cheeses from the marker", w.cheeses() == 20 and w.cheeses_max() == 20, [w.cheeses(), w.cheeses_max()])
	_expect("marker shows them all", _shown() == 20, _shown())
	_expect("preview", w.preview() == [{"kind": "kaasdief", "count": 3}], w.preview())
	_expect("no clock while waiting", w.seconds_left() == 0.0, w.seconds_left())

	# Without a mobs service the director waits.
	ctx.withdraw(&"mobs")
	w.request_next()
	_expect("idle without mobs", w.phase() == &"wacht", w.phase())
	ctx.provide(&"mobs", _stand_in)

	var coins_before: int = purse.coins() if purse != null else 0
	w.request_next()
	_expect("flood begins", w.phase() == &"vloed" and w.wave() == 1, [w.phase(), w.wave()])
	_expect("preview shows the wave after", w.preview().size() == 2, w.preview())
	await _until(func() -> bool: return w.phase() == &"eb", 5.0)
	_expect("wave 1 beaten", w.phase() == &"eb" and w.wave() == 2, [w.phase(), w.wave()])
	_expect("three spirits sent", _stand_in.spawned == 3, _stand_in.spawned)
	_expect("hp not scaled solo", _stand_in.hp_scales.all(func(v: float) -> bool: return is_equal_approx(v, 1.0)), _stand_in.hp_scales)
	_expect("cleared flawless", _cleared.size() == 1 and _cleared[0] == {"wave": 1, "of": 3, "flawless": true}, _cleared)
	_expect("clock runs", w.seconds_left() > 1.5 and w.seconds_left() <= 2.0, w.seconds_left())
	if purse != null:
		# The bonus for wave 1, and 15 lying in one merged coin swept at half: 8.
		var bonus := int(w.wave_bonus_base) + int(w.wave_bonus_per_wave)
		_expect("wave bonus and sweep paid", purse.coins() - coins_before == bonus + 8, purse.coins() - coins_before)
		_expect("road swept", purse.pickup_count() == 0, purse.pickup_count())

	await _seconds(0.5)
	var before_call: int = purse.coins() if purse != null else 0
	var left: float = w.seconds_left()
	w.request_next()
	_expect("called early", w.phase() == &"vloed" and w.wave() == 2, [w.phase(), w.wave()])
	if purse != null:
		_expect("early bonus", purse.coins() - before_call == roundi(left * 4.0), [purse.coins() - before_call, left])

	await _until(func() -> bool: return w.phase() == &"eb", 5.0)
	_expect("wave 2 beaten", w.phase() == &"eb" and w.wave() == 3, [w.phase(), w.wave()])
	_expect("bullebak took four", w.cheeses() == 16, w.cheeses())
	_expect("marker shows 16", _shown() == 16, _shown())
	_expect("cheese event", _cheese_events.size() == 1 and _cheese_events[0]["left"] == 16
		and _cheese_events[0]["lost"] == 4 and _cheese_events[0]["max"] == 20
		and _cheese_events[0]["pos"] is Vector3, _cheese_events)
	_expect("not flawless", _cleared.size() == 2 and _cleared[1]["flawless"] == false, _cleared)

	# Let the clock run out.
	await _until(func() -> bool: return w.phase() == &"vloed", 3.0)
	_expect("clock sends the flood", w.phase() == &"vloed" and w.wave() == 3, [w.phase(), w.wave()])
	await _until(func() -> bool: return w.phase() == &"gewonnen", 5.0)
	_expect("won", w.phase() == &"gewonnen", w.phase())
	_expect("phase events", _phases.map(func(p: Dictionary) -> String: return str(p["phase"]))
		== ["wacht", "vloed", "eb", "vloed", "eb", "vloed", "gewonnen"], _phases.map(func(p: Dictionary) -> String: return str(p["phase"])))
	w.request_next()
	_expect("next does nothing after winning", w.phase() == &"gewonnen", w.phase())

	w.request_restart()
	_expect("reset announced", _resets == 1, _resets)
	_expect("back to waiting", w.phase() == &"wacht" and w.wave() == 1 and w.cheeses() == 20, [w.phase(), w.wave(), w.cheeses()])
	_expect("marker full again", _shown() == 20, _shown())
	if purse != null:
		_expect("purse reset", purse.coins() == 150, purse.coins())

	# Losing: every thief takes ten.
	_stand_in.fates["kaasdief"] = {"fate": "leak", "after": 0.3, "steals": 10, "reward": 5}
	w.request_restart()
	_expect("no restart while waiting", _resets == 1, _resets)
	w.request_next()
	await _until(func() -> bool: return w.phase() == &"verloren", 5.0)
	_expect("lost", w.phase() == &"verloren" and w.cheeses() == 0, [w.phase(), w.cheeses()])
	_expect("spirits cleared", _stand_in.clears >= 1 and _stand_in.alive_count() == 0, [_stand_in.clears, _stand_in.alive_count()])
	_expect("marker empty", _shown() == 0, _shown())
	w.request_restart()
	_expect("restart after losing", w.phase() == &"wacht" and w.cheeses() == 20 and _resets == 2, [w.phase(), w.cheeses(), _resets])
	_finish()


# --- solo, the real mobs ----------------------------------------------------

func _run_real() -> void:
	var w := ctx.service(&"waves")
	var mobs := ctx.service(&"mobs")
	_expect("real mobs service", mobs != null and mobs.has_method("spawn"), mobs)
	if w == null or mobs == null:
		return _finish()
	_expect("knows the kinds", Array(mobs.kinds()).has("kaasdief"), mobs.kinds())
	w.eb_seconds = 3.0
	w.request_next()
	_expect("flood begins", w.phase() == &"vloed", w.phase())
	await _seconds(2.0)
	_expect("spirits on the road", mobs.alive_count() > 0, mobs.alive_count())
	# Kill everything that comes until the wave is over.
	var elapsed := 0.0
	while w.phase() == &"vloed" and elapsed < 40.0:
		for id: int in mobs.ids():
			mobs.damage(id, 9999.0, 0, &"test")
		await _seconds(0.25)
		elapsed += 0.25
	_expect("wave 1 beaten", w.phase() == &"eb" and w.wave() == 2, [w.phase(), w.wave()])
	_expect("flawless", not _cleared.is_empty() and _cleared[0]["flawless"] == true, _cleared)
	var purse := ctx.service(&"treasury")
	if purse != null:
		_expect("rewards dropped and swept", purse.coins() > 150 + 30, purse.coins())
	_finish()


# --- host + client + late joiner ------------------------------------------

func _net_host() -> void:
	var w := ctx.service(&"waves")
	var purse := ctx.service(&"treasury")
	w.waves = _test_waves()
	w.eb_seconds = 1000.0
	var joined: Array[int] = []
	ctx.net.peer_joined.connect(func(peer: int) -> void: joined.append(peer))
	# The first client begins the match.
	await _until(func() -> bool: return w.phase() == &"vloed", 30.0)
	_expect("a client began it", w.phase() == &"vloed" and not joined.is_empty(), [w.phase(), joined])
	await _until(func() -> bool: return w.phase() == &"eb", 10.0)
	purse.drop(Vector3(-40, 1, -30), 7)
	purse.drop(Vector3(-30, 1, 40), 3)
	purse.drop(Vector3(-30.5, 1, 40), 2)
	await _until(func() -> bool: return joined.size() >= 2, 40.0)
	await _seconds(4.0)
	_report("host")
	_finish()


func _net_client(mode: String) -> void:
	var w := ctx.service(&"waves")
	var purse := ctx.service(&"treasury")
	if mode == "client":
		await _until(func() -> bool: return w.phase() == &"wacht" and _phases.size() > 0, 10.0)
		await _seconds(1.0)
		w.request_next()
	await _until(func() -> bool: return w.phase() == &"eb" and purse.pickup_count() == 2, 20.0)
	await _seconds(1.5)
	_expect("phase event seen", not _phases.is_empty() and _phases[-1]["phase"] == &"eb", _phases)
	_expect("clock runs here", w.seconds_left() > 900.0, w.seconds_left())
	_expect("marker matches", _shown() == w.cheeses(), [_shown(), w.cheeses()])
	if mode == "client":
		_expect("saw the cheese go", not _cheese_events.is_empty(), _cheese_events)
		_expect("saw the wave cleared", not _cleared.is_empty(), _cleared)
	_report(mode)
	_finish()


func _report(who: String) -> void:
	var w := ctx.service(&"waves")
	var purse := ctx.service(&"treasury")
	var lying := 0
	for pickup: Dictionary in purse.pickups():
		lying += int(pickup["amount"])
	print("GNET %s phase=%s wave=%d cheeses=%d/%d coins=%d pickups=%d worth=%d" % [
		who, w.phase(), w.wave(), w.cheeses(), w.cheeses_max(), purse.coins(), purse.pickup_count(), lying])


# --- helpers ---------------------------------------------------------------

func _test_waves() -> Array[Golf]:
	var out: Array[Golf] = []
	out.append(_golf([["kaasdief", 3, 0.2, 0.0]]))
	out.append(_golf([["kaasdief", 2, 0.2, 0.0], ["bullebak", 1, 1.0, 0.3]]))
	out.append(_golf([["dwaallicht", 2, 0.2, 0.0]]))
	if str(ctx.args.get("golven-net", "")) == "host":
		out[0] = _golf([["kaasdief", 3, 0.2, 0.0], ["bullebak", 1, 1.0, 0.0]])
	return out


func _golf(groups: Array) -> Golf:
	var golf := Golf.new()
	golf.label = "Proef"
	for spec: Array in groups:
		var group := GolfGroep.new()
		group.kind = spec[0]
		group.count = spec[1]
		group.interval = spec[2]
		group.delay = spec[3]
		golf.groups.append(group)
	return golf


func _shown() -> int:
	var arena := ctx.service(&"arena")
	var markers: Array = arena.markers(&"kaasmarkt")
	if markers.is_empty():
		return -1
	var count := 0
	for cheese in (markers[0] as Node).get_node("Kazen").get_children():
		if (cheese as Node3D).visible:
			count += 1
	return count


func _until(condition: Callable, timeout: float) -> void:
	var elapsed := 0.0
	while not condition.call() and elapsed < timeout:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()


func _seconds(count: float) -> void:
	await get_tree().create_timer(count).timeout


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[golven] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("GOLVEN FAIL" if _failed else "GOLVEN PASS")
	get_tree().quit(1 if _failed else 0)
