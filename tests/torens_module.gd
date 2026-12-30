extends "res://core/module.gd"
## Checks the towers module on the frozen test level:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn --level=res://tests/oefenbaan.tscn \
##       --with=torens:res://modules/torens/torens.tscn --with=test:res://tests/torens_module.gd
##
## Uses a stand-in "mobs" (tests/torens_nep_geesten.gd) unless --torens-echt
## is given, then the real spirits module must be added with --with, and only
## the firing check runs against it. Stand-in "treasury" and "progress" come
## and go during the run. Prints TORENS PASS or TORENS FAIL and exits 0 or 1.
##
## Network (tests/torens_net.slarp): --torens-net=host|client|late. The host
## and a client each build a tower; every peer reports the towers it sees
## and the host compares them.

const Clock = preload("res://core/clock.gd")
const NepGeesten = preload("res://tests/torens_nep_geesten.gd")

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := -0.3

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


class NepSchatkist extends RefCounted:
	var purse := 1000
	var spent: Array[int] = []
	var added: Array[int] = []

	func coins() -> int:
		return purse

	func spend(amount: int) -> bool:
		if amount > purse:
			return false
		purse -= amount
		spent.append(amount)
		return true

	func add(amount: int, _reason: StringName = &"", _pos: Variant = null) -> void:
		purse += amount
		added.append(amount)


class NepAanwas extends RefCounted:
	var open := false

	func unlocked(_id: String) -> bool:
		return open


var _mobs: NepGeesten
var _failed := false
var _built: Array[int] = []
var _ready_ids: Array[int] = []
var _ready_at: Dictionary = {}
var _built_at: Dictionary = {}
var _fired: Dictionary = {}  # kind -> count
var _denied: Array[String] = []
var _modes: Array[String] = []
var _reports: Array = []
var _expected_reports := 2


func _module_setup() -> void:
	ctx.bus.on(&"tower.built", func(data: Dictionary) -> void:
		_built.append(int(data["id"]))
		_built_at[int(data["id"])] = Clock.now())
	ctx.bus.on(&"tower.ready", func(data: Dictionary) -> void:
		_ready_ids.append(int(data["id"]))
		_ready_at[int(data["id"])] = Clock.now())
	ctx.bus.on(&"tower.fired", func(data: Dictionary) -> void:
		_fired[str(data["kind"])] = int(_fired.get(str(data["kind"]), 0)) + 1)
	ctx.bus.on(&"tower.denied", func(data: Dictionary) -> void:
		_denied.append(str(data["reason"])))
	ctx.bus.on(&"towers.mode", func(data: Dictionary) -> void:
		_modes.append(str(data["kind"])))
	ctx.net.on_event(&"torens_test:report", _host_on_report)
	ctx.net.on_event(&"torens_test:done", func(_sender: int, data: Variant) -> void:
		print("[torens] host says: %s" % data)
		get_tree().quit(0 if str(data) == "PASS" else 1))


func _module_start() -> void:
	var mode := str(ctx.args.get("torens-net", ""))
	if mode == "":
		_run_solo()
	elif mode == "host":
		_run_net_host()
	else:
		_run_net_client(mode)


func _physics_process(delta: float) -> void:
	if _mobs != null:
		_mobs.tick(delta)


# --- solo ----------------------------------------------------------------------

func _run_solo() -> void:
	var towers := ctx.service(&"towers")
	var kolvers := ctx.service(&"kolvers")
	var arena := ctx.service(&"arena")
	var mods := ctx.service(&"mods")
	if towers == null or kolvers == null or arena == null or mods == null:
		_finish("a service is missing")
		return
	kolvers.set_local_brain(StillBrain.new())
	while kolvers.local_kolver() == null or arena.markers(&"pad").is_empty():
		await get_tree().physics_frame
	var pad: Node = arena.markers(&"pad")[0]
	var real := ctx.args.has("torens-echt")
	if not real:
		_mobs = NepGeesten.new(pad)
		ctx.provide(&"mobs", _mobs)
	await _ticks(10)
	var me := ctx.net.local_id()

	# The kinds, in key order, with the contract's first numbers.
	var kinds: Array = towers.kinds()
	_expect("the kinds in key order", kinds.size() == 11 and kinds[0]["id"] == "pijltoren"
		and kinds[1]["id"] == "windmolen" and kinds[2]["id"] == "ijspegeltoren", kinds.map(func(k: Dictionary) -> String: return k["id"]))
	# What a pijltoren costs is its scene's to say; the test follows it.
	var base := int(kinds[0]["base_cost"])
	_expect("pijltoren has its price and reaches 11", base > 0 and kinds[0]["cost"] == base and is_equal_approx(kinds[0]["range"], 11.0), kinds[0])

	if real:
		await _real_firing(towers, kolvers, pad)
		_finish("")
		return

	# Placement.
	var open := _open_spot(pad, towers, kolvers)
	_expect("found open ground", open != Vector3.INF, open)
	_stand(kolvers, open + Vector3(5, 0, 0))
	await _ticks(5)
	_reason(towers, "open ground", "pijltoren", open, "")
	var on_road: Vector3 = pad.point_at(pad.length() * 0.5)
	_stand(kolvers, on_road + Vector3(4, 0, 0))
	await _ticks(5)
	_reason(towers, "on the road", "pijltoren", on_road, "Niet op de weg")
	var verbod: Node3D = arena.markers(&"bouwverbod")[0]
	var in_verbod := _spot_in_verbod(verbod, pad)
	_stand(kolvers, in_verbod + Vector3(0, 0, 3))
	await _ticks(5)
	_reason(towers, "in the no-build circle", "pijltoren", in_verbod, "Hier mag niet gebouwd worden")
	_stand(kolvers, Vector3(-5, 0, 13))
	await _ticks(5)
	_reason(towers, "in the shed", "pijltoren", Vector3(-5, 0, 5), "Daar staat iets in de weg")
	_reason(towers, "on the shed's roof", "pijltoren", Vector3(-5, 4, 5), "Niet op een dak")
	_reason(towers, "against the shed", "pijltoren", Vector3(-1.6, 0, 5), "Daar staat iets in de weg")
	_stand(kolvers, open + Vector3(5, 0, 0))
	await _ticks(5)
	_reason(towers, "too far away", "pijltoren", open + Vector3(-25, 0, 0), "Te ver weg")
	_reason(towers, "on the builder", "pijltoren", open + Vector3(5, 0, 0), "Er staat iemand in de weg")

	# Purse, without and with a treasury.
	var purse := NepSchatkist.new()
	purse.purse = 20
	ctx.provide(&"treasury", purse)
	_reason(towers, "purse short", "pijltoren", open, "Te weinig duiten")
	purse.purse = 1000

	# Locked kinds.
	var progress := NepAanwas.new()
	ctx.provide(&"progress", progress)
	_reason(towers, "windmolen locked", "windmolen", open, "Nog op slot")
	_reason(towers, "pijltoren never locked", "pijltoren", open, "")
	_expect("kinds() says locked", not towers.kinds()[1]["unlocked"] and towers.kinds()[0]["unlocked"], towers.kinds()[1]["unlocked"])
	towers.select("windmolen")
	_expect("selecting a locked kind is refused", towers.selected() == "" and _denied.has("Nog op slot"), _denied)
	progress.open = true
	_reason(towers, "windmolen unlocked", "windmolen", open, "")
	ctx.withdraw(&"progress")

	# Discount and build time.
	mods.set_source(me, &"test", {"bouw.korting": 0.3, "bouw.tempo": 1.0})
	var discounted := roundi(base * 0.7)
	_expect("bouw.korting lowers the cost", towers.kinds()[0]["cost"] == discounted and towers.kinds()[0]["base_cost"] == base, towers.kinds()[0]["cost"])
	var first := await _build(towers, kolvers, "pijltoren", open)
	_expect("building spends the discounted cost", purse.spent == [discounted], purse.spent)
	_reason(towers, "on another tower", "pijltoren", open + Vector3(1.5, 0, 0.5), "Te dicht bij een andere toren")
	var waited := await _until_ready(first, 10.0)
	_expect("bouw.tempo halves the scaffold", absf(waited - 2.0) < 0.35, "%.2f s" % waited)
	mods.set_source(me, &"test", {})
	_denied.clear()
	_stand(kolvers, open + Vector3(towers.sell_reach + 1.0, 0, 0))
	await _ticks(2)
	towers.request_sell(first)
	await _ticks(3)
	_expect("nobody sells a tower from afar", _denied == ["Te ver weg"] and towers.count() == 1 and purse.added.is_empty(), _denied)
	_stand(kolvers, open + Vector3(4, 0, 0))
	await _ticks(2)
	towers.request_sell(first)
	await _ticks(3)
	_expect("selling refunds 70 % of what was paid", purse.added == [roundi(discounted * 0.7)] and towers.count() == 0, purse.added)
	ctx.withdraw(&"treasury")
	var second := await _build(towers, kolvers, "pijltoren", open)
	var plain := await _until_ready(second, 10.0)
	_expect("plain scaffold takes 4 s", absf(plain - 4.0) < 0.35, "%.2f s" % plain)
	_expect("built and ready events", _built.has(second) and _ready_ids.has(second), [_built, _ready_ids])
	towers.request_sell(second)
	await _ticks(3)

	# Damage per second against spirits that stand still.
	var dps := await _measure_dps(towers, kolvers, pad, {})
	_check("pijltoren dps", dps["pijltoren"], 10.0, 1.5)
	_check("ijspegeltoren dps", dps["ijspegeltoren"], 18.0, 2.7)
	_expect("ijspegeltoren out-damages the pijltoren", dps["ijspegeltoren"] > dps["pijltoren"] * 1.4, dps)
	var chill: Dictionary = _mobs.slow_log[0] if not _mobs.slow_log.is_empty() else {}
	_expect("an icicle chills to 60 % for 2 s", not chill.is_empty() and is_equal_approx(chill["factor"], 0.6) and is_equal_approx(chill["seconds"], 2.0), chill)
	var by_ok := true
	for entry in _mobs.damage_log:
		by_ok = by_ok and int(entry["by"]) == me
	_expect("damage is dealt by the builder", by_ok and not _mobs.damage_log.is_empty(), _mobs.damage_log.size())
	_expect("shots announced with tower.fired", int(_fired.get("pijltoren", 0)) > 5 and int(_fired.get("ijspegeltoren", 0)) > 1, _fired)

	mods.set_source(0, &"test", {"toren.schade": 0.5, "toren.ijspegeltoren.kracht": 0.5})
	var boosted := await _measure_dps(towers, kolvers, pad, {})
	_check("toren.schade +50 % on the pijltoren", boosted["pijltoren"], 15.0, 2.2)
	var deeper: float = _mobs.slow_log[-1]["factor"] if not _mobs.slow_log.is_empty() else 1.0
	_check("toren.ijspegeltoren.kracht deepens the chill", deeper, 0.4, 0.01)
	mods.set_source(0, &"test", {"toren.tempo": 1.0})
	var faster := await _measure_dps(towers, kolvers, pad, {})
	_check("toren.tempo +100 % doubles the pijltoren", faster["pijltoren"], 20.0, 3.0)
	mods.set_source(0, &"test", {})

	# The windmill pushes walking spirits back.
	var mill: Node = (load("res://modules/torens/windmolen.tscn") as PackedScene).instantiate()
	var push: float = mill.push_metres
	mill.free()
	await _windmill(towers, kolvers, pad, push)
	mods.set_source(0, &"test", {"toren.windmolen.kracht": 1.0})
	await _windmill(towers, kolvers, pad, push * 2.0)
	mods.set_source(0, &"test", {})

	# An icicle bursts over whoever stands beside the one it hits.
	await _splash(towers, kolvers, pad)

	# Build mode, from code.
	towers.select("ijspegeltoren")
	_expect("select enters build mode", towers.selected() == "ijspegeltoren" and _modes.back() == "ijspegeltoren", _modes)
	towers.select("")
	_expect("select('') leaves it", towers.selected() == "" and _modes.back() == "", _modes)

	# Reset.
	await _build(towers, kolvers, "pijltoren", open)
	await _build(towers, kolvers, "windmolen", open + Vector3(0, 0, 4))
	_expect("two towers stand", towers.count() == 2, towers.count())
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)
	_expect("match.reset removes every tower", towers.count() == 0, towers.count())
	_finish("")


func _real_firing(towers: Object, kolvers: Object, pad: Node) -> void:
	var mobs := ctx.service(&"mobs")
	if mobs == null:
		_expect("a real mobs service", false, null)
		return
	var spot := _beside_road(pad, towers, kolvers, pad.length() * 0.3, "ijspegeltoren", 3.5)
	var spot2 := _beside_road(pad, towers, kolvers, pad.length() * 0.3 + 6.0, "pijltoren", 3.5)
	_stand(kolvers, spot + (spot2 - spot) * 0.5 + Vector3(0, 0, 0))
	await _ticks(3)
	await _build(towers, kolvers, "ijspegeltoren", spot)
	await _build(towers, kolvers, "pijltoren", spot2)
	for index in 8:
		mobs.spawn(mobs.kinds()[0])
		await _seconds(0.5)
	await _seconds(30.0)
	_expect("towers fired at real spirits", int(_fired.get("pijltoren", 0)) > 0, _fired)


## Builds three towers beside stationary spirits and measures damage per second.
func _measure_dps(towers: Object, kolvers: Object, pad: Node, _extra: Dictionary) -> Dictionary:
	_mobs.clear()
	var result := {}
	for kind: String in ["pijltoren", "ijspegeltoren"]:
		var d: float = pad.length() * (0.35 if kind == "pijltoren" else 0.7)
		var spot := _beside_road(pad, towers, kolvers, d, kind, 3.0)
		var tower := await _build(towers, kolvers, kind, spot)
		await _until_ready(tower, 10.0)
		var target := _mobs.add(pad.nearest_offset(spot), 1.0e9, 0.0)
		# From the first hit to the last one in a window: damage after the
		# first hit over the time between them.
		var from := _mobs.damage_log.size()
		await _seconds(12.0)
		var hits: Array[Dictionary] = []
		for index in range(from, _mobs.damage_log.size()):
			if String(_mobs.damage_log[index]["source"]) == "toren." + kind:
				hits.append(_mobs.damage_log[index])
		var dps := 0.0
		if hits.size() >= 2:
			var sum := 0.0
			for index in range(1, hits.size()):
				sum += float(hits[index]["amount"])
			var span := float(int(hits[-1]["frame"]) - int(hits[0]["frame"])) / Engine.physics_ticks_per_second
			dps = sum / maxf(span, 0.01)
		result[kind] = dps
		_mobs.spirits.erase(target)
		towers.request_sell(tower)
		await _ticks(3)
	print("[torens] dps %s" % result)
	return result


