extends "res://core/module.gd"
## The campaign: which chapters there are, which are open, and the journeys
## between the hub and them. The campaign itself is a resource (`campaign`, a
## Veldtocht with its Hoofdstukken), edited in the inspector. The same module
## stands in the hub's ruleset and in every chapter's; it knows where it is
## from the ruleset it runs in.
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

const GATES := &"tochtpoort"
const BOARDS := &"kroniek"
const HUB := ""
const NO_FILE := "geen"
const SESSION_KEY := "veldtocht"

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
var _won: Dictionary = {}       # chapter id -> {lives, max}
var _faults: Dictionary = {}    # chapter id -> fault, "" when there is none
var _ending := ""               # "won" or "lost" once the chapter is over
var _to: Variant = null         # where the countdown leads (id, or HUB); null: none runs
var _seconds := 0.0
var _total := 0.0
var _why := ""
var _gates: Array[Node] = []
var _boards: Array[Node] = []
var _shown_second := -1
var _run: Dictionary = {}       # {active, id, first} of the run going on
var _peil := ""                 # the difficulty chosen

# host only
var _file := ""
var _brings_back := true
var _rest := 0.0
var _ball_was: Dictionary = {}  # ball id -> where it was last tick
var _ball_spent: Dictionary = {}  # ball id -> true once it asked, until it is struck again
var _stood: Dictionary = {}     # "gate:peer" -> seconds in the doorway


func _module_setup() -> void:
	if campaign == null:
		push_warning("[veldtocht] no campaign set: the gates stay shut")
		campaign = Veldtocht.new()
	_here = campaign.chapter_in(ctx.ruleset)
	_hub_there = campaign.hub != "" and ResourceLoader.exists(campaign.hub, "PackedScene")
	for entry in campaign.chapters:
		if entry != null:
			_faults[entry.id] = campaign.fault_of(entry.id)
	ctx.net.on_event(&"veldtocht:ask", _host_on_ask)
	ctx.net.on_host_event(&"veldtocht:progress", _on_progress)
	ctx.net.on_host_event(&"veldtocht:run", _on_run)
	ctx.net.on_host_event(&"veldtocht:countdown", _on_countdown)
	ctx.net.on_host_event(&"veldtocht:denied", _on_denied)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _ball_spent.erase(int(data.get("ball", -1))))
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.provide(&"campaign", self)
	if ctx.net.is_host():
		_brings_back = _argument("veldtocht-terug", "1") != "0"
		_file = _argument("veldtocht-bestand", "user://veldtocht-%s.json" % campaign.id)
		_host_warn()
		_host_recall()
		_run = (_session().get("run", {}) as Dictionary).duplicate()
		_peil = str(_session().get("peil", campaign.peil_at_start))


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
	for entry in campaign.chapters:
		if entry == null:
			continue
		var state := _state_of(entry.id)
		out.append({
			"id": entry.id, "title": entry.title, "place": entry.place, "state": state,
			"line": _line_of(entry.id, state), "best": (_won.get(entry.id, {}) as Dictionary).duplicate(),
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
		var text: String = {"won": _here.won_text, "lost": _here.lost_text}.get(_ending, _here.intro)
		told = {"kind": _ending if _ending != "" else "intro", "title": _here.title, "place": _here.place, "text": text}
	return told if str(told.get("text", "")) != "" else {}


func countdown() -> Dictionary:
	if _to == null:
		return {}
	return {"to": str(_to), "title": _title_of(str(_to)), "seconds": maxf(_seconds, 0.0), "total": _total, "why": _why}


func request_start(chapter: String) -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["start", chapter])


func request_cancel() -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["cancel", ""])


func request_return() -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["start", HUB])


func run() -> Dictionary:
	var first := campaign.chapters[int(_run.get("first", 0))] if int(_run.get("first", 0)) < campaign.chapters.size() else null
	return {
		"active": bool(_run.get("active", false)) and _here != null, "id": int(_run.get("id", 0)),
		"chapter": campaign.index_of(_here.id) + 1 if _here != null else 0, "of": campaign.chapters.size(),
		"points": first.advance_points if first != null else 0,
		"team_points": first.advance_team_points if first != null else 0,
		"difficulty": _peil,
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
				"chosen": entry.id == _peil,
			})
	return out


func request_difficulty(peil_id: String) -> void:
	ctx.net.send_to_host(&"veldtocht:ask", ["peil", peil_id])


func hardness() -> float:
	var entry := campaign.peil(_peil)
	return entry.hardness if entry != null else 1.0


func debug_text() -> String:
	var where := "hub" if in_hub() else (_here.id if _here != null else "no chapter")
	var going := ", to '%s' in %.0f s" % [_to, _seconds] if _to != null else ""
	return "campaign: %s, %s, won %s%s" % [campaign.id, where, _won.keys(), going]


# --- host: asking ----------------------------------------------------------

func _host_on_ask(sender: int, data: Variant) -> void:
	if not (data is Array) or (data as Array).size() != 2:
		return
	if str(data[0]) == "cancel":
		_host_cancel()
	elif str(data[0]) == "peil":
		if in_hub() and campaign.peil(str(data[1])) != null:
			_session()["peil"] = str(data[1])
			_peil = str(data[1])
			_host_tell_run()
	elif str(data[0]) == "start" and _to == null:
		var to := str(data[1])
		if to == HUB or campaign.chapter(to) != null:
			_host_begin(to, sender)


## Someone struck through a gate or stood in it.
func _host_gate_used(gate: Node) -> void:
	if _rest > 0.0 or _ending != "":
		return
	_rest = gate_rest_seconds
	if _to != null:
		_host_cancel()
	else:
		_host_begin(str(gate.get(&"chapter")))


## `asker` is the peer that asked for it; 0 when a gate was used, which
## everyone saw. A refusal is told to the asker alone, or to all at a gate.
func _host_begin(to: String, asker := 0) -> void:
	if _ending != "":
		return  # the way back is under way already, or this match is started over
	var state := _state_of(to)
	if state != "open" and state != "won":
		var refusal := [to, "%s. %s." % [_title_of(to), _line_of(to, state)]]
		if asker == 0:
			ctx.net.broadcast(&"veldtocht:denied", refusal)
		else:
			ctx.net.send_to(asker, &"veldtocht:denied", refusal)
		return
	_host_count_down(to, leave_seconds if to == HUB else start_seconds, "gate")


## What counts down after a win or a loss is nobody's to call off.
func _host_cancel() -> void:
	if _to != null and _why == "gate":
		ctx.net.broadcast(&"veldtocht:countdown", [])


func _host_count_down(to: String, seconds: float, why: String) -> void:
	ctx.net.broadcast(&"veldtocht:countdown", [to, seconds, seconds, why])


func _host_depart() -> void:
	var to := str(_to)
	var there := campaign.chapter(to)
	var path := campaign.hub if to == HUB else (there.ruleset if there != null else "")
	if path != "" and ctx.travel(path):
		_host_carry_on(to)
		set_physics_process(false)
		return
	# Never again by itself: whoever wants to go asks once more.
	push_warning("[veldtocht] the journey to '%s' did not begin" % path)
	ctx.net.broadcast(&"veldtocht:countdown", [])
	ctx.net.broadcast(&"veldtocht:denied", [to, blocked_line])


## The run as it is from here on: it ends on the way to the hub, and begins on
## the way out of it. The match that ends now still packs for the next one, so
## `_run` changes together with what the session remembers.
func _host_carry_on(to: String) -> void:
	if to == HUB:
		_run["active"] = false
	elif not bool(_run.get("active", false)):
		var first := campaign.index_of(_here.id) if _here != null else campaign.index_of(to)
		_run = {"active": true, "id": int(_run.get("id", 0)) + 1, "first": maxi(first, 0)}
	_session()["run"] = _run.duplicate()


func _host_tell_run() -> void:
	ctx.net.broadcast(&"veldtocht:run", [_run, _peil])


## The chapter after this one that can be played now, or HUB.
func _next_chapter() -> String:
	if not campaign.in_one_go:
		return HUB
	for index in range(campaign.index_of(_here.id) + 1, campaign.chapters.size()):
		var entry := campaign.chapters[index]
		if entry != null and _state_of(entry.id) in ["open", "won"]:
			return entry.id
	return HUB


# --- host: watching the gates ----------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	if _to != null:
		_seconds -= delta
		if ceili(_seconds) != _shown_second:
			_shown_second = ceili(_seconds)
			_refresh_signs()
	if not ctx.net.is_host():
		return
	if _to != null and _seconds <= 0.0:
		_host_depart()
		return
	_rest = maxf(_rest - delta, 0.0)
	_host_watch_balls()
	_host_watch_kolvers(delta)


func _host_watch_balls() -> void:
	var balls := ctx.service(&"balls")
	if balls == null or _gates.is_empty() or not balls.has_method(&"ball_ids") or not balls.has_method(&"ball_position"):
		return
	var now := {}
	for id: int in balls.ball_ids():
		var at: Variant = balls.ball_position(id)
		if not (at is Vector3) or (balls.has_method(&"is_loose") and balls.is_loose(id)):
			continue  # a loose one is spray, not somebody asking to leave
		now[id] = at
		if not _ball_was.has(id) or _ball_spent.has(id):
			continue
		for gate in _gates:
			if gate.call(&"crossed", _ball_was[id], at):
				_ball_spent[id] = true
				_host_gate_used(gate)
				break
	_ball_was = now
	for id: int in _ball_spent.keys():
		if not now.has(id):
			_ball_spent.erase(id)


func _host_watch_kolvers(delta: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method(&"position_of"):
		return
	var standing := {}
	for index in _gates.size():
		for peer_id in ctx.net.ready_peers():
			var at: Variant = kolvers.position_of(peer_id)
			if not (at is Vector3) or not _gates[index].call(&"covers", at):
				continue
			var key := "%d:%d" % [index, peer_id]
			var before := float(_stood.get(key, 0.0))
			var hold := float(_gates[index].get(&"hold_seconds"))
			standing[key] = before + delta
			if before < hold and before + delta >= hold:
				_host_gate_used(_gates[index])
	_stood = standing


# --- host: progress --------------------------------------------------------

func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"veldtocht:progress", _won)
	ctx.net.send_to(peer_id, &"veldtocht:run", [_run, _peil])
	if _to != null:
		ctx.net.send_to(peer_id, &"veldtocht:countdown", [_to, _seconds, _total, _why])


