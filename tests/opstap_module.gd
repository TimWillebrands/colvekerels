extends "res://core/module.gd"
## Can a kolver get onto a deck? Checks the ways on that building out leans
## on, on a small level far above the real one: a boggy Veld, a firm Plein, a
## deck against the Plein, a deck alone in the bog and a two-step stair of
## decks.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/toetsbank.tscn --with=opstap:res://tests/opstap_module.gd
##
## Prints OPSTAP PASS or OPSTAP FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Vlonder = preload("res://modules/bouwsels/vlonder.tscn")

const BASE := Vector3(0.0, 400.0, 0.0)
## A deck's top above the ground it stands on, and what stacking adds.
const DECK_TOP := 0.5
const STACK := 1.0
## The Plein lies south of the origin; its north edge is at z = 4.
const PLEIN_AT := Vector3(0.0, 0.0, 9.0)
const PLEIN_SIZE := Vector2(10.0, 10.0)
const DECK_AT_PLEIN := Vector3(0.0, 0.0, 3.0)
const DECK_IN_BOG := Vector3(0.0, 0.0, -8.0)
## The stair: a deck, and beside it one deck on another.
const STAIR_LOW := Vector3(8.0, 0.0, -6.0)
const STAIR_UNDER := Vector3(8.0, 0.0, -8.0)
const STAIR_HIGH := Vector3(8.0, STACK, -8.0)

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


## The "arena" service, with the Plein built here among its firm ground.
class ArenaStandIn extends RefCounted:
	var real: Object
	var extra: Array = []

	func markers(group: StringName) -> Array:
		var found: Array = real.markers(group) if real != null else []
		if group == &"vaste_grond":
			found = found + extra
		return found

	func spawn_point(index: int) -> Vector3:
		return real.spawn_point(index)

	func spawn_yaw(index: int) -> float:
		return real.spawn_yaw(index)

	func open(path: String) -> void:
		real.open(path)


var _brain := ScriptedBrain.new()
var _arena := ArenaStandIn.new()
var _kolvers: Object
var _me: Kolver
var _failed := false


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
	for at: Vector3 in [DECK_AT_PLEIN, DECK_IN_BOG, STAIR_LOW, STAIR_UNDER, STAIR_HIGH]:
		var deck: Node3D = Vlonder.instantiate()
		deck.position = BASE + at
		add_child(deck)
	_arena.real = ctx.service(&"arena")
	_arena.extra = [plein]
	ctx.provide(&"arena", _arena)
	_run()


func _run() -> void:
	_kolvers = ctx.service(&"kolvers")
	_kolvers.set_local_brain(_brain)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = _kolvers.local_kolver()
	ctx.bus.emit(&"arena.loaded", {"path": "opstap"})

	var walked := await _reaches(Vector3(0.0, 0.0, 7.0), DECK_AT_PLEIN, false, 180)
	_expect("walks from the square onto a deck without a jump", walked, _where())
	var waded := await _reaches(Vector3(0.0, 0.0, -5.0), DECK_IN_BOG, false, 600)
	_expect("wades out of the bog onto a deck without a jump", waded, _where())
	var hopped := await _reaches(Vector3(0.0, 0.0, -5.0), DECK_IN_BOG, true, 600)
	_expect("gets out of the bog onto a deck with the jump held too", hopped, _where())
	var stepped := await _reaches(STAIR_LOW + Vector3.UP * DECK_TOP, STAIR_HIGH, false, 180)
	_expect("a stacked deck is too high to walk onto", not stepped, _where())
	var climbed := await _reaches(STAIR_LOW + Vector3.UP * DECK_TOP, STAIR_HIGH, true, 180)
	_expect("jumps from a deck onto a stacked one", climbed, _where())
	var from_bog := await _reaches(Vector3(5.0, 0.0, -8.0), STAIR_HIGH, true, 600)
	_expect("a stacked deck is out of reach from the bog", not from_bog, _where())

	print("OPSTAP FAIL" if _failed else "OPSTAP PASS")
	get_tree().quit(1 if _failed else 0)


## Stand at `from`, head straight for the deck at `deck` for at most `ticks`
## (holding the jump when `jump`), and say whether the kolver came to stand on it.
func _reaches(from: Vector3, deck: Vector3, jump: bool, ticks: int) -> bool:
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + from + Vector3.UP * 0.05))
	await _ticks(20)
	var to := deck - from
	_brain.yaw = atan2(-to.x, -to.z)
	_brain.move = Vector2(0.0, 1.0)
	_brain.jump = jump
	var top := deck.y + DECK_TOP
	var on := false
	for tick in ticks:
		await _ticks(1)
		var at := _me.global_position - BASE
		on = _me.on_floor() and absf(at.y - top) < 0.1 and absf(at.x - deck.x) < 1.0 and absf(at.z - deck.z) < 1.0
		if on:
			break
	_brain.move = Vector2.ZERO
	_brain.jump = false
	return on


func _where() -> String:
	var at := _me.global_position - BASE
	return "(%.2f, %.2f, %.2f)" % [at.x, at.y, at.z]


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[opstap] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true
