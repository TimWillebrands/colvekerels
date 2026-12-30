extends "res://core/module.gd"
## Checks the progression module on its own (offline host). It stands in for
## the spirits, towers, purse and waves by emitting their bus events itself.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/oefenbaan.tscn \
##       --with=ambachten:res://modules/ambachten/ambachten.tscn \
##       --with=aanwas:res://modules/aanwas/aanwas.tscn \
##       --with=test:res://tests/aanwas_module.gd
##
## The web is whole (every node reachable, every key one a module reads, one
## start per class). Experience gives levels and points. The start node of
## the class is held for free; only nodes joined to a held one can be taken,
## each for a point, never another class's start; what they give reaches the
## mods and really makes the kolver faster and jump higher. A class change
## gives every point back and moves the start. Waves give team points, team
## nodes respect cost, order, choices and how many of their ways they need, and
## unlock towers; no node of the guild's tree is out of reach. match.reset puts it
## all back but the class's start.
## Prints AANWAS PASS or AANWAS FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")
const Kern = preload("res://core/kern.gd")

const BASE := Vector3(0.0, 300.0, 0.0)

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": false, "sprint": false}


var _brain := ScriptedBrain.new()
var _me: Kolver
var _failed := false
var _xp_events := 0
var _levelups: Array[int] = []
var _unlocked: Array[String] = []

## Every mod key some module reads. A web node with another key gives nothing.
const KNOWN_KEYS: Array[String] = [
	"slag.schade", "slag.kracht", "slag.opwinden", "slag.vol", "slag.doorslag", "slag.inslag", "slag.zuig", "slag.herstel", "slag.spreiding",
	"bouw.korting", "bouw.tempo", "bouw.toren_schade", "bouw.toren_bereik", "bouw.toren_tempo",
	"bouwsel.korting", "bouwsel.bereik", "tokkel.haak", "tokkel.snelheid", "springplank.kracht",
	"loop.snelheid", "loop.sprong", "loop.raap", "loop.dras", "knal.herladen", "knal.ladingen",
	"bal.vuur", "bal.vorst", "bal.barn", "slag.ketting", "slag.jacht", "slag.drieling", "ziel.voer",
	"loop.luchtsprong", "loop.polsstok", "kunst.balrijden", "kunst.meeslag",
	"boog.uittreding", "boog.schichten", "boog.knal", "boog.tempo", "boog.zweven", "boog.rust",
	"voer.waarde", "voer.ver", "voer.delen", "voer.gloei", "voer.rondje",
	"toren.vang", "toren.lading", "toren.nood", "toren.meesterstuk", "molen.tempo",
]


func _module_setup() -> void:
	ctx.bus.on(&"progress.xp", func(_data: Dictionary) -> void: _xp_events += 1)
	ctx.bus.on(&"progress.levelup", func(data: Dictionary) -> void: _levelups.append(int(data["level"])))
	ctx.bus.on(&"progress.unlocked", func(data: Dictionary) -> void: _unlocked.append(str(data["unlocks"])))


func _module_start() -> void:
	_block(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_run()


func _run() -> void:
	var progress := ctx.service(&"progress")
	var mods := ctx.service(&"mods")
	var kolvers := ctx.service(&"kolvers")
	var classes := ctx.service(&"classes")
	if progress == null or mods == null or kolvers == null or classes == null:
		_finish("a service is missing")
		return
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	var me := ctx.net.local_id()
	await _ticks(2)

	# The web the book is drawn from.
	var web: Array = progress.web_nodes(me)
	_expect("about fifty nodes", web.size() >= 40, web.size())
	for key in ["id", "label", "description", "pos", "links", "size", "start_for", "taken", "available"]:
		_expect("web nodes have %s" % key, (web[0] as Dictionary).has(key), web[0].keys())
	var links := _links(web)
	var by_id := {}
	for node: Dictionary in web:
		by_id[node["id"]] = node
	var odd: Array[String] = []
	for node: Dictionary in web:
		if str(node["description"]).length() < 15 or str(node["label"]) == "":
			odd.append("%s: text" % node["id"])
		for other: String in node["links"]:
			if not by_id.has(other):
				odd.append("%s: link to %s" % [node["id"], other])
		var granted: Dictionary = _web_mods(node["id"])
		if granted.is_empty():
			odd.append("%s: grants nothing" % node["id"])
		for key: String in granted:
			if not KNOWN_KEYS.has(key):
				odd.append("%s: key %s" % [node["id"], key])
	_expect("every node described, linked and granting known keys", odd.is_empty(), odd)
	_expect("the web holds together", _path(links, web[0]["id"], web[-1]["id"], {}).size() > 0 \
			and _spread(links, web[0]["id"]) == web.size(), _spread(links, web[0]["id"]))
	for kind: Dictionary in classes.kinds():
		var starts := web.filter(func(n: Dictionary) -> bool: return n["start_for"] == kind["id"])
		_expect("one start for %s" % kind["id"], starts.size() == 1 and starts[0]["size"] == "start", starts.size())
	var groot := web.filter(func(n: Dictionary) -> bool: return n["size"] == "groot")
	_expect("a few groot nodes", groot.size() >= 3 and groot.size() <= web.size() / 3, groot.size())

	var nodes: Array = progress.team_nodes()
	_expect("a team tree", nodes.size() >= 6, nodes.size())
	for key in ["id", "label", "description", "cost", "requires", "bought", "available", "unlocks"]:
		_expect("nodes have %s" % key, (nodes[0] as Dictionary).has(key), nodes[0].keys())

	# The class's start is held for free.
	_expect("a mepper by default", classes.class_of(me) == "mepper", classes.class_of(me))
	var start := _start(progress, me, "mepper")
	_expect("holds the mepper's start", _held(progress, me) == [start], _held(progress, me))
	_expect("starts at level 1", progress.level(me) == 1, progress.level(me))
	_expect("the start was free: one point", progress.points(me) == 1, progress.points(me))
	_same_mods("start grants its mods", mods.sources(me).get("web", {}), _web_mods(start))

	# Only nodes joined to a held one, a point each.
	var far: String = groot.filter(func(n: Dictionary) -> bool: return _path(links, start, n["id"], {}).size() > 3)[0]["id"]
	_expect("a far node is not available", not _node_in(progress.web_nodes(me), far)["available"], far)
	progress.request_web_node(far)
	await _ticks(2)
	_expect("a far node cannot be taken", _held(progress, me) == [start] and progress.points(me) == 1, _held(progress, me))
	var next: String = links[start][0]
	_expect("a joined node is available", _node_in(progress.web_nodes(me), next)["available"], next)
	progress.request_web_node(next)
	await _ticks(2)
	_expect("a joined node is taken", _held(progress, me).has(next), _held(progress, me))
	_expect("for one point", progress.points(me) == 0, progress.points(me))
	_same_mods("it grants its mods on top", mods.sources(me).get("web", {}), _sum_mods([start, next]))
	var after: String = links[start].filter(func(id: String) -> bool: return id != next)[0]
	progress.request_web_node(after)
	await _ticks(2)
	_expect("no point, no node", not _held(progress, me).has(after), _held(progress, me))
	_expect("nothing available without a point", progress.web_nodes(me).all(func(n: Dictionary) -> bool: return not n["available"]), "")
	progress.request_web_node("nergens")
	await _ticks(2)

	# Experience: 500 damage by a ball is 50 xp, level 2.
	ctx.bus.emit(&"mob.hit", {"id": 1, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 500.0, "by": me, "source": &"bal", "left": 0.0})
	await _seconds(0.5)
	_near("xp from ball damage", progress.xp_of(me), 50.0)
	_expect("level 2", progress.level(me) == 2, progress.level(me))
	_expect("levelup told", _levelups == [2], _levelups)
	_expect("progress.xp told", _xp_events >= 1, _xp_events)
	_expect("a point again", progress.points(me) == 1, progress.points(me))
	ctx.bus.emit(&"mob.died", {"id": 1, "kind": "kaasdief", "pos": Vector3.ZERO, "by": me, "source": &"bal", "reward": 5})
	ctx.bus.emit(&"mob.died", {"id": 2, "kind": "kaasdief", "pos": Vector3.ZERO, "by": me, "source": &"toren.pijltoren", "reward": 5})
	ctx.bus.emit(&"mob.hit", {"id": 3, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 100.0, "by": me, "source": &"toren.pijltoren", "left": 0.0})
	ctx.bus.emit(&"tower.built", {"id": 1, "kind": "pijltoren", "pos": Vector3.ZERO, "by": me})
	ctx.bus.emit(&"structure.built", {"id": 1, "kind": "vlonder", "pos": Vector3.ZERO, "by": me})
	ctx.bus.emit(&"treasury.picked", {"pos": Vector3.ZERO, "amount": 10, "peer": me})
	ctx.bus.emit(&"treasury.picked", {"pos": Vector3.ZERO, "amount": 10, "peer": 0})
	ctx.bus.emit(&"mob.hit", {"id": 4, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 100.0, "by": 0, "source": &"toren.pijltoren", "left": 0.0})
	await _seconds(0.5)
	var aanwas: Node = get_parent().get_node(^"aanwas")
	var built_xp: float = aanwas.get(&"xp_per_tower_built") + aanwas.get(&"xp_per_structure_built")
	_near("xp from kills, towers, pieces and coins", progress.xp_of(me), 50.0 + 3.0 + 1.0 + 4.0 + built_xp + 4.0)

	# A Mepper cannot take another class's start, even when next to it.
	ctx.bus.emit(&"mob.hit", {"id": 5, "kind": "bullebak", "pos": Vector3.ZERO, "amount": 30000.0, "by": me, "source": &"bal", "left": 0.0})
	await _seconds(0.5)
	var bouwkundige_start := _start(progress, me, "bouwkundige")
	var road := _path(links, next, bouwkundige_start, {start: true})
	for id: String in road.slice(1, road.size() - 1):
		progress.request_web_node(id)
		await _ticks(2)
	_expect("walked to the bouwkundige's start", road.size() > 2 and road.slice(0, road.size() - 1).all(func(id: String) -> bool: return _held(progress, me).has(id)), road)
	progress.request_web_node(bouwkundige_start)
	await _ticks(2)
	_expect("never another class's start", not _held(progress, me).has(bouwkundige_start), _held(progress, me))
	var spent_before: int = progress.points(me)

	# A class change gives every point back and moves the start.
	var speed_before := await _run_speed()
	var jump_before := await _jump_height()
	var snelheid_before: float = mods.total(me, &"loop.snelheid")
	var sprong_before: float = mods.total(me, &"loop.sprong")
	var earned: int = spent_before + road.size() - 1
	classes.request_class("bouwkundige")
	await _ticks(2)
	_expect("holds only the bouwkundige's start", _held(progress, me) == [bouwkundige_start], _held(progress, me))
	_expect("every point back", progress.points(me) == earned, "%d, wanted %d" % [progress.points(me), earned])
	_same_mods("only the new start's mods", mods.sources(me).get("web", {}), _web_mods(bouwkundige_start))
	var running := _best_toward(progress, me, links, &"loop.snelheid", &"loop.sprong")
	for id: String in running:
		progress.request_web_node(id)
		await _ticks(2)
	_expect("took the nodes toward speed", running.all(func(id: String) -> bool: return _held(progress, me).has(id)), running)
	var snelheid_after: float = mods.total(me, &"loop.snelheid")
	var sprong_after: float = mods.total(me, &"loop.sprong")
	_expect("the web made it faster", snelheid_after > snelheid_before and sprong_after > sprong_before, "%.2f %.2f" % [snelheid_after, sprong_after])
	var speed_after := await _run_speed()
	var jump_after := await _jump_height()
	_near("runs as fast as the mods say", speed_after / speed_before, (1.0 + snelheid_after) / (1.0 + snelheid_before))
	_expect("jumps as high as the mods say", absf(jump_after / jump_before - (1.0 + sprong_after) / (1.0 + sprong_before)) < 0.08,
			"%.2f m vs %.2f m" % [jump_after, jump_before])

	# The team: one point to begin with, more from waves; nodes in order,
	# within the purse, and one of each choice.
	_expect("one team point to begin with", progress.team_points() == 1, progress.team_points())
	_expect("windmolen locked", not progress.unlocked("windmolen"), progress.unlocked("windmolen"))
	_expect("pijltoren open", progress.unlocked("pijltoren"), progress.unlocked("pijltoren"))
	await _buy(progress, "stormwieken")
	_expect("stormwieken needs the windmolen", not _node(progress, "stormwieken")["bought"], progress.team_points())
	_expect("stormwieken not available", not _node(progress, "stormwieken")["available"], "")
	await _buy(progress, "windmolen")
	_expect("windmolen unlocked", progress.unlocked("windmolen"), progress.team_points())
	_expect("progress.unlocked told", _unlocked == ["windmolen"], _unlocked)
	_expect("the point is spent", progress.team_points() == 0, progress.team_points())
	await _buy(progress, "stormwieken")
	_expect("cannot buy without points", not _node(progress, "stormwieken")["bought"], progress.team_points())
	for number in 9:
		ctx.bus.emit(&"waves.cleared", {"wave": number + 1, "of": 9, "flawless": number == 0})
	await _ticks(2)
	_expect("a point a wave", progress.team_points() == 9, progress.team_points())
	_expect("no spirit shuts out another", _node(progress, "ijspegeltoren")["available"] and _node(progress, "vuurbaak")["available"], "")
	await _buy(progress, "stormwieken")
	_near("windmill push for everyone", mods.total(me, &"toren.windmolen.kracht"), 0.5)
	_near("and on the team", mods.total(0, &"toren.windmolen.kracht"), 0.5)
	_expect("the other upgrade of that tower is closed", _node(progress, "brede_wieken")["closed"], "")
	await _buy(progress, "brede_wieken")
	_expect("and cannot be bought", not _node(progress, "brede_wieken")["bought"] and progress.team_points() == 8, progress.team_points())

	# A fusion wants both its spirits.
	_expect("the blijde lacks one of its two", _node(progress, "blijde")["needs"] == 2 and _node(progress, "blijde")["lacks"] == 1, _node(progress, "blijde"))
	await _buy(progress, "blijde")
	_expect("so it cannot be bought", not progress.unlocked("blijde") and progress.team_points() == 8, progress.team_points())
	await _buy(progress, "weerhaken")
	_expect("with the arrow it opens", _node(progress, "blijde")["available"] and _node(progress, "blijde")["lacks"] == 0, "")
	await _buy(progress, "blijde")
	_expect("blijde for two points", progress.unlocked("blijde") and progress.team_points() == 5, progress.team_points())
	_expect("the heavy guilds are rivals", _node(progress, "donderbus")["closed"], "")
	await _buy(progress, "blijde")
	_expect("cannot buy twice", progress.team_points() == 5, progress.team_points())

	# The guild unlocks building pieces the same way, several at once too.
	_expect("the ways are locked", not progress.unlocked("tokkelbaan") and not progress.unlocked("springplank") and not progress.unlocked("glijbaan"), "")
	_expect("vlonder open", progress.unlocked("vlonder"), "")
	await _buy(progress, "glijbanen")
	_expect("one node opens every slide", progress.unlocked("glijbaan") and progress.unlocked("glijbaan_bocht"), progress.team_points())
	await _buy(progress, "tokkelbaan")
	_expect("beside another way", progress.unlocked("tokkelbaan") and progress.team_points() == 3, progress.team_points())
	await _buy(progress, "boenwas")
	_expect("waaghalzen lacks a second way", _node(progress, "waaghalzen")["lacks"] == 1, "")
	await _buy(progress, "tokkelhaak")
	ctx.bus.emit(&"waves.cleared", {"wave": 1, "of": 9, "flawless": false})
	await _ticks(2)
	await _buy(progress, "waaghalzen")
	_near("who combines two ways jumps in the air", mods.total(me, &"loop.luchtsprong"), 1.0)
	_expect("the whole tree can be drawn: a place for every node",
			_places(progress.team_nodes()) == (progress.team_nodes() as Array).size(), _places(progress.team_nodes()))
	_expect("every node of the tree can be reached", _out_of_reach(aanwas.get(&"gildeknopen")).is_empty(), _out_of_reach(aanwas.get(&"gildeknopen")))
	var greedy: Array = (aanwas.get(&"gildeknopen") as Array).map(func(k: Gildeknoop) -> Gildeknoop: return k.duplicate())
	for knoop: Gildeknoop in greedy:
		if knoop.id == "blijde":
			knoop.needs = 3
	_expect("a node that asks more than its choices leave is found", _out_of_reach(greedy) == ["blijde"], _out_of_reach(greedy))

	# Starting over keeps the class and its start, nothing else.
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)
	_expect("reset level", progress.level(me) == 1 and progress.points(me) == 1, progress.level(me))
	_expect("reset web: the bouwkundige's start only", _held(progress, me) == [bouwkundige_start], _held(progress, me))
	_same_mods("reset mods: the start's", mods.sources(me).get("web", {}), _web_mods(bouwkundige_start))
	_expect("reset team", progress.team_points() == 1 and not progress.unlocked("windmolen"), progress.team_points())
	_near("reset team mods", mods.total(me, &"toren.windmolen.kracht") + mods.total(me, &"tokkel.haak"), 0.0)
	_expect("reset unlocks", not progress.unlocked("tokkelbaan"), "")
	await _run_goes_on(aanwas, progress, me)
	_finish("")


