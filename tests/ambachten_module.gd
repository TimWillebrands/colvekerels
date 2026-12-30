extends "res://core/module.gd"
## Checks the classes module on its own (offline host):
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/oefenbaan.tscn \
##       --with=ambachten:res://modules/ambachten/ambachten.tscn \
##       --with=test:res://tests/ambachten_module.gd
##
## There are six classes, each with a figure, a picture, a colour and a
## stroke of its own to begin with. Choosing and switching a class grants and
## replaces the right mods, a Mepper's ball flies faster than a Bouwkundige's, a
## Hardrijder runs faster than both, wind-up and blast charges follow, only
## a Ratelaar has the Ratelslag, and a
## stand-in waves service closes the choice during a wave.
## Prints AMBACHTEN PASS or AMBACHTEN FAIL and exits 0 or 1.

class StandInWaves extends RefCounted:
	var now := &"vloed"

	func phase() -> StringName:
		return now


var _failed := false
var _struck: Array[Dictionary] = []
var _changes := 0


func _module_setup() -> void:
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _struck.append(data))
	ctx.bus.on(&"class.changed", func(_data: Dictionary) -> void: _changes += 1)


func _module_start() -> void:
	_run()


func _run() -> void:
	var classes := ctx.service(&"classes")
	var mods := ctx.service(&"mods")
	var kolvers := ctx.service(&"kolvers")
	var stroke := ctx.service(&"stroke")
	var blast := ctx.service(&"blast")
	if classes == null or mods == null or kolvers == null or stroke == null or blast == null:
		_finish("a service is missing")
		return
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	var me := ctx.net.local_id()

	var kinds: Array = classes.kinds()
	_expect("six classes", kinds.map(func(k: Dictionary) -> String: return k["id"]) == ["mepper", "bezweerder", "hardrijder", "bouwkundige", "foerier", "ratelaar"], kinds.size())
	for kind: Dictionary in kinds:
		_expect("%s has text" % kind["id"], str(kind["motto"]) != "" and str(kind["description"]).length() > 40, kind["label"])
		for key in ["id", "label", "motto", "description", "color", "icon"]:
			_expect("%s has %s" % [kind["id"], key], kind.has(key), kind.keys())
	var web: Groeiweb = load("res://modules/aanwas/groeiweb.tres")
	var strokes: Array = stroke.kinds().map(func(k: Dictionary) -> String: return k["id"])
	for key in ["look", "icon", "color"]:
		var seen := {}
		for kind: Dictionary in kinds:
			seen[(load("res://modules/ambachten/%s.tres" % kind["id"]) as Resource).get(key)] = true
		_expect("no two classes share a %s" % key, seen.size() == kinds.size() and not seen.has(null), seen.size())
	for kind: Dictionary in kinds:
		_expect("%s prefers a stroke there is" % kind["id"], strokes.has(kind["stroke"]) or (load("res://modules/ambachten/%s.tres" % kind["id"]) as Resource).get("mods").has("slag." + str(kind["stroke"])), kind["stroke"])
		_expect("%s has a place to start on the web" % kind["id"], web.nodes.any(func(n: Webknoop) -> bool: return n.size == "start" and n.start_for == kind["id"]), "")
	_expect("may change without waves", classes.can_change(), classes.can_change())
	_expect("default class without waves", classes.class_of(me) == "mepper", classes.class_of(me))

	classes.request_class("bouwkundige")
	await _ticks(2)
	_expect("now a bouwkundige", classes.class_of(me) == "bouwkundige", classes.class_of(me))
	_expect("with the class's stroke in hand", stroke.current_kind() == str((load("res://modules/ambachten/bouwkundige.tres") as Resource).get("stroke")), stroke.current_kind())
	# The class's own numbers are its resource's to say; the test follows them.
	var bouwkundige: Resource = load("res://modules/ambachten/bouwkundige.tres")
	_near("bouwkundige korting", mods.total(me, &"bouw.korting"), float((bouwkundige.get("mods") as Dictionary).get("bouw.korting", -1.0)))
	_near("bouwkundige tempo", mods.total(me, &"bouw.tempo"), 1.0)
	_near("bouwkundige toren_bereik", mods.total(me, &"bouw.toren_bereik"), 0.1)
	_near("bouwkundige schade", mods.total(me, &"slag.schade"), -0.25)
	_near("bouwkundige has no kracht", mods.total(me, &"slag.kracht"), 0.0)
	_expect("bouwkundige holds 4 blasts", blast.max_charges_of_local() == 4, blast.max_charges_of_local())
	var bouwkundige_windup: float = await _windup(stroke)
	var bouwkundige_speed := await _strike_speed(stroke)
	var base_run: float = kolvers.local_kolver().run_speed()

	classes.request_class("hardrijder")
	await _ticks(2)
	_expect("now a hardrijder", classes.class_of(me) == "hardrijder", classes.class_of(me))
	var hardrijder: Resource = load("res://modules/ambachten/hardrijder.tres")
	var granted: Dictionary = hardrijder.get("mods")
	for key: String in ["loop.snelheid", "loop.sprong", "loop.dras", "slag.schade"]:
		_near("hardrijder %s" % key, mods.total(me, StringName(key)), float(granted.get(key, -1.0)))
	_near("bouwkundige korting is gone for the hardrijder", mods.total(me, &"bouw.korting"), 0.0)
	_expect("the hardrijder has a figure and picture of its own", hardrijder.get("look") != bouwkundige.get("look") and hardrijder.get("icon") != bouwkundige.get("icon"), hardrijder.get("icon"))
	_expect("in its own colour", hardrijder.get("color") != bouwkundige.get("color"), hardrijder.get("color"))
	await _ticks(2)
	_near("hardrijder runs faster", kolvers.local_kolver().run_speed() / base_run, 1.0 + float(granted["loop.snelheid"]))
	_expect("hardrijder holds 3 blasts", blast.max_charges_of_local() == 3, blast.max_charges_of_local())

	stroke.select("rol")
	_expect("nobody else has the ratelslag", not "ratel" in stroke.kind_ids() and not stroke.request_strike("ratel", 1.0), stroke.kind_ids())
	classes.request_class("ratelaar")
	await _ticks(2)
	_expect("a ratelaar has it, in hand at once", stroke.current_kind() == "ratel" and stroke.kind_ids().size() == 4, stroke.kind_ids())
	_expect("the ratelaar's other strokes hurt less", float(mods.total(me, &"slag.schade")) < 0.0, mods.total(me, &"slag.schade"))

	classes.request_class("mepper")
	await _ticks(2)
	_expect("without the class the ratelslag is gone", not "ratel" in stroke.kind_ids() and stroke.current_kind() == "drijf", stroke.current_kind())
	_expect("a mepper again", classes.class_of(me) == "mepper", classes.class_of(me))
	_near("mepper schade", mods.total(me, &"slag.schade"), 0.5)
	_near("mepper kracht", mods.total(me, &"slag.kracht"), 0.15)
	_near("mepper opwinden", mods.total(me, &"slag.opwinden"), -0.2)
	_near("bouwkundige korting is gone", mods.total(me, &"bouw.korting"), 0.0)
	_expect("mepper holds 3 blasts", blast.max_charges_of_local() == 3, blast.max_charges_of_local())
	var mepper_windup: float = await _windup(stroke)
	_near("mepper winds up slower", mepper_windup, bouwkundige_windup / 0.8)
	var mepper_speed := await _strike_speed(stroke)
	_expect("mepper's ball flies faster", mepper_speed > bouwkundige_speed * 1.3,
			"%.1f vs %.1f m/s" % [mepper_speed, bouwkundige_speed])
	_near("full swing: kracht and vol", mepper_speed / bouwkundige_speed, 1.0 + 0.15 + 0.2)

	var looked := kolvers.local_kolver().get_node_or_null("Rig/Lijf/Figuur") != null
	print("[ambachten] mepper look on the kolver: %s" % looked)

	# During a wave the choice is closed.
	var waves := StandInWaves.new()
	ctx.provide(&"waves", waves)
	_expect("closed during a wave", not classes.can_change(), classes.can_change())
	classes.request_class("bouwkundige")
	await _ticks(2)
	_expect("still a mepper", classes.class_of(me) == "mepper", classes.class_of(me))
	waves.now = &"eb"
	_expect("open between waves", classes.can_change(), classes.can_change())
	ctx.withdraw(&"waves")

	ctx.bus.emit(&"match.reset", {})
	await _ticks(2)
	_expect("class kept on reset", classes.class_of(me) == "mepper", classes.class_of(me))
	_expect("class.changed was told", _changes >= 3, _changes)
	_finish("")


func _strike_speed(stroke: Object) -> float:
	while float(stroke.cooldown()["left"]) > 0.0:
		await _ticks(1)
	_struck.clear()
	stroke.request_strike("drijf", 1.0)
	await _ticks(1)
	if _struck.is_empty():
		_expect("a stroke happened", false, "none")
		return 1.0
	var balls := ctx.service(&"balls")
	var found: Variant = balls.ball_velocity(int(_struck[0]["ball"]))
	return (found as Vector3).length() if found != null else 1.0


## Seconds of a full wind-up, from how far it comes in a hundredth of one.
func _windup(stroke: Object) -> float:
	while float(stroke.cooldown()["left"]) > 0.0:
		await _ticks(1)
	var club: RefCounted = stroke.get(&"_core")
	club.begin()
	var charge: float = club.wind(0.01)
	club.cancel()
	return 0.01 / charge


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _near(what: String, found: float, wanted: float) -> void:
	_expect(what, absf(found - wanted) < 0.02, "%.3f, wanted %.3f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[ambachten] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(problem: String) -> void:
	if problem != "":
		print("[ambachten] %s" % problem)
		_failed = true
	print("AMBACHTEN FAIL" if _failed else "AMBACHTEN PASS")
	get_tree().quit(1 if _failed else 0)
