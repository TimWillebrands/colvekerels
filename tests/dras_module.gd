extends "res://core/module.gd"
## Checks the bog and the hooks that built pieces use, on a small level built
## far above the real one: a boggy Veld, a firm Plein on part of it and a
## block standing in the bog.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/toetsbank.tscn --with=dras:res://tests/dras_module.gd
##
## Expectations follow the kolver's config and the kolvers module's exports,
## so tuning does not break them. It stands in for the "mods" service, and
## wraps the "arena" service so that its markers() also finds the Plein built
## here. Prints DRAS PASS or DRAS FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 400.0, 0.0)
## The Plein: middle and size, on the west half of the field.
const PLEIN_AT := Vector3(-10.0, 0.0, 0.0)
const PLEIN_SIZE := Vector2(12.0, 12.0)
## A block standing in the bog, its top 1 m up.
const BLOCK_AT := Vector3(10.0, 0.5, 0.0)
const BLOCK_SIZE := Vector3(3.0, 1.0, 3.0)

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


## The "mods" service with bonuses the test sets.
class ModsStandIn extends RefCounted:
	var values: Dictionary = {}

	func total(_owner: int, key: StringName) -> float:
		return float(values.get(key, 0.0))


## Carries the kolver in a straight line to `to` at `speed`, then lets go
## with `throw`. `ticks` counts how often it was asked.
class LineCarrier extends RefCounted:
	var to := Vector3.ZERO
	var speed := 6.0
	var throw := Vector3.ZERO
	var ticks := 0
	var last_state: Dictionary = {}

	func carry(state: Dictionary, delta: float) -> Dictionary:
		ticks += 1
		last_state = state
		var at: Vector3 = state["pos"]
		var left := to - at
		if left.length() <= speed * delta:
			return {"pos": to, "vel": throw, "done": true}
		var step := left.normalized() * speed
		return {"pos": at + step * delta, "vel": step, "done": false}


## The real "arena" service, whose markers() also finds pieces built here.
class ArenaStandIn extends RefCounted:
	var real: Object
	var extra: Array = []

	func markers(group: StringName) -> Array:
		var found: Array = real.markers(group) if real != null else []
		for node: Node in extra:
			if node.is_in_group(group):
				found.append(node)
		return found

	func spawn_point(index: int) -> Vector3:
		return real.spawn_point(index)

	func spawn_yaw(index: int) -> float:
		return real.spawn_yaw(index)

	func open(path: String) -> void:
		real.open(path)


var _brain := ScriptedBrain.new()
var _mods := ModsStandIn.new()
var _arena := ArenaStandIn.new()
var _kolvers: Object
var _me: Kolver
var _failed := false
var _run_speed := 0.0
var _jump_height := 0.0


func _module_start() -> void:
	var veld := Veld.new()
	veld.size = Vector2i(40, 40)
	veld.boggy = true
	veld.position = BASE
	add_child(veld)
	var plein := Plein.new()
	plein.size = PLEIN_SIZE
	plein.position = BASE + PLEIN_AT
	add_child(plein)
	_block(BLOCK_AT, BLOCK_SIZE)

	_arena.real = ctx.service(&"arena")
	_arena.extra = [plein]
	ctx.provide(&"arena", _arena)
	ctx.provide(&"mods", _mods)
	_run()


func _run() -> void:
	_kolvers = ctx.service(&"kolvers")
	_kolvers.set_local_brain(_brain)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = _kolvers.local_kolver()
	# The level is in place; the kolvers module looks for firm pieces again.
	ctx.bus.emit(&"arena.loaded", {"path": "dras"})
	_run_speed = _me.config.max_speed
	_jump_height = _me.config.jump_height
	var bog_run: float = _run_speed * float(_kolvers.bog_speed)

	await _check_bog(bog_run)
	await _check_firm_again()
	await _check_bonuses()
	await _check_blast()
	await _check_carry()
	await _check_launch()

	print("DRAS FAIL" if _failed else "DRAS PASS")
	get_tree().quit(1 if _failed else 0)


func _check_bog(bog_run: float) -> void:
	await _place(PLEIN_AT + Vector3(0, 0, 4))
	_expect("the Plein is firm", not _kolvers.on_bog_local(), _kolvers.on_bog_local())
	_brain.move = Vector2(0, 1)
	await _ticks(60)
	_check("run speed on firm ground", _speed(), _run_speed, 0.2)

	await _place(Vector3(5, 0, 5))
	_expect("the field is bog", _kolvers.on_bog_local(), _kolvers.on_bog_local())
	_brain.move = Vector2(0, 1)
	await _ticks(60)
	_check("run speed in the bog", _speed(), bog_run, 0.05)
	_check("the figure sinks into the bog", -(_me.get_node("Rig/Lijf") as Node3D).position.y, float(_kolvers.get("bog_sink")), 0.01)

	await _place(Vector3(5, 0, 5))
	var peak := await _jump_peak()
	_check("jump height in the bog", peak, _jump_height * float(_kolvers.bog_jump), 0.05)

	# Thrown over the bog with no input: the landing eats the run-up.
	await _place(Vector3(0, 0, 10))
	_me.global_position += Vector3.UP * 1.0
	_me.velocity = Vector3(0, 0, -8)
	var before := 0.0
	var after := -1.0
	for tick in 90:
		before = _speed()
		var was_floor := _me.on_floor()
		await _ticks(1)
		if _me.on_floor() and not was_floor:
			after = _speed()
			break
	_check("landing in the bog keeps a share", after / maxf(before, 0.01), float(_kolvers.bog_landing_keep), 0.03)

	# From a fast run on the Plein east into the bog, with jump held. On firm
	# ground that keeps the speed (the loop test checks it).
	await _place(PLEIN_AT + Vector3(PLEIN_SIZE.x * 0.5 - 0.5, 0, 0))
	_brain.yaw = -PI * 0.5
	_brain.move = Vector2(0, 1)
	_brain.jump = true
	_me.launch(Vector3(10, 0, 0))
	# The first hop from the Plein's edge flies far; count from where it lands.
	for tick in 120:
		await _ticks(1)
		if _kolvers.on_bog_local():
			break
	var start := _me.global_position
	await _ticks(120)
	var hopping := (_me.global_position.x - start.x) / 2.0
	_expect("a held jump cannot hop across the bog", hopping < bog_run * 2.0,
		"%.2f m/s over two seconds" % hopping)


func _check_firm_again() -> void:
	# Walk out of the bog onto the Plein.
	await _place(PLEIN_AT + Vector3(PLEIN_SIZE.x * 0.5 + 0.5, 0, 0))
	_expect("beside the Plein is bog", _kolvers.on_bog_local(), _kolvers.on_bog_local())
	_brain.yaw = PI * 0.5
	_brain.move = Vector2(0, 1)
	await _ticks(90)
	_expect("onto the Plein is firm", not _kolvers.on_bog_local(), _me.global_position - BASE)
	_check("full speed again on the Plein", _speed(), _run_speed, 0.2)
	_check("the figure stands up out of it on the Plein", (_me.get_node("Rig/Lijf") as Node3D).position.y, 0.0, 0.01)

	await _place(BLOCK_AT + Vector3(0, BLOCK_SIZE.y * 0.5, 0))
	_expect("a block in the bog is firm", not _kolvers.on_bog_local(), _kolvers.on_bog_local())
	var top := _height()
	var peak := await _jump_peak() - top
	_check("full jump on the block", peak, _jump_height, 0.1)


func _check_bonuses() -> void:
	var me: int = ctx.net.local_id()
	var bog_speed: float = _kolvers.bog_speed
	for case: Dictionary in [
		{&"loop.dras": 1.0},
		{&"loop.dras": 50.0},
		{&"loop.snelheid": 0.5},
		{&"loop.snelheid": 0.5, &"loop.dras": 1.0},
	]:
		_set_mods(me, case)
		var dras := float(case.get(&"loop.dras", 0.0))
		var fast := 1.0 + float(case.get(&"loop.snelheid", 0.0))
		await _place(Vector3(5, 0, 5))
		_brain.move = Vector2(0, 1)
		await _ticks(90)
		_check("bog speed with %s" % case, _speed(), _run_speed * fast * minf(bog_speed * (1.0 + dras), 1.0), 0.06)
		await _place(PLEIN_AT + Vector3(0, 0, 4))
		_brain.move = Vector2(0, 1)
		await _ticks(60)
		_check("firm speed with %s" % case, _speed(), _run_speed * fast, 0.2)

	_set_mods(me, {&"loop.sprong": 0.5})
	await _place(Vector3(5, 0, 5))
	_check("bog jump with loop.sprong", await _jump_peak(), _jump_height * 1.5 * float(_kolvers.bog_jump), 0.05)
	await _place(PLEIN_AT)
	_check("firm jump with loop.sprong", await _jump_peak(), _jump_height * 1.5, 0.1)
	_set_mods(me, {})


func _check_blast() -> void:
	var blast := ctx.service(&"blast")
	var radius := 5.0
	var speed := 15.0
	if blast != null and "radius" in blast and "speed" in blast:
		radius = float(blast.get("radius"))
		speed = float(blast.get("speed"))
	# Four metres east of the Plein, facing it; the blast goes off behind the feet.
	var at := PLEIN_AT + Vector3(PLEIN_SIZE.x * 0.5 + 4.0, 0, 0)
	await _place(at)
	_expect("in the bog before the blast", _kolvers.on_bog_local(), _kolvers.on_bog_local())
	ctx.bus.emit(&"world.blast", {"pos": _me.global_position + Vector3(0.9, 0, 0),
		"radius": radius, "speed": speed, "by": ctx.net.local_id()})
	var peak := 0.0
	for tick in 120:
		await _ticks(1)
		peak = maxf(peak, _height())
	var plein: Vector3 = BASE + PLEIN_AT
	var on_plein := absf(_me.global_position.x - plein.x) <= PLEIN_SIZE.x * 0.5
	_expect("a blast throws you out of the bog", on_plein and not _kolvers.on_bog_local() and peak > 1.0,
		"%.1f m up, landed at %s" % [peak, _me.global_position - BASE])