class NepVeldtocht extends RefCounted:
	var going := {"active": true, "id": 7, "points": 5, "team_points": 4}

	func run() -> Dictionary:
		return going


## A run: what everybody learned goes along to the next level, starting a level
## over gives back what they had on arriving, and the hub takes it all.
func _run_goes_on(aanwas: Node, progress: Object, me: int) -> void:
	var campaign := NepVeldtocht.new()
	ctx.provide(&"campaign", campaign)
	aanwas.call(&"_host_arrive")
	aanwas.call(&"_host_settle", me)
	await _ticks(2)
	_expect("a run that starts late gets its advance", progress.points(me) == 6 and progress.team_points() == 5, [progress.points(me), progress.team_points()])
	progress.request_team_node("windmolen")
	var start := _start(progress, me, "bouwkundige")
	var next: String = _links(progress.web_nodes(me))[start][0]
	progress.request_web_node(next)
	await _ticks(2)
	aanwas.call(&"_host_pack")
	aanwas.call(&"_host_arrive")
	aanwas.call(&"_host_settle", me)
	await _ticks(2)
	_expect("the next level takes it up", _held(progress, me).has(next) and progress.points(me) == 5 and progress.unlocked("windmolen"), [_held(progress, me), progress.points(me)])
	progress.request_team_node("stormwieken")
	ctx.bus.emit(&"mob.hit", {"id": 5, "kind": "bullebak", "pos": Vector3.ZERO, "amount": 3000.0, "by": me, "source": &"bal", "left": 0.0})
	await _seconds(0.5)
	_expect("something to lose", progress.points(me) > 5 and _node(progress, "stormwieken")["bought"], progress.points(me))
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)
	_expect("starting over gives back the arrival", _held(progress, me).has(next) and progress.points(me) == 5
			and progress.unlocked("windmolen") and not _node(progress, "stormwieken")["bought"], [_held(progress, me), progress.points(me)])
	campaign.going["active"] = false
	aanwas.call(&"_host_pack")
	_expect("back in the hub nothing is kept", not ctx.session.has("aanwas"), ctx.session.keys())


