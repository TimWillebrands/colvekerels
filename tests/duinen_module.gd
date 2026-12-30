extends "res://tests/wiron_baan.gd"
## Checks wereld/veldtochten/wiron/duinen.slarp, the attack on the camp in the dunes: the roads of
## the three nests and of the heart, a way round to each of them that is not its
## road, ridges with a side to climb and a side to surf, veins far enough apart
## for a long shot, and flats for towers. Prints DUINEN PASS or DUINEN FAIL: why.
##
##   --level=duinen --with=geesten:res://modules/geesten/geesten.tscn
##   --with=torens:res://modules/torens/torens.tscn --with=duinen:res://tests/duinen_module.gd

const FLATS: Array[Vector2] = [Vector2(36, -14), Vector2(23, -8), Vector2(41, 21), Vector2(24, 22), Vector2(18, -40), Vector2(4, -12),
	Vector2(-8, 4), Vector2(4, 28), Vector2(-24, -24), Vector2(-34, 30), Vector2(-14, 9)]
## Ridge -> a place halfway up its steep side and one on its gentle side.
const RIDGES := {"Hoofdkam": [Vector2(-7.4, -26.2), Vector2(-11, -38)], "Uitkijkkam": [Vector2(28.4, -49.7), Vector2(27, -58)], "Middenkam": [Vector2(5.3, 20.2), Vector2(2, 10.5)]}


func _run() -> void:
	_half = Vector2(71, 61)
	_check_starts()
	_check_roads(4)
	_check_nothing_floats()
	var nests: Array = _arena.markers(&"nestplek")
	_expect(nests.size() == 4 and nests.filter(func(nest: Node) -> bool: return nest.heart).size() == 1, "not three nests and a heart")
	var start: Vector3 = _arena.markers(&"startplek")[0].global_position
	_check_markers(_walk(start, func(_at: Vector3) -> bool: return false))
	for nest: Node3D in nests:
		var pad: Node = _pads[nest.lane]
		var on_road: Vector3 = pad.point_at(nest.distance)
		_expect(nest.global_position.distance_to(on_road) < 3.0, "%s stands %.1f m from its road" % [nest.name, nest.global_position.distance_to(on_road)])
		# The road shut, but for its first metres round the nest and the wagon's yard.
		var shut := func(at: Vector3) -> bool:
			var d: float = pad.nearest_offset(at)
			return d > 14.0 and d < pad.length() - 16.0 and Vector2(at.x, at.z).distance_to(Vector2(pad.point_at(d).x, pad.point_at(d).z)) < 5.0
		var round_about := _walk(start, shut)
		# A road that goes under a crest is crossed over the ridge by a jump; walking
		# has to do here, so other roads may be used.
		_expect(_reached(round_about, nest.global_position), "%s has no other way in than its road" % nest.name)
	for ridge: String in RIDGES:
		var steep := _slope(RIDGES[ridge][0].x, RIDGES[ridge][0].y)
		var gentle := _slope(RIDGES[ridge][1].x, RIDGES[ridge][1].y)
		print("[wiron] %s: %.0f degrees to surf, %.0f to climb" % [ridge, steep, gentle])
		_expect(steep > 46.0 and steep < 60.0, "%s has %.0f degrees on its surf side" % [ridge, steep])
		_expect(gentle < 38.0, "%s has %.0f degrees on its gentle side" % [ridge, gentle])
	var good := _towers_at(FLATS)
	_expect(good >= 9, "only %d of %d flats take a tower" % [good, FLATS.size()])
	_expect(_towers_at([Vector2(15, -21), Vector2(40, -49), Vector2(-20, 24)]) == 3, "a tower does not fit on every ridge head")
	var stuff := {}
	for vein in _arena.markers(&"ader"):
		stuff[vein.stof] = minf(stuff.get(vein.stof, INF), vein.global_position.distance_to(_have.global_position))
	print("[wiron] nearest vein of each: %s" % stuff)
	_expect(stuff.get("ijzer", 99.0) < 20.0 and stuff.get("turf", 0.0) > 30.0 and stuff.get("barnsteen", 0.0) > 60.0, "the veins lie wrong: %s" % stuff)
	await _check_spirits()
	await _check_balls()
