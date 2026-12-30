extends "res://core/module.gd"
## The campaign: which chapters there are, which are open, and the journeys
## between the hub and them. The campaign itself is a resource (`campaign`, a
## Veldtocht with its Hoofdstukken), edited in the inspector. The same module
## stands in the hub's ruleset and in every chapter's; it knows where it is
## from the ruleset it runs in.
##
## The rules are in slarp/veldtocht/: what is open, when a journey begins and who
## may call it off, and the run. Here are the words, the signs, the story, the
## file and the journey itself.
##
## Gates. Every `Tochtpoort` in the level (group "tochtpoort") gets its sign
## and its doors from here. A ball struck through an open one, or a kolver who
## stands in it for the gate's `hold_seconds`, starts the countdown; while a
## countdown runs, the same at any gate calls it off. A ball asks once per
## stroke, and a kolver once per visit. When the countdown is over the host
## takes everyone along with ctx.travel().
##
## Winning and losing come from "waves.phase". Winning writes down the chapter
## with its best result, and counts down to the next chapter of the campaign,
## or to the hub after the last one (and after every one when the campaign is
## not `in_one_go`). Losing counts down to the hub. `--veldtocht-terug=0` stops both.
## Starting over ("match.reset") calls that off; what was won stays won.
##
## A run is one campaign played from the hub until everyone is back in it. While
## it lasts the aanwas module takes along what everybody has learned. The
## difficulty is chosen in the hub and holds for the run; the directors ask
## hardness().
##
## Progress is the host's: it decides, tells every peer, keeps it in
## ctx.session during the session and in a file under user:// between sessions.
## A client keeps nothing.
##
## A chapter that cannot be played (no ruleset file, no way back, a requirement
## that does not exist; see fault_of in veldtocht_verhaal.gd) is told in the log
## and on its gate, and stays shut.
##
## Uses services "arena" (markers tochtpoort, kroniek), "balls" (ball_ids,
## ball_position), "kolvers" (position_of) and "waves" (lives, lives_max,
## for the result), all optional.
##
## Service "campaign":
##   in_hub() -> bool
##   current() -> Dictionary          the chapter being played, {id, title, place}, or {}
##   about() -> Dictionary            the campaign, for the map table: {id, title, prologue, map,
##       hub_name, hub_at, in_one_go}
##   chapters() -> Array[Dictionary]  [{id, title, place, state, line, best, intro, map_at}];
##       state: "open", "won", "locked" (waits for others) or "closed" (cannot
##       be played); line: that in words; best: {lives, max} once won, or {}
##   story() -> Dictionary            what is to be told now: {kind, title, place, text};
##       kind: "prologue" in the hub, "intro" in a chapter, "won" or "lost" after it; or {}
##   countdown() -> Dictionary        {to, title, seconds, total, why} or {} when none runs;
##       to: a chapter's id, "" for the hub; why: "gate", "won" or "lost"
##   request_start(chapter), request_cancel(), request_return()   any peer
##   run() -> Dictionary              {active, id, chapter (1-based), of, points, team_points,
##       difficulty}; points and team_points: what a run gets that began at a
##       later chapter
##   request_run()                    any peer: start the campaign at its first chapter
##   difficulties() -> Array[Dictionary]  [{id, label, line, hardness, chosen}]
##   request_difficulty(id)           any peer, in the hub
##   hardness() -> float              how tough spirits are at the chosen difficulty
## Bus, on every peer: "campaign.story" (story(), once when it is to be told),
##   "campaign.countdown" (countdown(), when one begins; {} when it is called
##   off), "campaign.changed" {} (progress), "campaign.denied" {chapter, line}.
##   Reacts to "arena.loaded", "stroke.struck", "waves.phase" and "match.reset".
## Net: "veldtocht:ask" [what, chapter] (to the host), "veldtocht:progress",
##   "veldtocht:run", "veldtocht:countdown" and "veldtocht:denied" (host to all; a late joiner
##   is sent the first three).
## Arguments:
##   --veldtocht-terug=0       nobody is brought back after a win or a loss
##   --veldtocht-bestand=PATH  the save file; "geen" for none
## The last one given counts, so a test can overrule its runner.

const Args = preload("res://core/args.gd")
const Woorden = preload("res://core/woorden.gd")

