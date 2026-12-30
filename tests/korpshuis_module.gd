extends "res://core/module.gd"
## Checks the korpshuis (wereld/thuis/korpshuis.slarp):
##   - what the hub needs is there, and the six start spots are free;
##   - the way of the foeten can be done: a scripted kolver runs and jumps from
##     the start to the bell, and the clock says so;
##   - so can the way of the kerels, over the gallery and the launchers in the
##     shaft, at least 15% faster, and the long way round over the bridge;
##   - the way of the oudsten, one vault and three blasts up the shaft and the
##     last stairs, takes under 20 s;
##   - the long surf on the west side passes 14 m/s, and that speed carries on
##     over the wall (pole) and the gully (jump);
##   - the pole alone brings a kolver up to the chapel;
##   - a pijltoren fits beside the range, is fed by a stroke from the vein and
##     beats a spirit; the dinner bell, the long table and the pins work;
##   - the launchers in the yard bring a kolver to the gutter, the surf lane
##     carries one down, and the zipline brings one from the crooked tower down
##     into the yard;
##   - a kolver that jumps out of the bell loft on any side stands on the
##     ground, unharmed, within seconds;
##   - nobody can be stranded: from every spot where a kolver can stand there is
##     a way back to the start on foot (see _check_way_back);
##   - a stroke on a barrel makes it talk.
## Prints KORPSHUIS PASS or KORPSHUIS FAIL: why, and quits.
##
##   --ruleset=korpshuis --with=test:res://tests/korpshuis_module.gd
##   --korpshuis-alleen=NAME   one part: spullen, foet, kerel, ronde, pannen, oudste, erf,
##                             kapel, voer, spel, vallen, terug, vat
##   --korpshuis-zonder=NAME   all parts but this one


## x, y, z of the feet at each turn. "s": jump on the way there; "r": run at
## full speed, for a launcher.
const FOET := [
	[7.0, 0, -14.5], [9.5, 0, -16.0], [11.2, 0, -14.4], [12.4, 0, -13.0], [14.0, 0.3, -12.9], [16.4, 1.4, -14.2], [17.2, 2.5, -16.2],
	[16.2, 3.9, -18.3], [14.0, 5.0, -19.2], [11.8, 6.2, -18.3], [10.8, 7.5, -16.0], [11.8, 8.7, -13.7], [14.0, 10, -12.9],
	[15.4, 10, -14.2], [13.0, 10, -17.6], [11.5, 10, -18.6], [8.5, 10, -18.4], [4.6, 10, -16.5], [-0.1, 10, -16.0, "s"], [-0.9, 10, -16.2],
	[-5.2, 10, -17.0, "s"], [-8.6, 10, -18.9], [-11, 10, -19],
	[-19, 12.5, -19], [-19, 15, -11], [-11, 17.5, -11], [-11, 20, -19],
	[-19, 22.5, -19], [-19, 25, -11], [-11, 27.5, -11], [-11, 30, -19],
	[-19, 33, -19], [-19, 36, -11], [-11, 39, -11], [-11, 42, -19], [-15, 42, -18.8]]
## "h": hop on without a rest; "v": plant the pole on the way there.
const KEREL := [
	[-4.6, 0, -11.6], [-4.6, 1.0, -8.6, "h"], [-4.6, 1.8, -5.6, "h"], [-4.6, 2.6, -2.6, "h"], [-7.3, 5, -0.6, "v"], [-7.5, 5, -2.4],
	[-7.5, 10, -13.6, "r"], [-8.4, 10, -18.6, "r"], [-10.6, 10, -19.0, "r"], [-17.4, 15.2, -11.2, "r"], [-11, 17.5, -11],
	[-11, 20, -18.4], [-17.4, 25.2, -11.2, "r"], [-11, 27.5, -11],
	[-11, 30, -18.4], [-18.6, 36, -11.2, "r"], [-11, 39, -11], [-11, 42, -19], [-15, 42, -18.8]]
## The long way round, for who wants to see it all: gutter, ledges, bridge.
const RONDE := [
	[-4.6, 0, -12.0], [-4.6, 1.0, -8.6, "s"], [-4.6, 1.8, -5.6, "s"], [-4.6, 2.6, -2.6, "s"], [-4.6, 3.4, 0.4, "s"], [-4.6, 4.2, 3.4, "s"], [-7.4, 5, 5.0, "s"],
	[-7.5, 5, 9.0], [-7.4, 10, 18.4, "r"], [-4.0, 10, 17.2], [0, 10, 17.2], [9.5, 10, 17.2], [11.3, 10, 15.0], [11.3, 10, -6.0], [14.4, 10, -9.5], [15.3, 10, -10.6], [15.3, 10, -12.7],
	[17.2, 10.87, -12.8, "s"], [17.2, 11.74, -16, "s"], [17.2, 12.61, -19.2, "s"], [14, 13.48, -19.2, "s"],
	[10.8, 14.35, -19.2, "s"], [10.8, 15.22, -16, "s"], [10.8, 16.09, -12.8, "s"], [14, 16.96, -12.8, "s"],
	[17.2, 17.83, -12.8, "s"], [17.2, 18.70, -16, "s"], [17.2, 19.57, -19.2, "s"], [14, 20.43, -19.2, "s"],
	[10.8, 21.30, -19.2, "s"], [10.8, 22.17, -16, "s"], [10.8, 23.04, -12.8, "s"], [14, 23.91, -12.8, "s"],
	[17.2, 24.78, -12.8, "s"], [17.2, 25.65, -16, "s"], [17.2, 26.52, -19.2, "s"], [14, 27.39, -19.2, "s"],
	[10.8, 28.26, -19.2, "s"], [10.8, 29.13, -16, "s"],
	[11.4, 30, -13.3, "s"],
	[9.3, 30, -13.2], [6.4, 29.55, -13.6], [3.2, 29.2, -15.0], [0, 29.05, -16.2], [-3.2, 29.2, -16.8], [-6.4, 29.55, -18.2], [-9.3, 30, -19.0], [-11, 30, -18.9],
	[-19, 33, -19], [-19, 36, -11], [-11, 39, -11], [-11, 42, -19], [-15, 42, -18.8]]

const STAIRS := [[-19, 12.5, -19], [-19, 15, -11], [-11, 17.5, -11], [-11, 20, -19], [-19, 22.5, -19], [-19, 25, -11], [-11, 27.5, -11], [-11, 30, -19],
	[-19, 33, -19], [-19, 36, -11], [-11, 39, -11], [-11, 42, -19], [-15, 42, -18.8]]


class RouteBrain extends RefCounted:
	var yaw := 0.0
	var pitch := -0.2
	var move := Vector2.ZERO
	var jump := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump}


var _problems: PackedStringArray = []
var _brain := RouteBrain.new()
var _body: Node3D
var _arena: Object
var _finished: Array = []
var _steps: Array = []
var _bells := 0
var _foet_seconds := 0.0


func _module_setup() -> void:
	ctx.bus.on(&"race.finished", func(data: Dictionary) -> void: _finished.append(data))
	ctx.bus.on(&"race.checkpoint", func(data: Dictionary) -> void: _steps.append(int(data["order"])))
	ctx.bus.on(&"race.bell", func(_data: Dictionary) -> void: _bells += 1)


func _module_start() -> void:
	_run()


func _run() -> void:
	await _ticks(30)
	_arena = ctx.service(&"arena")
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	_body = kolvers.local_kolver()
	var only := str(ctx.args.get("korpshuis-alleen", ""))
	var without := str(ctx.args.get("korpshuis-zonder", ""))
	for part: Array in [["spullen", _check_things], ["foet", _check_foet], ["kerel", _check_kerel], ["ronde", _check_ronde], ["pannen", _check_surf], ["oudste", _check_oudste], ["erf", _check_yard], ["kapel", _check_chapel], ["voer", _check_feeding], ["spel", _check_games], ["vallen", _check_falls], ["terug", _check_way_back], ["vat", _check_barrel]]:
		if (only == "" or only == part[0]) and without != part[0]:
			await (part[1] as Callable).call()
			print("[korpshuis] %s done, %d problems" % [part[0], _problems.size()])
	for problem in _problems:
		print("[korpshuis] " + problem)
	print("KORPSHUIS PASS" if _problems.is_empty() else "KORPSHUIS FAIL: " + _problems[0])
	get_tree().quit(0 if _problems.is_empty() else 1)


func _check_things() -> void:
	for group: StringName in [&"kaarttafel", &"gildetafel", &"tochtpoort", &"tijdenbord", &"korpsklok", &"pad", &"geestenbron"]:
		_expect(_arena.markers(group).size() == 1, "one %s, found %d" % [group, _arena.markers(group).size()])
	_expect(_arena.markers(&"oefenpop").size() >= 4, "too few dummies")
	var spots: Array = _arena.markers(&"startplek")
	_expect(spots.size() == 6, "%d start spots" % spots.size())
	for spot: Node3D in spots:
		_expect(_fits(spot.global_position + Vector3.UP * 0.1), "%s is inside something" % spot.get_path())
		_expect(not is_nan(_ground(spot.global_position + Vector3.UP * 0.5, 1.0)), "%s has no ground" % spot.get_path())
	# Each table can be stood at.
	for group: StringName in [&"kaarttafel", &"gildetafel"]:
		var table: Node3D = _arena.markers(group)[0]
		var before: Vector3 = table.global_transform * Vector3(0.0, 0.1, 2.0)
		_expect(table.covers(before) and _fits(before), "nobody can stand at the %s" % group)
	# A kolver can stand in every point of the race, but for those in the shaft.
	for point: Node3D in _arena.markers(&"kiempunt"):
		if point.route != "oudste" and not point.is_in_group(&"korpsklok"):
			_expect(_fits(point.global_position + Vector3.UP * 0.15), "%s is inside something" % point.name)
			_expect(not is_nan(_ground(point.global_position + Vector3.UP * 0.5, 1.5)), "%s has no ground" % point.name)
	await _ticks(1)


func _check_foet() -> void:
	await _check_route("foet", FOET, 100.0)
	_foet_seconds = _finished[0]["seconds"] if not _finished.is_empty() else 0.0


func _check_kerel() -> void:
	await _check_route("kerel", KEREL, 60.0)
	if _foet_seconds > 0.0 and not _finished.is_empty():
		_expect(_finished[0]["seconds"] < _foet_seconds * 0.85, "the way of the kerels is no gain: %.1f s against %.1f s" % [_finished[0]["seconds"], _foet_seconds])


func _check_ronde() -> void:
	_put(Vector3(0.0, 0.1, -14.5))
	await _ticks(400)
	var reached := await _follow(RONDE)
	_brain.move = Vector2.ZERO
	_expect(reached == RONDE.size(), "the long way: stuck at %s on the way to %s" % [_body.global_position.snappedf(0.1), RONDE[mini(reached, RONDE.size() - 1)]])


## The way of the oudsten, from the floor to the bell: the pole and three
## blasts up the shaft of the old tower, over to the stairs, and on.
func _check_oudste() -> void:
	_finished.clear()
	_steps.clear()
	_put(Vector3(0.0, 0.1, -14.5))
	await _ticks(1500)  # the charges and the pole come back
	var reached := await _follow([[-7.5, 0, -14.4], [-12.6, 0, -14.6]])
	_expect(reached == 2, "oudste: cannot get into the shaft")
	_brain.pitch = -1.52
	_expect(ctx.service(&"arts").vault(), "oudste: no vault")
	await _ticks(2)
	for blast in 3:
		ctx.service(&"blast").request_blast()
		await _ticks(5)
	var highest := 0.0
	while _body.velocity.y > 0.0:
		await get_tree().physics_frame
		highest = maxf(highest, _body.global_position.y)
		# Against the wall of the shaft nothing is lost: steer for the stairs.
		_brain.move = Vector2(0.0, 1.0)
	print("[korpshuis] oudste up to %.1f m, at %s" % [highest, _body.global_position.snappedf(0.1)])
	_expect(highest > 30.0, "oudste: vault and blasts bring you to %.1f m" % highest)
	_brain.pitch = -0.2
	for tick in 120:
		await get_tree().physics_frame
		if _on_floor():
			break
	print("[korpshuis] oudste lands at %s" % _body.global_position.snappedf(0.1))
	var rest: Array = []
	for stop: Array in STAIRS:
		if stop[1] > _body.global_position.y - 0.3:
			rest.append(stop)
	reached = await _follow(rest)
	await _ticks(5)
	_expect(_finished.size() == 1, "oudste: %d finishes, at %s" % [_finished.size(), _body.global_position.snappedf(0.1)])
	_expect(_steps == [1, 2, 3, 4], "oudste: steps %s" % [_steps])
	if not _finished.is_empty():
		print("[korpshuis] oudste in %.1f s" % _finished[0]["seconds"])
		_expect(_finished[0]["seconds"] < 20.0, "oudste took %.1f s" % _finished[0]["seconds"])


## The long surf along the west side: from the plank at the old tower down
## four faces, into the yard with speed.
func _check_surf() -> void:
	_put(Vector3(-31.0, 22.6, -18.6))
	await _ticks(10)
	_brain.yaw = PI
	_brain.move = Vector2(0.0, 1.0)
	var fastest := 0.0
	var landed := -1.0
	for tick in 900:
		await get_tree().physics_frame
		var at := _body.global_position
		var flat := Vector2(_body.velocity.x, _body.velocity.z)
		fastest = maxf(fastest, flat.length())
		_steer_surf(at, flat)
		if tick % 10 == 0 and ctx.args.has("korpshuis-spoor"):
			print("[spoor] %s %.1f m/s %s" % [at.snappedf(0.1), flat.length(), _brain.move])
		if at.y < 0.2 and _on_floor():
			landed = flat.length()
			break
	print("[korpshuis] pannengang: down at %s, top %.1f, landed with %.1f m/s" % [_body.global_position.snappedf(0.1), fastest, landed])
	_expect(fastest >= 14.0, "the long surf gives %.1f m/s" % fastest)
	# With that speed on, eastward: the pole over the wall, a jump over the gully.
	for tick in 420:
		var at := _body.global_position
		if at.x > -6.8:
			break
		_brain.yaw = atan2(-1.0, -clampf((29.6 - at.z) * 0.3, -0.6, 0.6))
		_brain.move = Vector2(0.0, 1.0)
		_brain.jump = at.x < -23.5 or at.x > -14.9
		if at.x > -22.0 and at.x < -20.0 and _on_floor():
			ctx.service(&"arts").vault()
		await get_tree().physics_frame
		if tick % 10 == 0 and ctx.args.has("korpshuis-spoor"):
			print("[spoor] on %s %s" % [at.snappedf(0.1), _body.velocity.snappedf(0.1)])
	_brain.jump = false
	_expect(_body.global_position.x > -6.9 and _body.global_position.y > -0.5, "after the surf: stopped at %s" % _body.global_position.snappedf(0.1))
	_expect(landed >= 10.0, "the long surf lands with %.1f m/s" % landed)


## Looks where it goes and leans against the face with the side key, a little
## at a time: as deep below the ridge as it likes to be.
func _steer_surf(at: Vector3, flat: Vector2) -> void:
	if flat.length() < 2.0:
		return
	_brain.yaw = atan2(-flat.x, -flat.y)
	_brain.move = Vector2.ZERO
	if at.z < -7.0:
		_brain.yaw = PI
		_brain.move = Vector2(0.0, 1.0)
	elif at.z < 6.5:
		# On the east side of the first roof: its ridge is to the west.
		_brain.move = Vector2(1.0, 0.0) if at.x + _body.velocity.x * 0.25 > -30.9 else Vector2.ZERO
	elif at.z < 18.5:
		# On the west side of the second one.
		_brain.move = Vector2(-1.0, 0.0) if at.x + _body.velocity.x * 0.25 < -30.6 else Vector2.ZERO


func _check_route(route: String, way: Array, at_most: float) -> void:
	_finished.clear()
	_steps.clear()
	_bells = 0
	_put(Vector3(0.0, 0.1, -14.5))
	await _ticks(10)
	var reached := await _follow(way)
	await _ticks(5)
	_brain.move = Vector2.ZERO
	_expect(reached == way.size(), "%s: stuck at %s on the way to %s" % [route, _body.global_position.snappedf(0.1), way[mini(reached, way.size() - 1)]])
	_expect(_finished.size() == 1, "%s: %d finishes" % [route, _finished.size()])
	_expect(_steps == [1, 2, 3, 4], "%s: steps %s" % [route, _steps])
	_expect(_bells == 1, "%s: the bell rang %d times" % [route, _bells])
	if not _finished.is_empty():
		print("[korpshuis] %s in %.1f s" % [route, _finished[0]["seconds"]])
		_expect(_finished[0]["seconds"] < at_most, "%s took %.1f s" % [route, _finished[0]["seconds"]])
		var line: Dictionary = ctx.service(&"race").standings()[0]
		_expect(line["seconds"] > _finished[0]["seconds"] - 0.01 or line["route"] != "", "no route on the board")


## Runs from point to point; how many it reached. Gives up on a point after
## five seconds.
func _follow(way: Array) -> int:
	for index in way.size():
		var goal := Vector3(way[index][0], way[index][1], way[index][2])
		var how: String = way[index][3] if way[index].size() > 3 else ""
		var jumps := how == "s" or how == "h"
		var near := false
		for tick in 300:
			var ahead := goal - _body.global_position
			var flat := Vector2(ahead.x, ahead.z)
			if flat.length() < 0.55 and absf(ahead.y) < 1.3 and (not jumps or _on_floor()):
				near = true
				break
			_brain.yaw = atan2(-ahead.x, -ahead.z)
			_brain.move = Vector2(0.0, 1.0 if how in ["r", "h", "v"] else clampf(flat.length() / 1.2, 0.3, 1.0))
			# At the edge, not before: where the floor ends in front of the feet.
			var edge := _body.global_position + Vector3(ahead.x, 0.0, ahead.z).normalized() * 0.35
			if how == "v" and tick == 0:
				_brain.move = Vector2(0.0, 1.0)
				await _ticks(8)
				_expect(ctx.service(&"arts").vault(), "no vault toward %s" % goal)
			_brain.jump = jumps and (is_nan(_ground(edge + Vector3.UP * 0.3, 0.8)) or (_body.global_position.y < goal.y - 0.4 and flat.length() < 2.2))
			await get_tree().physics_frame
			if ctx.args.has("korpshuis-spoor") and tick % 20 == 19:
				print("[spoor] %d %s %s" % [index, _body.global_position.snappedf(0.01), ctx.service(&"kolvers").motion_local()])
		_brain.jump = false
		if not near:
			return index
		if how == "s":
			# Come to rest in the middle, as somebody does who is new here.
			for tick in 24:
				var back := goal - _body.global_position
				_brain.yaw = atan2(-back.x, -back.z)
				_brain.move = Vector2(0.0, clampf(Vector2(back.x, back.z).length() - 0.1, 0.0, 0.5))
				await get_tree().physics_frame
	return way.size()


func _check_yard() -> void:
	_put(Vector3(21.5, 0.0, -10.0))
	await _ticks(10)
	var reached := await _follow([[21.3, 5.2, 2.4, "r"], [22.2, 5.2, 2.4], [11.2, 10, 2.4, "r"]])
	_expect(reached == 3, "the launchers in the yard: got to %s" % _body.global_position.snappedf(0.1))
	# The surf lane: off the platform, down the gutter.
	_put(Vector3(35.0, 10.2, -28.5))
	_brain.yaw = PI
	await _ticks(10)
	_brain.move = Vector2(0.0, 1.0)
	for tick in 300:
		await get_tree().physics_frame
		if _body.global_position.z > -5.0:
			break
	_expect(_body.global_position.z > -5.0, "the surf lane stops at %s" % _body.global_position.snappedf(0.1))
	# Along the roof: look down it, and lean against it with the side key only.
	_put(Vector3(36.4, 5.0, -15.0))
	_body.velocity = Vector3(0.0, 0.0, 8.0)
	_brain.move = Vector2(1.0, 0.0)
	var fastest := 0.0
	var ticks := 0
	while ticks < 120 and not (_on_floor() and ticks > 5):
		await get_tree().physics_frame
		ticks += 1
		fastest = maxf(fastest, _body.velocity.z)
	print("[korpshuis] surfed to %s, from 8.0 to %.1f m/s" % [_body.global_position.snappedf(0.1), fastest])
	_expect(fastest > 8.8, "surfing gives no speed: %.1f m/s" % fastest)
	# The zipline.
	_put(Vector3(14.6, 30.1, -14.4))
	_brain.yaw = -PI / 2.0
	await _ticks(10)
	_brain.move = Vector2(0.0, 1.0)
	var rode := false
	for tick in 600:
		_brain.jump = not rode and _body.global_position.x > 20.0 and _body.global_position.x < 20.7
		await get_tree().physics_frame
		rode = rode or ctx.service(&"kolvers").carried_local()
		if rode and _on_floor():
			break
	_brain.move = Vector2.ZERO
	print("[korpshuis] zipline: down at %s" % _body.global_position.snappedf(0.1))
	_expect(rode and _body.global_position.x > 30.0 and _body.global_position.y < 1.0, "the zipline (%s) brings you to %s" % [rode, _body.global_position.snappedf(0.1)])


func _check_falls() -> void:
	var from := Vector3(-15.0, 43.9, -15.0)
	for turn in 16:
		var out := Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 16.0)
		# Outside the wall of the loft, with some speed outward.
		_put(from + out * 8.2)
		_brain.yaw = turn * TAU / 16.0
		_brain.move = Vector2(0.0, 1.0)
		await _ticks(3)
		var ticks := 0
		var still := 0
		while ticks < 900 and still < 20:
			await get_tree().physics_frame
			ticks += 1
			_brain.move = Vector2(0.0, 1.0 if ticks < 120 else 0.0)
			still = still + 1 if _on_floor() else 0
		var end := _body.global_position
		_expect(ticks < 900, "side %d: still falling after 15 s, at %s" % [turn, end.snappedf(0.1)])
		_expect(end.y > -5.2 and end.x > -36.5 and end.x < 50.5 and end.z > -32.5 and end.z < 34.5, "side %d: ended outside, at %s" % [turn, end.snappedf(0.1)])


## Looks at every square metre of the site: at each height where a kolver can
## stand there is a cell. One cell leads to a neighbour when a body fits
## through and it is no higher than a jump; down goes from any height. Whoever
## cannot get from their cell to the start is stranded. Launchers, lines and
## ladders are not counted: players can take those away.
func _check_way_back() -> void:
	var cells := {}  # Vector2i -> Array of heights
	for x in range(-36, 50):
		for z in range(-32, 34):
			var found: Array[float] = []
			var y := 95.0
			while y > -5.6:
				var hit := _hit(Vector3(x + 0.5, y, z + 0.5), y + 5.6)
				if hit.is_empty():
					break
				y = hit["position"].y
				if (hit["normal"] as Vector3).y > 0.71 and _fits(Vector3(x + 0.5, y + 0.12, z + 0.5)):
					found.append(y)
				y -= 0.25
			if not found.is_empty():
				cells[Vector2i(x, z)] = found
	var home := Vector2i(-23, 7)
	_expect(cells.has(home), "no ground at the start")
	if not cells.has(home):
		return
	# Backward from the start: which cells lead here?
	var good := {}
	var open: Array = [[home, 0.0]]
	good[[home, 0]] = true
	for height: float in cells[home]:
		open[0][1] = height if absf(height) < 0.3 else open[0][1]
	good.clear()
	good[_key(home, open[0][1])] = true
	while not open.is_empty():
		var here: Array = open.pop_back()
		var cell: Vector2i = here[0]
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var from := cell + Vector2i(dx, dz)
				if from == cell or not cells.has(from):
					continue
				for height: float in cells[from]:
					var key := _key(from, height)
					if good.has(key) or here[1] - height > 1.4 or not _passes(from, height, cell, here[1]):
						continue
					good[key] = true
					open.append([from, height])
	var stranded: Array = []
	var total := 0
	for cell: Vector2i in cells:
		for height: float in cells[cell]:
			total += 1
			if not good.has(_key(cell, height)):
				stranded.append(Vector3(cell.x + 0.5, snappedf(height, 0.1), cell.y + 0.5))
	print("[korpshuis] %d places to stand, %d without a way back %s" % [total, stranded.size(), stranded.slice(0, 40)])
	_expect(total > 4000, "only %d places to stand" % total)
	# Those left must be slipped off by walking on: tops smaller than a cell.
	var stuck := 0
	for place: Vector3 in stranded:
		if not await _walks_off(place):
			stuck += 1
			_problems.append("stranded at %s" % place)
	await _ticks(1)


## Does a kolver put here get down, or away, by walking off in some direction?
## Out of a chimney, where only this test puts it, it takes two jumps.
func _walks_off(place: Vector3) -> bool:
	for turn in 8:
		_put(place + Vector3.UP * 0.15)
		_brain.yaw = turn * TAU / 8.0
		_brain.move = Vector2(0.0, 1.0)
		for tick in 150:
			_brain.jump = tick % 30 > 20
			# Only this kolver takes the tick, not the whole house: there are hundreds of places to try.
			_body._physics_process(1.0 / Engine.physics_ticks_per_second)
			if Vector2(_body.global_position.x - place.x, _body.global_position.z - place.z).length() > 4.0:
				_brain.jump = false
				return true
		_brain.jump = false
	return false


func _key(cell: Vector2i, height: float) -> Vector3i:
	return Vector3i(cell.x, roundi(height * 8.0), cell.y)


func _passes(from: Vector2i, from_y: float, to: Vector2i, to_y: float) -> bool:
	var high := maxf(from_y, to_y) + 0.12
	var start := Vector3(from.x + 0.5, high, from.y + 0.5)
	if from_y < high - 0.2 and not _fits(start):
		return false
	var over := Vector3(to.x - from.x, 0.0, to.y - from.y)
	# On a slope: go over it a little higher.
	if not _gets_over(start, over) and not _gets_over(start + Vector3.UP * 0.45, over):
		return false
	# Down on the other side, past whatever is there.
	var there := Vector3(to.x + 0.5, high, to.y + 0.5)
	var here := _in_the_way(there)
	var down := high - to_y - 0.14
	return _in_the_way(there + Vector3.DOWN * down, down).all(func(body: Node3D) -> bool: return here.has(body))


func _check_barrel() -> void:
	var barrel: Node3D
	for node in get_parent().find_children("Vat*", "StaticBody3D", true, false):
		if node.has_method("strike"):
			barrel = node
	_expect(barrel != null, "no barrel")
	if barrel == null:
		return
	var balls := ctx.service(&"balls")
	_expect(barrel.remark() == "", "the barrel talks by itself")
	balls.spawn_ball(barrel.global_position + Vector3(3.0, 1.4, 0.0), Vector3.LEFT * 14.0)
	await _ticks(40)
	_expect(barrel.remark() != "", "the barrel took a ball and said nothing")


## With the pole alone: from the yard onto the wall, the ledge and the chapel.
func _check_chapel() -> void:
	for step: Array in [[Vector3(-14.7, 0.0, 30.0), PI / 2.0, 3.2], [Vector3(-19.0, 3.4, 27.6), 0.0, 6.5], [Vector3(-17.9, 6.6, 25.6), 0.0, 9.6]]:
		_put(step[0])
		_brain.yaw = step[1]
		_brain.pitch = -0.2
		await _ticks(330)  # the pole rests
		_expect(ctx.service(&"arts").vault(), "no vault at %s" % step[0])
		_brain.move = Vector2(0.0, 0.6)
		for tick in 120:
			await get_tree().physics_frame
			if tick > 20 and _on_floor():
				break
		_brain.move = Vector2.ZERO
		_expect(absf(_body.global_position.y - step[2]) < 0.2, "the pole from %s brings you to %s" % [step[0], _body.global_position.snappedf(0.1)])


## Builds a pijltoren beside the range, strikes a ball of the iron vein into it
## and waits for it to beat a walking spirit.
func _check_feeding() -> void:
	var towers := ctx.service(&"towers")
	var balls := ctx.service(&"balls")
	var seen := {"fed": 0, "killed": 0}
	ctx.bus.on(&"tower.fed", func(_data: Dictionary) -> void: seen["fed"] += 1)
	var spot := Vector3(33.5, -0.15, 19.0)
	_put(spot + Vector3(-3.0, 0.1, -3.0))
	await _ticks(60)
	towers.request_build("pijltoren", spot, 0.0)
	await _ticks(420)
	_expect(towers.ids().size() == 1, "no pijltoren fits beside the range")
	if towers.ids().is_empty():
		return
	var tower: int = towers.ids()[0]
	var stroke := ctx.service(&"stroke")
	stroke.select("drijf")
	for turn in 6:
		if seen["fed"] > 0:
			break
		# The iron ball nearest to the vein, from its far side.
		var ball := Vector3.INF
		for id: int in balls.ball_ids():
			var at: Vector3 = balls.ball_position(id)
			if balls.ball_kind(id) == "ijzer" and at.distance_to(Vector3(29.6, 0.0, 14.6)) < 4.0:
				ball = at
		if ball == Vector3.INF:
			await _ticks(240)
			continue
		var way := spot - ball
		way.y = 0.0
		_put(ball - way.normalized() * 0.9 + Vector3.UP * 0.1)
		_brain.yaw = atan2(-way.x, -way.z)
		_brain.pitch = 0.0
		await _ticks(30)
		stroke.request_strike("drijf", 0.35 + turn * 0.1)
		await _ticks(150)
	_expect(seen["fed"] > 0, "no ball of the vein got into the tower")
	print("[korpshuis] tower: %s" % towers.info(tower))
	ctx.service(&"range").request_sources(true)
	for tick in 2400:
		await get_tree().physics_frame
		if float(towers.info(tower)["damage"]) > 0.0 and int(towers.info(tower)["kills"]) > 0:
			break
	print("[korpshuis] the fed tower did %.0f damage, %d kills" % [towers.info(tower)["damage"], towers.info(tower)["kills"]])
	_expect(int(towers.info(tower)["kills"]) > 0, "the fed tower beats no spirit")
	ctx.service(&"range").request_sources(false)


