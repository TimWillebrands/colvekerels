extends "res://core/module.gd"
## The race with three peers. Run by tests/parcours_net.slarp.
##
## Host:   --parcours-net=host    has a best time of 99 s from before. Watches
##                                the client's run, then compares what client
##                                and late joiner report with its own.
## Client: --parcours-net=client  has 50 s in its file. Runs from the start to
##                                the bell in 4.5 s, sees that on its
##                                board, and reports.
## Late:   --parcours-net=late    comes after the run and must see both times.
## A report is the peer's standings and what its board says.

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


const COURSE := "res://levels/korpshuis.tscn"

var _role := ""
var _reports: Dictionary = {}
var _heard: Array = []


func _module_setup() -> void:
	_role = str(ctx.args.get("parcours-net", "host"))
	ctx.net.on_event(&"parcoursnet:report", func(sender: int, data: Variant) -> void: _reports[sender] = data)
	ctx.net.on_host_event(&"parcoursnet:done", func(_sender: int, good: Variant) -> void: _end(good))
	for event: StringName in [&"race.started", &"race.checkpoint", &"race.finished"]:
		ctx.bus.on(event, func(data: Dictionary) -> void: _heard.append([event, data]))
	if _role == "host":
		ctx.session["parcours"] = {COURSE: {"seconds": 99.0, "route": "foet", "track": []}}
	elif _role == "client":
		var file := FileAccess.open(str(ctx.args["parcours-bestand"]), FileAccess.WRITE)
		file.store_string(JSON.stringify({COURSE: {"seconds": 50.0, "route": "kerel", "track": []}}))
		file.close()


func _module_start() -> void:
	ctx.service(&"kolvers").set_local_brain(StillBrain.new())
	call("_run_" + _role)


func _run_host() -> void:
	for tick in 3000:
		await get_tree().physics_frame
		if _reports.size() == 2:
			break
	var race := ctx.service(&"race")
	var mine := _report()
	var good := _reports.size() == 2
	for sender: int in _reports:
		print("[parcoursnet] %d says %s" % [sender, _reports[sender]])
		good = good and _reports[sender] == mine
	print("[parcoursnet] host has %s" % [mine])
	var lines: Array = race.standings()
	good = good and lines.size() == 2 and absf(lines[0]["seconds"] - 4.5) < 0.3 \
			and lines[1]["seconds"] == 99.0 and lines[1]["route"] == "foet"
	# The client's own run, as the host heard it.
	good = good and _heard.map(func(event: Array) -> StringName: return event[0]) == [&"race.started", &"race.checkpoint", &"race.checkpoint", &"race.checkpoint", &"race.checkpoint", &"race.finished"]
	good = good and _heard.all(func(event: Array) -> bool: return event[1]["peer"] == lines[0]["peer"] and event[1]["peer"] != 1)
	print("PARCOURS NET PASS" if good else "PARCOURS NET FAIL: %s" % [_heard])
	ctx.net.broadcast(&"parcoursnet:done", good, false)
	await _ticks(20)
	_end(good)


func _run_client() -> void:
	await _ticks(60)
	var race := ctx.service(&"race")
	var before: Array = race.standings()
	print("[parcoursnet] client before: %s" % [before])
	if before.size() != 2 or before[0]["seconds"] != 50.0 or before[0]["peer"] != ctx.net.local_id():
		print("[parcoursnet] FAIL: the kept times did not come along")
		return
	for order in 5:
		await _go(order)
	for tick in 120:
		await get_tree().physics_frame
		if race.best_of(ctx.net.local_id()) < 50.0:
			break
	await _ticks(10)
	ctx.net.send_to_host(&"parcoursnet:report", _report())


func _run_late() -> void:
	await _ticks(90)
	ctx.net.send_to_host(&"parcoursnet:report", _report())


func _go(order: int) -> void:
	var body: Node3D = ctx.service(&"kolvers").local_kolver()
	for point: Node3D in ctx.service(&"arena").markers(&"kiempunt"):
		if point.order == order:
			body.global_position = point.global_position + (Vector3(-3.9, 0.1, 0.0) if order == 4 else Vector3.UP * 0.1)
			break
	await _ticks(90)


func _report() -> Array:
	var race := ctx.service(&"race")
	return [race.standings(), ctx.service(&"arena").markers(&"tijdenbord")[0].shown()]


func _end(good: Variant) -> void:
	get_tree().quit(0 if good else 1)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame
