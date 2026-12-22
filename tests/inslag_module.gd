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

## The stroke that makes an impact; what it is worth is asked from the stroke service.
const STRIKER := 5    # slag.schade 0.5
const SUCKER := 6     # slag.zuig 0.25
const WIDENER := 7    # slag.inslag 0.5

var _failed := false
var _events: Array[Dictionary] = []
var _watch: Array[int] = []       # spirits whose road distance is noted at the first impact hit
var _at_hurt: Dictionary = {}     # id -> road distance when the impact hurt
var _remove_on_landing := false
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
	await _weak_roll()
	await _bounces()
	await _empty_landing_keeps_it()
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
	if event == &"ball.landed" and _remove_on_landing:
		# The bounce would fly up through the gathered spirits and hit them.
		_balls.call_deferred(&"remove_ball", int(data["ball"]))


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
	_remove_on_landing = true
	_drop(_pad.point_at((start[0] + start[1]) * 0.5), 20.0, STRIKER)
	await _until_hurt()
	_remove_on_landing = false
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
	var landings := 0
	for entry in _events.slice(mark):
		if entry["event"] == &"ball.landed" and entry["ball"] == ball:
			landings += 1
	_expect("the ball lands after the hit and makes no second impact", landings == 1 and _count(&"mob.impact", mark) == 1,
			"%d landing(s), %d impact(s)" % [landings, _count(&"mob.impact", mark)])
	await _clean()


## A ball that trickles off the tee lands, but makes no impact.
func _weak_roll() -> void:
	var line := await _line_up([-18.0, -5.0])
	var near: int = line[0]
	var mark := _events.size()
	var d: float = _mobs.progress_of(near)
	var start := _progress(line)
	var ball: int = _balls.spawn_ball(_pad.point_at(d + 1.5) + Vector3.UP * 0.3, _pad.forward_at(d) * 2.0, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 0.05})
	await _ticks(40)
	var landed := _first(&"ball.landed", mark)
	var vel: Vector3 = landed.get("vel", Vector3.ZERO)
	var smak := float(landed.get("mass", 0.0)) * vel.length()
	_expect("a weak roll lands", not landed.is_empty() and smak < _num(&"min_impact_smak"), smak)
	_expect("and makes no impact", _count(&"mob.impact", mark) == 0 and _hits(near, &"slag.inslag", mark).is_empty(), _count(&"mob.impact", mark))
	var now := _progress(line)
	_check("nor pulls", (now[0] - start[0]) - (now[1] - start[1]), 0.0, 0.25)
	await _clean()


## A ball bounces on after its first landing: no second impact until it is
## struck again.
func _bounces() -> void:
	var line := await _line_up([-18.0])
	# Held in place, so it is still in reach when the ball comes down again.
	_mobs.slow(line[0], 0.0, 60.0)
	var mark := _events.size()
	var ball := _drop(_pad.point_at(_mobs.progress_of(line[0]) + 2.5), 20.0, STRIKER)
	await _ticks(150)
	_expect("bouncing on lands once and makes one impact", _landings(ball, mark) == 1 and _count(&"mob.impact", mark) == 1,
			"%d landing(s), %d impact(s)" % [_landings(ball, mark), _count(&"mob.impact", mark)])
	_balls.strike_ball(ball, Vector3.UP * 14.0)
	ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 1.0})
	await _ticks(240)
	_expect("struck again, it lands and makes an impact once more", _landings(ball, mark) == 2 and _count(&"mob.impact", mark) == 2,
			"%d landing(s), %d impact(s)" % [_landings(ball, mark), _count(&"mob.impact", mark)])
	await _clean()


## A ball that lands where no spirit is in reach keeps its impact for the
## first spirit it hits: a rolled stroke is not spent at the tee.
func _empty_landing_keeps_it() -> void:
	var line := await _line_up([-18.0, -16.5])
	var target: int = line[1]
	var mark := _events.size()
	var d: float = _mobs.progress_of(target)
	var side: Vector3 = _pad.side_at(d)
	var reach := maxf(_num(&"suck_radius"), _num(&"impact_radius"))
	# Teed beside the road, out of reach of both, and driven low at the spirit.
	var from: Vector3 = _mobs.position_of(target) + _pad.forward_at(d) * 0.5 + side * (reach + 6.0)
	var ball: int = _balls.spawn_ball(Vector3(from.x, _pad.point_at(d).y + 0.3, from.z), -side * 30.0, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": STRIKER, "ball": ball, "kind": "boog", "power": 1.0})
	await _ticks(90)
	var landed := _first(&"ball.landed", mark)
	var impact := _first(&"mob.impact", mark)
	_expect("the rolled ball lands out of reach of every spirit", not landed.is_empty()
			and _mobs.in_range(landed.get("pos", Vector3.ZERO), reach).is_empty(), landed.get("pos"))
	_expect("that landing makes no impact, the hit on the spirit makes the one", _count(&"mob.impact", mark) == 1
			and _hits(target, &"bal", mark).size() == 1, "%d impact(s), %d hit(s)" % [_count(&"mob.impact", mark), _hits(target, &"bal", mark).size()])
	if not impact.is_empty():
		var at: Vector3 = impact["pos"]
		var seen: Vector3 = _mobs.position_of(target) if _mobs.position_of(target) is Vector3 else at
		var touched: Vector3 = landed.get("pos", at)
		var from_landing := Vector2(at.x - touched.x, at.z - touched.z).length()
		var from_spirit := Vector2(at.x - seen.x, at.z - seen.z).length()
		# The spirit was bowled back since, so "at the spirit" is a few metres wide.
		_expect("the impact is at the spirit, not at the landing", from_spirit < 4.0 and from_landing > reach * 0.5,
				"%.1f m from the spirit, %.1f m from the landing" % [from_spirit, from_landing])
		_expect("the neighbour takes impact damage", _hits(line[0], &"slag.inslag", mark).size() == 1, _hits(line[0], &"slag.inslag", mark).size())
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
	_remove_on_landing = true
	_drop(_pad.point_at(start[0] + 5.5), 20.0, SUCKER)
	await _until_hurt()
	_remove_on_landing = false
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
func _drop(at: Vector3, speed: float, striker: int) -> int:
	var ball: int = _balls.spawn_ball(Vector3(at.x, at.y + 2.0, at.z), Vector3.DOWN * speed, "klei")
	ctx.bus.emit(&"stroke.struck", {"peer": striker, "ball": ball, "kind": "boog", "power": 1.0})
	return ball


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
