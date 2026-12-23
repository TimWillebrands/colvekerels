extends "res://core/module.gd"
## Checks the impact of a struck ball through the balls and spirits services
## and the bus only. Solo:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##     --level=res://tests/kaasmarkt_baan.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=test:res://tests/inslag_module.gd
##
## Prints INSLAG PASS or INSLAG FAIL and exits 0 or 1.

const Layers = preload("res://core/layers.gd")

## The stroke that makes an impact; what it is worth is asked from the stroke service.
const STRIKER := 5    # slag.schade 0.5
const SUCKER := 6     # slag.zuig 0.25
const WIDENER := 7    # slag.inslag 0.5

var _failed := false
var _events: Array[Dictionary] = []
var _watch: Array[int] = []       # spirits whose road distance is noted at the first impact hit
var _at_hurt: Dictionary = {}     # id -> road distance when the impact hurt
var _mobs: Object
var _balls: Object
var _pad: Node


func _module_setup() -> void:
	for event: StringName in [&"mob.hit", &"mob.impact", &"ball.landed"]:
		ctx.bus.on(event, _record.bind(event))


func _module_start() -> void:
	_mobs = ctx.service(&"mobs")
	_balls = ctx.service(&"balls")
	var mods := ctx.service(&"mods")
	var arena := ctx.service(&"arena")
	if _mobs == null or _balls == null or mods == null or arena == null:
		_expect("mobs, balls, mods and arena services", false, "missing")
		_finish()
		return
	var waited := 0
	while arena.markers(&"pad").is_empty() and waited < 600:
		await _ticks(1)
		waited += 1
	_pad = arena.markers(&"pad")[0]
	mods.set_source(STRIKER, &"test", {"slag.schade": 0.5})
	mods.set_source(SUCKER, &"test", {"slag.zuig": 0.25})
	mods.set_source(WIDENER, &"test", {"slag.inslag": 0.5})
	await _ticks(2)
	await _landing_gathers_and_hurts()
	await _direct_hit()
	await _through_two()
	await _weak_landing()
	await _slow_touch()
	await _empty_landing()
	await _wall()
	await _struck_again()
	await _others_keep_their_ball()
	await _pull_mod()
	await _radius_mod()
	_finish()


func _record(data: Dictionary, event: StringName) -> void:
	var copy := data.duplicate()
	copy["event"] = event
	_events.append(copy)
	if event == &"mob.hit" and data.get("source") == &"slag.inslag" and _at_hurt.is_empty():
		for id in _watch:
			_at_hurt[id] = _mobs.progress_of(id)


# --- cases -------------------------------------------------------------------

## A ball lands on the road between two spirits: both are drawn to the point,
## one a little further back is pulled the full suck_metres, one far back is
## left alone; all near enough are hurt by the formula.
func _landing_gathers_and_hurts() -> void:
	var line := await _line_up([-22.0, -19.0, -15.0, -7.0])
	var ahead: int = line[0]
	var behind: int = line[1]
	var back: int = line[2]
	var far: int = line[3]
	var mark := _events.size()
	var start := _progress(line)
	_watch = line
	_at_hurt = {}
	var ball := _drop(_pad.point_at((start[0] + start[1]) * 0.5), 20.0, STRIKER)
	await _until_hurt()
	var landed := _first(&"ball.landed", mark)
	var impact := _first(&"mob.impact", mark)
	var vel: Vector3 = landed.get("vel", Vector3.ZERO)
	# Dropped at 20 m/s from 1.84 m above the touch: about 20.9 m/s, still downward.
	_expect("ball.landed carries the velocity before the touch", vel.y < 0.0 and vel.length() > 19.5 and vel.length() < 21.5, vel)
	var smak := float(landed.get("mass", 0.0)) * vel.length()
	_expect("one mob.impact", _count(&"mob.impact", mark) == 1, _count(&"mob.impact", mark))
	_expect("mob.impact: by, radius, smak", impact.get("by") == STRIKER
			and is_equal_approx(float(impact.get("radius", 0.0)), _num(&"impact_radius"))
			and absf(float(impact.get("smak", 0.0)) - smak) < 0.01, impact)
	var point: float = _pad.nearest_offset(impact["pos"])
	var walk := float(_at_hurt[far]) - float(start[3])
	var a: float = _at_hurt[ahead]
	var b: float = _at_hurt[behind]
	_expect("the spirit ahead is pulled back to the point, not past it", a >= point - 0.05 and a - point < 0.2, "%.2f, point %.2f" % [a, point])
	_expect("the spirit behind is pulled forward to the point, not past it", b <= point + 0.06 and point - b < 0.2, "%.2f, point %.2f" % [b, point])
	var pulled := float(_at_hurt[back]) - float(start[2]) - walk
	_check("one 5 m back is pulled suck_metres", pulled, _num(&"suck_metres"), 0.35)
	_expect("and stays behind the point", float(_at_hurt[back]) <= point + 0.06, _at_hurt[back])
	# About 0.4 s of walking; a pull would add suck_metres.
	_expect("one 13 m back is not pulled", walk > 0.4 and walk < 1.6, walk)
	for id: int in [ahead, behind, back]:
		_expect_impact_hit(id, impact, smak * 1.5, mark)
	_expect_gone(ball)
	_expect("one 13 m back is not hurt", _hits(far, &"slag.inslag", mark).is_empty(), _hits(far, &"slag.inslag", mark))
	await _clean()


