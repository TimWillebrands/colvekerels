extends "res://core/module.gd"
## Checks the blast (modules/knal) on a floor of its own far above the level: how many
## go at once, how soon one is back, what "knal.ladingen" and "knal.herladen" do to
## that, and how it throws the kolver who sets it off.
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn --with=test:res://tests/knal_module.gd
##
## Prints KNAL PASS or KNAL FAIL and exits 0 or 1.

const Layers = preload("res://core/layers.gd")

const BASE := Vector3(0.0, 300.0, 0.0)

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := -PI * 0.5

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false}


var _failed := false
var _blast: Object
var _mods: Object
var _kolver: Node3D
var _me := 1
var _booms: Array[Dictionary] = []


func _module_setup() -> void:
	ctx.bus.on(&"world.blast", func(data: Dictionary) -> void: _booms.append(data))


func _module_start() -> void:
	_blast = ctx.service(&"blast")
	_mods = ctx.service(&"mods")
	_me = ctx.net.local_id()
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(StillBrain.new())
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_kolver = kolvers.local_kolver()
	_floor()
	await _stand()

	_near("all are there at the start", _blast.charges(), 3.0, 0.001)
	_blast.request_blast()
	await _ticks(1)
	_near("one aimed at the feet goes off there", (_booms[0]["pos"] as Vector3).y, BASE.y, 0.05)
	_expect("and throws the kolver up", _kolver.velocity.y > 8.0 and _kolver.velocity.y < 15.0, _kolver.velocity)
	for again in 4:
		_blast.request_blast()
	_expect("three go at once and no more", _booms.size() == 3, _booms.size())
	_near("then there is hardly anything left", _blast.charges(), 0.0, 0.05)
	await _ticks(480)
	_near("one is back after recharge_seconds", _blast.charges(), 1.0, 0.05)

	_mods.set_source(_me, &"test", {"knal.herladen": 1.0, "knal.ladingen": 1.0})
	await _ticks(240)
	_near("knal.herladen 1: the next takes half as long", _blast.charges(), 2.0, 0.05)
	_expect("knal.ladingen 1: four at once", _blast.max_charges_of_local() == 4, _blast.max_charges_of_local())
	await _ticks(600)
	_near("and there it stops", _blast.charges(), 4.0, 0.001)
	_mods.set_source(_me, &"test", {})
	await _ticks(2)
	_near("what the bonus gave goes with it", _blast.charges(), 3.0, 0.001)
	print("KNAL FAIL" if _failed else "KNAL PASS")
	get_tree().quit(1 if _failed else 0)


func _floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = BASE + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	body.add_child(shape)
	add_child(body)


func _stand() -> void:
	await _ticks(2)
	_kolver.velocity = Vector3.ZERO
	_kolver.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(0, 0.05, 0)))
	await _ticks(10)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _near(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.4f, wanted %.4f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[knal] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true
