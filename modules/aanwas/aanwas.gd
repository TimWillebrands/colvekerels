extends "res://core/module.gd"
## Growth. Every player earns experience from what they do, climbs levels and
## spends the points those give on a web of linked nodes (`web`, a Groeiweb).
## Each class starts on its own node of the web; a player holds that one for
## free and takes the others one at a time, each next to a node they hold
## already. Without a class nothing can be taken. A class change gives every
## point back and moves the player to the new class's start. The team earns
## team points by beating waves and spends them on guild nodes
## (`gildeknopen`) that unlock towers and building pieces and make them
## better.
##
## Everything a node gives goes through the "mods" service: source "web" per
## peer (the sum of the nodes they hold, start node included) and
## "gilde.<node id>" on owner 0. The host decides; every peer knows everyone's
## nodes, and a late joiner is sent them all.
##
## Experience (all numbers exported), counted on the host from bus events:
##   mob.hit         by a player's ball: xp_per_damage per point of damage;
##                   by a player's tower (source "toren.*"): xp_per_tower_damage
##   mob.died        xp_per_kill, or xp_per_tower_kill for a tower's kill
##   tower.built     xp_per_tower_built to the builder
##   structure.built xp_per_structure_built to the builder ("by")
##   treasury.picked xp_per_coin per coin, to the one who picked it up
##   waves.cleared   xp_per_wave to everyone; team_points_per_wave to the team,
##                   team_points_flawless more when no life was lost
## Level 2 takes first_level_xp; every next level takes level_xp_growth more
## than the one before (50, 120, 210, 320 ...). Each level gives
## points_per_level; a player starts with start_points. A node costs
## node_cost.
##
## A run. While the service "campaign" says a run is on (run().active) the
## host takes everyone's record along from one level to the next, in
## ctx.session. Starting a level over gives back what everybody had on
## arriving. Outside a run every match starts from nothing. Whoever joins
## halfway gets `late_share` of what the others earned on average, and a run
## that starts at a later chapter gets that chapter's advance (run().points and
## run().team_points).
##
## Uses services "campaign" (run), "mods" (set_source; without it the numbers still grow but
## grant nothing), "classes" (class_of; without it nobody has a class, so
## the web stays shut) and "kolvers" (set_traits: a kolver's figure is told
## how many nodes its player took and what those show, see `shows` of a
## Webknoop, so a doll takes shape and dress as its player spends points).
## Service "progress":
##   level(peer) -> int, level_progress(peer) -> float, points(peer) -> int,
##   xp_of(peer) -> float
##   web_nodes(peer) -> Array[Dictionary]  [{id, label, description, pos: Vector2,
##       links: Array[String], size, start_for, taken, available}]; links: each
##       link once, on one of its two ends; size "klein", "groot" or "start";
##       available: that peer could take it right now
##   request_web_node(id)          any peer, for itself
##   team_points() -> int
##   team_nodes() -> Array[Dictionary]  [{id, label, description, cost, requires,
##       requires_any, keuze, keten, pos: Vector2, bought, available, closed,
##       unlocks, unlocks_more}]; available: can be bought right now; closed:
##       another node of the same keuze was bought
##   request_team_node(id),  unlocked(id) -> bool
## Bus: emits "progress.xp" {peer, amount, pos}, "progress.levelup" {peer,
## level}, "progress.changed" {peer} (0 = the team), "progress.unlocked"
## {node, unlocks} on every peer. Reacts to the events above, "class.changed"
## and "match.reset" (experience, points and the team's nodes back to nothing;
## everyone keeps only their class's start).
## Net: "aanwas:web" and "aanwas:node" (to the host), "aanwas:player"
## [peer, record, gained, pos] with record {xp, spent, nodes: [ids]},
## "aanwas:team" [record, bought node id], "aanwas:all" {players, team}
## (late joiners and resets).

const Knoop = preload("res://modules/aanwas/gildeknoop.gd")
const Web = preload("res://modules/aanwas/groeiweb.gd")
const Webknoop = preload("res://modules/aanwas/webknoop.gd")

const TEAM := 0
const SESSION_KEY := "aanwas"
const WEB_SOURCE := &"web"