## A ball straight through a spirit: it takes its ball hit and what the impact
## is worth above that; its neighbour takes the impact by the area rule, with the smak of the hit.
func _direct_hit() -> void:
	var line := await _line_up([-18.0, -16.0, -5.0])
	var neighbour: int = line[0]
	var target: int = line[1]
	var far: int = line[2]
	var mark := _events.size()
	var d: float = _mobs.progress_of(target)
	var side: Vector3 = _pad.side_at(d)
	# Lead it by the 0.1 s the ball needs to get there.
	var aim: Vector3 = _mobs.position_of(target) + _pad.forward_at(d) * 0.26
	var ball: int = _balls.spawn_ball(aim + side * 3.0, -side * 30.0 + Vector3.UP * 0.6, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 1.0})
	await _ticks(90)
	var direct := _hits(target, &"bal", mark)
	_expect("the spirit hit takes one ball hit", direct.size() == 1, direct.size())
	_expect("one mob.impact", _count(&"mob.impact", mark) == 1, _count(&"mob.impact", mark))
	if direct.size() == 1:
		var smak := float(direct[0]["amount"]) / (_num(&"damage_per_smak") * 1.5 * _boog("damage"))
		var impact := _first(&"mob.impact", mark)
		_check("the impact has the smak of the hit", float(impact.get("smak", 0.0)), smak, 0.5)
		_expect_impact_hit(neighbour, impact, smak * 1.5, mark)
		_expect_impact_hit(target, impact, smak * 1.5, mark, float(direct[0]["amount"]))
	_expect("the far one is not hurt", _hits(far, &"slag.inslag", mark).is_empty(), "")
	await _ticks(60)
	_expect_gone(ball)
	_expect("it never lands and makes no second impact", _landings(ball, mark) == 0 and _count(&"mob.impact", mark) == 1,
			"%d landing(s), %d impact(s)" % [_landings(ball, mark), _count(&"mob.impact", mark)])
	await _clean()


## Two spirits on one spot: the ball hits the first it finds and is gone
## before it can hit the other.
func _through_two() -> void:
	var line: Array[int] = [_mobs.stand("kaasdief", 0, 20.0, 0.0, 20.0), _mobs.stand("kaasdief", 0, 20.0, 0.0, 20.0)]
	await _ticks(10)
	var mark := _events.size()
	var ball := _drop(_mobs.position_of(line[0]), 25.0, STRIKER)
	await _ticks(60)
	var direct := _hits(line[0], &"bal", mark).size() + _hits(line[1], &"bal", mark).size()
	_expect("of two on one spot one takes the ball hit", direct == 1 and _count(&"mob.impact", mark) == 1,
			"%d hit(s), %d impact(s)" % [direct, _count(&"mob.impact", mark)])
	_expect_gone(ball)
	await _clean()


## The softest landing explodes too; it hurts by the same formula, so little.
func _weak_landing() -> void:
	var line := await _line_up([-18.0])
	var mark := _events.size()
	var d: float = _mobs.progress_of(line[0])
	var ball: int = _balls.spawn_ball(_pad.point_at(d + 1.5) + Vector3.UP * 0.3, _pad.forward_at(d) * 2.0, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 0.05})
	await _ticks(60)
	var landed := _first(&"ball.landed", mark)
	var vel: Vector3 = landed.get("vel", Vector3.ZERO)
	var smak := float(landed.get("mass", 0.0)) * vel.length()
	_expect("a ball that trickles off the tee makes its impact", _landings(ball, mark) == 1 and _count(&"mob.impact", mark) == 1,
			"%d impact(s), %.1f smak" % [_count(&"mob.impact", mark), smak])
	_expect_impact_hit(line[0], _first(&"mob.impact", mark), smak * 1.5, mark)
	_expect_gone(ball)
	await _clean()


## A ball too slow to hit a spirit explodes against it all the same.
func _slow_touch() -> void:
	var target: int = _mobs.stand("bullebak", 0, 20.0, 0.0, 20.0)
	await _ticks(10)
	var mark := _events.size()
	var middle: Vector3 = _mobs.position_of(target)
	var side: Vector3 = _pad.side_at(20.0)
	var speed := _num(&"min_hit_speed") * 0.75
	var ball: int = _balls.spawn_ball(middle + side * 1.5 + Vector3.UP * 0.5, -side * speed, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 0.05})
	await _ticks(60)
	_expect("a slow touch of a spirit is no ball hit, but the impact", _hits(target, &"bal", mark).is_empty()
			and _landings(ball, mark) == 0 and _count(&"mob.impact", mark) == 1,
			"%d landing(s), %d impact(s)" % [_landings(ball, mark), _count(&"mob.impact", mark)])
	_expect_gone(ball)
	await _clean()


## With no spirit anywhere near, a landing explodes just the same.
func _empty_landing() -> void:
	var line := await _line_up([-18.0])
	var full := float(_mobs.hp_of(line[0]))
	var mark := _events.size()
	var ball := _drop(_pad.point_at(_mobs.progress_of(line[0]) + 15.0), 20.0, STRIKER)
	await _ticks(90)
	var impact := _first(&"mob.impact", mark)
	_expect("a landing far from every spirit makes the impact", _count(&"mob.impact", mark) == 1
			and impact["pos"] == _first(&"ball.landed", mark)["pos"], impact)
	_expect("and hurts none", float(_mobs.hp_of(line[0])) == full, _mobs.hp_of(line[0]))
	_expect_gone(ball)
	await _clean()


## A wall is a first touch as good as the ground.
func _wall() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 8, 8)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 200, 0)
	add_child(wall)
	await _ticks(2)
	var mark := _events.size()
	var ball: int = _balls.spawn_ball(Vector3(5, 200, 0), Vector3.LEFT * 20.0, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 1.0})
	await _ticks(60)
	var at: Vector3 = _first(&"mob.impact", mark).get("pos", Vector3.ZERO)
	_expect("a ball against a wall explodes there", _count(&"mob.impact", mark) == 1 and absf(at.x - 0.66) < 0.3 and at.y > 198.0, at)
	_expect_gone(ball)
	wall.queue_free()
	await _clean()


## A ball that lies still, or still bounces from another stroke, explodes at
## its first touch after the boogslag, not before it.
func _struck_again() -> void:
	for wait: int in [30, 400]:
		var mark := _events.size()
		var ball := _drop(_pad.point_at(20.0), 10.0, STRIKER, "drijf")
		await _ticks(wait)
		_expect("%d ticks after a drijf the ball is still there, unexploded" % wait,
				_balls.ball_position(ball) != null and _count(&"mob.impact", mark) == 0, _count(&"mob.impact", mark))
		if _balls.ball_position(ball) == null:
			continue
		_balls.strike_ball(ball, Vector3.UP * 8.0)
		ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 0.2})
		await _ticks(30)
		_expect("struck up, it is still whole in the air", _balls.ball_position(ball) != null and _count(&"mob.impact", mark) == 0, _count(&"mob.impact", mark))
		await _ticks(120)
		_expect("and explodes once when it comes down", _count(&"mob.impact", mark) == 1, _count(&"mob.impact", mark))
		_expect_gone(ball)
		await _clean()