const GATES := &"tochtpoort"
const BOARDS := &"kroniek"
const HUB := ""
const NO_FILE := "geen"
const SESSION_KEY := "veldtocht"
## What the core tells: one of these and three numbers.
enum Event { LEAVING, STAYING, DENIED, DEPART }
const EVENT_WIDTH := 4
## The rows of what was won: a chapter, lives kept (-1: no result), of how many,
## and the word for them.
const RESULT_WIDTH := 4
## How a chapter stands, and why something counts down, by the numbers of the core.
const STATES: Array[String] = ["closed", "locked", "open", "won"]
const REASONS: Array[String] = ["", "gate", "won", "lost"]

## The campaign this ruleset belongs to: a file from veldtochten/.
@export var campaign: Veldtocht

@export_group("Journeys")
## Seconds between asking at a gate and leaving. Everyone sees them count.
@export_range(0.0, 60.0, 0.5) var start_seconds := 8.0
## The same for the way back to the hub in the middle of a chapter.
@export_range(0.0, 60.0, 0.5) var leave_seconds := 8.0
## Seconds the end tally stands before everyone goes back to the hub.
@export_range(0.0, 120.0, 0.5) var return_seconds := 16.0
## After a gate was used, all gates rest this long, so that two balls on each
## other's heels do not call off what the first one asked.
@export_range(0.0, 10.0, 0.1) var gate_rest_seconds := 1.5

@export_group("Words")
@export var hub_title := "Terug naar het korpshuis"
@export var open_line := "Sla een bal door de poort"
@export var leave_line := "Sla een bal door de poort"
@export var won_line := "Gewonnen: %d van de %d %s behouden"
@export var won_line_plain := "Gewonnen"
@export var locked_line := "Eerst: %s"
@export var closed_line := "Deze weg is nog niet aangelegd"
@export var unknown_line := "Hierachter weet niemand de weg"
@export var countdown_line := "Vertrek over %d"
@export var blocked_line := "De weg is versperd. Niemand vertrekt."

var _here: Hoofdstuk            # the chapter this ruleset is, or null
var _hub_there := false         # the hub's ruleset exists
var _gates: Array[Node] = []
var _boards: Array[Node] = []

var _core := Kern.make(&"SlarpCampaign")
var _names := Woorden.new()     # chapters, difficulties and what is kept

# host only
var _file := ""
var _brings_back := true


func _module_setup() -> void:
	if campaign == null:
		push_warning("[veldtocht] no campaign set: the gates stay shut")
		campaign = Veldtocht.new()
	_here = campaign.chapter_in(ctx.ruleset)
	_hub_there = campaign.hub != "" and ResourceLoader.exists(campaign.hub, "PackedScene")
	campaign.tell(_core, _names)
	ctx.net.on_event(&"veldtocht:ask", _host_on_ask)
	ctx.net.on_host_event(&"veldtocht:progress", _on_progress)
	ctx.net.on_host_event(&"veldtocht:run", _on_run)
	ctx.net.on_host_event(&"veldtocht:countdown", _on_countdown)
	ctx.net.on_host_event(&"veldtocht:denied", _on_denied)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _core.struck(int(data.get("ball", -1))))
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.provide(&"campaign", self)
	if ctx.net.is_host():
		_brings_back = _argument("veldtocht-terug", "1") != "0"
		_file = _argument("veldtocht-bestand", "user://veldtocht-%s.json" % campaign.id)
		_host_warn()
		_host_recall()
		_learn_run(_session().get("run", {}), str(_session().get("peil", campaign.peil_at_start)))
	_tell_rules()


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)
	_refresh_signs()
	var told := "%s/%s" % [campaign.id, ctx.ruleset]
	var mine := _session()
	# The prologue once a session; a chapter's intro on every arrival.
	if not story().is_empty() and not (in_hub() and mine.get("told", "") == told):
		mine["told"] = told if in_hub() else mine.get("told", "")
		ctx.bus.emit(&"campaign.story", story())


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func in_hub() -> bool:
	return campaign.hub != "" and ctx.ruleset == campaign.hub


func current() -> Dictionary:
	return {"id": _here.id, "title": _here.title, "place": _here.place} if _here != null else {}


func chapters() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var won := _won(_core.won())
	for entry in campaign.chapters:
		if entry == null:
			continue
		var state := _state_of(entry.id)
		out.append({
			"id": entry.id, "title": entry.title, "place": entry.place, "state": state,
			"line": _line_of(entry.id, state), "best": won.get(entry.id, {}),
			"intro": entry.intro, "map_at": entry.map_at,
		})
	return out


func about() -> Dictionary:
	return {
		"id": campaign.id, "title": campaign.title, "prologue": campaign.prologue, "map": campaign.map,
		"hub_name": campaign.hub_name, "hub_at": campaign.hub_at, "in_one_go": campaign.in_one_go,
	}


func story() -> Dictionary:
	var told := {}
	if in_hub():
		told = {"kind": "prologue", "title": campaign.title, "place": "", "text": campaign.prologue}
	elif _here != null:
		var ending := REASONS[_core.ending()]
		var text: String = {"won": _here.won_text, "lost": _here.lost_text}.get(ending, _here.intro)
		told = {"kind": ending if ending != "" else "intro", "title": _here.title, "place": _here.place, "text": text}
	return told if str(told.get("text", "")) != "" else {}


func countdown() -> Dictionary:
	var going: PackedFloat64Array = _core.countdown()
	if going.is_empty():
		return {}
	var to := _names.text(int(going[0]))
	return {"to": to, "title": _title_of(to), "seconds": maxf(going[1], 0.0), "total": going[2], "why": REASONS[int(going[3])]}


func request_start(chapter: String) -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["start", chapter])


func request_cancel() -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["cancel", ""])


func request_return() -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["start", HUB])


func run() -> Dictionary:
	var run_now := _run(_core.run())
	var at: int = run_now["first"]
	var first := campaign.chapters[at] if at < campaign.chapters.size() else null
	return {
		"active": run_now["active"] and _here != null, "id": run_now["id"],
		"chapter": campaign.index_of(_here.id) + 1 if _here != null else 0, "of": campaign.chapters.size(),
		"points": first.advance_points if first != null else 0,
		"team_points": first.advance_team_points if first != null else 0,
		"difficulty": _peil(),
	}


func request_run() -> void:
	if not campaign.chapters.is_empty() and campaign.chapters[0] != null:
		request_start(campaign.chapters[0].id)


func difficulties() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in campaign.peilen:
		if entry != null:
			out.append({
				"id": entry.id, "label": entry.label, "line": entry.line, "hardness": entry.hardness,
				"chosen": entry.id == _peil(),
			})
	return out


func request_difficulty(peil_id: String) -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["peil", peil_id])


func hardness() -> float:
	var entry := campaign.peil(_peil())
	return entry.hardness if entry != null else 1.0


func debug_text() -> String:
	var where := "hub" if in_hub() else (_here.id if _here != null else "no chapter")
	var to := countdown()
	var going := ", to '%s' in %.0f s" % [to["to"], to["seconds"]] if not to.is_empty() else ""
	return "campaign: %s, %s, won %s%s" % [campaign.id, where, _won(_core.won()).keys(), going]


# --- host ------------------------------------------------------------------

func _tell_rules() -> void:
	_core.set_rules(Kern.row({
		"start_seconds": start_seconds, "leave_seconds": leave_seconds, "return_seconds": return_seconds,
		"gate_rest_seconds": gate_rest_seconds, "in_one_go": campaign.in_one_go, "brings_back": _brings_back,
		"here": _names.number(_here.id) if _here != null else -1, "hub_there": _hub_there, "in_hub": in_hub(),
	}, _core.rule_names()))


func _host_on_ask(sender: int, data: Variant) -> void:
	if not (data is Array) or (data as Array).size() != 2:
		return
	var what := str(data[1])
	match str(data[0]):
		"start":
			_host_act(_core.ask(_names.known(what), sender))
		"cancel":
			_host_act(_core.cancel())
		"peil":
			var run_then: PackedFloat64Array = _core.choose(_names.number(what)) if campaign.peil(what) != null else PackedFloat64Array()
			if not run_then.is_empty():
				_session()["peil"] = what
				ctx.net.broadcast(&"veldtocht:run", [_run(run_then), what])


## Does what the core says, in order.
func _host_act(events: PackedFloat64Array) -> void:
	for at in range(0, events.size(), EVENT_WIDTH):
		var to := _names.text(int(events[at + 1]))
		match int(events[at]) as Event:
			Event.LEAVING:
				ctx.net.broadcast(&"veldtocht:countdown", [to, events[at + 2], events[at + 2], REASONS[int(events[at + 3])]])
			Event.STAYING:
				ctx.net.broadcast(&"veldtocht:countdown", [])
			Event.DENIED:
				_host_deny(to, STATES[int(events[at + 2])], int(events[at + 3]))
			Event.DEPART:
				_host_depart(to)


## A refusal is told to the peer that asked, or to all when a gate was used, which
## everyone saw: then `asker` is 0.
func _host_deny(to: String, state: String, asker: int) -> void:
	var refusal := [to, "%s. %s." % [_title_of(to), _line_of(to, state)]]
	if asker == 0:
		ctx.net.broadcast(&"veldtocht:denied", refusal)
	else:
		ctx.net.send_to(asker, &"veldtocht:denied", refusal)


func _host_depart(to: String) -> void:
	var there := campaign.chapter(to)
	var path := campaign.hub if to == HUB else (there.ruleset if there != null else "")
	if path != "" and ctx.travel(path):
		# Only now: the match that ends still packs for the next one, so the run
		# changes together with what the session remembers.
		_session()["run"] = _run(_core.set_off(_names.number(to)))
		set_physics_process(false)
		return
	# Never again by itself: whoever wants to go asks once more.
	push_warning("[veldtocht] the journey to '%s' did not begin" % path)
	ctx.net.broadcast(&"veldtocht:countdown", [])
	ctx.net.broadcast(&"veldtocht:denied", [to, blocked_line])


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	var shown := _seconds_shown()
	_core.step(delta)
	if _seconds_shown() != shown:
		_refresh_signs()
	if ctx.net.is_host():
		_tell_rules()
		_core.set_gates(_gate_rows())
		_host_act(_core.watch(delta, _ball_rows(), _kolver_rows()))


func _gate_rows() -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	for gate: Node3D in _gates:
		var inward := gate.global_transform.affine_inverse()
		var x := inward.basis.x
		var y := inward.basis.y
		var z := inward.basis.z
		var doorway: Vector2 = gate.get(&"doorway")
		rows.append_array(Kern.row({
			"chapter": _names.number(str(gate.get(&"chapter"))), "hold_seconds": gate.get(&"hold_seconds"),
			"width": doorway.x, "height": doorway.y, "doorstep": gate.get(&"doorstep"),
			"ax": x.x, "ay": x.y, "az": x.z, "bx": y.x, "by": y.y, "bz": y.z, "cx": z.x, "cy": z.y, "cz": z.z,
			"ox": inward.origin.x, "oy": inward.origin.y, "oz": inward.origin.z,
		}, _core.gate_names()))
	return rows


func _ball_rows() -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	var balls := ctx.service(&"balls")
	if balls == null or not balls.has_method(&"ball_ids") or not balls.has_method(&"ball_position"):
		return rows
	for id: int in balls.ball_ids():
		var at: Variant = balls.ball_position(id)
		if at is Vector3 and not (balls.has_method(&"is_loose") and balls.is_loose(id)):
			rows.append_array([id, at.x, at.y, at.z])  # a loose one is spray, not somebody asking to leave
	return rows


func _kolver_rows() -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method(&"position_of"):
		return rows
	for peer_id: int in ctx.net.ready_peers():
		var at: Variant = kolvers.position_of(peer_id)
		if at is Vector3:
			rows.append_array([peer_id, at.x, at.y, at.z])
	return rows


# --- host: progress --------------------------------------------------------

func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"veldtocht:progress", _won(_core.won()))
	ctx.net.send_to(peer_id, &"veldtocht:run", [_run(_core.run()), _peil()])
	var going: PackedFloat64Array = _core.countdown()
	if not going.is_empty():
		ctx.net.send_to(peer_id, &"veldtocht:countdown", [_names.text(int(going[0])), going[1], going[2], REASONS[int(going[3])]])


func _host_write_down() -> void:
	var lives := -1
	var most := 0
	var many := ""
	var waves := ctx.service(&"waves")
	if waves != null and waves.has_method(&"lives") and waves.has_method(&"lives_max"):
		lives = int(waves.lives())
		most = int(waves.lives_max())
		if waves.has_method(&"lives_words"):
			many = str(waves.lives_words().get("many", ""))
	var won := _won(_core.record(lives, most, _names.number(many)))
	_session()["won"] = won
	_host_save(won)
	ctx.net.broadcast(&"veldtocht:progress", won)


## What was won before: from this session, or at its start from the file.
func _host_recall() -> void:
	var mine := _session()
	if not mine.has("won"):
		mine["won"] = _host_load()
	_learn_won(mine["won"])


func _host_load() -> Dictionary:
	if _file == NO_FILE or not FileAccess.file_exists(_file):
		return {}
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file))
	if not (read is Dictionary) or not (read.get("won") is Dictionary):
		# Kept aside, so the next win does not write over what may be mended.
		push_warning("[veldtocht] cannot read %s: starting afresh, the old file is %s.kapot" % [_file, _file])
		DirAccess.rename_absolute(_file, _file + ".kapot")
		return {}
	var won := {}
	for id: Variant in read["won"]:
		var best: Variant = read["won"][id]
		won[str(id)] = {"lives": int(best.get("lives", 0)), "max": int(best.get("max", 0)), "many": str(best.get("many", ""))} \
				if best is Dictionary and best.has("lives") else {}
	return won


## Written beside the old file and put in its place, so a game that stops
## halfway leaves the old one whole.
func _host_save(won: Dictionary) -> void:
	if _file == NO_FILE:
		return
	var beside := _file + ".nieuw"
	var file := FileAccess.open(beside, FileAccess.WRITE)
	if file == null:
		push_warning("[veldtocht] cannot write %s: %s" % [beside, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify({"campaign": campaign.id, "won": won}, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(beside, _file)
	if error != OK:
		push_warning("[veldtocht] cannot write %s: %s" % [_file, error_string(error)])


## Once a session: the same campaign comes along to every match.
func _host_warn() -> void:
	if _session().get("warned", false):
		return
	_session()["warned"] = true
	for entry in campaign.chapters:
		var fault := campaign.fault_in(_core, _names, entry.id) if entry != null else ""
		if fault != "":
			push_warning("[veldtocht] chapter '%s' stays shut: %s" % [entry.id, fault])


# --- every peer ------------------------------------------------------------

func _on_progress(_sender: int, payload: Variant) -> void:
	_learn_won(payload)
	_refresh_signs()
	ctx.bus.emit(&"campaign.changed", {})


func _on_run(_sender: int, payload: Variant) -> void:
	_learn_run(payload[0], str(payload[1]))
	ctx.bus.emit(&"campaign.changed", {})


func _on_countdown(_sender: int, payload: Variant) -> void:
	var told: Array = payload
	var row := PackedFloat64Array()
	if not told.is_empty():
		row = [_names.number(str(told[0])), told[1], told[2], REASONS.find(str(told[3]))]
	_core.receive_countdown(row)
	_refresh_signs()
	ctx.bus.emit(&"campaign.countdown", countdown())


func _on_denied(_sender: int, payload: Variant) -> void:
	ctx.bus.emit(&"campaign.denied", {"chapter": str(payload[0]), "line": str(payload[1])})


func _on_phase(data: Dictionary) -> void:
	var over: String = {"gewonnen": "won", "verloren": "lost"}.get(str(data.get("phase", "")), "")
	if not _core.over(REASONS.find(over)):
		return
	ctx.bus.emit(&"campaign.story", story())
	if not ctx.net.is_host():
		return
	if over == "won":
		_host_write_down()
	_host_act(_core.go_on())


## The chapter is played again: nobody goes back yet.
func _on_reset(_data: Dictionary) -> void:
	_core.over(0)
	if ctx.net.is_host():
		_host_act(_core.reset())


func _on_arena_loaded(_data: Dictionary) -> void:
	_gates = _markers(GATES)
	_boards = _markers(BOARDS)
	_core.open()
	if ctx.net.is_host():
		for gate in _gates:
			var id := str(gate.get(&"chapter"))
			if id != HUB and campaign.chapter(id) == null:
				push_warning("[veldtocht] the gate %s names a chapter '%s' that '%s' does not have" % [gate.name, id, campaign.id])
	_refresh_signs()


func _refresh_signs() -> void:
	var going := countdown()
	for gate in _gates:
		if not is_instance_valid(gate):
			continue
		var id := str(gate.get(&"chapter"))
		var state := _state_of(id)
		var line := _line_of(id, state)
		if going.get("to") == id:
			line = countdown_line % ceili(going["seconds"])
		gate.call(&"show_sign", _title_of(id), line, StringName(state))
	for board in _boards:
		if is_instance_valid(board):
			board.call(&"show_story", campaign.title, _chronicle())


## The board in the hub: the prologue, and how each chapter stands.
func _chronicle() -> String:
	var lines: PackedStringArray = [campaign.prologue, ""]
	for entry in chapters():
		lines.append("%s: %s" % [entry["title"], _lower_first(str(entry["line"])) if entry["state"] != "open" else "de poort staat open"])
	return "\n".join(lines).strip_edges()


# --- helpers ---------------------------------------------------------------

func _state_of(id: String) -> String:
	return STATES[_core.state_of(_names.known(id))]


## What was won, as it goes over the net and in the file: chapter id -> {lives, max,
## many}, or {} without a result.
func _won(rows: PackedFloat64Array) -> Dictionary:
	var won := {}
	for at in range(0, rows.size(), RESULT_WIDTH):
		won[_names.text(int(rows[at]))] = {
			"lives": int(rows[at + 1]), "max": int(rows[at + 2]), "many": _names.text(int(rows[at + 3])),
		} if rows[at + 1] >= 0.0 else {}
	return won


func _learn_won(won: Dictionary) -> void:
	var rows := PackedFloat64Array()
	for id: String in won:
		var best: Dictionary = won[id]
		rows.append_array([_names.number(id), best.get("lives", -1), best.get("max", 0), _names.number(str(best.get("many", "")))])
	_core.receive_won(rows)


## The run, as it goes over the net and to the next match. `first`: the place in the
## story of the chapter it began at.
func _run(row: PackedFloat64Array) -> Dictionary:
	return {"active": row[0] != 0.0, "id": int(row[1]), "first": int(row[2])}


## The difficulty chosen.
func _peil() -> String:
	return _names.text(int(_core.run()[3]))


func _learn_run(run_now: Dictionary, peil: String) -> void:
	_core.receive_run(PackedFloat64Array([
		bool(run_now.get("active", false)), int(run_now.get("id", 0)), int(run_now.get("first", 0)), _names.number(peil),
	]))


## The whole seconds that the signs show; -1 when nothing counts down.
func _seconds_shown() -> int:
	var going: PackedFloat64Array = _core.countdown()
	return ceili(going[1]) if not going.is_empty() else -1


func _line_of(id: String, state: String) -> String:
	if id == HUB:
		return leave_line if state == "open" else unknown_line
	var entry := campaign.chapter(id)
	if entry == null:
		return unknown_line
	match state:
		"won":
			var best: Dictionary = _won(_core.won())[id]
			if not best.has("lives"):
				return won_line_plain
			var many := str(best.get("many", ""))
			return won_line % [best["lives"], best["max"], many if many != "" else "levens"]
		"locked":
			var titles: PackedStringArray = []
			for needed: float in _core.waits_for(_names.known(id)):
				titles.append(_title_of(_names.text(int(needed))))
			return locked_line % ", ".join(titles)
		"closed":
			return closed_line
	return open_line


func _title_of(id: String) -> String:
	if id == HUB:
		return hub_title
	var entry := campaign.chapter(id)
	return entry.title if entry != null else id


func _lower_first(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)


func _markers(group: StringName) -> Array[Node]:
	var found: Array[Node] = []
	var arena := ctx.service(&"arena")
	if arena != null and arena.has_method(&"markers"):
		found.assign(arena.markers(group))
	return found


## This campaign's part of what the peer remembers between matches.
func _session() -> Dictionary:
	var all: Dictionary = ctx.session.get_or_add(SESSION_KEY, {})
	return all.get_or_add(campaign.id, {})


func _argument(key: String, fallback: String) -> String:
	var given := Args.list(ctx.args, key)
	return str(given.back()) if not given.is_empty() else fallback