## Three spirits that stand still by an ijspegeltoren: the one in front is
## hit, the one right behind it takes the scene's splash share, the one well
## outside the burst takes nothing.
func _splash(towers: Object, kolvers: Object, pad: Node) -> void:
	_mobs.clear()
	var proto: Node = (load("res://modules/torens/ijspegeltoren.tscn") as PackedScene).instantiate()
	var radius: float = proto.splash_radius
	var share: float = proto.splash_share
	proto.free()
	var spot := _beside_road(pad, towers, kolvers, pad.length() * 0.7, "ijspegeltoren", 3.0)
	var tower := await _build(towers, kolvers, "ijspegeltoren", spot)
	await _until_ready(tower, 10.0)
	var at: float = pad.nearest_offset(spot)
	var front := _mobs.add(at, 1.0e9, 0.0)
	var beside := _mobs.add(at - maxf(radius * 0.5, 0.3), 1.0e9, 0.0)
	var far := _mobs.add(at - radius - 3.0, 1.0e9, 0.0)
	var from := _mobs.damage_log.size()
	await _seconds(7.0)
	var took := {front: 0.0, beside: 0.0, far: 0.0}
	for index in range(from, _mobs.damage_log.size()):
		var entry: Dictionary = _mobs.damage_log[index]
		if took.has(entry["id"]):
			took[entry["id"]] += float(entry["amount"])
	_expect("the icicle hits the first spirit", took[front] > 0.0, took)
	if radius > 0.0:
		_check("the spirit beside it takes the splash share", took[beside] / maxf(took[front], 0.001), share, 0.02)
	else:
		_expect("no splash without a radius", took[beside] == 0.0, took)
	_expect("a spirit outside the burst takes nothing", took[far] == 0.0, took)
	_mobs.clear()
	towers.request_sell(tower)
	await _ticks(3)