## Strokes without an impact, a kind nobody knows and a match without a stroke
## service: the ball stays, and hitting a spirit later makes no impact either.
func _others_keep_their_ball() -> void:
	for kind: String in ["drijf", "rol", "onbekend", "geen dienst"]:
		var target: int = _mobs.stand("bullebak", 0, 20.0, 0.0, 20.0)
		await _ticks(10)
		var service := ctx.service(&"stroke")
		if kind == "geen dienst":
			ctx.withdraw(&"stroke")
		var mark := _events.size()
		var ball := _drop(_pad.point_at(30.0), 12.0, STRIKER, "boog" if kind == "geen dienst" else kind)
		await _ticks(60)
		_expect("%s: lands and stays" % kind, _landings(ball, mark) == 1 and _balls.ball_position(ball) != null, _landings(ball, mark))
		if _balls.ball_position(ball) != null:
			var way: Vector3 = _mobs.position_of(target) - _balls.ball_position(ball)
			_balls.deflect_ball(ball, way.normalized() * 25.0 + Vector3.UP)
		await _ticks(60)
		_expect("%s: hits a spirit after it, with no impact" % kind, _hits(target, &"bal", mark).size() >= 1
				and _count(&"mob.impact", mark) == 0 and _balls.ball_position(ball) != null,
				"%d hit(s), %d impact(s)" % [_hits(target, &"bal", mark).size(), _count(&"mob.impact", mark)])
		if kind == "geen dienst":
			ctx.provide(&"stroke", service)
		await _clean()


## slag.zuig pulls further: 3.75 m instead of 3 for a spirit 5.5 m back.
func _pull_mod() -> void:
	var line := await _line_up([-15.0, -5.0])
	var back: int = line[0]
	var far: int = line[1]
	var start := _progress(line)
	_watch = line
	_at_hurt = {}
	var mark := _events.size()
	_drop(_pad.point_at(start[0] + 5.5), 20.0, SUCKER)
	await _until_hurt()
	var walk := float(_at_hurt.get(far, start[1])) - float(start[1])
	var pulled := float(_at_hurt.get(back, start[0])) - float(start[0]) - walk
	_check("slag.zuig 0.25 pulls 1.25 times as far", pulled, _num(&"suck_metres") * 1.25, 0.35)
	_expect("mob.impact by the striker", _first(&"mob.impact", mark).get("by") == SUCKER, _first(&"mob.impact", mark))
	await _clean()


## slag.inslag widens the impact: a spirit about 3.9 m from a landing beside
## the road is out of reach at 3.5 m and in reach at 5.25 m.
func _radius_mod() -> void:
	for case: Array in [[STRIKER, 1.0, false], [WIDENER, 1.5, true]]:
		var line := await _line_up([-15.0])
		var spirit: int = line[0]
		var d: float = _mobs.progress_of(spirit)
		var mark := _events.size()
		_watch = []
		_at_hurt = {}
		_drop(_pad.point_at(d + 0.5) + _pad.side_at(d + 0.5) * 5.0, 20.0, case[0])
		await _ticks(40)
		var impact := _first(&"mob.impact", mark)
		_check("slag.inslag %.1f: radius" % (float(case[1]) - 1.0), float(impact.get("radius", 0.0)), _num(&"impact_radius") * float(case[1]), 0.01)
		var hit := not _hits(spirit, &"slag.inslag", mark).is_empty()
		_expect("slag.inslag %.1f: the spirit 3.9 m away is %s" % [float(case[1]) - 1.0, "hurt" if case[2] else "not hurt"], hit == case[2], hit)
		await _clean()


