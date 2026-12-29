extends "res://tests/wiron_baan.gd"
## Checks levels/wiron.tscn and the waves of rulesets/wiron.tscn, the defence of
## the harbour town: four roads to the church, a ship for each, 40 lights that
## go out one by one, stairs out of the water and up to the roofs, places for
## towers, veins one can walk to. Prints WIRON PASS or WIRON FAIL: why.
##
##   --level=res://levels/wiron.tscn --with=geesten:res://modules/geesten/geesten.tscn
##   --with=torens:res://modules/torens/torens.tscn --with=wiron:res://tests/wiron_module.gd
##
## With a "waves" service (the ruleset wiron itself) it plays the whole match
## instead, every spirit struck down on its way, up to the win:
##   --ruleset=wiron --with=wiron:res://tests/wiron_module.gd

const SQUARES: Array[Vector2] = [Vector2(5, -1), Vector2(12, 0), Vector2(-20, -35), Vector2(-18, 5), Vector2(16, 22), Vector2(18, 32), Vector2(16, -14), Vector2(-19, -46), Vector2(46, 12), Vector2(33, -1), Vector2(54, 18), Vector2(24, -28), Vector2(-18, 48), Vector2(16, 50)]
## In the water, at the places from which somebody must get out.
const WATER: Array[Vector2] = [Vector2(-31, -42), Vector2(-31, -15), Vector2(-31, 9), Vector2(-12, 14), Vector2(-12, 22), Vector2(-45, 30), Vector2(-50, -20)]
## The match must last between these, in minutes.
const LENGTH := Vector2(13.0, 22.0)
## How many times as long a tick is while the whole match is played. No ball
## flies in it, so nothing needs the short ones.
const TEMPO := 4.0

## Places one can walk to: (x, z) -> the heights of the floors there.
var _floors := {}


func _run() -> void:
	_half = Vector2(72, 62)
	if ctx.service(&"waves") != null:
		await _play()
		return
	_check_starts()
	_check_roads(4)
	# It hangs between its two towers.
	_check_nothing_floats([&"Waterpoort"])
	_check_walk()
	_check_towers()
	_check_lights()
	_check_waves()
	await _check_spirits()
	await _check_balls()


## The next floor from `from` at (x, z), or NAN: a wall, a drop is allowed.
func _step(from: float, x: int, z: int) -> float:
	var floor_ := _solid(Vector3(x, 0, z), from + 1.0)
	if floor_ == -INF or floor_ - from > WALKABLE:
		return NAN
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.2
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = Layers.WORLD
	query.transform.origin = Vector3(x, floor_ + 1.25, z)
	return NAN if not get_viewport().world_3d.direct_space_state.intersect_shape(query, 1).is_empty() else floor_


## Every floor one can walk to. `until`: stops at the first dry floor in it.
func _flood(from: Vector3, until := {}) -> Dictionary:
	var seen := {}
	var open: Array[Vector3] = [Vector3(roundf(from.x), _solid(from), roundf(from.z))]
	while not open.is_empty():
		var here: Vector3 = open.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var x := int(here.x) + step.x
			var z := int(here.z) + step.y
			if absi(x) > _half.x - 1.0 or absi(z) > _half.y - 1.0:
				continue
			var y := _step(here.y, x, z)
			if is_nan(y):
				continue
			var key := Vector2i(x, z)
			var floors: Array = seen.get(key, [])
			if floors.any(func(other: float) -> bool: return absf(other - y) < 0.7):
				continue
			floors.append(y)
			seen[key] = floors
			if y > -0.3 and _stands(until, Vector3(x, y, z), 0):
				return {}
			open.append(Vector3(x, y, z))
	return seen


func _stands(seen: Dictionary, at: Vector3, reach := 2, height := 0.9) -> bool:
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			for y: float in seen.get(Vector2i(roundi(at.x) + x, roundi(at.z) + z), []):
				if absf(y - at.y) < height:
					return true
	return false


func _check_walk() -> void:
	var start: Vector3 = _arena.markers(&"startplek")[0].global_position
	_floors = _flood(start)
	for group: StringName in [&"startplek", &"gildetafel", &"ader", &"have"]:
		for marker: Node3D in _arena.markers(group):
			_expect(_stands(_floors, marker.global_position), "nobody can walk to %s" % marker.name)
	_expect(_arena.markers(&"ader").size() >= 6, "%d veins" % _arena.markers(&"ader").size())
	var high := 0
	for roof: Node3D in _arena.markers(&"bouwdak"):
		if _stands(_floors, roof.global_position, 2, 0.8):
			high += 1
		else:
			print("[wiron] no way on foot to %s" % roof.name)
	print("[wiron] %d of %d roofs and walls can be walked to" % [high, _arena.markers(&"bouwdak").size()])
	_expect(high >= 8, "only %d roofs can be walked to" % high)
	for spot in WATER:
		var at := Vector3(spot.x, _solid(Vector3(spot.x, 0, spot.y), -1.0), spot.y)
		_expect(at.y < -1.2, "it is dry at %s: %.2f" % [spot, at.y])
		_expect(_flood(at, _floors).is_empty(), "who falls in the water at %s does not get out" % spot)


func _check_towers() -> void:
	var good := _towers_at(SQUARES)
	print("[wiron] %d of %d squares take a tower" % [good, SQUARES.size()])
	_expect(good >= SQUARES.size() - 1, "only %d of %d squares take a tower" % [good, SQUARES.size()])
	var towers := ctx.service(&"towers")
	var roofs := 0
	for roof: Node3D in _arena.markers(&"bouwdak"):
		var why := ""
		var ok := false
		for dx: float in [-1.5, -0.8, 0.0, 0.8, 1.5]:
			if ok:
				break
			for dz: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var at: Vector3 = roof.global_transform * Vector3(dx, 0.0, dz)
				var answer: Dictionary = towers.can_place("pijltoren", at)
				ok = ok or answer["ok"]
				why = str(answer.get("reason", why))
		if ok:
			roofs += 1
		else:
			print("[wiron] no tower on %s: %s" % [roof.name, why])
	print("[wiron] %d of %d roofs take a tower" % [roofs, _arena.markers(&"bouwdak").size()])
	_expect(roofs >= _arena.markers(&"bouwdak").size() - 2, "only %d roofs take a tower" % roofs)


## The Have's lights go out from the sea to the church, one for each life.
func _check_lights() -> void:
	var lights: Array = _have.get_node("Stukken").get_children()
	_expect(lights.size() == 40 and _have.lives == 40, "%d lights, %d lives" % [lights.size(), _have.lives])
	for left: int in [40, 25, 1, 0, 40]:
		_have.show_left(left)
		var burning := lights.filter(func(light: Node) -> bool: return light.burns()).size()
		_expect(burning == left, "%d lights burn with %d lives" % [burning, left])
	for light: Node in lights:
		for path: NodePath in light.windows:
			_expect(light.get_node_or_null(path) != null, "%s knows no house %s" % [light.name, path])
	var near: Vector3 = lights[0].global_position - _have.global_position
	var far: Vector3 = lights[39].global_position - _have.global_position
	_expect(near.length() + 20.0 < far.length(), "the last light to go out is not the one at the church")


func _check_waves() -> void:
	var rules: Node = (load("res://rulesets/wiron.tscn") as PackedScene).instantiate()
	var waves: Array = rules.get_node("golven").waves
	_expect(waves.size() == 8, "%d waves" % waves.size())
	var opened := {}
	var skippers := []
	for n in waves.size():
		for group in waves[n].groups:
			if not opened.has(group.lane):
				opened[group.lane] = n + 1
			if group.kind == "schipper":
				skippers.append(n + 1)
	print("[wiron] roads open in wave %s, the Schipper in %s" % [opened, skippers])
	_expect(opened == {0: 1, 1: 3, 2: 4, 3: 5}, "the roads open in other waves: %s" % opened)
	_expect(skippers == [8], "the Schipper comes in %s" % [skippers])
	rules.free()


## The whole match, with every spirit struck down on its way; the first one of
## wave 2 is let through, for its light.
func _play() -> void:
	var waves := ctx.service(&"waves")
	var mobs := ctx.service(&"mobs")
	var ships: Array = _arena.markers(&"schip")
	_expect(ships.size() == 5, "%d ships" % ships.size())
	var lights: Array = _have.get_node("Stukken").get_children()
	var full: int = waves.lives()
	var time := 0.0
	var known := {}
	var last := ""
	var stolen := false
	await _ticks(120)
	Engine.time_scale = TEMPO
	waves.request_next()
	while waves.phase() not in [&"gewonnen", &"verloren"] and time < 60.0 * 30.0:
		await _ticks(2)
		time += TEMPO * 2.0 / Engine.physics_ticks_per_second
		var now := "%s %d" % [waves.phase(), waves.wave()]
		if now != last:
			last = now
			print("[wiron] %.1f min: %s, lives %d, ships at %s" % [time / 60.0, now, waves.lives(), ships.map(func(ship: Node) -> String: return "%.2f" % ship.way_done())])
			if waves.phase() == &"eb":
				for ship in ships:
					if ship.its_wave() > waves.wave():
						_expect(not ship.at_berth(), "%s lies at its berth in wave %d already" % [ship.name, waves.wave()])
		for id in mobs.ids():
			var lane := int(mobs.lane_of(id))
			if not known.has(id):
				known[id] = true
				if mobs.progress_of(id) < 4.0:
					var mine := ships.filter(func(ship: Node) -> bool: return ship.lane == lane and ship.opens_wave == 0)
					_expect(mine[0].at_berth(), "a spirit walks lane %d and its ship is not in (wave %d, %.2f)" % [lane, waves.wave(), mine[0].way_done()])
			var pass_: bool = waves.wave() == 2 and not stolen
			if not pass_ and mobs.progress_of(id) > 75.0:
				mobs.damage(id, 1000000.0)
		stolen = stolen or waves.lives() < full
		var burning := lights.filter(func(light: Node) -> bool: return light.burns()).size()
		_expect(burning == waves.lives(), "%d lights burn with %d lives" % [burning, waves.lives()])
	print("[wiron] %s after %.1f min, %d spirits, %d of %d lives" % [waves.phase(), time / 60.0, known.size(), waves.lives(), full])
	_expect(waves.phase() == &"gewonnen", "the match ended as %s" % waves.phase())
	_expect(stolen, "no spirit reached the Have")
	_expect(time / 60.0 > LENGTH.x and time / 60.0 < LENGTH.y, "the match lasts %.1f minutes" % (time / 60.0))
	await _ticks(int(60 * 12 / TEMPO))
	_expect(not ships[0].at_berth(), "the ships do not go after the win")