func _windmill(towers: Object, kolvers: Object, pad: Node, metres: float) -> void:
	_mobs.clear()
	_mobs.push_log.clear()
	var d: float = pad.length() * 0.5
	var spot := _beside_road(pad, towers, kolvers, d, "windmolen", 2.5)
	var tower := await _build(towers, kolvers, "windmolen", spot)
	await _until_ready(tower, 10.0)
	var walker := _mobs.add(pad.nearest_offset(spot) - 7.0, 1.0e9, 2.6)
	var before := 0.0
	var pushed := false
	for tick in 60 * 8:
		before = _mobs.progress_of(walker)
		await get_tree().physics_frame
		if not _mobs.push_log.is_empty():
			pushed = true
			break
	var after := _mobs.progress_of(walker)
	_expect("windmolen pushes back %.1f m" % metres, pushed and is_equal_approx(float(_mobs.push_log[0]["metres"]), metres)
		and before - after > metres - 0.5, "%s, %.1f -> %.1f" % [_mobs.push_log, before, after])
	_expect("windmolen gust is announced", int(_fired.get("windmolen", 0)) > 0, _fired)
	var gust_hp := 1.0e9 - _mobs.hp_of(walker)
	_check("windmolen gust deals 2", gust_hp, 2.0, 0.01)
	_mobs.spirits.erase(walker)
	towers.request_sell(tower)
	await _ticks(3)


## A spot beside the road at distance d where `kind` may stand; the local
## kolver is put next to it.
func _beside_road(pad: Node, towers: Object, kolvers: Object, d: float, kind: String, gap: float) -> Vector3:
	for attempt in 40:
		var along: float = d + float(attempt / 2) * 3.0
		var side: Vector3 = pad.side_at(along) * (1.0 if attempt % 2 == 0 else -1.0)
		var spot: Vector3 = pad.point_at(along) + side * (pad.width * 0.5 + gap)
		spot.y = 0.0
		_stand(kolvers, spot + side * 4.0)
		var verdict: Dictionary = towers.can_place(kind, spot)
		if verdict["ok"]:
			return spot
	push_error("[torens] no spot beside the road at %.0f" % d)
	return pad.point_at(d)


func _open_spot(pad: Node, towers: Object, kolvers: Object) -> Vector3:
	for x in range(10, 50, 4):
		for z in range(-50, 0, 4):
			var spot := Vector3(x, 0, z)
			if pad.distance_to(spot) < 8.0:
				continue
			_stand(kolvers, spot + Vector3(5, 0, 0))
			if towers.can_place("pijltoren", spot)["ok"] and towers.can_place("windmolen", spot + Vector3(0, 0, 4))["ok"]:
				return spot
	return Vector3.INF


func _spot_in_verbod(verbod: Node3D, pad: Node) -> Vector3:
	var radius := float(verbod.get("radius"))
	for step in 16:
		var angle := TAU * step / 16.0
		var spot := verbod.global_position + Vector3(sin(angle), 0, cos(angle)) * radius * 0.6
		if pad.distance_to(spot) > pad.width * 0.5 + 2.0:
			return spot
	return verbod.global_position


func _stand(kolvers: Object, at: Vector3) -> void:
	var me: Node = kolvers.local_kolver()
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, Vector3(at.x, 0.1, at.z)))


func _build(towers: Object, kolvers: Object, kind: String, at: Vector3) -> int:
	_stand(kolvers, at + Vector3(4, 0, 0))
	await _ticks(2)
	var verdict: Dictionary = towers.can_place(kind, at)
	if not verdict["ok"]:
		_stand(kolvers, at + Vector3(-4, 0, 0))
		await _ticks(2)
	var before := _built.size()
	towers.request_build(kind, at, 0.0)
	await _ticks(2)
	if _built.size() == before:
		_expect("build %s at %s" % [kind, at], false, towers.can_place(kind, at))
		return -1
	return _built.back()


func _until_ready(id: int, limit: float) -> float:
	var start: float = _built_at.get(id, Clock.now())
	var waited := 0.0
	while not _ready_ids.has(id) and waited < limit:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	return float(_ready_at.get(id, Clock.now())) - start


func _reason(towers: Object, what: String, kind: String, at: Vector3, wanted: String) -> void:
	var verdict: Dictionary = towers.can_place(kind, at)
	var good: bool = (wanted == "" and verdict["ok"]) or (wanted != "" and not verdict["ok"] and verdict["reason"] == wanted)
	_expect("placement %s" % what, good, verdict)


# --- network -------------------------------------------------------------------

func _run_net_host() -> void:
	_expected_reports = int(str(ctx.args.get("torens-reports", 2)))
	var towers := ctx.service(&"towers")
	var kolvers := ctx.service(&"kolvers")
	var arena := ctx.service(&"arena")
	kolvers.set_local_brain(StillBrain.new())
	while kolvers.local_kolver() == null or arena.markers(&"pad").is_empty():
		await get_tree().physics_frame
	var pad: Node = arena.markers(&"pad")[0]
	_mobs = NepGeesten.new(pad)
	ctx.provide(&"mobs", _mobs)
	await _ticks(10)
	var spot := _beside_road(pad, towers, kolvers, pad.length() * 0.85, "pijltoren", 3.0)
	await _build(towers, kolvers, "pijltoren", spot)
	_stand(kolvers, Vector3(26, 0, -8))
	print("[torens] host waits for %d report(s)" % _expected_reports)
	# Spirits keep walking past it, so it keeps shooting.
	var index := 0
	while true:
		if index % 60 == 0:
			_mobs.add(pad.nearest_offset(spot) - 14.0, 1.0e6, 2.6)
		await get_tree().physics_frame
		index += 1


func _host_on_report(sender: int, data: Variant) -> void:
	var mine := _describe()
	var theirs: Dictionary = data
	var same: bool = theirs["towers"] == mine
	print("[torens] report from %d: %s, fired %s; host sees %s" % [sender, theirs["towers"], theirs["fired"], mine])
	_expect("peer %d sees the same towers" % sender, same and mine.size() == 2, theirs["towers"])
	_expect("peer %d sees shots" % sender, int(theirs["fired"]) > 0, theirs["fired"])
	_reports.append(sender)
	if _reports.size() < _expected_reports:
		ctx.net.send_to(sender, &"torens_test:done", "PASS" if not _failed else "FAIL")
		return
	ctx.net.send_to(sender, &"torens_test:done", "PASS" if not _failed else "FAIL")
	await _seconds(0.5)
	_finish("")


func _run_net_client(mode: String) -> void:
	var towers := ctx.service(&"towers")
	var kolvers := ctx.service(&"kolvers")
	var arena := ctx.service(&"arena")
	kolvers.set_local_brain(StillBrain.new())
	var waited := 0
	while (kolvers.local_kolver() == null or arena.markers(&"pad").is_empty()) and waited < 600:
		await get_tree().physics_frame
		waited += 1
	await _seconds(0.5)
	var pad: Node = arena.markers(&"pad")[0]
	if mode == "client":
		var spot := _beside_road(pad, towers, kolvers, pad.length() * 0.85 - 12.0, "pijltoren", 3.0)
		await _seconds(0.5)
		var before: int = towers.count()
		print("[torens] client builds at %s: %s" % [spot, towers.can_place("pijltoren", spot)])
		towers.request_build("pijltoren", spot, 0.0)
		waited = 0
		while towers.count() == before and waited < 300:
			await get_tree().physics_frame
			waited += 1
	# Wait until both towers stand and are finished.
	waited = 0
	while waited < 900:
		var all_ready: bool = towers.count() >= 2
		for id: int in towers.ids():
			all_ready = all_ready and bool(towers.info(id)["ready"])
		if all_ready:
			break
		await get_tree().physics_frame
		waited += 1
	await _seconds(2.5)
	var total := 0
	for kind: String in _fired:
		total += int(_fired[kind])
	print("[torens] %s sees %s, fired %d, denied %s" % [mode, _describe(), total, _denied])
	ctx.net.send_to_host(&"torens_test:report", {"towers": _describe(), "fired": total})


## Every tower as text: kind, where (to 0.1 m), finished or not.
func _describe() -> Array:
	var towers := ctx.service(&"towers")
	var out: Array = []
	for id: int in towers.ids():
		var data: Dictionary = towers.info(id)
		var at: Vector3 = data["pos"]
		out.append("%d:%s@%.1f,%.1f:%s" % [id, data["kind"], at.x, at.z, "ready" if data["ready"] else "scaffold"])
	out.sort()
	return out


# --- helpers -------------------------------------------------------------------

func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _seconds(seconds: float) -> void:
	await _ticks(int(round(seconds * Engine.physics_ticks_per_second)))


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[torens] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(why: String) -> void:
	if why != "":
		_failed = true
		print("[torens] %s" % why)
	print("TORENS FAIL" if _failed else "TORENS PASS")
	get_tree().quit(1 if _failed else 0)