# --- helpers -----------------------------------------------------------------

## Kaasdieven tough enough to live through every case, pulled forward along
## the road by these (negative) metres and given time to settle.
func _line_up(metres: Array) -> Array[int]:
	var line: Array[int] = []
	for m: float in metres:
		var id: int = _mobs.spawn("kaasdief", 0, 20.0)
		line.append(id)
	await _ticks(2)
	for i in line.size():
		_mobs.push(line[i], metres[i])
	# A push slides over about slide_seconds; after two seconds none of it is left.
	await _ticks(120)
	return line


## A ball straight down onto a point on the ground, from 2 m above it.
func _drop(at: Vector3, speed: float, striker: int, kind: String = "boog") -> int:
	var ball: int = _balls.spawn_ball(Vector3(at.x, at.y + 2.0, at.z), Vector3.DOWN * speed, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": striker, "ball": ball, "kind": kind, "power": 1.0})
	return ball


func _expect_gone(ball: int) -> void:
	_expect("the ball is gone with its impact", _balls.ball_position(ball) == null, _balls.ball_position(ball))


func _until_hurt() -> void:
	var waited := 0
	while _at_hurt.is_empty() and waited < 60:
		await _ticks(1)
		waited += 1
	await _ticks(1)


## One impact hit on a spirit, of smak * damage_per_smak * (1 + slag.schade)
## * impact_share at the middle, falling off linearly to impact_edge at the rim.
## `had` is what a direct hit already did to it, which the impact leaves off.
func _expect_impact_hit(id: int, impact: Dictionary, scaled_smak: float, mark: int, had: float = 0.0) -> void:
	var hits := _hits(id, &"slag.inslag", mark)
	if hits.size() != 1:
		_expect("spirit %d takes one impact hit" % id, false, hits.size())
		return
	var at: Vector3 = impact["pos"]
	var where: Vector3 = hits[0]["pos"]
	var radius := float(impact["radius"])
	var off := Vector2(where.x - at.x, where.z - at.z).length() / radius
	var wanted := scaled_smak * _num(&"damage_per_smak") * _num(&"impact_share") * _boog("impact") * lerpf(1.0, _num(&"impact_edge"), clampf(off, 0.0, 1.0)) - had
	_check("spirit %d takes one impact hit by the formula (%.1f m out)" % [id, off * radius], float(hits[0]["amount"]), wanted, wanted * 0.01 + 0.01)
	_expect("by the striker", hits[0].get("by") == impact.get("by"), hits[0].get("by"))


func _clean() -> void:
	_mobs.clear()
	for id: int in _balls.ball_ids():
		_balls.remove_ball(id)
	await _ticks(5)


func _progress(ids: Array) -> Array[float]:
	var found: Array[float] = []
	for id: int in ids:
		found.append(_mobs.progress_of(id))
	return found


## A factor of the boogslag, from its resource.
func _boog(property: String) -> float:
	for soort: Resource in ctx.service(&"stroke").get(&"soorten"):
		if soort.get(&"id") == "boog":
			return float(soort.get(property))
	return NAN


func _num(property: StringName) -> float:
	return float(_mobs.get(property))


func _hits(id: int, source: StringName, mark: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry in _events.slice(mark):
		if entry["event"] == &"mob.hit" and entry.get("id") == id and entry.get("source") == source:
			found.append(entry)
	return found


func _landings(ball: int, mark: int) -> int:
	var n := 0
	for entry in _events.slice(mark):
		if entry["event"] == &"ball.landed" and entry["ball"] == ball:
			n += 1
	return n


func _first(event: StringName, mark: int) -> Dictionary:
	for entry in _events.slice(mark):
		if entry["event"] == event:
			return entry
	return {}


func _count(event: StringName, mark: int) -> int:
	var n := 0
	for entry in _events.slice(mark):
		if entry["event"] == event:
			n += 1
	return n


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[inslag] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("INSLAG FAIL" if _failed else "INSLAG PASS")
	get_tree().quit(1 if _failed else 0)
