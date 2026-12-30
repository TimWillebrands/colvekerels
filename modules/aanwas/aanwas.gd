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
##   web_words() -> Array          names of parts of the web: [[pos, text], ...]
##   request_web_node(id)          any peer, for itself
##   team_points() -> int
##   team_nodes() -> Array[Dictionary]  [{id, label, description, cost, requires,
##       requires_any, needs, lacks, keuze, keten, pos: Vector2, bought, available,
##       closed, unlocks, unlocks_more}]; needs: how many of requires and
##       requires_any must be bought; lacks: how many of those are still to come;
##       available: can be bought right now; closed: another node of the same
##       keuze was bought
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
##
## The rules are in the core: slarp/aanwas/ (`_core`), which knows every id by a
## number. This script tells it the numbers and trees of the editor and what the
## bus says, sends what it decides to every peer, and has them receive it.

const Woorden = preload("res://core/woorden.gd")
const Knoop = preload("res://modules/aanwas/gildeknoop.gd")
const Web = preload("res://modules/aanwas/groeiweb.gd")
const Webknoop = preload("res://modules/aanwas/webknoop.gd")

const TEAM := 0
const SESSION_KEY := "aanwas"
const NO_TEAM := {"earned": 0, "spent": 0, "bought": []}
const WEB_SOURCE := &"web"
## What gives experience, in the order of the core.
enum Deed { HIT, TOWER_HIT, KILL, TOWER_KILL, TOWER_BUILT, PIECE_BUILT, COIN }
## What the core tells when it received something: one of these, a peer and a number.
enum Event { GAINED, GREW, LEVEL, CHANGED }
const EVENT_WIDTH := 3
## A record in a row of the core: these numbers, and then as many nodes as MANY says.
enum Head { PEER, XP, SPENT, GAINED, PLACED, X, Y, Z, MANY, WIDTH }

## The web every player grows on. Made by maak_web.slarp; edit it in the
## inspector.
@export var web: Web
## The team's guild tree. The book draws every node at its `position`, or lays
## them out from `requires` when none has one.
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

var _core := Kern.make(&"SlarpGrowth")
var _words := Woorden.new()  # nodes, classes, choices and what is unlocked


func _module_setup() -> void:
	ctx.net.on_event(&"aanwas:web", _host_on_web)
	ctx.net.on_event(&"aanwas:node", _host_on_node)
	ctx.net.on_event(&"aanwas:player", _on_player)
	ctx.net.on_event(&"aanwas:team", _on_team)
	ctx.net.on_event(&"aanwas:all", _on_all)
	ctx.bus.on(&"mob.hit", _on_mob_hit)
	ctx.bus.on(&"mob.died", _on_mob_died)
	ctx.bus.on(&"tower.built", _on_built.bind(Deed.TOWER_BUILT))
	ctx.bus.on(&"structure.built", _on_built.bind(Deed.PIECE_BUILT))
	ctx.bus.on(&"class.changed", _on_class_changed)
	ctx.bus.on(&"treasury.picked", _on_picked)
	ctx.bus.on(&"waves.cleared", _on_cleared)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.net.on_joined(_host_on_joined)
	ctx.net.on_left(_host_on_left)
	ctx.provide(&"progress", self)
	_tell_rules()
	_tell_web()
	_tell_guild()


func _module_start() -> void:
	if ctx.net.is_host():
		_host_arrive()
		for peer_id in ctx.net.ready_peers():
			_host_settle(peer_id)


func _module_teardown() -> void:
	if ctx.net.is_host():
		_host_pack()


# --- service: the player ---------------------------------------------------

func level(peer_id: int) -> int:
	return _core.level(peer_id)


func level_progress(peer_id: int) -> float:
	return _core.progress(peer_id)


func xp_of(peer_id: int) -> float:
	return _core.xp(peer_id)


func points(peer_id: int) -> int:
	return _core.points(peer_id)


func web_nodes(peer_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_tell_web()
	var now: PackedFloat64Array = _core.web(peer_id)
	for knoop in _web_list():
		var at := out.size() * 2
		out.append({
			"id": knoop.id, "label": knoop.label, "description": knoop.description,
			"pos": knoop.position, "links": Array(Array(knoop.links), TYPE_STRING, &"", null),
			"size": knoop.size, "start_for": knoop.start_for,
			"taken": now[at] > 0.0, "available": now[at + 1] > 0.0,
		})
	return out


func web_words() -> Array:
	var out: Array = []
	if web != null:
		for text in web.words:
			out.append([web.words[text], text])
	return out


func request_web_node(id: String) -> void:
	ctx.net.send_to_host(&"aanwas:web", id)


# --- service: the team -----------------------------------------------------

func team_points() -> int:
	return _core.team_points()


func team_nodes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_tell_guild()
	var now: PackedFloat64Array = _core.guild()
	for knoop in _guild_list():
		var at := out.size() * 4
		out.append({
			"id": knoop.id, "label": knoop.label, "description": knoop.description,
			"cost": knoop.cost, "requires": knoop.requires, "requires_any": Array(knoop.requires_any),
			"needs": knoop.needs, "lacks": int(now[at + 3]), "keuze": knoop.keuze, "keten": knoop.keten, "pos": knoop.position,
			"bought": now[at] > 0.0, "available": now[at + 1] > 0.0, "closed": now[at + 2] > 0.0,
			"unlocks": knoop.unlocks, "unlocks_more": Array(knoop.unlocks_more),
		})
	return out


func request_team_node(id: String) -> void:
	ctx.net.send_to_host(&"aanwas:node", id)


## Whether the team may use a tower or piece of this id. One that no node
## unlocks is always unlocked.
func unlocked(id: String) -> bool:
	return _core.unlocked(_words.known(id))


func debug_text() -> String:
	var me := ctx.net.local_id()
	return "progress: level %d (%d xp), %d point(s), team %d point(s), %d node(s)" % [
		level(me), int(xp_of(me)), points(me), team_points(), (_team(_core.team())["bought"] as Array).size(),
	]


# --- input for the core ------------------------------------------------------

func _tell_rules() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))


func _tell_web() -> void:
	var nodes := PackedFloat64Array()
	var links := PackedFloat64Array()
	for knoop in _web_list():
		var number := _words.number(knoop.id)
		nodes.append_array([number, 1.0 if knoop.size == "start" else 0.0, _words.number(knoop.start_for)])
		for other in knoop.links:
			links.append_array([number, _words.number(other)])
	_core.set_web(nodes, links)


func _tell_guild() -> void:
	var nodes := PackedFloat64Array()
	var ways := PackedFloat64Array()
	var unlocks := PackedFloat64Array()
	for knoop in _guild_list():
		var number := _words.number(knoop.id)
		nodes.append_array([number, knoop.cost, _words.number(knoop.keuze), knoop.needs])
		for other in _with(knoop.requires, knoop.requires_any):
			ways.append_array([number, _words.number(other)])
		for thing in _with(knoop.unlocks, knoop.unlocks_more):
			unlocks.append_array([number, _words.number(thing)])
	_core.set_guild(nodes, ways, unlocks)


## A record as a row, and records from a row: [peer, record, gained, pos] of each,
## as "aanwas:player" sends them.
func _row(peer_id: int, record: Dictionary, gained := 0.0) -> PackedFloat64Array:
	var nodes: Array = record.get("nodes", [])
	var row := PackedFloat64Array([peer_id, record.get("xp", 0.0), record.get("spent", 0), gained, 0, 0, 0, 0, nodes.size()])
	for id: Variant in nodes:
		row.append(_words.number(str(id)))
	return row


func _told(rows: PackedFloat64Array) -> Array[Array]:
	var out: Array[Array] = []
	var at := 0
	while at < rows.size():
		var end := at + Head.WIDTH + int(rows[at + Head.MANY])
		var record := {"xp": rows[at + Head.XP], "spent": int(rows[at + Head.SPENT]), "nodes": _ids(rows.slice(at + Head.WIDTH, end))}
		var pos: Variant = Vector3(rows[at + Head.X], rows[at + Head.Y], rows[at + Head.Z]) if rows[at + Head.PLACED] > 0.0 else null
		out.append([int(rows[at + Head.PEER]), record, rows[at + Head.GAINED], pos])
		at = end
	return out


## Everybody's records by peer, as they are kept and sent, and as a row.
func _players(rows: PackedFloat64Array) -> Dictionary:
	var players := {}
	for told in _told(rows):
		players[told[0]] = told[1]
	return players


func _players_row(players: Dictionary) -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	for peer_id: int in players:
		rows.append_array(_row(peer_id, players[peer_id]))
	return rows


## The team, in the same two ways.
func _team(row: PackedFloat64Array) -> Dictionary:
	return {"earned": int(row[0]), "spent": int(row[1]), "bought": _ids(row.slice(2))}


func _team_row(team: Dictionary) -> PackedFloat64Array:
	var row := PackedFloat64Array([team["earned"], team["spent"]])
	for id: Variant in team["bought"]:
		row.append(_words.number(str(id)))
	return row


func _ids(numbers: PackedFloat64Array) -> Array[String]:
	var ids: Array[String] = []
	for number in numbers:
		ids.append(_words.text(int(number)))
	return ids


# --- host: requests --------------------------------------------------------

func _host_on_web(sender: int, data: Variant) -> void:
	_tell_web()
	_host_store(_core.take(sender, _words.known(str(data))))


## Host: the start node follows the peer's class. A peer whose start is not
## their class's (a new class, or none yet) gets every point back and holds
## only the new start. Does nothing when it already matches.
func _host_settle(peer_id: int) -> void:
	_tell_web()
	_host_store(_core.settle(peer_id, _class_of(peer_id), bool(_run().get("active", false))))


## Host: grant what the nodes give and tell everyone the new record, if any.
func _host_store(rows: PackedFloat64Array) -> void:
	for told in _told(rows):
		_grant(told[0], told[1]["nodes"])
		ctx.net.broadcast(&"aanwas:player", told)


func _grant(peer_id: int, nodes: Array) -> void:
	var sum := {}
	for id: String in nodes:
		var knoop := _find_web(id)
		if knoop != null:
			for key: Variant in knoop.mods:
				sum[key] = float(sum.get(key, 0.0)) + float(knoop.mods[key])
	ctx.grant(peer_id, WEB_SOURCE, sum)


func _host_on_node(_sender: int, data: Variant) -> void:
	_tell_guild()
	var bought: PackedFloat64Array = _core.buy(_words.known(str(data)))
	if bought.is_empty():
		return
	_grant_team(_find_node(str(data)), true)
	ctx.net.broadcast(&"aanwas:team", [_team(bought), str(data)])


func _grant_team(knoop: Knoop, on: bool) -> void:
	if knoop != null and not knoop.mods.is_empty():
		ctx.grant(TEAM, StringName("gilde." + knoop.id), knoop.mods.duplicate() if on else {})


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
		_core.arrive(_players_row(packed["players"]), _team_row(packed["team"]))
	else:
		_core.advance(int(run.get("points", 0)), int(run.get("team_points", 0)), PackedFloat64Array(ctx.net.ready_peers()))
	_host_restore()


## Gives everyone what they had on arriving.
func _host_restore() -> void:
	var players := _players(_core.restored(PackedFloat64Array(ctx.net.ready_peers())))
	var team := _team(_core.restored_team())
	for peer_id: int in _players(_core.records(false)):
		if not players.has(peer_id):
			_grant(peer_id, [])
	for peer_id: int in players:
		_grant(peer_id, players[peer_id]["nodes"])
	for knoop in _guild_list():
		_grant_team(knoop, (team["bought"] as Array).has(knoop.id))
	ctx.net.broadcast(&"aanwas:all", {"players": players, "team": team})


## The level is over: what everybody has goes along to the next.
func _host_pack() -> void:
	var run := _run()
	if not bool(run.get("active", false)):
		ctx.session.erase(SESSION_KEY)
		return
	ctx.session[SESSION_KEY] = {
		"run": int(run.get("id", 0)), "players": _players(_core.records(true)), "team": _team(_core.team()),
	}


# --- host: experience ------------------------------------------------------

func _on_mob_hit(data: Dictionary) -> void:
	_earn(Deed.TOWER_HIT if _by_tower(data) else Deed.HIT, data.get("by", 0), data, data.get("amount", 0.0))


func _on_mob_died(data: Dictionary) -> void:
	_earn(Deed.TOWER_KILL if _by_tower(data) else Deed.KILL, data.get("by", 0), data)


func _on_built(data: Dictionary, deed: Deed) -> void:
	_earn(deed, data.get("by", 0), data)


func _on_picked(data: Dictionary) -> void:
	_earn(Deed.COIN, data.get("peer", 0), data, data.get("amount", 0))


func _earn(deed: Deed, peer_id: int, data: Dictionary, amount := 1.0) -> void:
	if ctx.net.is_host():
		var pos: Variant = data.get("pos")
		_core.earn(deed, peer_id, amount, pos is Vector3, pos if pos is Vector3 else Vector3.ZERO)


func _on_class_changed(data: Dictionary) -> void:
	if ctx.net.is_host():
		_host_settle(int(data.get("peer", 0)))


func _on_cleared(data: Dictionary) -> void:
	if ctx.net.is_host():
		var team: PackedFloat64Array = _core.cleared(bool(data.get("flawless", false)), PackedFloat64Array(ctx.net.ready_peers()))
		ctx.net.broadcast(&"aanwas:team", [_team(team), ""])


func _process(delta: float) -> void:
	if ctx == null:
		return
	_tell_rules()
	if ctx.net.is_host():
		for told in _told(_core.step(delta)):
			ctx.net.broadcast(&"aanwas:player", told)


# --- host: joining, leaving, starting over ---------------------------------

func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"aanwas:all", {"players": _players(_core.records(false)), "team": _team(_core.team())})


func _host_on_left(peer_id: int) -> void:
	if _core.left(peer_id):
		_grant(peer_id, [])
		ctx.net.broadcast(&"aanwas:player", [peer_id, {}, 0.0, null])


func _on_reset(_data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	_core.forget_gains()
	if _core.arrived() and bool(_run().get("active", false)):
		_host_restore()
		for peer_id in ctx.net.ready_peers():
			_host_settle(peer_id)
		return
	_tell_web()
	var everyone := _players(_core.records(false)).keys()
	for peer_id in ctx.net.ready_peers():
		if not everyone.has(peer_id):
			everyone.append(peer_id)
	var classes := PackedFloat64Array()
	for peer_id: int in everyone:
		classes.append_array([peer_id, _class_of(peer_id)])
	var players := _players(_core.afresh(classes))
	for peer_id: int in players:
		_grant(peer_id, players[peer_id]["nodes"])
	for id: String in _team(_core.team())["bought"]:
		_grant_team(_find_node(id), false)
	ctx.net.broadcast(&"aanwas:all", {"players": players, "team": NO_TEAM.duplicate(true)})


# --- every peer ------------------------------------------------------------

func _on_player(_sender: int, payload: Variant) -> void:
	var record: Dictionary = payload[1]
	var row := PackedFloat64Array() if record.is_empty() else _row(payload[0], record, payload[2])
	_act(_core.receive(payload[0], row), payload[3])


func _on_team(_sender: int, payload: Variant) -> void:
	_core.receive_team(_team_row(payload[0]))
	var bought: String = payload[1]
	if bought != "":
		var knoop := _find_node(bought)
		ctx.bus.emit(&"progress.unlocked", {"node": bought, "unlocks": knoop.unlocks if knoop != null else ""})
	ctx.bus.emit(&"progress.changed", {"peer": TEAM})


func _on_all(_sender: int, payload: Variant) -> void:
	var all: Dictionary = payload
	_act(_core.receive_all(_players_row(all.get("players", {})), _team_row(all.get("team", NO_TEAM))))


## Tells this peer what changed. `pos`: where experience was earned, or null.
func _act(events: PackedFloat64Array, pos: Variant = null) -> void:
	for at in range(0, events.size(), EVENT_WIDTH):
		var peer_id := int(events[at + 1])
		match int(events[at]) as Event:
			Event.GAINED:
				ctx.bus.emit(&"progress.xp", {"peer": peer_id, "amount": events[at + 2], "pos": pos})
			Event.GREW:
				_show_growth(peer_id)
			Event.LEVEL:
				ctx.bus.emit(&"progress.levelup", {"peer": peer_id, "level": int(events[at + 2])})
			Event.CHANGED:
				ctx.bus.emit(&"progress.changed", {"peer": peer_id})


# --- helpers ---------------------------------------------------------------

## Tells the kolver's figure what its player has taken of the web.
func _show_growth(peer_id: int) -> void:
	var kolvers := ctx.service(&"kolvers")
	if web != null and kolvers != null and kolvers.has_method("set_traits"):
		kolvers.set_traits(peer_id, web.traits_of(_ids(_core.held(peer_id))))


## The core's number for the class of a peer: 0 without one.
func _class_of(peer_id: int) -> int:
	var classes := ctx.service(&"classes")
	return _words.number(str(classes.class_of(peer_id))) if classes != null and classes.has_method("class_of") else 0


func _web_list() -> Array[Webknoop]:
	var out: Array[Webknoop] = []
	if web != null:
		for knoop in web.nodes:
			if knoop != null and knoop.id != "":
				out.append(knoop)
	return out


func _guild_list() -> Array[Knoop]:
	return gildeknopen.filter(func(knoop: Knoop) -> bool: return knoop != null)


func _find_web(id: String) -> Webknoop:
	for knoop in _web_list():
		if knoop.id == id:
			return knoop
	return null


func _find_node(id: String) -> Knoop:
	for knoop in _guild_list():
		if knoop.id == id:
			return knoop
	return null


## `one`, unless it is empty, and `more`; none of them twice.
func _with(one: String, more: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for id in PackedStringArray([one]) + more:
		if id != "" and not out.has(id):
			out.append(id)
	return out


func _by_tower(data: Dictionary) -> bool:
	return str(data.get("source", "")).begins_with("toren")