func _check_carry() -> void:
	# Up and along a line over the Plein, then thrown on.
	await _place(PLEIN_AT + Vector3(-4, 0, 0))
	var from := _me.global_position
	var carrier := LineCarrier.new()
	carrier.to = from + Vector3(6, 2, 0)
	carrier.throw = Vector3(4, 3, 0)
	_expect("a carrier takes the kolver", _kolvers.carry_local(carrier), _kolvers.carried_local())
	_expect("one carrier at a time", not _kolvers.carry_local(LineCarrier.new()), "")
	var off_line := 0.0
	var airborne := true
	var line := carrier.to - from
	for tick in 120:
		await _ticks(1)
		if not _kolvers.carried_local():
			break
		airborne = airborne and not _me.on_floor()
		var along := clampf((_me.global_position - from).dot(line) / line.length_squared(), 0.0, 1.0)
		off_line = maxf(off_line, _me.global_position.distance_to(from + line * along))
	_expect("the carrier gets state", carrier.last_state.has("move") and carrier.last_state.has("yaw"), carrier.last_state.keys())
	_expect("carried along the line", off_line < 0.02, "%.3f m off" % off_line)
	_expect("carried is in the air", airborne, airborne)
	_expect("the ride ends where the carrier let go", _me.global_position.distance_to(carrier.to) < 0.05,
		_me.global_position - carrier.to)
	var vel := _me.velocity
	await _ticks(1)
	_expect("let go with the carrier's velocity", Vector2(vel.x - 4.0, vel.z).length() < 0.05 and absf(vel.y - 3.0) < 0.05, vel)
	_expect("and flies on by itself", _me.velocity.x > 3.9 and _me.velocity.y < 3.0, _me.velocity)

	# A line through the block ends at the block.
	await _place(BLOCK_AT + Vector3(-5, -0.5, 0))
	carrier = LineCarrier.new()
	carrier.to = _me.global_position + Vector3(10, 0.3, 0)
	_kolvers.carry_local(carrier)
	for tick in 120:
		await _ticks(1)
		if not _kolvers.carried_local():
			break
	var face := BASE.x + BLOCK_AT.x - BLOCK_SIZE.x * 0.5
	_expect("a block ends the ride", not _kolvers.carried_local() and _me.global_position.x < face,
		"x %.2f, the block starts at %.2f" % [_me.global_position.x, face])

	# Let go by the carrier before the end: the kolver keeps its speed.
	await _place(PLEIN_AT + Vector3(-4, 0, 0))
	carrier = LineCarrier.new()
	carrier.to = _me.global_position + Vector3(20, 3, 0)
	_kolvers.carry_local(carrier)
	await _ticks(20)
	var held := _me.velocity
	_kolvers.release_local(carrier)
	_expect("released", not _kolvers.carried_local(), _kolvers.carried_local())
	await _ticks(1)
	_expect("released keeps its velocity", Vector2(_me.velocity.x - held.x, _me.velocity.z - held.z).length() < 0.05,
		"%s, had %s" % [_me.velocity, held])
	await _ticks(60)


func _check_launch() -> void:
	var lift := Vector3(0, 10, 0)
	var rise := lift.length_squared() / (2.0 * _me.config.gravity)
	for cancel: bool in [true, false]:
		await _place(PLEIN_AT + Vector3(0, 8, 0))
		await _ticks(20)
		var falling := _me.velocity.y
		var from := _height()
		_kolvers.launch_local(lift, cancel)
		await _ticks(1)
		var going := _me.velocity.y
		var peak := from
		for tick in 60:
			await _ticks(1)
			peak = maxf(peak, _height())
		var gravity_tick: float = _me.config.gravity / Engine.physics_ticks_per_second
		if cancel:
			_check("launch with cancel_fall rises", peak - from, rise, 0.25)
			_check("launch with cancel_fall: speed up", going, lift.y - gravity_tick, 0.05)
		else:
			_check("launch adds to the fall", going, falling + lift.y - gravity_tick, 0.05)
			_expect("launch without cancel_fall rises less", peak - from < rise * 0.5, "%.2f m" % (peak - from))


func _set_mods(me: int, values: Dictionary) -> void:
	_mods.values = values
	ctx.bus.emit(&"mods.changed", {"owner": me})


## Jump once from standing and return the highest the feet got.
func _jump_peak() -> float:
	_brain.jump = true
	await _ticks(1)
	_brain.jump = false
	var peak := -INF
	for tick in 60:
		await _ticks(1)
		peak = maxf(peak, _height())
	return peak


## Stand still at a spot on the test level, with no input.
func _place(at: Vector3) -> void:
	_brain.yaw = 0.0
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_brain.crouch = false
	_brain.sprint = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + at + Vector3.UP * 0.05))
	await _ticks(20)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _speed() -> float:
	return Vector2(_me.velocity.x, _me.velocity.z).length()


func _height() -> float:
	return _me.global_position.y - BASE.y


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[dras] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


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
