extends "res://core/module.gd"
## Checks that the cheese market level plays: one road of about 200 m, level
## and clear; six start spots on solid ground; a market at the road's end with
## 20 cheeses; plenty of open, level ground near the road to build on.
## Prints BAAN PASS or BAAN FAIL: why, and quits.
##
##   --level=res://levels/kaasmarkt.tscn --with=baan:res://tests/baan_module.gd

const Layers = preload("res://core/layers.gd")

var _problems: PackedStringArray = []


func _module_setup() -> void:
	ctx.bus.on(&"arena.loaded", _on_loaded)


func _on_loaded(_data: Dictionary) -> void:
	for i in 4:
		await get_tree().physics_frame
	var arena := ctx.service(&"arena")
	var pads: Array = arena.markers(&"pad")
	var markets: Array = arena.markers(&"kaasmarkt")
	var spots: Array = arena.markers(&"startplek")
	var verboden: Array = arena.markers(&"bouwverbod")
	var slooten: Array = arena.markers(&"sloot")
	var space := get_viewport().world_3d.direct_space_state

	_expect(pads.size() == 1, "one road, found %d" % pads.size())
	if pads.is_empty() or markets.is_empty():
		_expect(false, "no market")
		_finish()
		return
	var pad: Node = pads[0]
	var length: float = pad.length()
	print("[baan] road %.1f m, width %.1f" % [length, pad.width])
	_expect(length > 185.0 and length < 215.0, "road length %.1f" % length)

	# Level and on the ground, and nothing solid standing on it.
	var d := 0.0
	var blocked := 0
	while d <= length:
		var p: Vector3 = pad.point_at(d)
		_expect(absf(p.y) < 0.01, "road not level at %.0f m (y %.2f)" % [d, p.y])
		var ground: Variant = _ground(space, p + Vector3(0.013, 0.0, 0.017))
		if ground == null or absf(float(ground) - p.y) > 0.15:
			_problems.append("no ground under the road at %.0f m (%s, %s)" % [d, ground, p])
		for side in [-1.0, 0.0, 1.0]:
			var probe: Vector3 = p + pad.side_at(d) * side * pad.width * 0.4 + Vector3.UP * 1.0
			if _solid_at(space, probe, 0.35):
				blocked += 1
				print("[baan] blocked at %.0f m: %s" % [d, probe])
		d += 1.0
	_expect(blocked == 0, "%d spots on the road are blocked by something solid" % blocked)

	var market: Node3D = markets[0]
	var end: Vector3 = pad.point_at(length)
	_expect(Vector2(end.x - market.global_position.x, end.z - market.global_position.z).length() < 4.0,
		"market is %.1f m from the road's end" % end.distance_to(market.global_position))
	var pile: Node = market.get_node_or_null("Kazen")
	var cheeses := pile.get_child_count() if pile != null else 0
	print("[baan] %d cheeses, market wants %d" % [cheeses, market.cheeses])
	_expect(cheeses == 20 and market.cheeses == 20, "cheeses %d" % cheeses)

	_expect(spots.size() == 6, "start spots %d" % spots.size())
	for spot: Node3D in spots:
		var ground: Variant = _ground(space, spot.global_position + Vector3.UP * 0.5)
		_expect(ground != null and spot.global_position.y - float(ground) < 1.0 and spot.global_position.y >= float(ground),
			"%s not on the ground" % spot.name)
		_expect(not _solid_at(space, spot.global_position + Vector3.UP * 1.0, 0.4), "%s is inside something" % spot.name)

	# The open ground is a bog; a kolver must start on firm ground.
	var bogs: Array = arena.markers(&"drassig")
	var firm_pieces: Array = arena.markers(&"vaste_grond")
	print("[baan] %d boggy ground, %d firm pieces" % [bogs.size(), firm_pieces.size()])
	_expect(not bogs.is_empty(), "no boggy ground")
	for spot: Node3D in spots:
		var query := PhysicsRayQueryParameters3D.create(spot.global_position + Vector3.UP * 0.5,
				spot.global_position + Vector3.DOWN * 2.0, Layers.WORLD)
		var hit := space.intersect_ray(query)
		var under: Object = hit.get("collider")
		var boggy := under is Node and (under as Node).is_in_group(&"drassig")
		var covered := false
		for piece in firm_pieces:
			if not hit.is_empty() and piece.covers(hit.position):
				covered = true
		var firm := not boggy or covered
		var verdict := "bog"
		if not boggy:
			verdict = "firm: %s" % (under as Node).name if under is Node else "firm: nothing under it"
		elif covered:
			verdict = "firm: a firm piece covers the bog"
		print("[baan] %s at %s: %s" % [spot.name, spot.global_position, verdict])
		_expect(firm, "%s stands in the bog" % spot.name)

	# Open ground to build on: points within 12 m of the road that are not on
	# it, not in a no-build circle or water, level, and with nothing solid there.
	var buildable := 0
	var near := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 4000:
		var at := Vector3(rng.randf_range(-50, 50), 0.0, rng.randf_range(-40, 40))
		var off: float = pad.distance_to(at) - pad.width * 0.5
		if off > 12.0:
			continue
		near += 1
		if off < 1.0:
			continue
		var ok := true
		for verbod in verboden:
			if verbod.contains(at):
				ok = false
		for sloot in slooten:
			if sloot.covers(at, 0.5):
				ok = false
		var ground: Variant = _ground(space, at)
		if ground == null or absf(float(ground)) > 0.05:
			ok = false
		if ok and _solid_at(space, at + Vector3.UP * 1.6, 1.1):
			ok = false
		if ok:
			buildable += 1
	var share := float(buildable) / maxf(near, 1)
	print("[baan] buildable within 12 m of the road: %d%%" % roundi(share * 100.0))
	_expect(share > 0.5, "only %d%% of the ground near the road is buildable" % roundi(share * 100.0))
	_finish()


func _ground(space: PhysicsDirectSpaceState3D, at: Vector3) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 5.0, Layers.WORLD)
	var hit := space.intersect_ray(query)
	return hit.position.y if not hit.is_empty() else null


func _solid_at(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.collision_mask = Layers.WORLD
	return not space.intersect_shape(query, 1).is_empty()


func _expect(ok: bool, why: String) -> void:
	if not ok:
		_problems.append(why)


func _finish() -> void:
	if _problems.is_empty():
		print("BAAN PASS")
		get_tree().quit(0)
	else:
		print("BAAN FAIL: " + "; ".join(_problems.slice(0, 12)))
		get_tree().quit(1)
