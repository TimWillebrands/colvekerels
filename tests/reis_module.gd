extends "res://core/module.gd"
## Travel over the network: a host, a client that is there from the start and
## one that joins late. Run by tests/reis_net.sh.
##
## The host starts on ruleset A with a level of its own (--level) and goes
## A -> B, straight on from B -> A before the client can have loaded B, waits
## for the late joiner, and goes A -> B and, after a while, B -> A. All the
## while every peer sends an event and a stream packet each tick that name the
## ruleset they were sent in; one that arrives in another ruleset is stale and
## fails the test. At the end all three must see the same match.
##
##   --reis=host|client|late

const A := "res://tests/reis_a.tscn"
const B := "res://tests/reis_b.tscn"

var _role := ""
var _elapsed := 0
var _level := ""
var _mine: Dictionary  # in ctx.session: {matches: [ruleset], levels: [path], stale: int, faults: [text]}
var _reports: Dictionary = {}
var _asked := false


func _module_setup() -> void:
	_role = str(ctx.args.get("reis", ""))
	if not ctx.session.has("reis"):
		ctx.session["reis"] = {"matches": [], "levels": [], "stale": 0, "heard": 0, "faults": []}
	_mine = ctx.session["reis"]
	_mine["matches"].append(ctx.ruleset)
	ctx.net.on_event(&"reis:ping", _on_ping)
	ctx.net.on_event(&"reis:report", _host_on_report)
	ctx.net.on_event(&"reis:done", _on_done)
	ctx.net.on_event(&"reis:early", _host_on_early)
	ctx.net.stream_up(&"reis.up", 60.0, _name_bytes, func(_peer: int, bytes: PackedByteArray, _tick: int) -> void: _check(bytes.get_string_from_utf8()))
	ctx.net.stream_down(&"reis.down", 60.0, _name_bytes, func(bytes: PackedByteArray, _tick: int) -> void: _check(bytes.get_string_from_utf8()))
	ctx.bus.on(&"arena.loaded", func(data: Dictionary) -> void:
		_level = str(data["path"])
		_mine["levels"].append(_level))


func _module_start() -> void:
	# A client may ask before it is ready; the host must get it all the same.
	if not ctx.net.is_host():
		ctx.net.send_to_host(&"reis:early", ctx.ruleset)
	elif _count() == 2:
		_expect(ctx.travel(A), "the host may travel on at once")


func _module_teardown() -> void:
	# The match is over: nothing sent from here may reach the next one.
	if ctx.net.is_host():
		ctx.net.broadcast(&"reis:ping", ctx.ruleset)
	else:
		ctx.net.send_to_host(&"reis:ping", ctx.ruleset)


func _physics_process(_delta: float) -> void:
	_elapsed += 1
	if not ctx.net.is_host():
		ctx.net.send_to_host(&"reis:ping", ctx.ruleset)
		if _elapsed == 30:
			_expect(not ctx.travel(B), "a client cannot travel")
		return
	ctx.net.broadcast(&"reis:ping", ctx.ruleset, false)
	var peers := ctx.net.ready_peers().size()
	match _count():
		1:
			if peers == 2 and _elapsed >= 240 and not _asked:
				_asked = true
				_expect(not ctx.travel("res://tests/bestaat_niet.tscn"), "a missing ruleset is refused")
				_expect(not ctx.travel("res://tests/smoke_baan.tscn"), "a scene that is no ruleset is refused")
				_expect(ctx.travel(B), "the first journey begins")
				_expect(not ctx.travel(A), "a second one while it is under way is refused")
		3:
			if peers == 3 and _elapsed >= 120 and not _asked:
				_asked = true
				_expect(ctx.travel(B), "with a late joiner")
		4:
			if peers == 3 and _elapsed >= 120 and not _asked:
				_asked = true
				_expect(ctx.travel(A), "and back")
		5:
			if peers == 3 and _elapsed == 120:
				ctx.net.broadcast(&"reis:done", "report")


func _on_ping(_sender: int, data: Variant) -> void:
	_check(str(data))


func _host_on_early(sender: int, data: Variant) -> void:
	_check(str(data))
	_expect(ctx.net.ready_peers().has(sender), "asked while loading, heard once ready")
	_mine["early"] = int(_mine.get("early", 0)) + 1


func _on_done(_sender: int, data: Variant) -> void:
	if str(data) == "report":
		var kolvers: Array = ctx.service(&"kolvers").peer_ids()
		kolvers.sort()
		var sees := "%s %s kolvers %s" % [ctx.ruleset.get_file(), _level.get_file(), kolvers]
		print("REIS %s sees %s; matches %s; heard %d, stale %d" % [
			_role, sees, _mine["matches"].map(func(path: String) -> String: return path.get_file()), _mine["heard"], _mine["stale"]])
		ctx.net.send_to_host(&"reis:report", {"role": _role, "sees": sees, "stale": _mine["stale"], "heard": _mine["heard"], "faults": _mine["faults"], "levels": _mine["levels"]})
	else:
		for fault: String in _mine["faults"]:
			print("[reis] FAIL ", fault)
		# The clients go first, or they would see the host leave.
		while ctx.net.is_host() and ctx.net.ready_peers().size() > 1:
			await get_tree().physics_frame
		get_tree().quit(0 if str(data) == "pass" else 1)


func _host_on_report(_sender: int, data: Variant) -> void:
	_reports[data["role"]] = data
	if _reports.size() < 3:
		return
	var seen := {}
	var good := true
	for role: String in _reports:
		var report: Dictionary = _reports[role]
		seen[report["sees"]] = true
		print("[reis] %s: %s" % [role, report])
		good = good and int(report["stale"]) == 0 and (report["faults"] as Array).is_empty() and int(report["heard"]) > 100
	good = good and seen.size() == 1 and _mine["matches"] == [A, B, A, B, A]
	# --level was for the first match only.
	good = good and _mine["levels"][0] == "res://tests/kaasmarkt_baan.tscn" and _mine["levels"][2] == "res://tests/smoke_baan.tscn"
	good = good and int(_mine.get("early", 0)) >= 6
	print("REIS NET %s" % ("PASS" if good else "FAIL"))
	ctx.net.broadcast(&"reis:done", "pass" if good else "fail")


func _name_bytes() -> PackedByteArray:
	return ctx.ruleset.to_utf8_buffer()


func _check(sent_in: String) -> void:
	_mine["heard"] += 1
	if sent_in != ctx.ruleset:
		_mine["stale"] += 1


func _count() -> int:
	return _mine["matches"].size()


func _expect(good: bool, what: String) -> void:
	print("[reis] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_mine["faults"].append(what)
