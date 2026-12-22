extends "res://core/module.gd"
## Checks that the park level plays: one lane from the park gate to the
## pavilion, level and clear, dry where it crosses the stream; six start spots
## on firm ground; twenty cheeses at the lane's end; bends that lie so close
## that one tower covers the lane more than once, with real room for the towers
## there; and the open corner beside the start for the guild table and the gate.
## Prints WARANDE PASS or WARANDE FAIL: why, and quits.
##
##   --level=res://levels/warande.tscn --with=torens:res://modules/torens/torens.tscn --with=warande:res://tests/warande_module.gd

const Layers = preload("res://core/layers.gd")

## Spots between two stretches where a player should be able to build.
const TOWER_SPOTS: Array[Vector3] = [
	Vector3(-10.0, 0.0, -21.0), Vector3(-26.5, 0.0, -9.0), Vector3(21.5, 0.0, -20.0),
	Vector3(23.6, 0.0, -4.5), Vector3(22.2, 0.0, 2.6),
]
## Metres of lane an arrow tower covers when it stands between two stretches.
## Beside one straight stretch it is about 20.
const DOUBLE_COVER := 28.0
## The guild table and the gate to the hub, and how far before each somebody stands to use it.
const USED_FROM := {&"gildetafel": 1.6, &"tochtpoort": 2.5}

var _problems: PackedStringArray = []


func _module_setup() -> void:
	ctx.bus.on(&"arena.loaded", _on_loaded)


func _on_loaded(_data: Dictionary) -> void:
	for i in 4:
		await get_tree().physics_frame
	var arena := ctx.service(&"arena")
	var pads: Array = arena.markers(&"pad")
	var markets: Array = arena.markers(&"kaasmarkt")
	_expect(pads.size() == 1 and markets.size() == 1, "one lane and one pavilion, found %d and %d" % [pads.size(), markets.size()])
	if _problems.is_empty():
		_check_lane(pads[0], arena)
		_check_market(pads[0], markets[0])
		_check_firm(arena)
		_check_towers(pads[0], arena)
	if _problems.is_empty():
		print("WARANDE PASS")
	else:
		print("WARANDE FAIL: " + "; ".join(_problems.slice(0, 12)))
	get_tree().quit(0 if _problems.is_empty() else 1)


func _check_lane(pad: Node, arena: Object) -> void:
	var length: float = pad.length()
	print("[warande] lane %.1f m, width %.1f" % [length, pad.width])
	_expect(length > 220.0 and length < 260.0, "lane length %.1f" % length)
	var over_water := 0
	var crossings := 0
	var was_over := false
	var d := 0.0
	while d <= length:
		var p: Vector3 = pad.point_at(d)
		_expect(absf(p.y) < 0.01, "lane not level at %.0f m" % d)
		# Five lines along the lane: ground at the lane's height, nothing on it.
		for side: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var at: Vector3 = p + pad.side_at(d) * side * pad.width * 0.45 + Vector3(0.013, 0.0, 0.017)
			var hit := _down(at)
			if hit.is_empty() or absf(float(hit.position.y) - p.y) > 0.1:
				_problems.append("no ground under the lane at %.0f m, side %.1f" % [d, side])
			if _solid_at(at + Vector3.UP * 1.0, 0.35):
				_problems.append("something solid on the lane at %.0f m, side %.1f" % [d, side])
		var over: bool = arena.markers(&"sloot").any(func(sloot: Node) -> bool: return sloot.distance_to(p) < sloot.width * 0.5)
		over_water += int(over)
		crossings += int(over and not was_over)
		was_over = over
		d += 0.5
	print("[warande] %d crossings, %.1f m of lane over open water" % [crossings, over_water * 0.5])
	_expect(crossings == 3, "crossings %d" % crossings)


func _check_market(pad: Node, market: Node3D) -> void:
	var end: Vector3 = pad.point_at(pad.length())
	_expect(end.distance_to(market.global_position) < 4.0, "the cheeses are %.1f m from the lane's end" % end.distance_to(market.global_position))
	var pile: Node = market.get_node_or_null("Kazen")
	var cheeses := pile.get_child_count() if pile != null else 0
	_expect(cheeses == 20 and market.cheeses == 20, "%d cheeses lie there, the marker says %d" % [cheeses, market.cheeses])


func _check_firm(arena: Object) -> void:
	var spots: Array = arena.markers(&"startplek")
	_expect(spots.size() == 6, "start spots %d" % spots.size())
	for spot: Node3D in spots:
		var hit := _down(spot.global_position)
		_expect(not hit.is_empty() and absf(spot.global_position.y - float(hit.position.y)) < 1.0, "%s not on the ground" % spot.name)
		_expect(not _solid_at(spot.global_position + Vector3.UP * 1.0, 0.4), "%s is inside something" % spot.name)
		_expect(not _boggy(hit, arena), "%s stands in the bog" % spot.name)
	for group: StringName in USED_FROM:
		var pieces: Array = arena.markers(group)
		_expect(pieces.size() == 1, "%d of %s" % [pieces.size(), group])
		for piece: Node3D in pieces:
			var at := piece.global_transform * Vector3(0.0, 0.0, USED_FROM[group])
			for angle in 8:
				var hit := _down(at + Vector3.FORWARD.rotated(Vector3.UP, TAU * angle / 8.0) * 0.5)
				_expect(not hit.is_empty() and absf(float(hit.position.y)) < 0.1 and not _boggy(hit, arena), "the ground before %s is not level and firm" % piece.name)
			_expect(not _solid_at(at + Vector3.UP * 1.0, 0.6), "something stands before %s" % piece.name)
	_expect(arena.markers(&"drassig").size() == 2, "boggy fields %d" % arena.markers(&"drassig").size())
	_expect(_boggy(_down(Vector3(-32.0, 0.0, 11.0)), arena), "the reed land is not boggy")


func _check_towers(pad: Node, arena: Object) -> void:
	var towers := ctx.service(&"towers")
	_expect(towers != null, "no towers module")
	if towers == null:
		return
	var reach := 11.0
	towers.set(&"reach", 1000.0)  # the kolver stays at the start; judge the ground alone
	for kind: Dictionary in towers.kinds():
		if kind["id"] == "pijltoren":
			reach = float(kind["range"])
	for spot in TOWER_SPOTS:
		_expect(_may_stand(towers, spot), "no arrow tower may stand at %s: %s" % [spot, towers.can_place("pijltoren", spot)])
		var covered := _covered(pad, spot, reach)
		print("[warande] an arrow tower at %s covers %.0f m of the lane" % [spot, covered])
		_expect(covered >= DOUBLE_COVER, "a tower at %s covers only %.0f m" % [spot, covered])
	for forbidden: Vector3 in [Vector3(30, 0, 17), Vector3(18.5, 0, 28), Vector3(-37, 0, -24)]:
		_expect(not _may_stand(towers, forbidden), "a tower may stand at %s" % forbidden)
	# All open ground near the lane.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var near := 0
	var free := 0
	var double := 0
	for i in 3000:
		var at := Vector3(rng.randf_range(-39, 39), 0.0, rng.randf_range(-33, 33))
		var off: float = pad.distance_to(at) - pad.width * 0.5
		if off < 1.0 or off > 9.0:
			continue
		near += 1
		if _may_stand(towers, at):
			free += 1
			double += int(_covered(pad, at, reach) >= DOUBLE_COVER)
	print("[warande] towers may stand on %d%% of the ground near the lane; %d%% of those cover two stretches" % [free * 100 / near, double * 100 / maxi(free, 1)])
	_expect(free * 100 / near > 40, "only %d%% of the ground near the lane takes a tower" % (free * 100 / near))
	_expect(double * 100 / maxi(free, 1) > 12, "only %d%% of the tower ground covers two stretches" % (double * 100 / maxi(free, 1)))


func _may_stand(towers: Object, at: Vector3) -> bool:
	return bool(towers.can_place("pijltoren", at)["ok"])


## Metres of lane within reach of a spot, seen from above.
func _covered(pad: Node, at: Vector3, reach: float) -> float:
	var metres := 0.0
	var d := 0.0
	while d <= pad.length():
		var p: Vector3 = pad.point_at(d)
		metres += float(Vector2(p.x - at.x, p.z - at.z).length() <= reach)
		d += 1.0
	return metres


func _down(at: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 0.6, at.z), Vector3(at.x, -5.0, at.z), Layers.WORLD)
	return get_viewport().world_3d.direct_space_state.intersect_ray(query)


func _boggy(hit: Dictionary, arena: Object) -> bool:
	var under: Object = hit.get("collider")
	if not (under is Node and (under as Node).is_in_group(&"drassig")):
		return false
	return not arena.markers(&"vaste_grond").any(func(piece: Node) -> bool: return piece.covers(hit.position))


func _solid_at(at: Vector3, radius: float) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.collision_mask = Layers.WORLD
	return not get_viewport().world_3d.direct_space_state.intersect_shape(query, 1).is_empty()


func _expect(ok: bool, why: String) -> void:
	if not ok:
		_problems.append(why)