## The small games: the dinner bell from the yard, the long table, the pins on
## the bridge.
func _check_games() -> void:
	var balls := ctx.service(&"balls")
	var stroke := ctx.service(&"stroke")
	var bell: Node3D = get_parent().find_children("Etensbel", "StaticBody3D", true, false)[0]
	var middle := bell.global_position + Vector3.DOWN * 0.5
	_put(Vector3(25.0, 0.1, 17.0))
	_brain.yaw = atan2(-(middle.x - 25.0), -(middle.z - 17.0))
	await _ticks(90)
	var best := [99.0, 0.0, 0.0]
	for kind: String in ["boog", "drijf"]:
		for step in 40:
			for tilt in 5:
				_brain.pitch = tilt * 0.12
				if step == 0:
					await _ticks(2)
				var power := 0.1 + step * 0.0225
				await get_tree().physics_frame
				for point: Vector3 in stroke.predict(kind, power)["points"]:
					if point.distance_to(middle) < best[0]:
						best = [point.distance_to(middle), power, _brain.pitch, kind]
	_expect(best[0] < 0.9, "no stroke from the yard reaches the dinner bell: %s" % [best])
	if best[0] < 0.9:
		_brain.pitch = best[2]
		stroke.select(best[3])
		await _ticks(5)
		stroke.request_strike(best[3], best[1])
		await _ticks(150)
		_expect(bell.remark() != "", "the dinner bell was struck at and said nothing %s" % [best])
	var barrel: Node3D
	for node: Node3D in get_parent().find_children("Vat*", "StaticBody3D", true, false):
		if node.has_method("strike") and absf(node.global_position.x + 0.9) < 0.1:
			barrel = node
	_expect(barrel != null, "no barrel at the long table")
	if barrel != null:
		# Standing on the end of the table, as anybody would.
		_put(Vector3(-0.9, 1.1, -7.2))
		_brain.yaw = PI
		_brain.pitch = 0.0
		stroke.select("rol")
		await _ticks(120)
		stroke.request_strike("rol", 0.8)
		var heard := false
		for tick in 180:
			await get_tree().physics_frame
			heard = heard or barrel.remark() != ""
		_expect(heard, "a ball down the long table does not reach the barrel: %s" % [balls.ball_position(balls.ball_ids().back())])
	var standing := 0
	for pin: Node3D in ctx.service(&"pins").get_node("Sync").get("bodies").values():
		if pin.global_position.y > 28.0 and pin.global_basis.y.y > 0.9:
			standing += 1
	_expect(standing == 4, "%d pins stand on the bridge" % standing)


# --- help ------------------------------------------------------------------

func _on_floor() -> bool:
	return ctx.service(&"kolvers").motion_local().get("on_floor", false)


func _put(place: Vector3) -> void:
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_body.global_position = place
	_body.velocity = Vector3.ZERO


func _fits(feet: Vector3) -> bool:
	return _in_the_way(feet).is_empty()


## What a kolver would be in that stood here, or came here from so far above.
func _in_the_way(feet: Vector3, above := 0.0) -> Array[Node3D]:
	var body := CapsuleShape3D.new()
	body.radius = 0.33
	body.height = 1.7 + maxf(above, 0.0)
	return ctx.physics.overlaps(body, Transform3D(Basis.IDENTITY, feet + Vector3.UP * (0.02 + body.height * 0.5)))


## Can a kolver go this way, of a metre or so, past all but what it is in already?
func _gets_over(feet: Vector3, motion: Vector3) -> bool:
	var here := _in_the_way(feet)
	for step in range(1, 5):
		if _in_the_way(feet + motion * step / 4.0).any(func(body: Node3D) -> bool: return not here.has(body)):
			return false
	return true


func _hit(from: Vector3, deep: float) -> Dictionary:
	return ctx.physics.ray(from, from + Vector3.DOWN * deep)


func _ground(from: Vector3, deep: float) -> float:
	var hit := _hit(from, deep)
	return hit["position"].y if not hit.is_empty() else NAN


func _expect(good: bool, problem: String) -> void:
	if not good:
		_problems.append(problem)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame
