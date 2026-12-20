extends "res://core/module.gd"
## Tests the team's purse (modules/schatkist): arithmetic, coins on the
## ground, merging, a kolver walking over them, the pickup radius growing with
## loop.raap, the sweep at a wave's end and starting over.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##       --level=res://tests/kaasmarkt_baan.tscn \
##       --with=schatkist:res://modules/schatkist/schatkist.tscn \
##       --with=test:res://tests/schatkist_module.gd
##
## Prints SCHATKIST PASS or SCHATKIST FAIL and exits 0 or 1.

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": false, "crouch": false, "sprint": false}


var _brain := ScriptedBrain.new()
var _failed := false
var _changed: Array[Dictionary] = []
var _dropped: Array[Dictionary] = []
var _picked: Array[Dictionary] = []


func _module_setup() -> void:
	ctx.bus.on(&"treasury.changed", func(data: Dictionary) -> void: _changed.append(data))
	ctx.bus.on(&"treasury.dropped", func(data: Dictionary) -> void: _dropped.append(data))
	ctx.bus.on(&"treasury.picked", func(data: Dictionary) -> void: _picked.append(data))


func _module_start() -> void:
	_run()


func _run() -> void:
	var purse := ctx.service(&"treasury")
	var kolvers := ctx.service(&"kolvers")
	var mods := ctx.service(&"mods")
	_expect("treasury service", purse != null, purse)
	if purse == null:
		return _finish()
	kolvers.set_local_brain(_brain)
	await _until(func() -> bool: return kolvers.local_kolver() != null, 5.0)
	await _seconds(0.5)
	var me := ctx.net.local_id()

	_expect("starting purse", purse.coins() == 150, purse.coins())
	purse.add(25, &"proef")
	_expect("add", purse.coins() == 175, purse.coins())
	_expect("changed event", _changed[-1] == {"coins": 175, "delta": 25, "reason": &"proef"}, _changed[-1])
	_expect("spend", purse.spend(100) == true and purse.coins() == 75, purse.coins())
	_expect("spend refuses when short", purse.spend(1000) == false and purse.coins() == 75, purse.coins())
	_expect("spend refuses a negative", purse.spend(-5) == false and purse.coins() == 75, purse.coins())
	_expect("spending nothing is fine", purse.spend(0) == true and purse.coins() == 75, purse.coins())

	# A coin ten metres in front of the kolver, another that joins it, one far off.
	var start: Vector3 = kolvers.position_of(me)
	purse.drop(start + Vector3(0, 1.0, -10), 5)
	purse.drop(start + Vector3(0.6, 1.0, -10), 3)
	purse.drop(Vector3(-40, 1, -30), 4)
	_expect("near coins merge", purse.pickup_count() == 2, purse.pickups())
	var near: Dictionary = purse.pickups()[0]
	_expect("merged worth", near["amount"] == 8, near)
	_expect("lies on the ground", absf((near["pos"] as Vector3).y - 0.45) < 0.05, near["pos"])
	_expect("dropped events", _dropped.size() == 3 and _dropped[1]["amount"] == 3, _dropped)

	_brain.move = Vector2(0, 1)
	await _until(func() -> bool: return purse.pickup_count() == 1, 5.0)
	_brain.move = Vector2.ZERO
	_expect("walked over it", purse.pickup_count() == 1 and purse.coins() == 83, [purse.pickup_count(), purse.coins()])
	_expect("picked by me", not _picked.is_empty() and _picked[-1]["peer"] == me and _picked[-1]["amount"] == 8, _picked)
	await _seconds(0.3)

	# Four metres to the side: out of reach, until loop.raap widens it.
	var here: Vector3 = kolvers.position_of(me)
	purse.drop(here + Vector3(4, 1, 0), 2)
	await _seconds(0.4)
	_expect("out of reach", purse.pickup_count() == 2, purse.pickup_count())
	mods.set_source(me, &"proef", {"loop.raap": 2.0})
	await _seconds(0.2)
	_expect("raap reaches it", purse.pickup_count() == 1 and purse.coins() == 85, [purse.pickup_count(), purse.coins()])
	mods.set_source(me, &"proef", {})

	# A spirit falls far away: its reward lies there.
	ctx.bus.emit(&"mob.died", {"id": 7, "kind": "kaasdief", "pos": Vector3(-30, 1.2, 40), "by": 0, "source": &"", "reward": 6})
	_expect("reward dropped", purse.pickup_count() == 2, purse.pickups())

	# The wave is beaten: 4 and 6 lying, half is paid.
	var picked_before := _picked.size()
	ctx.bus.emit(&"waves.cleared", {"wave": 1, "of": 6, "flawless": true})
	_expect("swept up", purse.pickup_count() == 0 and purse.coins() == 90, [purse.pickup_count(), purse.coins()])
	_expect("swept by nobody", _picked.size() == picked_before + 2 and _picked[-1]["peer"] == 0, _picked)
	_expect("sweep reason", _changed[-1]["reason"] == &"veeg" and _changed[-1]["delta"] == 5, _changed[-1])

	# Too many coins: the newest join the nearest.
	purse.max_pickups = 3
	for index in 5:
		purse.drop(Vector3(-50 + index * 8, 1, 50), 1)
	_expect("capped", purse.pickup_count() == 3, purse.pickup_count())
	var worth := 0
	for pickup: Dictionary in purse.pickups():
		worth += int(pickup["amount"])
	_expect("nothing lost when capped", worth == 5, worth)

	ctx.bus.emit(&"match.reset", {})
	_expect("reset purse", purse.coins() == 150 and purse.pickup_count() == 0, [purse.coins(), purse.pickup_count()])
	_finish()


func _until(condition: Callable, timeout: float) -> void:
	var elapsed := 0.0
	while not condition.call() and elapsed < timeout:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()


func _seconds(count: float) -> void:
	await get_tree().create_timer(count).timeout


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[schatkist] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("SCHATKIST FAIL" if _failed else "SCHATKIST PASS")
	get_tree().quit(1 if _failed else 0)