## How many different places the nodes have.
func _places(nodes: Array) -> int:
	var seen := {}
	for node: Dictionary in nodes:
		seen["%s %s" % [node["keten"], node["pos"]]] = true
	return seen.size()


## id -> every id joined to it, both ways.
func _links(web: Array) -> Dictionary:
	var links := {}
	for node: Dictionary in web:
		if not links.has(node["id"]):
			links[node["id"]] = []
		for other: String in node["links"]:
			links[node["id"]].append(other)
			if not links.has(other):
				links[other] = []
			links[other].append(node["id"])
	return links


## The shortest way from one id to another, both ends included; [] when none.
## `avoid` holds ids the way may not pass through.
func _path(links: Dictionary, from: String, to: String, avoid: Dictionary) -> Array:
	var came := {from: ""}
	var todo := [from]
	while not todo.is_empty():
		var here: String = todo.pop_front()
		if here == to:
			var way := [here]
			while came[way[0]] != "":
				way.push_front(came[way[0]])
			return way
		for other: String in links.get(here, []):
			if not came.has(other) and not avoid.has(other):
				came[other] = here
				todo.append(other)
	return []


func _spread(links: Dictionary, from: String) -> int:
	var seen := {from: true}
	var todo := [from]
	while not todo.is_empty():
		for other: String in links.get(todo.pop_front(), []):
			if not seen.has(other):
				seen[other] = true
				todo.append(other)
	return seen.size()


## The nodes to take, in order, to reach the closest node granting `key`
## (and then one granting `also`).
func _best_toward(progress: Object, me: int, links: Dictionary, key: StringName, also: StringName) -> Array:
	var starts := {}
	for node: Dictionary in progress.web_nodes(me):
		if node["size"] == "start":
			starts[node["id"]] = true
	var way: Array = []
	for wanted: StringName in [key, also]:
		var held := _held(progress, me) + way
		var best: Array = []
		for node: Dictionary in progress.web_nodes(me):
			if held.has(node["id"]) or node["size"] == "start" or not _web_mods(node["id"]).has(String(wanted)):
				continue
			for from: String in held:
				var road := _path(links, from, node["id"], starts)
				if road.size() > 1 and (best.is_empty() or road.size() < best.size()):
					best = road
		way += best.slice(1)
	return way


func _start(progress: Object, me: int, kind: String) -> String:
	for node: Dictionary in progress.web_nodes(me):
		if node["start_for"] == kind:
			return node["id"]
	return ""


func _held(progress: Object, me: int) -> Array:
	return progress.web_nodes(me).filter(func(n: Dictionary) -> bool: return n["taken"]).map(func(n: Dictionary) -> String: return n["id"])


func _node_in(web: Array, id: String) -> Dictionary:
	for node: Dictionary in web:
		if node["id"] == id:
			return node
	return {}


## What a web node grants, read from the module's resource (the service does
## not hand out mods).
func _web_mods(id: String) -> Dictionary:
	var aanwas: Node = get_parent().get_node(^"aanwas")
	for knoop: Resource in aanwas.get(&"web").get(&"nodes"):
		if knoop.get(&"id") == id:
			return knoop.get(&"mods")
	return {}


func _sum_mods(ids: Array) -> Dictionary:
	var sum := {}
	for id: String in ids:
		var granted := _web_mods(id)
		for key: String in granted:
			sum[key] = float(sum.get(key, 0.0)) + float(granted[key])
	return sum


func _same_mods(what: String, found: Dictionary, wanted: Dictionary) -> void:
	var good := found.size() == wanted.size()
	for key: String in wanted:
		good = good and absf(float(found.get(key, -99.0)) - float(wanted[key])) < 0.001
	_expect(what, good, "%s, wanted %s" % [found, wanted])


func _buy(progress: Object, id: String) -> void:
	progress.request_team_node(id)
	await _ticks(2)


## The guild nodes that no team could ever buy, however many points it had: those
## that name a node that is not there, or need more than the choices leave them. The
## core buys, for every way the choices can go, all it can.
func _out_of_reach(tree: Array) -> Array[String]:
	var number := {}
	var choices := {}  # keuze -> the numbers of its nodes
	for knoop: Gildeknoop in tree:
		number[knoop.id] = number.size() + 1
		if knoop.keuze != "":
			choices[knoop.keuze] = choices.get(knoop.keuze, []) + [number[knoop.id]]
	var nodes := PackedFloat64Array()
	var ways := PackedFloat64Array()
	for knoop: Gildeknoop in tree:
		nodes.append_array([number[knoop.id], knoop.cost, choices.keys().find(knoop.keuze) + 1, knoop.needs])
		var named := {}
		for other in PackedStringArray([knoop.requires]) + knoop.requires_any:
			if other != "" and not named.has(other):
				named[other] = true
				ways.append_array([number[knoop.id], number.get(other, 0)])
	var core := Kern.make(&"SlarpGrowth")
	core.set_guild(nodes, ways, PackedFloat64Array())
	var routes: Array = [[]]  # each: the numbers it passes over
	for word: String in choices:
		var longer: Array = []
		for route: Array in routes:
			for kept: int in choices[word]:
				longer.append(route + choices[word].filter(func(n: int) -> bool: return n != kept))
		routes = longer
	var reached := {}
	for route: Array in routes:
		var team := PackedFloat64Array([1000.0, 0.0])
		var before := -1
		while team.size() != before:
			before = team.size()
			for id: int in number.values():
				if not route.has(id):
					core.receive_team(team)
					var bought: PackedFloat64Array = core.buy(id)
					if not bought.is_empty():
						team = bought
						reached[id] = true
	var out: Array[String] = []
	for id: String in number:
		if not reached.has(number[id]):
			out.append(id)
	return out


func _node(progress: Object, id: String) -> Dictionary:
	for node: Dictionary in progress.team_nodes():
		if node["id"] == id:
			return node
	return {}


func _run_speed() -> float:
	await _place()
	_brain.move = Vector2(0, 1)
	await _ticks(90)
	var speed := Vector2(_me.velocity.x, _me.velocity.z).length()
	print("[aanwas] run speed %.2f m/s" % speed)
	return speed


func _jump_height() -> float:
	await _place()
	_brain.jump = true
	await _ticks(1)
	_brain.jump = false
	var peak := 0.0
	for tick in 70:
		await _ticks(1)
		peak = maxf(peak, _me.global_position.y - BASE.y)
	print("[aanwas] jump height %.2f m" % peak)
	return peak


func _place() -> void:
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(0, 0.05, 60)))
	await _ticks(20)


func _block(at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = BASE + at
	body.add_child(collision)
	add_child(body)


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _near(what: String, found: float, wanted: float) -> void:
	_expect(what, absf(found - wanted) < 0.03, "%.3f, wanted %.3f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[aanwas] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(problem: String) -> void:
	if problem != "":
		print("[aanwas] %s" % problem)
		_failed = true
	print("AANWAS FAIL" if _failed else "AANWAS PASS")
	get_tree().quit(1 if _failed else 0)
