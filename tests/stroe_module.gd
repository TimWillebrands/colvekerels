extends "res://tests/wiron_baan.gd"
## Checks wereld/veldtochten/wiron/stroe.slarp and its waves, the defence of
## the terp in the bog: three roads to the church, dry feet on every road and to
## every vein, bog beside them, donken that take towers, and waves that open the
## roads one after another. Prints STROE PASS or STROE FAIL: why.
##
##   --level=stroe --with=geesten:res://modules/geesten/geesten.tscn
##   --with=torens:res://modules/torens/torens.tscn --with=stroe:res://tests/stroe_module.gd

const Wereldboek = preload("res://modules/werkplaats/wereldboek.gd")
const FLATS: Array[Vector2] = [Vector2(-42, -16), Vector2(-20, 34), Vector2(47, -31), Vector2(47, 27), Vector2(-15, -30), Vector2(-18, 2), Vector2(9, -37), Vector2(26, 33), Vector2(-45, 35), Vector2(-3, 9), Vector2(24, -2)]
const BOG: Array[Vector2] = [Vector2(-56, 0), Vector2(-52, 24), Vector2(-26, -4), Vector2(28, -24), Vector2(2, 42), Vector2(58, -20), Vector2(-20, -52)]


func _run() -> void:
	_half = Vector2(65, 59)
	_check_starts()
	_check_roads(3)
	_check_nothing_floats()
	var start: Vector3 = _arena.markers(&"startplek")[0].global_position
	_check_markers(_walk(start, func(at: Vector3) -> bool: return not _is_firm(at)))
	for pad in _pads:
		for d in range(0, int(pad.length())):
			for side: float in [-0.4, 0.0, 0.4]:
				var at: Vector3 = pad.point_at(d) + pad.side_at(d) * side * pad.width
				_expect(_is_firm(at), "%s is bog at %d m" % [pad.name, d])
	for spot in BOG:
		_expect(not _is_firm(Vector3(spot.x, 0, spot.y)), "it is dry at %s" % spot)
	var good := _towers_at(FLATS)
	_expect(good >= 9, "only %d of %d flats take a tower" % [good, FLATS.size()])
	_check_waves()
	await _check_spirits()
	await _check_balls()


func _is_firm(at: Vector3) -> bool:
	return _arena.markers(&"vaste_grond").any(func(piece: Node) -> bool: return piece.covers(at))


func _check_waves() -> void:
	var rules := Wereldboek.build(Wereldboek.read("stroe"), "rules")
	var waves: Array = rules.get_node("golven").waves
	_expect(waves.size() == 6, "%d waves" % waves.size())
	var opened := {}
	for n in waves.size():
		for group in waves[n].groups:
			if not opened.has(group.lane):
				opened[group.lane] = n + 1
	print("[wiron] roads open in wave %s" % opened)
	_expect(opened == {0: 1, 1: 3, 2: 4}, "the roads open in other waves: %s" % opened)
	rules.free()
