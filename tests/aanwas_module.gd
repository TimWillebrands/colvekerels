extends "res://core/module.gd"
## Checks the progression module on its own (offline host). It stands in for
## the spirits, towers, purse and waves by emitting their bus events itself.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##       --level=res://tests/kaasmarkt_baan.tscn \
##       --with=aanwas:res://modules/aanwas/aanwas.tscn \
##       --with=test:res://tests/aanwas_module.gd
##
## Experience gives levels and points, steps cost points and grant their
## mods, the loop path really makes the kolver faster and jump higher and
## gives a blast charge, waves give team points, team nodes respect cost and
## order and unlock towers, and match.reset puts it all back.
## Prints AANWAS PASS or AANWAS FAIL and exits 0 or 1.

const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 300.0, 0.0)

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": false, "sprint": false}


var _brain := ScriptedBrain.new()
var _me: SUCC
var _failed := false
var _xp_events := 0
var _levelups: Array[int] = []
var _unlocked: Array[String] = []


func _module_setup() -> void:
	ctx.bus.on(&"progress.xp", func(_data: Dictionary) -> void: _xp_events += 1)
	ctx.bus.on(&"progress.levelup", func(data: Dictionary) -> void: _levelups.append(int(data["level"])))
	ctx.bus.on(&"progress.unlocked", func(data: Dictionary) -> void: _unlocked.append(str(data["tower"])))


