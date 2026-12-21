extends "res://core/module.gd"
## Checks the mist on the bog against what a kolver feels, on a small level
## built far above the real one: a boggy Veld with a firm Plein, a firm road,
## a road that is not firm, and a stream with water in it.
##
##   godot --headless --path . -- --solo --ruleset=speelgoed --with=veennevel:res://tests/veennevel_module.gd
##
## The mist must rise where a kolver sinks in and nowhere a kolver walks
## firm: not on the square, not on the firm road, not over open water. It
## wraps the "arena" service so the kolvers module finds the firm pieces built
## here. Prints VEENNEVEL PASS or VEENNEVEL FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")

const BASE := Vector3(0.0, 400.0, 0.0)
const PLEIN_AT := Vector3(-10.0, 0.0, -8.0)
const PLEIN_SIZE := Vector2(12.0, 12.0)
## Where the square goes when it is moved.
const PLEIN_MOVED := Vector3(0.0, 0.0, -8.0)
## Two roads running east-west, one firm, one not.
const FIRM_ROAD_Z := 8.0
const SOFT_ROAD_Z := 14.0
const ROAD_WIDTH := 3.0
## A stream running north-south, and the water's surface below the field.
const STREAM_X := 12.0
const WATER_Y := -0.45
## Open bog between the square and the stream: x from, x to, z from, z to.
const OPEN_BOG := [-2.0, 5.0, -16.0, -4.0]

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false}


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


var _arena := ArenaStandIn.new()
var _kolvers: Object
var _me: Kolver
var _veld: Veld
var _plein: Plein
var _stream: Sloot
var _failed := false


func _module_start() -> void:
	var level := Node3D.new()
	level.position = BASE
	_veld = Veld.new()
	_veld.size = Vector2i(40, 40)
	_veld.boggy = true
	level.add_child(_veld)
	_plein = Plein.new()
	_plein.size = PLEIN_SIZE
	_plein.position = PLEIN_AT
	level.add_child(_plein)
	var firm_road := _road(level, FIRM_ROAD_Z, true)
	var soft_road := _road(level, SOFT_ROAD_Z, false)
	_stream = Sloot.new()
	_stream.curve = Curve3D.new()
	_stream.curve.add_point(Vector3(STREAM_X, 0.0, -20.0))
	_stream.curve.add_point(Vector3(STREAM_X, 0.0, 4.0))
	_stream.width = 3.0
	level.add_child(_stream)
	var water := Water.new()
	water.size = Vector2(40, 40)
	water.position = Vector3(0.0, WATER_Y, 0.0)
	level.add_child(water)
	add_child(level)

	_arena.real = ctx.service(&"arena")
	_arena.extra = [_plein, firm_road, soft_road]
	ctx.provide(&"arena", _arena)
	_run()


func _run() -> void:
	_kolvers = ctx.service(&"kolvers")
	_kolvers.set_local_brain(StillBrain.new())
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = _kolvers.local_kolver()
	ctx.bus.emit(&"arena.loaded", {"path": "veennevel"})

	var sources := _veld.mist_sources()
	_expect("a headless host builds no mist", _particles() == 0, _particles())
	_check_where(sources)
	await _check_feel(sources)
	await _check_moved()

	print("VEENNEVEL FAIL" if _failed else "VEENNEVEL PASS")
	get_tree().quit(1 if _failed else 0)


## Where the mist rises, seen from above.
func _check_where(sources: PackedVector3Array) -> void:
	var open := _within(sources, func(p: Vector3) -> bool:
		return p.x >= OPEN_BOG[0] and p.x <= OPEN_BOG[1] and p.z >= OPEN_BOG[2] and p.z <= OPEN_BOG[3])
	var area: float = (OPEN_BOG[1] - OPEN_BOG[0]) * (OPEN_BOG[3] - OPEN_BOG[2])
	_expect("mist rises all over open bog", open.size() >= area * 0.6, "%d sources on %d m²" % [open.size(), area])
	var on_square := _within(sources, func(p: Vector3) -> bool: return _plein.covers(BASE + p))
	_expect("no mist on the square", on_square.is_empty(), on_square)
	var on_firm_road := _within(sources, func(p: Vector3) -> bool:
		return absf(p.z - FIRM_ROAD_Z) <= ROAD_WIDTH * 0.5 and absf(p.x) < 18.0)
	_expect("no mist on the firm road", on_firm_road.is_empty(), on_firm_road)
	var on_soft_road := _within(sources, func(p: Vector3) -> bool:
		return absf(p.z - SOFT_ROAD_Z) <= ROAD_WIDTH * 0.5 and absf(p.x) < 18.0)
	_expect("mist on the road that is not firm", on_soft_road.size() >= 20, "%d sources" % on_soft_road.size())
	var on_water := _within(sources, func(p: Vector3) -> bool:
		return _stream.lowering(_stream.distance_to(BASE + p)) > -WATER_Y)
	_expect("no mist over open water", on_water.is_empty(), on_water)
	var beside_water := _within(sources, func(p: Vector3) -> bool:
		return absf(p.x - STREAM_X) < 6.0 and p.z < 0.0)
	_expect("mist on the banks beside the water", beside_water.size() >= 20, "%d sources" % beside_water.size())


## The kolver sinks in where the mist rises, and walks firm where it does not.
func _check_feel(sources: PackedVector3Array) -> void:
	for index in [0, sources.size() / 3, sources.size() / 2, sources.size() * 2 / 3, sources.size() - 1]:
		var at := sources[index]
		await _place(Vector3(at.x, 0.0, at.z))
		_expect("a kolver sinks in where mist rises at %s" % at, _kolvers.on_bog_local(), _me.global_position - BASE)
	for at: Vector3 in [PLEIN_AT, Vector3(0.0, 0.0, FIRM_ROAD_Z)]:
		await _place(at)
		_expect("a kolver walks firm at %s, where no mist rises" % at, not _kolvers.on_bog_local(), _me.global_position - BASE)


## Move the square and build the field again: the mist follows.
func _check_moved() -> void:
	_plein.position = PLEIN_MOVED
	_veld.rebuild_button.call()
	var sources := _veld.mist_sources()
	var on_square := _within(sources, func(p: Vector3) -> bool: return _plein.covers(BASE + p))
	_expect("no mist where the square was moved to", on_square.is_empty(), on_square)
	var old_spot := _within(sources, func(p: Vector3) -> bool:
		return Vector2(p.x - (PLEIN_AT.x - 3.0), p.z - PLEIN_AT.z).length() < 2.0)
	_expect("mist where the square was", old_spot.size() >= 6, "%d sources" % old_spot.size())


## The sources, relative to the test level, for which `test` holds.
func _within(sources: PackedVector3Array, test: Callable) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for source in sources:
		var at := source - BASE
		if test.call(at):
			found.append(at)
	return found


func _particles() -> int:
	var count := 0
	for child in _veld.get_children(true):
		if child is GPUParticles3D:
			count += 1
	return count


func _road(level: Node3D, z: float, firm: bool) -> Straat:
	var pad := Pad.new()
	pad.curve = Curve3D.new()
	pad.curve.add_point(Vector3(-20.0, 0.0, z))
	pad.curve.add_point(Vector3(20.0, 0.0, z))
	pad.width = ROAD_WIDTH
	level.add_child(pad)
	var straat := Straat.new()
	straat.firm = firm
	pad.add_child(straat)
	return straat


## Stand still at a spot on the test level.
func _place(at: Vector3) -> void:
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + at + Vector3.UP * 0.05))
	for tick in 20:
		await get_tree().physics_frame


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[veennevel] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true
