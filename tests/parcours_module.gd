extends "res://core/module.gd"
## Checks the race up the house (modules/parcours): the clock starts when a
## kolver leaves the first point and not before, counts right, takes each step
## once and in order, forgives a step passed over (and does not when `strict`),
## goes back when the start is entered again, ends at the bell, keeps the
## fastest time on the board and in the file, and stops on "match.reset". The
## bell also rings for somebody who does not race.
## Prints PARCOURS PASS or PARCOURS FAIL: why, and quits.
##
##   --ruleset=korpshuis --with=test:res://tests/parcours_module.gd \
##       --parcours-bestand=user://parcours-toets.json

const Args = preload("res://core/args.gd")

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


var _problems: PackedStringArray = []
var _events: Array = []
var _body: Node3D
var _points: Array = []
var _file := ""


func _module_setup() -> void:
	_file = str(Args.list(ctx.args, "parcours-bestand").back())
	if FileAccess.file_exists(_file):
		DirAccess.remove_absolute(_file)
	for event: StringName in [&"race.started", &"race.checkpoint", &"race.finished", &"race.bell"]:
		ctx.bus.on(event, func(data: Dictionary) -> void: _events.append([event, data]))


func _module_start() -> void:
	_run()


func _run() -> void:
	await _ticks(30)
	var race := ctx.service(&"race")
	var arena := ctx.service(&"arena")
	var module: Node = race
	var board: Node = arena.markers(&"tijdenbord")[0]
	var me := ctx.net.local_id()
	ctx.service(&"kolvers").set_local_brain(StillBrain.new())
	_body = ctx.service(&"kolvers").local_kolver()
	_points = arena.markers(&"kiempunt")
	_expect(race.points() == 4, "%d steps" % race.points())
	_expect(race.best_of(me) == 0.0 and race.standings().is_empty(), "somebody has a time already")
	_expect(race.time_text(67.44) == "1:07,4" and race.time_text(9.0) == "0:09,0", "time text %s" % race.time_text(67.44))

	# The bell without a race.
	await _go(4)
	_expect(_names() == [&"race.bell"], "only the bell: %s" % [_names()])
	await _ticks(60)
	_expect(_events.size() == 1, "the bell rings once for one touch")

	# A whole run, two seconds at each point.
	await _go(0)
	await _ticks(60)
	_expect(race.running(me).is_empty(), "the clock runs while the kolver waits in the start")
	_events.clear()
	for order in [1, 2, 3]:
		await _go(order, 120)
	await _go(4)
	_expect(_names() == [&"race.started", &"race.checkpoint", &"race.checkpoint", &"race.checkpoint", &"race.bell", &"race.checkpoint", &"race.finished"], "a run: %s" % [_names()])
	var orders := _events.filter(func(event: Array) -> bool: return event[0] == &"race.checkpoint").map(func(event: Array) -> int: return event[1]["order"])
	_expect(orders == [1, 2, 3, 4], "orders %s" % [orders])
	for event: Array in _events:
		_expect(event[1]["peer"] == me, "%s for peer %s" % [event[0], event[1]["peer"]])
		if event[0] == &"race.checkpoint":
			_expect(event[1]["of"] == 4, "of %s" % event[1]["of"])
	var slow: float = _events.back()[1]["seconds"]
	_expect(absf(slow - 6.0) < 0.3, "three times two seconds took %.2f s" % slow)
	_expect(_events.back()[1]["best"] == slow and race.best_of(me) == slow, "the first run is the best")
	_expect(race.running(me).is_empty(), "the clock runs on after the bell")
	_expect(board.shown().contains(race.time_text(slow)), "the board says '%s'" % board.shown())

	# Into the start again: the clock goes back, and a step passed over counts.
	await _go(0)
	await _go(1, 60)
	await _go(0, 10)
	_expect(race.running(me).is_empty(), "the start does not put the clock back")
	_events.clear()
	await _go(2, 60)
	await _go(1, 30)
	_expect(race.running(me).get("order") == 2, "a step back counts: %s" % race.running(me))
	await _go(3, 120)
	await _go(4)
	var fast: float = _events.back()[1]["seconds"]
	_expect(_events.back()[0] == &"race.finished" and fast < slow and race.best_of(me) == fast, "a faster run is not the best")

	# Slower than the best: the best stays.
	await _go(0)
	_events.clear()
	await _go(3, 420)
	await _go(4)
	_expect(_events.back()[1]["seconds"] > fast and _events.back()[1]["best"] == fast and race.best_of(me) == fast, "a slow run took the best's place")

	# Strict: no step may be passed over.
	module.strict = true
	await _go(0)
	_events.clear()
	await _go(2, 30)
	await _go(4)
	_expect(not _names().has(&"race.checkpoint") and not _names().has(&"race.finished"), "strict lets steps be passed over")
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)
	_expect(race.running(me).is_empty(), "a reset leaves the clock running")
	_expect(race.best_of(me) == fast, "a reset takes the best time")

	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file))
	var course: Dictionary = (kept as Dictionary).values()[0] if kept is Dictionary and not kept.is_empty() else {}
	_expect(absf(float(course.get("seconds", 0.0)) - fast) < 0.001, "the file says %s" % course.get("seconds"))
	_expect((course.get("track", []) as Array).size() >= 3 * 8 * 3, "the ghost has %d numbers" % (course.get("track", []) as Array).size())
	DirAccess.remove_absolute(_file)

	for problem in _problems:
		print("[parcours] " + problem)
	print("PARCOURS PASS" if _problems.is_empty() else "PARCOURS FAIL: " + _problems[0])
	get_tree().quit(0 if _problems.is_empty() else 1)


## Puts the kolver in the first point with this order and waits.
func _go(order: int, ticks: int = 4) -> void:
	for point: Node3D in _points:
		if point.order == order:
			# Over the floor beside the bell, not over the shaft under it.
			_body.global_position = point.global_position + (Vector3(-3.9, 0.1, 0.0) if order == 4 else Vector3.UP * 0.1)
			_body.velocity = Vector3.ZERO
			break
	await _ticks(ticks)


func _names() -> Array:
	return _events.map(func(event: Array) -> StringName: return event[0])


func _expect(good: bool, problem: String) -> void:
	if not good:
		_problems.append(problem)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame
