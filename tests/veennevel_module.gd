extends "res://core/module.gd"
## Checks the mist on the bog against what a kolver feels, on a small level
## built far above the real one: a boggy Veld with a firm Plein, a firm road,
## a road that is not firm, and a stream with water in it.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/toetsbank.tscn --with=veennevel:res://tests/veennevel_module.gd
##
## The mist must lie where a kolver sinks in and nowhere a kolver walks firm:
## not on the square, not on the firm road, not over open water, not in the
## hole of a field that has one. It ends softly, moves along when the square
## does, and what a kolver stirs up must reach the shader and settle again. It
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
## Open bog between the square and the stream.
const OPEN_BOG := Rect2(-1.0, -16.0, 5.0, 12.0)
## A second field beside the first, with a hole in it.
const HOLED_AT := Vector3(100.0, 0.0, 0.0)
const HOLE := Vector2(12.0, 12.0)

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
var _holed: Veld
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
	_holed = Veld.new()
	_holed.size = Vector2i(40, 40)
	_holed.boggy = true
	_holed.hole = HOLE
	_holed.position = HOLED_AT
	level.add_child(_holed)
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

	_expect("a headless host builds no mist", _sheet(_veld) == null, _sheet(_veld))
	_check_where()
	await _check_feel()
	_check_moved()
	await _check_sheet()

	print("VEENNEVEL FAIL" if _failed else "VEENNEVEL PASS")
	get_tree().quit(1 if _failed else 0)


## Where the mist may lie, seen from above.
func _check_where() -> void:
	var open := _mist_over(OPEN_BOG)
	_expect("mist all over open bog", open.x > 0.4 and open.y > 0.99, open)
	var square := _mist_over(Rect2(PLEIN_AT.x - PLEIN_SIZE.x * 0.5, PLEIN_AT.z - PLEIN_SIZE.y * 0.5, PLEIN_SIZE.x, PLEIN_SIZE.y))
	_expect("no mist on the square", square.y == 0.0, square)
	var firm := _mist_over(Rect2(-18.0, FIRM_ROAD_Z - ROAD_WIDTH * 0.5, 36.0, ROAD_WIDTH))
	_expect("no mist on the firm road", firm.y == 0.0, firm)
	var soft := _mist_over(Rect2(-14.0, SOFT_ROAD_Z - 0.5, 24.0, 1.0))
	_expect("mist on the road that is not firm", soft.x > 0.4, soft)
	var wettest := 0.0
	for step in 40:
		var at := Vector3(STREAM_X, 0.0, -19.0 + step * 0.5)
		for side in range(-20, 21):
			var beside := at + Vector3(side * 0.1, 0.0, 0.0)
			if _stream.lowering(_stream.distance_to(BASE + beside)) > -WATER_Y:
				wettest = maxf(wettest, _veld.mist_at(BASE + beside))
	_expect("no mist over open water", wettest == 0.0, wettest)
	var banks := _mist_over(Rect2(STREAM_X + 4.0, -14.0, 1.0, 12.0))
	_expect("mist on the banks beside the water", banks.y > 0.4, banks)
	var from_edge: Array[float] = []
	for step in 7:
		from_edge.append(_veld.mist_at(BASE + PLEIN_AT + Vector3(PLEIN_SIZE.x * 0.5 + step * 0.5, 0.0, 0.0)))
	var rising := true
	for step in range(1, from_edge.size()):
		rising = rising and from_edge[step] >= from_edge[step - 1] and from_edge[step] - from_edge[step - 1] < 0.45
	_expect("the mist comes up softly beside the square", rising and from_edge[-1] > 0.5, from_edge)
	_expect("no mist off the field", _veld.mist_at(BASE + Vector3(25.0, 0.0, 0.0)) == 0.0, "")
	_expect("no mist in the hole of a field", _holed.mist_at(BASE + HOLED_AT) == 0.0, _holed.mist_at(BASE + HOLED_AT))
	var beside_hole := _holed.mist_at(BASE + HOLED_AT + Vector3(HOLE.x * 0.5 + 6.0, 0.0, 0.0))
	_expect("mist beside that hole", beside_hole > 0.9, beside_hole)


## The kolver sinks in where the mist lies, and walks firm where none may.
func _check_feel() -> void:
	var misty := 0
	for at: Vector3 in [Vector3(1, 0, -10), Vector3(-16, 0, 2), Vector3(4, 0, 3), Vector3(-6, 0, SOFT_ROAD_Z), Vector3(17, 0, -9)]:
		if _veld.mist_at(BASE + at) <= 0.0:
			continue
		misty += 1
		await _place(at)
		_expect("a kolver sinks in where mist lies at %s" % at, _kolvers.on_bog_local(), _me.global_position - BASE)
	_expect("mist at most of the places asked", misty >= 4, misty)
	for at: Vector3 in [PLEIN_AT, Vector3(0.0, 0.0, FIRM_ROAD_Z)]:
		await _place(at)
		_expect("a kolver walks firm at %s, where no mist lies" % at,
				not _kolvers.on_bog_local() and _veld.mist_at(BASE + at) == 0.0, _me.global_position - BASE)


## Move the square and build the field again: the mist follows.
func _check_moved() -> void:
	_plein.position = PLEIN_MOVED
	_veld.rebuild_button.call()
	var now := _mist_over(Rect2(PLEIN_MOVED.x - PLEIN_SIZE.x * 0.5, PLEIN_MOVED.z - PLEIN_SIZE.y * 0.5, PLEIN_SIZE.x, PLEIN_SIZE.y))
	_expect("no mist where the square was moved to", now.y == 0.0, now)
	var before := _veld.mist_at(BASE + Vector3(PLEIN_AT.x - 2.0, 0.0, PLEIN_AT.z))
	_expect("mist where the square was", before > 0.9, before)


## The sheet itself, laid by hand because a headless host lays none: it
## carries the map and the look, and shows where kolvers wade.
func _check_sheet() -> void:
	_veld.lay_mist()
	var sheet := _sheet(_veld)
	_expect("the mist is one sheet over the field", sheet != null and sheet.get_aabb().size.x >= 40.0, sheet)
	if sheet == null:
		return
	var look := sheet.material_override as ShaderMaterial
	_expect("the sheet has the map of the bog", look.get_shader_parameter(&"bog") is Texture2D, "")
	_veld.mist_glow = 0.123
	_expect("a property reaches the shader at once", is_equal_approx(look.get_shader_parameter(&"glow"), 0.123), look.get_shader_parameter(&"glow"))
	_expect("nothing stirs it yet", look.get_shader_parameter(&"stirs") == 0, look.get_shader_parameter(&"stirs"))

	var first := BASE + Vector3(4.0, 0.0, 0.0)
	var second := BASE + Vector3(-16.0, 0.0, 2.0)
	for frame in 60:
		first.x += 0.02
		_veld.stir(PackedVector3Array([first, second, BASE + HOLED_AT]))
		await get_tree().process_frame
	var places: PackedVector4Array = look.get_shader_parameter(&"stir_place")
	var strengths: PackedFloat32Array = look.get_shader_parameter(&"stir_strength")
	_expect("two kolvers stir it, not the one off the field", look.get_shader_parameter(&"stirs") == 2, look.get_shader_parameter(&"stirs"))
	_expect("at the place of the first", Vector2(places[0].x - first.x, places[0].y - first.z).length() < 0.05, places[0])
	_expect("with a wake behind it", places[0].z < places[0].x - 0.2, places[0])
	_expect("and none behind one that stands still", Vector2(places[1].x - places[1].z, places[1].y - places[1].w).length() < 0.01, places[1])
	_expect("it grows strong", strengths[0] > 0.3, strengths)

	for frame in 1200:
		if look.get_shader_parameter(&"stirs") == 0:
			break
		_veld.stir(PackedVector3Array())
		await get_tree().process_frame
	_expect("it settles when nobody wades", look.get_shader_parameter(&"stirs") == 0, look.get_shader_parameter(&"stirs"))
	_veld.mist = false
	await get_tree().process_frame
	await get_tree().process_frame
	_expect("mist off: no sheet", _sheet(_veld) == null and _veld.mist_at(BASE + Vector3(1, 0, -10)) == 0.0, _sheet(_veld))


## The least and the most mist over a part of the test level.
func _mist_over(area: Rect2) -> Vector2:
	var found := Vector2(INF, 0.0)
	for i in 25:
		for j in 25:
			var at := area.position + area.size * Vector2(i, j) / 24.0
			var mist := _veld.mist_at(BASE + Vector3(at.x, 0.0, at.y))
			found = Vector2(minf(found.x, mist), maxf(found.y, mist))
	return found


func _sheet(veld: Veld) -> MeshInstance3D:
	for child in veld.get_children(true):
		if child is MeshInstance3D and child.name.begins_with("Veennevel"):
			return child
	return null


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
