extends "res://core/module.gd"
## Checks the ways up that need no blast: stairs (trap) and ladders. Builds
## them through the real "structures" service on a bog far above the level,
## then walks and climbs with a scripted kolver:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=speelgoed \
##     --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=navigatie:res://tests/navigatie_module.gd
##
## Stairs: aimed at a deck's edge a trap joins it rising away from the deck
## (the wheel's next way goes down instead), a second trap joins the top of
## the first and a deck the top of the second. The kolver walks from the low
## deck up both traps onto the deck two levels higher without leaving the
## ground for more than a moment, and back down.
##
## Prints NAVIGATIE PASS or NAVIGATIE FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")

const BASE := Vector3(0.0, 450.0, 0.0)
## A deck's top above its origin, and one level of stacking.
const DECK_TOP := 0.5
const LEVEL := 1.0
## The low deck of the stairs.
const STAIRS_AT := Vector3(0.0, 0.0, -6.0)
## Ticks in a row in the air that still count as walking, not hopping.
const MOMENT := 3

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
var _kolvers: Object
var _structures: Object
var _built: Array[int] = []
var _failed := false


func _module_start() -> void:
	ctx.bus.on(&"structure.built", func(data: Dictionary) -> void: _built.append(int(data["id"])))
	var veld := Veld.new()
	veld.size = Vector2i(40, 40)
	veld.boggy = true
	veld.position = BASE
	add_child(veld)
	_kolvers = ctx.service(&"kolvers")
	_structures = ctx.service(&"structures")
	if _kolvers == null or _structures == null:
		_expect("the kolvers and structures services are there", false, "add --with=bouwsels:res://modules/bouwsels/bouwsels.tscn")
		_finish()
		return
	_kolvers.set_local_brain(_brain)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = _kolvers.local_kolver()
	await _ticks(5)
	await _stairs()
	_finish()


# --- stairs --------------------------------------------------------------------

func _stairs() -> void:
	var low := STAIRS_AT
	await _stand(low + Vector3(3, 0, 3))
	var deck := await _build("vlonder", Transform3D(Basis.IDENTITY, BASE + low))
	if deck < 0:
		return
	var edge := low + Vector3(0, DECK_TOP, 1)
	var up: Dictionary = _snap("trap", edge, Vector3.BACK)
	_expect_at("aimed at a deck's edge, a trap joins it rising away from the deck", up, low + Vector3(0, 0, 2), Basis.IDENTITY)
	var down: Dictionary = _snap("trap", edge, Vector3.BACK, 1)
	_expect_at("the wheel's next way turns it to go down from the edge", down, low + Vector3(0, -LEVEL, 2), Basis(Vector3.UP, PI))
	var first := await _build("trap", up["xf"])
	if first < 0:
		return
	await _stand(low + Vector3(3, 0, 5))
	var next: Dictionary = _snap("trap", low + Vector3(0, DECK_TOP + LEVEL, 3), Vector3.BACK)
	_expect_at("the next trap joins the top of the first", next, low + Vector3(0, LEVEL, 4), Basis.IDENTITY)
	var second := await _build("trap", next["xf"])
	if second < 0:
		return
	var landing: Dictionary = _snap("vlonder", low + Vector3(0, DECK_TOP + 2 * LEVEL, 5), Vector3.BACK)
	_expect_at("a deck joins the top of the second trap", landing, low + Vector3(0, 2 * LEVEL, 6), Basis.IDENTITY)
	var high := await _build("vlonder", landing["xf"])
	if high < 0:
		return

	var high_at := low + Vector3(0, 2 * LEVEL, 6)
	var walk := await _walk(low + Vector3(0, DECK_TOP, -0.3), PI, high_at, 240)
	_expect("walks from a deck up two traps onto the deck two levels higher", walk["on"], walk["where"])
	_expect("without leaving the ground on the way up", walk["air"] <= MOMENT, "%d ticks in the air at most" % walk["air"])
	var back := await _walk(high_at + Vector3(0, DECK_TOP, 0.3), 0.0, low, 240)
	_expect("walks back down onto the low deck", back["on"], back["where"])
	_expect("without leaving the ground on the way down", back["air"] <= MOMENT, "%d ticks in the air at most" % back["air"])


# --- helpers -------------------------------------------------------------------

## Aims at `target` (relative to BASE) from three metres out along `out` and
## one and a half up, the way a player looks at a free socket, and snaps.
func _snap(kind: String, target: Vector3, out: Vector3, variant := 0) -> Dictionary:
	var eye := BASE + target + out * 3.0 + Vector3.UP * 1.5
	var at := BASE + target + Vector3.DOWN * 0.05
	return _structures.snap(kind, {"origin": eye, "dir": (at - eye).normalized(), "yaw": 0.0}, 0, variant)


func _expect_at(what: String, snapped: Dictionary, origin: Vector3, basis: Basis) -> void:
	var xf: Transform3D = snapped["xf"]
	var good: bool = snapped["on_socket"] and xf.origin.distance_to(BASE + origin) < 0.01 \
		and xf.basis.z.distance_to(basis.z) < 0.01 and xf.basis.y.distance_to(basis.y) < 0.01
	_expect(what, good, "%s at %s facing %s" % ["on a socket" if snapped["on_socket"] else "on the grid", xf.origin - BASE, xf.basis.z])


func _build(kind: String, xf: Transform3D) -> int:
	var before := _built.size()
	_structures.request_build(kind, xf)
	await _ticks(2)
	if _built.size() == before:
		_expect("build %s at %s" % [kind, xf.origin - BASE], false, _structures.can_place(kind, xf))
		return -1
	return _built.back()


## Stand still at `at` (relative to BASE), with no input.
func _stand(at: Vector3) -> void:
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_brain.crouch = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + at + Vector3.UP * 0.05))
	await _ticks(20)


## Stand at `from`, look along `yaw`, hold forward until the kolver stands on
## the deck whose origin is `deck`, then let go and let it come to rest.
## {on: still on that deck at rest, where, air: most ticks in a row it was in
## the air on the way}.
func _walk(from: Vector3, yaw: float, deck: Vector3, ticks: int) -> Dictionary:
	await _stand(from)
	_brain.yaw = yaw
	_brain.move = Vector2(0, 1)
	var air := 0
	var longest := 0
	for tick in ticks:
		await _ticks(1)
		air = 0 if _me.on_floor() else air + 1
		longest = maxi(longest, air)
		if _on_deck(deck):
			break
	_brain.move = Vector2.ZERO
	await _ticks(45)
	return {"on": _on_deck(deck), "where": _where(), "air": longest}


func _on_deck(deck: Vector3) -> bool:
	var at := _me.global_position - BASE
	return _me.on_floor() and absf(at.y - deck.y - DECK_TOP) < 0.1 \
		and absf(at.x - deck.x) < 1.0 and absf(at.z - deck.z) < 1.0


func _where() -> String:
	var at := _me.global_position - BASE
	return "(%.2f, %.2f, %.2f)" % [at.x, at.y, at.z]


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[navigatie] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("NAVIGATIE FAIL" if _failed else "NAVIGATIE PASS")
	get_tree().quit(1 if _failed else 0)
