extends "res://core/module.gd"
## Checks land with height (`Landvorm` and what `Veld` and `Pad` make of it) on
## tests/landschap_baan.tscn: the ground that collides is the ground that is
## drawn; a road over a hill is level across and a spirit walks it with its feet
## on the ground; a kolver walks up the gentle side of a ridge, cannot stand on
## the steep one and surfs along it; balls roll down and none falls through; a
## tower may stand on a terp and not on a slope. Prints LANDSCHAP PASS or
## LANDSCHAP FAIL: why, and quits.
##
##   --level=res://tests/landschap_baan.tscn --with=geesten:res://modules/geesten/geesten.tscn
##   --with=torens:res://modules/torens/torens.tscn --with=test:res://tests/landschap_module.gd

const Layers = preload("res://core/layers.gd")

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
var _problems: PackedStringArray = []
var _field: Node
var _pad: Node


func _module_setup() -> void:
	ctx.bus.on(&"arena.loaded", _on_loaded)


func _on_loaded(_data: Dictionary) -> void:
	await _ticks(4)
	var arena := ctx.service(&"arena")
	_field = arena.markers(&"veld")[0]
	_pad = arena.markers(&"pad")[0]
	_check_ground()
	_check_road(arena)
	_check_towers()
	await _check_spirit()
	await _check_balls()
	await _check_kolver()
	print("LANDSCHAP PASS" if _problems.is_empty() else "LANDSCHAP FAIL: " + "; ".join(_problems.slice(0, 12)))
	get_tree().quit(0 if _problems.is_empty() else 1)


func _check_ground() -> void:
	var worst := 0.0
	var where := Vector3.ZERO
	for x in range(-43, 44):
		for z in range(-43, 44):
			var at := Vector3(x + 0.37, 0.0, z + 0.21)
			var off := absf(_solid(at) - _field.ground_at(at))
			if off > worst:
				worst = off
				where = at
	print("[landschap] drawn and solid ground differ %.2f m at most, at %s" % [worst, where])
	_expect(worst < 0.1, "the drawn ground lies %.2f m from the solid one at %s" % [worst, where])
	_expect(absf(_solid(Vector3(24, 0, 6)) - 2.0) < 0.01 and absf(_solid(Vector3(28, 0, 8)) - 2.0) < 0.05, "the terp is not level at 2 m")
	_expect(_solid(Vector3(-12, 0, 30)) < -1.5, "the hollow is not there")
	_expect(_solid(Vector3(-25, 0, 0)) > 5.0, "the ridge is not there")


func _check_road(arena: Object) -> void:
	var lowest := INF
	var highest := -INF
	var steepest := 0.0
	var d := 1.0
	while d < _pad.length() - 1.0:
		var p: Vector3 = _pad.point_at(d)
		lowest = minf(lowest, p.y)
		highest = maxf(highest, p.y)
		steepest = maxf(steepest, absf(_pad.point_at(d + 1.0).y - p.y))
		for side: float in [-1.0, 0.0, 1.0]:
			var at: Vector3 = p + _pad.side_at(d) * side * _pad.width * 0.45
			_expect(absf(_solid(at) - p.y) < 0.16, "the road hangs %.2f m off the ground at %.0f m, side %.0f" % [p.y - _solid(at), d, side])
		_expect(_pad.covers(p + Vector3.UP * 3.0), "the road does not cover its own middle at %.0f m" % d)
		_expect(absf(_pad.nearest_offset(p) - d) < 0.3, "nearest_offset is off at %.0f m" % d)
		d += 1.0
	print("[landschap] the road runs from %.1f to %.1f m high, steepest %.0f%%" % [lowest, highest, steepest * 100.0])
	_expect(highest - lowest > 1.5, "the road does not climb")
	var runs: PackedVector3Array = _pad.runs_near(_pad.point_at(30.0), 4.0)
	_expect(runs.size() > 0, "no runs of road near its middle")
	for run in runs:
		_expect(absf(run.y - _pad.point_at(_pad.nearest_offset(run)).y) < 0.2, "a run of the road lies at another height")
	_expect(arena.markers(&"vaste_grond").any(func(piece: Node) -> bool: return piece.covers(Vector3(24, 2, 6))), "the terp is not firm")


func _check_towers() -> void:
	var towers := ctx.service(&"towers")
	towers.set(&"reach", 1000.0)
	towers.set(&"max_ground_height", 100.0)
	var good: Dictionary = towers.can_place("pijltoren", Vector3(25, 2, 7))
	_expect(good["ok"], "no tower may stand on the terp: %s" % good)
	_expect(not towers.can_place("pijltoren", Vector3(-22.5, 4, 0))["ok"], "a tower may stand on a surf slope")


func _check_spirit() -> void:
	var mobs := ctx.service(&"mobs")
	var id: int = mobs.spawn("kaasdief", 0, 1.0)
	mobs.soorten[0].speed = 12.0
	var worst := 0.0
	var furthest := 0.0
	for tick in 60 * 20:
		await _ticks(1)
		var at: Variant = mobs.position_of(id)
		if at == null:
			break
		furthest = mobs.progress_of(id)
		var feet: float = at.y - mobs._geesten[id].centre_height
		worst = maxf(worst, absf(feet - _solid(at)))
	print("[landschap] a spirit walked %.0f of %.0f m, feet at most %.2f m off the ground" % [furthest, _pad.length(), worst])
	_expect(furthest > _pad.length() - 2.0, "the spirit stopped at %.0f m" % furthest)
	_expect(worst < 0.2, "the spirit's feet are %.2f m off the ground" % worst)


func _check_balls() -> void:
	var balls := ctx.service(&"balls")
	var rolled: int = balls.spawn_ball(Vector3(-22.0, 9.0, 0.0), Vector3.ZERO)
	var many: Array[int] = []
	for x in range(-40, 41, 16):
		for z in range(-40, 41, 16):
			many.append(balls.spawn_ball(Vector3(x, 14.0, z), Vector3(3, -30, 2)))
	var under := {}
	for tick in 420:
		await _ticks(1)
		for id in many:
			var place: Variant = balls.ball_position(id)
			# A ball may roll off the edge of the field; under it is what counts.
			if place != null and maxf(absf(place.x), absf(place.z)) < 44.5 and place.y < _field.ground_at(place) - 0.1:
				under[id] = place
	var at: Variant = balls.ball_position(rolled)
	_expect(at != null and at.x > -18.0 and at.y < 1.0, "a ball on the steep side did not roll down: %s" % at)
	_expect(under.is_empty(), "%d of %d balls fell through the ground: %s" % [under.size(), many.size(), under])


func _check_kolver() -> void:
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await _ticks(1)
	var me: Object = kolvers.local_kolver()
	# Up the gentle side, from the west.
	_brain.yaw = -PI / 2.0
	_put(me, Vector3(-41.0, _solid(Vector3(-41, 0, 5)) + 0.1, 5.0))
	_brain.move = Vector2(0, 1)
	var top := 0.0
	for tick in 240:
		await _ticks(1)
		top = maxf(top, me.global_position.y)
	_expect(top > 5.0, "a kolver walks up the gentle side only to %.1f m" % top)
	# Standing still on the steep one: it slides off.
	_brain.move = Vector2.ZERO
	_put(me, Vector3(-22.0, _solid(Vector3(-22, 0, 0)) + 0.3, 0.0))
	await _ticks(150)
	_expect(me.global_position.y < 1.5, "a kolver stands on the steep side at %.1f m" % me.global_position.y)
	# Surfing along it, south, with the ridge on the right hand.
	var ridge := func(z: float) -> float: return lerpf(7.5, 4.0, (z + 38.0) / 76.0)
	_put(me, Vector3(-22.8, _solid(Vector3(-22.8, 0, -30)) + 0.6, -30.0))
	me.velocity = Vector3(0.0, 0.0, 8.0)
	_brain.yaw = PI
	var ticks := 0
	var fastest := 0.0
	var last_z := -30.0
	for tick in 600:
		await _ticks(1)
		if tick > 30 and me.floor_type != SUCC.FloorType.RAMP and me.global_position.y < _solid(me.global_position) + 0.3:
			break
		last_z = me.global_position.z
		if me.floor_type == SUCC.FloorType.RAMP:
			ticks += 1
			fastest = maxf(fastest, me.velocity.length())
		_brain.yaw = atan2(-me.velocity.x, -me.velocity.z)
		var below: float = ridge.call(last_z) - me.global_position.y
		_brain.move = Vector2(1, 0) if below - 2.2 - 0.25 * me.velocity.y > 0.0 else Vector2.ZERO
		if last_z > 28.0:
			break
	_brain.move = Vector2.ZERO
	print("[landschap] surfed %.0f m of the ridge, %.1f s on it, fastest %.1f m/s" % [last_z + 30.0, ticks / 60.0, fastest])
	_expect(last_z > 20.0, "the surf along the ridge ends after %.0f m" % (last_z + 30.0))
	_expect(fastest > 8.0, "the surf along the ridge gives no speed: %.1f m/s" % fastest)


func _put(me: Object, at: Vector3) -> void:
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, at))


## The height of the ground that collides.
func _solid(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 40.0, at.z), Vector3(at.x, -20.0, at.z), Layers.WORLD)
	var hit: Dictionary = get_viewport().world_3d.direct_space_state.intersect_ray(query)
	return hit["position"].y if not hit.is_empty() else -INF


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(ok: bool, why: String) -> void:
	if not ok:
		_problems.append(why)