func _module_start() -> void:
	_block(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_run()


func _run() -> void:
	var progress := ctx.service(&"progress")
	var mods := ctx.service(&"mods")
	var kolvers := ctx.service(&"kolvers")
	var blast := ctx.service(&"blast")
	if progress == null or mods == null or kolvers == null or blast == null:
		_finish("a service is missing")
		return
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	var me := ctx.net.local_id()

	# The shapes the book is built from.
	var paths: Array = progress.paths()
	_expect("three paths", paths.size() == 3, paths.size())
	for path: Dictionary in paths:
		_expect("path %s has four steps" % path["id"], (path["steps"] as Array).size() == 4, path["label"])
		for step: Dictionary in path["steps"]:
			_expect("step %s is described" % step["label"], str(step["description"]).length() > 20, step["description"])
	var nodes: Array = progress.team_nodes()
	_expect("a team tree", nodes.size() >= 6, nodes.size())
	for key in ["id", "label", "description", "cost", "requires", "bought", "available", "tower"]:
		_expect("nodes have %s" % key, (nodes[0] as Dictionary).has(key), nodes[0].keys())

	_expect("starts at level 1", progress.level(me) == 1, progress.level(me))
	_expect("starts with one point", progress.points(me) == 1, progress.points(me))

	# Experience: 500 damage by a ball is 50 xp, level 2.
	ctx.bus.emit(&"mob.hit", {"id": 1, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 500.0, "by": me, "source": &"bal", "left": 0.0})
	await _seconds(0.5)
	_near("xp from ball damage", progress.xp_of(me), 50.0)
	_expect("level 2", progress.level(me) == 2, progress.level(me))
	_expect("levelup told", _levelups == [2], _levelups)
	_expect("progress.xp told", _xp_events >= 1, _xp_events)
	_expect("two points", progress.points(me) == 2, progress.points(me))
	ctx.bus.emit(&"mob.died", {"id": 1, "kind": "kaasdief", "pos": Vector3.ZERO, "by": me, "source": &"bal", "reward": 5})
	ctx.bus.emit(&"mob.died", {"id": 2, "kind": "kaasdief", "pos": Vector3.ZERO, "by": me, "source": &"toren.pijltoren", "reward": 5})
	ctx.bus.emit(&"mob.hit", {"id": 3, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 100.0, "by": me, "source": &"toren.pijltoren", "left": 0.0})
	ctx.bus.emit(&"tower.built", {"id": 1, "kind": "pijltoren", "pos": Vector3.ZERO, "by": me})
	ctx.bus.emit(&"treasury.picked", {"pos": Vector3.ZERO, "amount": 10, "peer": me})
	ctx.bus.emit(&"treasury.picked", {"pos": Vector3.ZERO, "amount": 10, "peer": 0})
	ctx.bus.emit(&"mob.hit", {"id": 4, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 100.0, "by": 0, "source": &"toren.pijltoren", "left": 0.0})
	await _seconds(0.5)
	_near("xp from kills, towers and coins", progress.xp_of(me), 50.0 + 3.0 + 1.0 + 4.0 + 8.0 + 4.0)

	# Steps cost points and grant their mods.
	progress.request_step("slag")
	progress.request_step("slag")
	progress.request_step("slag")
	await _ticks(2)
	_expect("two slag steps, no more", progress.step(me, "slag") == 2, progress.step(me, "slag"))
	_expect("no points left", progress.points(me) == 0, progress.points(me))
	_near("slag schade", mods.total(me, &"slag.schade"), 0.2)
	_near("slag kracht", mods.total(me, &"slag.kracht"), 0.1)
	_near("slag opwinden", mods.total(me, &"slag.opwinden"), 0.25)
	progress.request_step("nergens")
	await _ticks(2)

	# The loop path changes how the kolver moves.
	var speed_before := await _run_speed()
	var jump_before := await _jump_height()
	var charges_before: int = blast.max_charges_of_local()
	ctx.bus.emit(&"mob.hit", {"id": 5, "kind": "bullebak", "pos": Vector3.ZERO, "amount": 4500.0, "by": me, "source": &"bal", "left": 0.0})
	await _seconds(0.5)
	_expect("level 6 after 520 xp", progress.level(me) == 6, progress.level(me))
	_expect("four points", progress.points(me) == 4, progress.points(me))
	for i in 3:
		progress.request_step("loop")
	await _ticks(2)
	_expect("three loop steps", progress.step(me, "loop") == 3, progress.step(me, "loop"))
	var speed_after := await _run_speed()
	var jump_after := await _jump_height()
	_near("runs 15% faster", speed_after / speed_before, 1.15)
	_expect("jumps 35% higher", absf(jump_after / jump_before - 1.35) < 0.08, "%.2f m vs %.2f m" % [jump_after, jump_before])
	_expect("one blast more", blast.max_charges_of_local() == charges_before + 1, blast.max_charges_of_local())
	_near("raap radius", mods.total(me, &"loop.raap"), 0.5)

	# The team: points from waves, nodes in order and within the purse.
	_expect("no team points yet", progress.team_points() == 0, progress.team_points())
	_expect("windmolen locked", not progress.tower_unlocked("windmolen"), progress.tower_unlocked("windmolen"))
	_expect("pijltoren open", progress.tower_unlocked("pijltoren"), progress.tower_unlocked("pijltoren"))
	progress.request_team_node("windmolen")
	await _ticks(2)
	_expect("cannot buy without points", not progress.tower_unlocked("windmolen"), progress.team_points())
	ctx.bus.emit(&"waves.cleared", {"wave": 1, "of": 6, "flawless": true})
	await _ticks(2)
	_expect("flawless wave gives 2", progress.team_points() == 2, progress.team_points())
	progress.request_team_node("stormwieken")
	await _ticks(2)
	_expect("stormwieken needs the windmolen", not _node(progress, "stormwieken")["bought"], progress.team_points())
	_expect("stormwieken not available", not _node(progress, "stormwieken")["available"], "")
	progress.request_team_node("windmolen")
	await _ticks(2)
	_expect("windmolen unlocked", progress.tower_unlocked("windmolen"), progress.team_points())
	_expect("progress.unlocked told", _unlocked == ["windmolen"], _unlocked)
	_expect("one team point left", progress.team_points() == 1, progress.team_points())
	_expect("stormwieken available now", _node(progress, "stormwieken")["available"], "")
	progress.request_team_node("stormwieken")
	await _ticks(2)
	_near("windmill push for everyone", mods.total(me, &"toren.windmolen.kracht"), 0.4)
	_near("and on the team", mods.total(0, &"toren.windmolen.kracht"), 0.4)
	ctx.bus.emit(&"waves.cleared", {"wave": 2, "of": 6, "flawless": false})
	await _ticks(2)
	_expect("plain wave gives 1", progress.team_points() == 1, progress.team_points())
	progress.request_team_node("ijspegeltoren")
	await _ticks(2)
	_expect("ijspegeltoren costs 2", not progress.tower_unlocked("ijspegeltoren"), progress.team_points())
	progress.request_team_node("windmolen")
	await _ticks(2)
	_expect("cannot buy twice", progress.team_points() == 1, progress.team_points())
	ctx.bus.emit(&"waves.cleared", {"wave": 3, "of": 6, "flawless": false})
	await _ticks(2)
	progress.request_team_node("ijspegeltoren")
	await _ticks(2)
	_expect("ijspegeltoren unlocked", progress.tower_unlocked("ijspegeltoren"), progress.team_points())
	_near("waves gave everyone xp", progress.xp_of(me), 520.0 + 3.0 * 15.0)

	# Starting over.
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)
	_expect("reset level", progress.level(me) == 1 and progress.points(me) == 1, progress.level(me))
	_expect("reset steps", progress.step(me, "loop") == 0, progress.step(me, "loop"))
	_expect("reset team", progress.team_points() == 0 and not progress.tower_unlocked("windmolen"), progress.team_points())
	_near("reset mods", mods.total(me, &"slag.schade") + mods.total(me, &"toren.windmolen.kracht") + mods.total(me, &"loop.snelheid"), 0.0)
	_near("reset run speed", await _run_speed(), speed_before)
	_expect("reset blasts", blast.max_charges_of_local() == charges_before, blast.max_charges_of_local())
	_finish("")


func _node(progress: Object, id: String) -> Dictionary:
	for node: Dictionary in progress.team_nodes():
		if node["id"] == id:
			return node
	return {}


func _run_speed() -> float:
	await _place()
	_brain.move = Vector2(0, 1)
	await _ticks(90)
	var speed := Vector2(_me.velocity.x, _me.velocity.z).length()
	print("[aanwas] run speed %.2f m/s" % speed)
	return speed


func _jump_height() -> float:
	await _place()
	_brain.jump = true
	await _ticks(1)
	_brain.jump = false
	var peak := 0.0
	for tick in 70:
		await _ticks(1)
		peak = maxf(peak, _me.global_position.y - BASE.y)
	print("[aanwas] jump height %.2f m" % peak)
	return peak


func _place() -> void:
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(0, 0.05, 60)))
	await _ticks(20)


func _block(at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = BASE + at
	body.add_child(collision)
	add_child(body)


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _near(what: String, found: float, wanted: float) -> void:
	_expect(what, absf(found - wanted) < 0.03, "%.3f, wanted %.3f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[aanwas] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(problem: String) -> void:
	if problem != "":
		print("[aanwas] %s" % problem)
		_failed = true
	print("AANWAS FAIL" if _failed else "AANWAS PASS")
	get_tree().quit(1 if _failed else 0)
