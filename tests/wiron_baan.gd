extends "res://core/module.gd"
## What the tests of the levels of Wiron share (duinen_module.gd,
## stroe_module.gd): checks on a level with hills, its roads and its markers.
## Not a test by itself. Each check adds what is wrong to `_problems`.

## The steepest ground a kolver walks up, as rise per metre, with some to spare.
const WALKABLE := 0.95

var _problems: PackedStringArray = []
var _arena: Object
var _field: Node
var _pads: Array = []
var _half := Vector2(60, 60)
var _have: Node3D


func _module_setup() -> void:
	ctx.bus.on(&"arena.loaded", _on_loaded)


func _on_loaded(_data: Dictionary) -> void:
	await _ticks(6)
	_arena = ctx.service(&"arena")
	_field = _arena.markers(&"veld").filter(func(field: Node) -> bool: return field.get(&"solid"))[0]
	_pads = _arena.markers(&"pad")
	_pads.sort_custom(func(a: Node, b: Node) -> bool: return a.lane < b.lane)
	_have = _arena.markers(&"have")[0]
	await _run()
	var title := str(get_script().resource_path).get_file().get_slice("_", 0).to_upper()
	print("%s PASS" % title if _problems.is_empty() else "%s FAIL: %s" % [title, "; ".join(_problems.slice(0, 14))])
	get_tree().quit(0 if _problems.is_empty() else 1)


func _run() -> void:
	pass


## Six free places to start, standing on the ground.
func _check_starts() -> void:
	var starts: Array = _arena.markers(&"startplek")
	_expect(starts.size() == 6, "%d start places" % starts.size())
	for start: Node3D in starts:
		var at := start.global_position
		_expect(absf(at.y - _solid(at)) < 0.6, "%s hangs %.2f m off the ground" % [start.name, at.y - _solid(at)])
		_expect(not _blocked(at, 0.4), "%s is not free" % start.name)


## Every road ends at the Have, lies on the ground, and nothing stands on it.
func _check_roads(lanes: int) -> void:
	_expect(_pads.size() == lanes, "%d roads" % _pads.size())
	for pad in _pads:
		var end: Vector3 = pad.point_at(pad.length())
		_expect(Vector2(end.x - _have.global_position.x, end.z - _have.global_position.z).length() < 4.0, "%s does not end at the Have" % pad.name)
		var steepest := 0.0
		var worst := 0.0
		for d in range(1, int(pad.length()) - 1):
			var p: Vector3 = pad.point_at(d)
			steepest = maxf(steepest, absf(pad.point_at(d + 1.0).y - p.y))
			for side: float in [-1.0, 0.0, 1.0]:
				var off := absf(_solid(p + pad.side_at(d) * side * pad.width * 0.4, p.y + 0.6) - p.y)
				if off > 0.3:
					print("[wiron] %s at %d m, side %.0f: %.2f m off at %s" % [pad.name, d, side, off, p])
				worst = maxf(worst, off)
			_expect(not _blocked(p, 0.4, p.y), "something stands on %s at %d m" % [pad.name, d])
		print("[wiron] %s: %.0f m, steepest %.0f%%, at most %.2f m off the ground" % [pad.name, pad.length(), steepest * 100.0, worst])
		_expect(steepest < 0.6, "%s climbs %.0f%%" % [pad.name, steepest * 100.0])
		_expect(worst < 0.3, "%s lies %.2f m off the ground" % [pad.name, worst])


## One spirit walks each road to its end, with its feet on the ground.
func _check_spirits() -> void:
	var mobs := ctx.service(&"mobs")
	mobs.soorten[0].speed = 10.0
	var walking := {}
	var worst := {}
	for pad in _pads:
		walking[mobs.spawn("kaasdief", pad.lane, 1.0)] = pad
	var furthest := {}
	for tick in 60 * 25:
		await _ticks(1)
		var alive := false
		for id: int in walking:
			var at: Variant = mobs.position_of(id)
			if at == null:
				continue
			alive = true
			furthest[id] = mobs.progress_of(id)
			worst[id] = maxf(worst.get(id, 0.0), absf(at.y - mobs._geesten[id].centre_height - _solid(at, at.y - mobs._geesten[id].centre_height + 0.6)))
		if not alive:
			break
	for id: int in walking:
		var pad: Node = walking[id]
		print("[wiron] spirit on lane %d: %.0f of %.0f m, feet at most %.2f m off" % [pad.lane, furthest.get(id, 0.0), pad.length(), worst.get(id, 0.0)])
		_expect(furthest.get(id, 0.0) > pad.length() - 2.5, "the spirit on lane %d stopped at %.0f m" % [pad.lane, furthest.get(id, 0.0)])
		_expect(worst.get(id, 9.0) < 0.35, "the spirit on lane %d walks %.2f m off the ground" % [pad.lane, worst.get(id, 9.0)])


## Balls from the sky all over the level: none ends under the ground.
func _check_balls() -> void:
	var balls := ctx.service(&"balls")
	var many: Array[int] = []
	for x in range(-int(_half.x) + 6, int(_half.x) - 5, 18):
		for z in range(-int(_half.y) + 6, int(_half.y) - 5, 18):
			many.append(balls.spawn_ball(Vector3(x, 22.0, z), Vector3(3, -30, 2)))
	var under := {}
	for tick in 360:
		await _ticks(1)
		for id in many:
			var place: Variant = balls.ball_position(id)
			if place == null:
				continue
			if place.y < _field.ground_at(place) - 0.12:
				under[id] = place
			if absf(place.x) > _half.x + 1.0 or absf(place.z) > _half.y + 1.0:
				under[id] = place
	_expect(under.is_empty(), "%d of %d balls fell through or left the level: %s" % [under.size(), many.size(), under])


## No model hangs in the air: its lowest point is in the ground or on a solid.
## `but`: names of models that hang on purpose.
func _check_nothing_floats(but: Array[StringName] = []) -> void:
	var seen := 0
	for piece in _field.get_tree().root.find_children("*", "StaticBody3D", true, false):
		if not piece is Model or not piece.solid or piece.name in but:
			continue
		seen += 1
		var box := AABB()
		for mesh: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			var part := mesh.global_transform * mesh.get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
		if box.size == Vector3.ZERO:
			continue
		var highest := -INF
		for u: float in [0.25, 0.5, 0.75]:
			for v: float in [0.25, 0.5, 0.75]:
				var at := box.position + Vector3(box.size.x * u, 0.0, box.size.z * v)
				if _field.ground_at(at) > box.position.y - 0.1:
					highest = INF
				else:
					highest = maxf(highest, _solid(at, box.position.y + 0.3, piece))
		_expect(box.position.y < highest + 0.12, "%s hangs %.2f m in the air at %s" % [piece.name, box.position.y - highest, piece.global_position])
	print("[wiron] %d solid models stand on something" % seen)
	_expect(seen > 40, "only %d models found" % seen)


## Every place a kolver can walk to from `from`, on a grid of a metre.
## `closed(Vector3) -> bool` shuts places.
func _walk(from: Vector3, closed: Callable) -> Dictionary:
	var seen := {Vector2i(roundi(from.x), roundi(from.z)): true}
	var open: Array[Vector2i] = [Vector2i(roundi(from.x), roundi(from.z))]
	while not open.is_empty():
		var spot: Vector2i = open.pop_back()
		var here: float = _field.ground_at(Vector3(spot.x, 0, spot.y))
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := spot + step
			if seen.has(next) or absi(next.x) > _half.x - 1.0 or absi(next.y) > _half.y - 1.0:
				continue
			var at := Vector3(next.x, 0, next.y)
			at.y = _field.ground_at(at)
			if at.y - here > WALKABLE or closed.call(at) or _blocked(at, 0.35):
				continue
			seen[next] = true
			open.append(next)
	return seen


func _reached(seen: Dictionary, at: Vector3, reach := 2) -> bool:
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			if seen.has(Vector2i(roundi(at.x) + x, roundi(at.z) + z)):
				return true
	return false


func _check_markers(seen: Dictionary) -> void:
	for group: StringName in [&"startplek", &"gildetafel", &"ader", &"nestplek", &"have"]:
		for marker: Node3D in _arena.markers(group):
			var at := marker.global_position
			_expect(absf(at.x) < _half.x and absf(at.z) < _half.y, "%s stands outside the level" % marker.name)
			_expect(_reached(seen, at), "nobody can walk to %s" % marker.name)
			_expect(absf(at.y - _field.ground_at(at)) < 0.6, "%s is %.2f m off the ground" % [marker.name, at.y - _field.ground_at(at)])


## How many of `spots` take a tower, there or within three metres.
func _towers_at(spots: Array) -> int:
	var towers := ctx.service(&"towers")
	towers.set(&"reach", 1000.0)
	towers.set(&"max_ground_height", 100.0)
	var good := 0
	for spot: Vector2 in spots:
		var why := ""
		var ok := false
		for x in range(-3, 4):
			for z in range(-3, 4):
				var at := Vector3(spot.x + x, 0.0, spot.y + z)
				at.y = _solid(at)
				var answer: Dictionary = towers.can_place("pijltoren", at)
				ok = ok or answer["ok"]
				why = str(answer.get("reason", why))
		if ok:
			good += 1
		else:
			print("[wiron] no tower round %s: %s" % [spot, why])
	return good


func _slope(x: float, z: float) -> float:
	var at := func(dx: float, dz: float) -> float: return _solid(Vector3(x + dx, 0, z + dz))
	return rad_to_deg(atan(Vector2(at.call(0.4, 0) - at.call(-0.4, 0), at.call(0, 0.4) - at.call(0, -0.4)).length() / 0.8))


## `floor_`: the height of the floor there, when that is not the ground.
func _blocked(at: Vector3, radius: float, floor_ := NAN) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = 1.4
	var place := Vector3(at.x, (_field.ground_at(at) if is_nan(floor_) else floor_) + 1.15, at.z)
	return ctx.physics.overlaps(shape, Transform3D(Basis.IDENTITY, place)).any(func(body: Node3D) -> bool: return body != _field)


## The height of what collides under a point, but for `skip`.
func _solid(at: Vector3, from := NAN, skip: Node3D = null) -> float:
	var top: float = _field.ground_at(at) + 0.6 if is_nan(from) else from
	var hit := ctx.physics.ray(Vector3(at.x, top, at.z), Vector3(at.x, -20.0, at.z))
	if hit.is_empty():
		# Right on the seam of two triangles a ray can slip through the ground.
		at += Vector3(0.002, 0.0, 0.001)
		hit = ctx.physics.ray(Vector3(at.x, top, at.z), Vector3(at.x, -20.0, at.z))
	while not hit.is_empty() and hit["collider"] == skip:
		hit = ctx.physics.ray(hit["position"] + Vector3.DOWN * 0.01, Vector3(at.x, -20.0, at.z))
	return hit["position"].y if not hit.is_empty() else -INF


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(ok: bool, why: String) -> void:
	if not ok:
		_problems.append(why)
