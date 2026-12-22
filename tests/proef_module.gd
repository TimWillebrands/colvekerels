extends "res://core/module.gd"
## Checks the test range: the proefbaan ruleset on its own level, through
## services and the bus only.
##
##   godot --headless --path . -- --solo --ruleset=proefbaan --with=test:res://tests/proef_module.gd
##
## The dummies stand at their posts and stay there, a knock moves one and it
## walks back, a beaten one comes back, the boards count what hits them, the
## sources send spirits only while they run, clearing the ground starts it all
## again, the level's own build pieces stand, and the ruleset has no waves, a
## deep purse and nothing locked.
##
## Prints PROEF PASS or PROEF FAIL and exits 0 or 1.

var _failed := false
var _events: Array[Dictionary] = []


func _module_setup() -> void:
	for event: StringName in [&"mob.died", &"mob.leaked", &"structure.built", &"range.sources", &"range.cleared"]:
		ctx.bus.on(event, _record.bind(event))


func _record(data: Dictionary, event: StringName) -> void:
	var copy := data.duplicate()
	copy["event"] = event
	_events.append(copy)


func _module_start() -> void:
	_run()


func _run() -> void:
	await _ticks(20)
	var keeper := ctx.service(&"range")
	var mobs := ctx.service(&"mobs")
	var arena := ctx.service(&"arena")
	if keeper == null or mobs == null or arena == null:
		_expect("the ruleset has a range, spirits and an arena", false, ctx.service_names())
		_finish()
		return

	# The ruleset: every system, no match.
	_expect("no wave director", ctx.service(&"waves") == null, ctx.service_names())
	for wanted: StringName in [&"kolvers", &"balls", &"pins", &"stroke", &"blast", &"mods", &"classes", &"progress",
			&"treasury", &"towers", &"structures", &"buildmenu"]:
		_expect("service %s" % wanted, ctx.service(wanted) != null, "")
	var me := ctx.net.local_id()
	_expect("a deep purse", int(ctx.service(&"treasury").coins()) >= 100000, ctx.service(&"treasury").coins())
	_expect("points to spare", int(ctx.service(&"progress").points(me)) >= 30 and int(ctx.service(&"progress").team_points()) >= 30,
		[ctx.service(&"progress").points(me), ctx.service(&"progress").team_points()])
	_expect("a class from the start", str(ctx.service(&"classes").class_of(me)) != "", ctx.service(&"classes").class_of(me))
	var locked: Array[String] = []
	for source: StringName in [&"towers", &"structures"]:
		for kind: Dictionary in ctx.service(source).kinds():
			if not bool(kind["unlocked"]):
				locked.append(str(kind["id"]))
	_expect("nothing is locked", locked.is_empty(), locked)
	_expect("pins stand", int(ctx.service(&"pins").pin_count()) == 30, ctx.service(&"pins").pin_count())

	# The dummies stand at their posts.
	var markers: Array = arena.markers(&"oefenpop")
	var posts: Array[Dictionary] = keeper.posts()
	_expect("a post for every Oefenpop", posts.size() == markers.size() and posts.size() == 10, [posts.size(), markers.size()])
	var empty := 0
	var off := 0.0
	for post in posts:
		if int(post["mob"]) < 0:
			empty += 1
			continue
		var at: Vector3 = mobs.position_of(int(post["mob"]))
		var want: Vector3 = post["pos"]
		off = maxf(off, Vector2(at.x - want.x, at.z - want.z).length())
	_expect("every post has its spirit", empty == 0 and int(mobs.alive_count()) == posts.size(), [empty, mobs.alive_count()])
	_check("each stands on its post", off, 0.0, 0.05)
	var tough := _post(keeper, "TaaieKaasdief")
	var plain := _post(keeper, "Kaasdief")
	var info: Dictionary = mobs.info("kaasdief")
	_check("hp_scale makes a tough one", float(tough["max_hp"]), float(info["hp"]) * 50.0, 0.01)
	var before: float = mobs.progress_of(int(plain["mob"]))
	await _ticks(180)
	_check("it does not walk", float(mobs.progress_of(int(plain["mob"]))), before, 0.01)
	_expect("none left its road", _count(&"mob.leaked") == 0, _count(&"mob.leaked"))

	# The board counts what hits it.
	mobs.damage(int(tough["mob"]), 40.0, me, &"toren.proef")
	mobs.damage(int(tough["mob"]), 12.5, me, &"toren.proef")
	tough = _post(keeper, "TaaieKaasdief")
	_check("the last hit", float(tough["last"]), 12.5, 0.01)
	_check("the hardest hit", float(tough["peak"]), 40.0, 0.01)
	_check("the total", float(tough["total"]), 52.5, 0.01)
	_expect("the hits", int(tough["hits"]) == 2, tough["hits"])
	_check("damage per second over the window", float(tough["dps"]), 52.5 / float(keeper.get("dps_window")), 0.01)
	_check("its health", float(tough["hp"]), float(tough["max_hp"]) - 52.5, 0.01)

	# A push moves it in full; it rests and walks back.
	var pushed := int(plain["mob"])
	mobs.push(pushed, 3.0, me)
	await _ticks(45)
	_check("a push moves a dummy in full", before - float(mobs.progress_of(pushed)), 3.0, 0.3)
	await _ticks(int((float(mobs.get("post_rest_seconds")) + 3.0 / float(info["speed"]) + 1.0) * 60.0))
	_check("it walks back to its post", float(mobs.progress_of(pushed)), before, 0.02)

	# Beaten, a fresh one comes back.
	mobs.damage(pushed, 100000.0, me, &"toren.proef")
	_expect("a beaten dummy leaves its post empty", int(_post(keeper, "Kaasdief")["mob"]) == -1, _post(keeper, "Kaasdief")["mob"])
	var wait := float((arena.markers(&"oefenpop")[int(plain["index"])] as Node).get("respawn_seconds"))
	await _ticks(int(wait * 60.0) - 30)
	_expect("not before respawn_seconds", int(_post(keeper, "Kaasdief")["mob"]) == -1, _post(keeper, "Kaasdief")["mob"])
	await _ticks(60)
	var fresh := _post(keeper, "Kaasdief")
	_expect("a fresh one stands there", int(fresh["mob"]) >= 0 and int(fresh["mob"]) != pushed, fresh["mob"])
	_check("at full health", float(fresh["hp"]), float(info["hp"]), 0.01)

	# The sources send spirits only while they run.
	var sources: Array[Dictionary] = keeper.sources()
	_expect("three sources on lane 1, off", sources.size() == 3 and not bool(keeper.sources_running())
		and sources.all(func(source: Dictionary) -> bool: return int(source["lane"]) == 1 and not bool(source["on"])), sources)
	_expect("nothing walks while they are off", int(mobs.alive_count()) == posts.size(), mobs.alive_count())
	keeper.request_sources(true)
	await _ticks(150)
	var walking := int(mobs.alive_count()) - posts.size()
	_expect("spirits come while they run", bool(keeper.sources_running()) and walking >= 4, walking)
	_expect("range.sources", _last(&"range.sources").get("on") == true, _last(&"range.sources"))
	var on_lane := 0
	for id: int in mobs.ids():
		var at: Vector3 = mobs.position_of(id)
		if absf(at.x - 64.0) < 2.5 and at.z > -57.0 and at.z < -30.0:
			on_lane += 1
	_expect("they walk the tower lane", on_lane == walking, [on_lane, walking])
	keeper.request_sources(false)
	await _ticks(5)
	var stopped := int(mobs.alive_count())
	await _ticks(200)
	_expect("none come once they are off", int(mobs.alive_count()) == stopped and not bool(keeper.sources_running()), [mobs.alive_count(), stopped])

	# Clearing the ground starts it again.
	keeper.request_clear()
	await _ticks(5)
	_expect("cleared: only fresh dummies", int(mobs.alive_count()) == posts.size(), mobs.alive_count())
	_expect("cleared: the boards start again", float(_post(keeper, "TaaieKaasdief")["total"]) == 0.0, _post(keeper, "TaaieKaasdief")["total"])
	_check("cleared: at full health", float(_post(keeper, "TaaieKaasdief")["hp"]), float(tough["max_hp"]), 0.01)
	_expect("range.cleared", _count(&"range.cleared") == 1, _count(&"range.cleared"))

	# The level's own build pieces.
	var structures := ctx.service(&"structures")
	var asked: Array = arena.markers(&"bouwwerk")
	_expect("a piece for every Bouwwerk", int(structures.count()) == asked.size() and asked.size() == 18, [structures.count(), asked.size()])
	_expect("the level's pieces are not announced", _count(&"structure.built") == 0, _count(&"structure.built"))
	var ropes := 0
	var rope := {}
	var kinds := {}
	for id: int in structures.ids():
		var piece: Dictionary = structures.info(id)
		kinds[piece["kind"]] = int(kinds.get(piece["kind"], 0)) + 1
		if int(piece["by"]) != 0 or int(piece["paid"]) != 0:
			_expect("a level piece has no builder and cost nothing", false, piece)
		var line: Dictionary = structures.line(id)
		if not line.is_empty():
			ropes += 1
			rope = line
	_expect("each kind as the level asks", kinds == {"vlonder": 7, "trap": 2, "glijbaan_aanloop": 1, "glijbaan": 3,
		"ladder": 3, "tokkelbaan": 1, "springplank": 1}, kinds)
	var high: Vector3 = rope.get("a", Vector3.ZERO)
	var low: Vector3 = rope.get("b", Vector3.ZERO)
	_expect("one rope, from the stack down to the grass", ropes == 1 and absf(high.y - 6.3) < 0.01 and absf(low.y - 3.8) < 0.01
		and absf(high.distance_to(low) - Vector3(30, 2.5, 0).length()) < 0.01, rope)
	_finish()


func _post(keeper: Object, marker: String) -> Dictionary:
	var markers: Array = ctx.service(&"arena").markers(&"oefenpop")
	for post: Dictionary in keeper.posts():
		if (markers[int(post["index"])] as Node).name == marker:
			return post
	_expect("post %s" % marker, false, "missing")
	return {"mob": -1, "index": 0, "max_hp": 0.0, "hp": 0.0, "last": 0.0, "peak": 0.0, "total": 0.0, "hits": 0, "dps": 0.0}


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


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[proef] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("PROEF FAIL" if _failed else "PROEF PASS")
	get_tree().quit(1 if _failed else 0)
