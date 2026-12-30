extends "res://core/module.gd"
## Tests the campaign (modules/veldtocht) on a tiny one of its own,
## tests/veldtocht_proef.tres: a hub with a gate per chapter, a chapter of one
## wave, one that waits for it (its ruleset inherits the first's), and three
## that cannot be played: no ruleset file, no way back, and one that requires
## itself. It travels hub, een, hub, twee, hub, and goes on in every next match
## from what it left in ctx.session.
##
##   godot --headless --fixed-fps 60 --path . -- --solo \
##       --ruleset=res://tests/veldtocht_hub.tscn --with=test:res://tests/veldtocht_module.gd \
##       --veldtocht-terug=1 --veldtocht-bestand=user://veldtocht-toets.json
##
## Prints VELDTOCHT PASS or VELDTOCHT FAIL and exits 0 or 1.

const FILE := "user://veldtocht-toets.json"

## One spirit that dies or takes lives, as `steals` says.
class StandIn extends Node:
	var ctx: RefCounted
	var steals := 0
	var _left := {}
	var _next := 1

	func kinds() -> Array[String]:
		return ["kaasdief"]

	func spawn(_kind: String, _lane := 0, _hp := 1.0) -> int:
		_left[_next] = 0.3
		_next += 1
		return _next - 1

	func ids() -> Array:
		return _left.keys()

	func clear() -> void:
		_left.clear()

	func _process(delta: float) -> void:
		for id: int in _left.keys():
			_left[id] -= delta
			if _left[id] <= 0.0:
				_left.erase(id)
				if steals > 0:
					ctx.bus.emit(&"mob.leaked", {"id": id, "steals": steals, "pos": Vector3.ZERO})
				else:
					ctx.bus.emit(&"mob.died", {"id": id, "by": 0, "pos": Vector3.ZERO, "reward": 0})


var _mine: Dictionary
var _mobs: StandIn
var _stories: Array[String] = []
var _denied: Array[String] = []
var _countdowns: Array[Dictionary] = []


func _module_setup() -> void:
	_mine = ctx.session.get_or_add("toets", {"leg": 0, "through": 0, "failed": false})
	if _mine["leg"] == 0:
		# This module is set up after the campaign: the file of an earlier run
		# that broke off has been read by now, so such a run must not leave one.
		for left_over: String in [FILE, FILE + ".kapot", FILE + ".nieuw"]:
			if FileAccess.file_exists(left_over):
				DirAccess.remove_absolute(left_over)
				print("[veldtocht] an earlier run left %s: removed, run again" % left_over)
				_mine["failed"] = true
	_mine["leg"] += 1
	_mobs = StandIn.new()
	_mobs.ctx = ctx
	add_child(_mobs)
	ctx.provide(&"mobs", _mobs)
	ctx.bus.on(&"campaign.story", func(data: Dictionary) -> void: _stories.append(str(data["kind"])))
	ctx.bus.on(&"campaign.denied", func(data: Dictionary) -> void: _denied.append(str(data["line"])))
	ctx.bus.on(&"campaign.countdown", func(data: Dictionary) -> void: _countdowns.append(data))


func _module_start() -> void:
	await _wait(0.3)
	_check(_mine["through"] == _mine["leg"] - 1, "the leg before this one ran to its end")
	match int(_mine["leg"]):
		1: await _first_time_in_the_hub()
		2: await _win_the_first()
		3: await _hub_after_winning()
		4: await _lose_the_second()
		5: await _hub_after_losing()


func _first_time_in_the_hub() -> void:
	var campaign := ctx.service(&"campaign")
	_check(campaign.in_hub() and campaign.current().is_empty(), "this is the hub, not a chapter")
	_check(_stories == ["prologue"] and campaign.story()["text"] == "Proloog.", "the prologue is told: %s" % [_stories])
	_check(_states() == {"een": "open", "twee": "locked", "weg": "closed", "dicht": "closed", "kring": "closed"}, "the state of every chapter: %s" % _states())
	var faults: Dictionary = {}
	for id: String in ["een", "twee", "weg", "dicht", "kring", "onzin"]:
		faults[id] = campaign.campaign.fault_of(id)
	_check(faults["een"] == "" and faults["twee"] == "", "no fault in what can be played: %s, %s" % [faults["een"], faults["twee"]])
	_check("bestaat_niet.tscn is missing" in faults["weg"], "a missing ruleset is named: %s" % faults["weg"])
	_check("no veldtocht module" in faults["dicht"], "a ruleset without a way back: %s" % faults["dicht"])
	_check("requires itself" in faults["kring"], "a chapter that waits for itself: %s" % faults["kring"])
	_check("no chapter 'onzin'" in faults["onzin"], "a wrong id: %s" % faults["onzin"])
	for id: String in ["een", "twee", "weg", "dicht", "kring", "onzin"]:
		_check(_gate(id).is_open() == (id == "een"), "the doors of the gate '%s'" % id)
	_check("Eerst: Een" in _line("twee"), "what a locked one waits for: %s" % _line("twee"))

	# The doors of a shut gate stop a ball; standing before them says why.
	await _strike("weg", 12.0)
	_check(campaign.countdown().is_empty(), "a ball does not pass a shut gate")
	_stand_in("twee")
	await _wait(0.8)
	_check(_denied.size() == 1 and "Eerst: Een" in _denied[0], "a shut gate says why: %s" % [_denied])
	_stand_at(Vector3(0, 0.1, 12))
	await _wait(0.5)

	# A ball through the open gate, and one that comes back by itself.
	var ball: int = await _strike("een", 12.0)
	_check(campaign.countdown().get("to", "") == "een" and _countdowns.size() == 1, "a ball through the gate starts the countdown")
	ctx.service(&"balls").strike_ball(ball, Vector3(0, 1, 14))
	await _wait(0.5)
	_check(not campaign.countdown().is_empty(), "a ball that rolls back asks nothing")
	await _strike("een", 12.0, 0.0)
	await _wait(0.4)
	_check(campaign.countdown().is_empty() and _countdowns.size() == 2, "the next stroke calls it off: %s" % [_countdowns])
	await _wait(3.0)
	_check(true, "and nobody leaves")

	campaign.request_start("twee")
	_check(_denied.size() == 2 and campaign.countdown().is_empty(), "asking for a locked chapter is refused")
	_stand_in("een")
	await _wait(0.3)
	_check(campaign.countdown().is_empty(), "walking in is not yet asking")
	await _wait(0.4)
	_check(campaign.countdown().get("to", "") == "een", "standing there is")
	_mine["through"] = _mine["leg"]
	await _wait(4.0)
	_check(false, "the countdown ends in the next match")
	_finish()


func _win_the_first() -> void:
	var campaign := ctx.service(&"campaign")
	var waves := ctx.service(&"waves")
	_check(campaign.current() == {"id": "een", "title": "Een", "place": "ergens"} and not campaign.in_hub(), "arrived in the chapter: %s" % campaign.current())
	_check(_stories == ["intro"], "its intro is told: %s" % [_stories])
	_check(_gate("").is_open(), "the gate back stands open")
	waves.request_next()
	await _wait(0.6)
	_check(waves.phase() == &"gewonnen" and campaign.story()["text"] == "Gewonnen: een.", "won, and told so")
	_check(campaign.countdown().get("why", "") == "won" and campaign.countdown()["to"] == "", "on the way back to the hub")
	_check(_best("een") == {"lives": 20, "max": 20, "many": "levens"}, "the result: %s" % _best("een"))
	var run: Dictionary = campaign.run()
	_check(run["active"] and run["chapter"] == 1 and run["of"] == 5, "a run is on: %s" % run)
	campaign.request_cancel()
	_check(not campaign.countdown().is_empty(), "nobody calls that off")
	waves.request_restart()
	await _wait(1.5)
	_check(campaign.countdown().is_empty() and campaign.story()["kind"] == "intro", "playing again does")
	campaign.campaign.in_one_go = true
	waves.request_next()
	await _wait(0.6)
	_check(campaign.countdown().get("to", "") == "twee", "a campaign in one go leads on: %s" % campaign.countdown())
	campaign.campaign.in_one_go = false
	waves.request_restart()
	await _wait(1.5)
	_mobs.steals = 3
	waves.request_next()
	await _wait(0.6)
	_check(waves.phase() == &"gewonnen" and waves.lives() == 17 and _best("een")["lives"] == 20, "a worse result does not replace the best")
	_mine["through"] = _mine["leg"]
	await _wait(4.0)
	_check(false, "winning leads back to the hub")
	_finish()


func _hub_after_winning() -> void:
	var campaign := ctx.service(&"campaign")
	_check(campaign.in_hub() and _stories.is_empty(), "back in the hub, and the prologue is not told again")
	_check(_states()["een"] == "won" and _states()["twee"] == "open", "won, and the next one open: %s" % _states())
	_check(_gate("twee").is_open(), "its doors too")
	_check(not campaign.run()["active"], "the run is over")
	_check(campaign.hardness() == 1.0, "without a difficulty all is ordinary")
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	_check(kept is Dictionary and int(kept["won"]["een"]["lives"]) == 20, "the file has it: %s" % [kept])
	campaign.request_start("twee")
	_mine["through"] = _mine["leg"]
	await _wait(4.0)
	_check(false, "the second chapter begins")
	_finish()


func _lose_the_second() -> void:
	var campaign := ctx.service(&"campaign")
	var waves := ctx.service(&"waves")
	_check(campaign.current().get("id", "") == "twee", "a ruleset that inherits another is its own chapter")
	_mobs.steals = 50
	waves.request_next()
	await _wait(0.6)
	_check(waves.phase() == &"verloren" and campaign.story()["text"] == "Verloren: twee.", "lost, and told so")
	_check(campaign.countdown().get("why", "") == "lost", "back to the hub all the same")
	_mine["through"] = _mine["leg"]
	await _wait(4.0)
	_check(false, "losing leads back to the hub")
	_finish()


func _hub_after_losing() -> void:
	var campaign := ctx.service(&"campaign")
	_check(_states()["twee"] == "open" and _states()["een"] == "won", "a lost chapter is not won: %s" % _states())
	# The file: what is in it comes back, and one that is broken is kept aside.
	_check(campaign._host_load() == {"een": {"lives": 20, "max": 20, "many": "levens"}}, "the file reads back: %s" % campaign._host_load())
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string("{ half")
	file.close()
	_check(campaign._host_load().is_empty() and FileAccess.file_exists(FILE + ".kapot") and not FileAccess.file_exists(FILE), "a broken file is set aside")
	DirAccess.remove_absolute(FILE + ".kapot")
	# A journey that does not begin: told once, not tried again.
	var tries := [0]
	ctx.on_travel = func(_ruleset: String) -> bool:
		tries[0] += 1
		return false
	campaign.request_start("een")
	await _wait(6.0)
	_check(tries[0] == 1 and campaign.countdown().is_empty() and _denied.size() == 1, "a journey that does not begin is told and not repeated: %d tries, %s" % [tries[0], _denied])
	_finish()


# --- helpers ---------------------------------------------------------------

## Strikes a new ball at a gate from in front of it, and waits.
func _strike(id: String, speed: float, seconds := 0.6) -> int:
	var balls := ctx.service(&"balls")
	var from: Vector3 = _gate(id).global_position + Vector3(0, 1.0, 4.0)
	var ball: int = balls.spawn_ball(from, Vector3(0, 2, -speed))
	ctx.bus.emit(&"stroke.struck", {"peer": 1, "ball": ball, "kind": "", "power": 1.0})
	await _wait(maxf(seconds, 0.02))
	return ball


func _stand_in(id: String) -> void:
	_stand_at(_gate(id).global_position + Vector3(0, 0.1, 0.8))


func _stand_at(at: Vector3) -> void:
	var kolver: Node3D = ctx.service(&"kolvers").local_kolver()
	kolver.global_position = at
	kolver.set(&"velocity", Vector3.ZERO)


func _gate(id: String) -> Node:
	for gate: Node in ctx.service(&"arena").markers(&"tochtpoort"):
		if gate.get(&"chapter") == id:
			return gate
	return null


func _states() -> Dictionary:
	var out := {}
	for chapter: Dictionary in ctx.service(&"campaign").chapters():
		out[chapter["id"]] = chapter["state"]
	return out


func _line(id: String) -> String:
	for chapter: Dictionary in ctx.service(&"campaign").chapters():
		if chapter["id"] == id:
			return chapter["line"]
	return ""


func _best(id: String) -> Dictionary:
	for chapter: Dictionary in ctx.service(&"campaign").chapters():
		if chapter["id"] == id:
			return chapter["best"]
	return {}


func _wait(seconds: float) -> void:
	for tick in ceili(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _check(good: bool, what: String) -> void:
	print("[veldtocht] %s leg %d: %s" % ["ok  " if good else "FAIL", _mine["leg"], what])
	if not good:
		_mine["failed"] = true


func _finish() -> void:
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(FILE)
	var good := not bool(_mine["failed"]) and int(_mine["leg"]) == 5
	print("VELDTOCHT %s" % ("PASS" if good else "FAIL"))
	get_tree().quit(0 if good else 1)