func _host_write_down() -> void:
	var best: Dictionary = (_won.get(_here.id, {}) as Dictionary).duplicate()
	var waves := ctx.service(&"waves")
	if waves != null and waves.has_method(&"lives") and waves.has_method(&"lives_max"):
		if int(waves.lives()) >= int(best.get("lives", 0)):
			best = {"lives": int(waves.lives()), "max": int(waves.lives_max())}
			if waves.has_method(&"lives_words"):
				best["many"] = str(waves.lives_words().get("many", ""))
	var won := _won.duplicate(true)
	won[_here.id] = best
	_session()["won"] = won
	_host_save(won)
	ctx.net.broadcast(&"veldtocht:progress", won)


## What was won before: from this session, or at its start from the file.
func _host_recall() -> void:
	var mine := _session()
	if not mine.has("won"):
		mine["won"] = _host_load()
	_won = (mine["won"] as Dictionary).duplicate(true)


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
	for id: String in _faults:
		if _faults[id] != "":
			push_warning("[veldtocht] chapter '%s' stays shut: %s" % [id, _faults[id]])


# --- every peer ------------------------------------------------------------

func _on_progress(_sender: int, payload: Variant) -> void:
	_won = (payload as Dictionary).duplicate(true)
	_refresh_signs()
	ctx.bus.emit(&"campaign.changed", {})


func _on_run(_sender: int, payload: Variant) -> void:
	_run = (payload[0] as Dictionary).duplicate()
	_peil = str(payload[1])
	ctx.bus.emit(&"campaign.changed", {})


func _on_countdown(_sender: int, payload: Variant) -> void:
	var told: Array = payload
	if told.is_empty():
		_to = null
	else:
		_to = str(told[0])
		_seconds = told[1]
		_total = told[2]
		_why = told[3]
	_shown_second = ceili(_seconds)
	_refresh_signs()
	ctx.bus.emit(&"campaign.countdown", countdown())


func _on_denied(_sender: int, payload: Variant) -> void:
	ctx.bus.emit(&"campaign.denied", {"chapter": str(payload[0]), "line": str(payload[1])})


func _on_phase(data: Dictionary) -> void:
	var over: String = {"gewonnen": "won", "verloren": "lost"}.get(str(data.get("phase", "")), "")
	if over == _ending or _here == null:
		return
	_ending = over
	if over == "":
		return
	ctx.bus.emit(&"campaign.story", story())
	if not ctx.net.is_host():
		return
	if over == "won":
		_host_write_down()
	if _brings_back and _hub_there:
		_host_count_down(_next_chapter() if over == "won" else HUB, return_seconds, over)


## The chapter is played again: nobody goes back yet.
func _on_reset(_data: Dictionary) -> void:
	_ending = ""
	if ctx.net.is_host() and _to != null and _why != "gate":
		ctx.net.broadcast(&"veldtocht:countdown", [])


func _on_arena_loaded(_data: Dictionary) -> void:
	_gates = _markers(GATES)
	_boards = _markers(BOARDS)
	_ball_was.clear()
	_stood.clear()
	if ctx.net.is_host():
		for gate in _gates:
			var id := str(gate.get(&"chapter"))
			if id != HUB and campaign.chapter(id) == null:
				push_warning("[veldtocht] the gate %s names a chapter '%s' that '%s' does not have" % [gate.name, id, campaign.id])
	_refresh_signs()


func _refresh_signs() -> void:
	for gate in _gates:
		if not is_instance_valid(gate):
			continue
		var id := str(gate.get(&"chapter"))
		var state := _state_of(id)
		var line := _line_of(id, state)
		if _to != null and str(_to) == id:
			line = countdown_line % maxi(ceili(_seconds), 0)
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
	if id == HUB:
		return "open" if _hub_there and not in_hub() else "closed"
	var entry := campaign.chapter(id)
	if entry == null or _faults.get(id, "") != "":
		return "closed"
	if _won.has(id):
		return "won"
	for needed in entry.requires:
		if not _won.has(needed):
			return "locked"
	return "open"


func _line_of(id: String, state: String) -> String:
	if id == HUB:
		return leave_line if state == "open" else unknown_line
	var entry := campaign.chapter(id)
	if entry == null:
		return unknown_line
	match state:
		"won":
			var best: Dictionary = _won[id]
			if not best.has("lives"):
				return won_line_plain
			var many := str(best.get("many", ""))
			return won_line % [best["lives"], best["max"], many if many != "" else "levens"]
		"locked":
			var titles: PackedStringArray = []
			for needed in entry.requires:
				if not _won.has(needed):
					titles.append(_title_of(needed))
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