## The web every player grows on. Made by maak_web.py; edit it in the
## inspector.
@export var web: Web
## The team's guild tree. The book lays it out from `requires`.
@export var gildeknopen: Array[Knoop] = []

@export_group("Levels")
## Experience to reach level 2.
@export var first_level_xp := 50.0
## How much more each next level takes than the one before.
@export var level_xp_growth := 20.0
## Points a player has before the first level.
@export var start_points := 1
@export var points_per_level := 1
## Points one node of the web costs.
@export var node_cost := 1

@export_group("Experience")
## Per point of damage a player's ball deals.
@export var xp_per_damage := 0.1
## Per point of damage a player's tower deals.
@export var xp_per_tower_damage := 0.04
@export var xp_per_kill := 3.0
@export var xp_per_tower_kill := 1.0
## When a player's tower is up as a scaffold.
@export var xp_per_tower_built := 8.0
## When a player builds a piece (a deck, a ramp, a zipline pole ...).
@export var xp_per_structure_built := 4.0
## Per coin a player picks up for the team.
@export var xp_per_coin := 0.4
## To every player when a wave is beaten.
@export var xp_per_wave := 15.0
## Experience is sent to everyone at most this often, in seconds.
@export var xp_send_seconds := 0.25

@export_group("Team")
## Team points the team has before it beats a wave.
@export var start_team_points := 0
## On: every tower and piece may be built without the guild node that unlocks
## it. The nodes can still be bought, for what else they give. For a ruleset
## that tries things out instead of playing a match.
@export var everything_unlocked := false
@export var team_points_per_wave := 1
## Extra when a wave is beaten without losing a life.
@export var team_points_flawless := 1

@export_group("Run")
## Whoever joins a run halfway gets this share of what the others have earned
## on average.
@export_range(0.0, 1.0, 0.05) var late_share := 0.9

var _players: Dictionary = {}  # peer id -> {xp: float, spent: int, nodes: Array[String]}
var _team: Dictionary = {"earned": 0, "spent": 0, "bought": []}
var _pending: Dictionary = {}  # host: peer id -> [amount, pos]
var _send_clock := 0.0
var _arrival: Dictionary = {}  # host, in a run: {players, team} as the level began


func _module_setup() -> void:
	ctx.net.on_event(&"aanwas:web", _host_on_web)
	ctx.net.on_event(&"aanwas:node", _host_on_node)
	ctx.net.on_event(&"aanwas:player", _on_player)
	ctx.net.on_event(&"aanwas:team", _on_team)
	ctx.net.on_event(&"aanwas:all", _on_all)
	ctx.bus.on(&"mob.hit", _on_mob_hit)
	ctx.bus.on(&"mob.died", _on_mob_died)
	ctx.bus.on(&"tower.built", _on_tower_built)
	ctx.bus.on(&"structure.built", _on_structure_built)
	ctx.bus.on(&"class.changed", _on_class_changed)
	ctx.bus.on(&"treasury.picked", _on_picked)
	ctx.bus.on(&"waves.cleared", _on_cleared)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.provide(&"progress", self)


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)
		ctx.net.peer_left.connect(_host_on_left)
		_host_arrive()
		for peer_id in ctx.net.ready_peers():
			_host_settle(peer_id)


func _module_teardown() -> void:
	if ctx.net.is_host():
		_host_pack()
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)
	if ctx.net.peer_left.is_connected(_host_on_left):
		ctx.net.peer_left.disconnect(_host_on_left)


# --- service: the player ---------------------------------------------------

func level(peer_id: int) -> int:
	return _level_for(xp_of(peer_id))


func level_progress(peer_id: int) -> float:
	var xp := xp_of(peer_id)
	var at := _level_for(xp)
	var low := _xp_for(at)
	var high := _xp_for(at + 1)
	return clampf((xp - low) / maxf(high - low, 0.001), 0.0, 1.0)


func xp_of(peer_id: int) -> float:
	return float(_record(peer_id).get("xp", 0.0))


func points(peer_id: int) -> int:
	var earned := start_points + (level(peer_id) - 1) * points_per_level
	return maxi(earned - int(_record(peer_id).get("spent", 0)), 0)


func web_nodes(peer_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var held := _held(peer_id)
	var links := _links()
	var can_pay := points(peer_id) >= node_cost
	for knoop in _web_list():
		var taken := held.has(knoop.id)
		var joined: Array[String] = []
		joined.assign(Array(knoop.links))
		out.append({
			"id": knoop.id, "label": knoop.label, "description": knoop.description,
			"pos": knoop.position, "links": joined,
			"size": knoop.size, "start_for": knoop.start_for, "taken": taken,
			"available": not taken and can_pay and _reachable(knoop, held, links),
		})
	return out


func request_web_node(id: String) -> void:
	ctx.net.send_to_host(&"aanwas:web", id)


# --- service: the team -----------------------------------------------------

func team_points() -> int:
	return maxi(start_team_points + int(_team["earned"]) - int(_team["spent"]), 0)


func team_nodes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for knoop in gildeknopen:
		if knoop == null:
			continue
		var bought := _bought(knoop.id)
		out.append({
			"id": knoop.id, "label": knoop.label, "description": knoop.description,
			"cost": knoop.cost, "requires": knoop.requires, "requires_any": Array(knoop.requires_any),
			"keuze": knoop.keuze, "keten": knoop.keten, "pos": knoop.position,
			"bought": bought, "available": _can_buy(knoop), "closed": not bought and _closed(knoop),
			"unlocks": knoop.unlocks, "unlocks_more": Array(knoop.unlocks_more),
		})
	return out


func request_team_node(id: String) -> void:
	ctx.net.send_to_host(&"aanwas:node", id)


## Whether the team may use a tower or piece of this id. One that no node
## unlocks is always unlocked.
func unlocked(id: String) -> bool:
	if everything_unlocked:
		return true
	var some := false
	for knoop in gildeknopen:
		if knoop != null and (knoop.unlocks == id or knoop.unlocks_more.has(id)):
			some = true
			if _bought(knoop.id):
				return true
	return not some


func debug_text() -> String:
	var me := ctx.net.local_id()
	return "progress: level %d (%d xp), %d point(s), team %d point(s), %d node(s)" % [
		level(me), int(xp_of(me)), points(me), team_points(), (_team["bought"] as Array).size(),
	]


# --- host: requests --------------------------------------------------------

func _host_on_web(sender: int, data: Variant) -> void:
	var knoop := _find_web(str(data))
	var held := _held(sender)
	if knoop == null or held.has(knoop.id) or points(sender) < node_cost \
			or not _reachable(knoop, held, _links()):
		return
	var record := _record(sender).duplicate(true)
	record["spent"] = int(record.get("spent", 0)) + node_cost
	held.append(knoop.id)
	record["nodes"] = held
	_host_store(sender, record)


## Host: the start node follows the peer's class. A peer whose start is not
## their class's (a new class, or none yet) gets every point back and holds
## only the new start. Does nothing when it already matches.
func _host_settle(peer_id: int) -> void:
	var want := _start_nodes(peer_id)
	var starts: Array[String] = []
	for id in _held(peer_id):
		var knoop := _find_web(id)
		if knoop != null and knoop.size == "start":
			starts.append(id)
	if starts == want:
		return
	var record := _record(peer_id).duplicate(true)
	if not record.has("xp"):
		record["xp"] = _late_xp(peer_id)
	record["spent"] = 0
	record["nodes"] = want
	_host_store(peer_id, record)


## Host: grant what the nodes give and tell everyone the new record.
func _host_store(peer_id: int, record: Dictionary) -> void:
	_grant(peer_id, record.get("nodes", []))
	ctx.net.broadcast(&"aanwas:player", [peer_id, record, 0.0, null])


func _grant(peer_id: int, nodes: Array) -> void:
	var mods := ctx.service(&"mods")
	if mods == null or not mods.has_method("set_source"):
		return
	var sum := {}
	for id: Variant in nodes:
		var knoop := _find_web(str(id))
		if knoop == null:
			continue
		for key: Variant in knoop.mods:
			sum[key] = float(sum.get(key, 0.0)) + float(knoop.mods[key])
	mods.set_source(peer_id, WEB_SOURCE, sum)


func _host_on_node(_sender: int, data: Variant) -> void:
	var knoop := _find_node(str(data))
	if knoop == null or not _can_buy(knoop):
		return
	var team := _team.duplicate(true)
	team["spent"] = int(team["spent"]) + knoop.cost
	(team["bought"] as Array).append(knoop.id)
	_grant_team(knoop, true)
	ctx.net.broadcast(&"aanwas:team", [team, knoop.id])


func _grant_team(knoop: Knoop, on: bool) -> void:
	var mods := ctx.service(&"mods")
	if knoop != null and mods != null and mods.has_method("set_source") and not knoop.mods.is_empty():
		mods.set_source(TEAM, StringName("gilde." + knoop.id), knoop.mods.duplicate() if on else {})


# --- host: a run ------------------------------------------------------------

func _run() -> Dictionary:
	var campaign := ctx.service(&"campaign")
	return campaign.run() if campaign != null and campaign.has_method("run") else {}


## The level begins: take up what the last one of this run left.
func _host_arrive() -> void:
	var run := _run()
	if not bool(run.get("active", false)):
		ctx.session.erase(SESSION_KEY)
		return
	var packed: Dictionary = ctx.session.get(SESSION_KEY, {})
	if int(packed.get("run", -1)) == int(run.get("id", 0)):
		_arrival = {"players": packed["players"], "team": packed["team"]}
	else:
		var players := {}
		for peer_id in ctx.net.ready_peers():
			players[peer_id] = {"xp": _xp_for(1 + int(run.get("points", 0))), "spent": 0, "nodes": []}
		_arrival = {"players": players, "team": {"earned": int(run.get("team_points", 0)), "spent": 0, "bought": []}}
	_host_restore()


## Gives everyone what they had on arriving.
func _host_restore() -> void:
	var players: Dictionary = (_arrival["players"] as Dictionary).duplicate(true)
	var team: Dictionary = (_arrival["team"] as Dictionary).duplicate(true)
	for peer_id: int in players.keys():
		if not ctx.net.ready_peers().has(peer_id):
			players.erase(peer_id)
			_grant(peer_id, [])
	for peer_id: int in players:
		_grant(peer_id, players[peer_id].get("nodes", []))
	for knoop in gildeknopen:
		if knoop != null:
			_grant_team(knoop, (team["bought"] as Array).has(knoop.id))
	ctx.net.broadcast(&"aanwas:all", {"players": players, "team": team})


## The level is over: what everybody has goes along to the next.
func _host_pack() -> void:
	var run := _run()
	if not bool(run.get("active", false)):
		ctx.session.erase(SESSION_KEY)
		return
	for peer_id: int in _pending:
		if _players.has(peer_id):
			_players[peer_id]["xp"] = float(_players[peer_id].get("xp", 0.0)) + float(_pending[peer_id][0])
	ctx.session[SESSION_KEY] = {
		"run": int(run.get("id", 0)), "players": _players.duplicate(true), "team": _team.duplicate(true),
	}


## What somebody who comes in halfway starts with.
func _late_xp(peer_id: int) -> float:
	if not bool(_run().get("active", false)):
		return 0.0
	var sum := 0.0
	var count := 0
	for other: int in _players:
		if other != peer_id:
			sum += xp_of(other)
			count += 1
	return sum / count * late_share if count > 0 else 0.0


# --- host: experience ------------------------------------------------------

func _on_mob_hit(data: Dictionary) -> void:
	var by := int(data.get("by", 0))
	if not ctx.net.is_host() or by <= 0:
		return
	var rate := xp_per_tower_damage if _by_tower(data) else xp_per_damage
	_give(by, float(data.get("amount", 0.0)) * rate, data.get("pos"))


func _on_mob_died(data: Dictionary) -> void:
	var by := int(data.get("by", 0))
	if not ctx.net.is_host() or by <= 0:
		return
	_give(by, xp_per_tower_kill if _by_tower(data) else xp_per_kill, data.get("pos"))


func _on_tower_built(data: Dictionary) -> void:
	var by := int(data.get("by", 0))
	if ctx.net.is_host() and by > 0:
		_give(by, xp_per_tower_built, data.get("pos"))


func _on_structure_built(data: Dictionary) -> void:
	var by := int(data.get("by", 0))
	if ctx.net.is_host() and by > 0:
		_give(by, xp_per_structure_built, data.get("pos"))


func _on_class_changed(data: Dictionary) -> void:
	if ctx.net.is_host():
		_host_settle(int(data.get("peer", 0)))


func _on_picked(data: Dictionary) -> void:
	var by := int(data.get("peer", 0))
	if ctx.net.is_host() and by > 0:
		_give(by, float(data.get("amount", 0)) * xp_per_coin, data.get("pos"))


func _on_cleared(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var team := _team.duplicate(true)
	team["earned"] = int(team["earned"]) + team_points_per_wave
	if bool(data.get("flawless", false)):
		team["earned"] = int(team["earned"]) + team_points_flawless
	ctx.net.broadcast(&"aanwas:team", [team, ""])
	for peer_id in ctx.net.ready_peers():
		_give(peer_id, xp_per_wave, null)


func _give(peer_id: int, amount: float, pos: Variant) -> void:
	if amount <= 0.0:
		return
	var waiting: Array = _pending.get(peer_id, [0.0, null])
	waiting[0] = float(waiting[0]) + amount
	if pos is Vector3:
		waiting[1] = pos
	_pending[peer_id] = waiting


func _process(delta: float) -> void:
	if ctx == null or _pending.is_empty() or not ctx.net.is_host():
		return
	_send_clock += delta
	if _send_clock < xp_send_seconds:
		return
	_send_clock = 0.0
	_flush()


## Host: send the experience gathered since last time.
func _flush() -> void:
	var waiting := _pending
	_pending = {}
	for peer_id: int in waiting:
		var gained := float(waiting[peer_id][0])
		var record := _record(peer_id).duplicate(true)
		record["xp"] = float(record.get("xp", 0.0)) + gained
		ctx.net.broadcast(&"aanwas:player", [peer_id, record, gained, waiting[peer_id][1]])


# --- host: joining, leaving, starting over ---------------------------------

func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"aanwas:all", {"players": _players.duplicate(true), "team": _team.duplicate(true)})


func _host_on_left(peer_id: int) -> void:
	_pending.erase(peer_id)
	if not _players.has(peer_id):
		return
	_grant(peer_id, [])
	ctx.net.broadcast(&"aanwas:player", [peer_id, {}, 0.0, null])


func _on_reset(_data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	_pending.clear()
	if not _arrival.is_empty() and bool(_run().get("active", false)):
		_host_restore()
		for peer_id in ctx.net.ready_peers():
			_host_settle(peer_id)
		return
	var players := {}
	var everyone := _players.keys()
	for peer_id in ctx.net.ready_peers():
		if not everyone.has(peer_id):
			everyone.append(peer_id)
	for peer_id: int in everyone:
		var nodes := _start_nodes(peer_id)
		players[peer_id] = {"xp": 0.0, "spent": 0, "nodes": nodes}
		_grant(peer_id, nodes)
	for id: String in _team["bought"]:
		_grant_team(_find_node(id), false)
	ctx.net.broadcast(&"aanwas:all", {"players": players, "team": {"earned": 0, "spent": 0, "bought": []}})


# --- every peer ------------------------------------------------------------

func _on_player(_sender: int, payload: Variant) -> void:
	var peer_id: int = payload[0]
	var record: Dictionary = payload[1]
	var gained: float = payload[2]
	var before := level(peer_id)
	var held_before := _held(peer_id)
	if record.is_empty():
		_players.erase(peer_id)
	else:
		_players[peer_id] = record
	if gained > 0.0:
		ctx.bus.emit(&"progress.xp", {"peer": peer_id, "amount": gained, "pos": payload[3]})
	var after := level(peer_id)
	if not record.is_empty() and _held(peer_id) != held_before:
		_show_growth(peer_id)
	if after > before and not record.is_empty():
		ctx.bus.emit(&"progress.levelup", {"peer": peer_id, "level": after})
	ctx.bus.emit(&"progress.changed", {"peer": peer_id})


func _on_team(_sender: int, payload: Variant) -> void:
	_team = payload[0]
	var bought: String = payload[1]
	if bought != "":
		var knoop := _find_node(bought)
		ctx.bus.emit(&"progress.unlocked", {"node": bought, "unlocks": knoop.unlocks if knoop != null else ""})
	ctx.bus.emit(&"progress.changed", {"peer": TEAM})


func _on_all(_sender: int, payload: Variant) -> void:
	var all: Dictionary = payload
	var before := _players.keys()
	_players = (all.get("players", {}) as Dictionary).duplicate(true)
	_team = (all.get("team", {"earned": 0, "spent": 0, "bought": []}) as Dictionary).duplicate(true)
	for peer_id: int in before:
		if not _players.has(peer_id):
			ctx.bus.emit(&"progress.changed", {"peer": peer_id})
	for peer_id: int in _players:
		_show_growth(peer_id)
		ctx.bus.emit(&"progress.changed", {"peer": peer_id})
	ctx.bus.emit(&"progress.changed", {"peer": TEAM})


# --- helpers ---------------------------------------------------------------

## Tells the kolver's figure what its player has taken of the web.
func _show_growth(peer_id: int) -> void:
	var kolvers := ctx.service(&"kolvers")
	if web != null and kolvers != null and kolvers.has_method("set_traits"):
		kolvers.set_traits(peer_id, web.traits_of(_held(peer_id)))


func _record(peer_id: int) -> Dictionary:
	return _players.get(peer_id, {})


## Experience needed to reach a level; level 1 needs none.
func _xp_for(at: int) -> float:
	var n := at - 1
	if n <= 0:
		return 0.0
	return first_level_xp * n + level_xp_growth * n * (n - 1) * 0.5


func _level_for(xp: float) -> int:
	var at := 1
	while _xp_for(at + 1) <= xp and at < 999:
		at += 1
	return at


func _held(peer_id: int) -> Array[String]:
	var held: Array[String] = []
	for id: Variant in _record(peer_id).get("nodes", []):
		held.append(str(id))
	return held


func _class_of(peer_id: int) -> String:
	var classes := ctx.service(&"classes")
	if classes == null or not classes.has_method("class_of"):
		return ""
	return str(classes.class_of(peer_id))


func _web_list() -> Array[Webknoop]:
	var out: Array[Webknoop] = []
	if web != null:
		for knoop in web.nodes:
			if knoop != null and knoop.id != "":
				out.append(knoop)
	return out


## id -> every id it is joined to, both ways.
func _links() -> Dictionary:
	var links := {}
	for knoop in _web_list():
		for other in knoop.links:
			if not links.has(knoop.id):
				links[knoop.id] = []
			if not links.has(other):
				links[other] = []
			links[knoop.id].append(other)
			links[other].append(knoop.id)
	return links


## A node can be taken when it is not a start and joins one held already. A
## player without a class holds nothing, so nothing joins.
func _reachable(knoop: Webknoop, held: Array[String], links: Dictionary) -> bool:
	if knoop.size == "start":
		return false
	for other: String in links.get(knoop.id, []):
		if held.has(other):
			return true
	return false


## What a peer holds when they have taken nothing: their class's start, or
## nothing without a class.
func _start_nodes(peer_id: int) -> Array[String]:
	var kind := _class_of(peer_id)
	var nodes: Array[String] = []
	for knoop in _web_list():
		if kind != "" and knoop.size == "start" and knoop.start_for == kind:
			nodes.append(knoop.id)
			break
	return nodes


func _bought(id: String) -> bool:
	return (_team["bought"] as Array).has(id)


func _can_buy(knoop: Knoop) -> bool:
	if _bought(knoop.id) or team_points() < knoop.cost:
		return false
	if _closed(knoop):
		return false
	if knoop.requires == "" and knoop.requires_any.is_empty():
		return true
	if knoop.requires != "" and _bought(knoop.requires):
		return true
	for other in knoop.requires_any:
		if _bought(other):
			return true
	return false


## Another node of the same choice was bought.
func _closed(knoop: Knoop) -> bool:
	if knoop.keuze == "":
		return false
	for other in gildeknopen:
		if other != null and other != knoop and other.keuze == knoop.keuze and _bought(other.id):
			return true
	return false


func _by_tower(data: Dictionary) -> bool:
	return str(data.get("source", "")).begins_with("toren")


func _find_web(id: String) -> Webknoop:
	for knoop in _web_list():
		if knoop.id == id:
			return knoop
	return null


func _find_node(id: String) -> Knoop:
	for knoop in gildeknopen:
		if knoop != null and knoop.id == id:
			return knoop
	return null
