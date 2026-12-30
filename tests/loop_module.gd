extends "res://core/module.gd"
## Checks how a kolver moves, on blocks built far above the level:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/toetsbank.tscn --with=loop:res://tests/loop_module.gd
##
## Expectations follow the kolver's config, so tuning it does not break them.
## Prints LOOP PASS or LOOP FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 300.0, 0.0)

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
var _me: Kolver
var _failed := false


func _module_start() -> void:
	_block(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	# Stairs of ten steps, going up towards -Z, with a landing on top.
	for step in 10:
		_block(Vector3(20, 0.15 * (step + 1), -5.0 - 0.4 * step), Vector3(9, 0.3 * (step + 1), 0.4))
	_block(Vector3(20, 1.5, -18.8), Vector3(9, 3.0, 20))
	# A low tunnel.
	_block(Vector3(40, 1.7, -8), Vector3(4, 1, 6))
	_run()


func _run() -> void:
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	var config := _me.config

	await _place(Vector3.ZERO)
	_brain.move = Vector2(0, 1)
	await _ticks(60)
	_check("run speed", _speed(), config.max_speed, 0.2)
	_check("runs forward", -_me.velocity.z, config.max_speed, 0.2)
	_brain.sprint = true
	await _ticks(60)
	_check("sprint speed", _speed(), config.max_speed * config.sprint_speed_modifier, 0.2)
	_brain.sprint = false
	_brain.crouch = true
	await _ticks(60)
	_check("crouch speed", _speed(), config.max_speed * config.crouch_speed_modifier, 0.2)

	await _place(Vector3.ZERO)
	_brain.jump = true
	await _ticks(1)
	_brain.jump = false
	var peak := 0.0
	for tick in 60:
		await _ticks(1)
		peak = maxf(peak, _height())
	_check("jump height", peak, config.jump_height, 0.1)

	# A held jump keeps speed that friction would eat on the ground.
	for hop: bool in [false, true]:
		await _place(Vector3(0, 0, 60))
		_brain.move = Vector2(0, 1)
		_brain.jump = hop
		_me.launch(Vector3(0, 0, -15))
		await _ticks(120)
		if hop:
			_expect("bunnyhop keeps speed", _speed() > 13.0, _speed())
		else:
			_check("running does not", _speed(), config.max_speed, 0.2)

	await _place(Vector3(20, 0, -2))
	_brain.move = Vector2(0, 1)
	var slowest := INF
	for tick in 75:
		await _ticks(1)
		if tick > 20:
			slowest = minf(slowest, _speed())
	_check("stairs climbed", _height(), 3.0, 0.05)
	_expect("stairs keep speed", slowest > config.max_speed * 0.8, slowest)
	for angle: float in [0.0, 0.3]:
		await _place(Vector3(20, 3.0, -12))
		_brain.yaw = PI + angle
		_brain.move = Vector2(0, 1)
		var airborne := 0
		for tick in 90:
			await _ticks(1)
			if not _me.on_floor():
				airborne += 1
		_check("stairs descended at %.1f rad" % angle, _height(), 0.0, 0.05)
		_expect("feet stay on the stairs", airborne <= 2, airborne)

	await _place(Vector3(40, 0, -2))
	_brain.move = Vector2(0, 1)
	await _ticks(60)
	_expect("too tall for the tunnel", _me.global_position.z - BASE.z > -5.0, _me.global_position.z)
	_brain.crouch = true
	await _ticks(60)
	_brain.crouch = false
	await _ticks(10)
	_expect("cannot stand up inside", _me.crouched, _me.crouched)
	await _ticks(120)
	_expect("stands up behind it", not _me.crouched, _me.global_position.z)

	await _place(Vector3.ZERO)
	_me.launch(Vector3(0, 10, 0))
	peak = 0.0
	for tick in 90:
		await _ticks(1)
		peak = maxf(peak, _height())
	_check("launch height", peak, 100.0 / (2.0 * config.gravity), 0.25)

	_me.global_position.y = -100.0
	await _ticks(2)
	_expect("falling out returns you", _me.global_position.distance_to(_me.spawn_position) < 1.0, _me.global_position)

	print("LOOP FAIL" if _failed else "LOOP PASS")
	get_tree().quit(1 if _failed else 0)


## Stand still at a spot on the test floor, with no input.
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
	print("[loop] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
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
