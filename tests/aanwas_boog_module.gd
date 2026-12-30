extends "res://core/module.gd"
## Checks the stroke's arc preview (stroke.predict) against real balls, on a
## floor built far above the level:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/oefenbaan.tscn --with=test:res://tests/aanwas_boog_module.gd
##
## For every stroke kind, two charges, and with and without the Mepper's
## slag.kracht and slag.vol, the point where the preview lands must be within
## `tolerance` metres of where the struck ball first touches the floor.
## Prints BOOG PASS or BOOG FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 300.0, 0.0)
const TOLERANCE := 1.0

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false}


var _brain := ScriptedBrain.new()
var _failed := false
var _struck := -1


func _module_setup() -> void:
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _struck = int(data["ball"]))


func _module_start() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	floor_body.position = BASE + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	shape.shape = box
	floor_body.add_child(shape)
	add_child(floor_body)
	_run()


func _run() -> void:
	var kolvers := ctx.service(&"kolvers")
	var stroke := ctx.service(&"stroke")
	var balls := ctx.service(&"balls")
	var mods := ctx.service(&"mods")
	if kolvers == null or stroke == null or balls == null or mods == null:
		_finish("a service is missing")
		return
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	var me: Kolver = kolvers.local_kolver()
	var id := ctx.net.local_id()

	for mepper: bool in [false, true]:
		mods.set_source(id, &"test", {"slag.kracht": 0.15, "slag.vol": 0.2} if mepper else {})
		for kind: String in stroke.kind_ids():
			for power: float in [0.45, 1.0]:
				for pitch: float in [0.0, 0.25]:
					# Stand at the south edge facing north, clear of earlier balls.
					_brain.yaw = 0.0
					_brain.pitch = pitch
					me.velocity = Vector3.ZERO
					me.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(ctx.chance.randf_range(-200, 200), 0.05, 250)))
					await _ticks(15)
					while float(stroke.cooldown()["left"]) > 0.0:
						await _ticks(1)
					var predicted: Dictionary = stroke.predict(kind, power)
					var landing: Variant = predicted["landing"]
					var start: Vector3 = (predicted["points"] as PackedVector3Array)[0]
					_struck = -1
					stroke.request_strike(kind, power)
					await _ticks(1)
					var touched: Variant = await _first_touch(balls, _struck)
					var what := "%s %s power %.2f pitch %.2f" % ["mepper" if mepper else "plain", kind, power, pitch]
					if landing == null or touched == null:
						_expect(what, false, "predicted %s, touched %s" % [landing, touched])
						continue
					var flat_error := Vector2((landing as Vector3).x - (touched as Vector3).x, (landing as Vector3).z - (touched as Vector3).z).length()
					var carry := Vector2((touched as Vector3).x - start.x, (touched as Vector3).z - start.z).length()
					_expect(what, flat_error <= TOLERANCE, "carry %.1f m, off by %.2f m" % [carry, flat_error])
	mods.set_source(id, &"test", {})
	_finish("")


## Where the ball's middle is when it first bounces off the floor.
func _first_touch(balls: Object, ball_id: int) -> Variant:
	if ball_id < 0:
		return null
	var before: Variant = balls.ball_velocity(ball_id)
	for tick in 60 * 12:
		await get_tree().physics_frame
		var now: Variant = balls.ball_velocity(ball_id)
		var at: Variant = balls.ball_position(ball_id)
		if now == null or at == null:
			return null
		if (now as Vector3).y - (before as Vector3).y > 0.5:
			return at
		before = now
	return null


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[boog] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(problem: String) -> void:
	if problem != "":
		print("[boog] %s" % problem)
		_failed = true
	print("BOOG FAIL" if _failed else "BOOG PASS")
	get_tree().quit(1 if _failed else 0)
