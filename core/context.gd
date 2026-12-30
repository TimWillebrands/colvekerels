extends RefCounted
## Everything a module may touch outside its own scene.
## Modules receive one of these; they never reach for globals or each other.

const Net = preload("res://core/net/net.gd")
const Bus = preload("res://core/bus.gd")
const Natuur = preload("res://core/natuur.gd")

var net: Net
var bus: Bus
## What is solid and what moves; core/natuur.gd.
var physics: Natuur
## The chance of the game: every number a rule draws comes from here, and
## nothing else does. What only looks or sounds different draws from Godot's
## own randf(): how much of that there is depends on the machine (a sound that
## still plays, a cloud that is not drawn) and may never change the game.
var chance := RandomNumberGenerator.new()
var args: Dictionary = {}
var headless: bool = false
## The scene file of the ruleset this match was made from.
var ruleset := ""
## What this peer remembers from one match of a session to the next. The same
## Dictionary is handed to every match, and nothing in it crosses the network.
## Put your things under a key with your module's name.
var session: Dictionary = {}

## Set by the entry point; see travel().
var on_travel: Callable
## Set by the entry point; see leave().
var on_leave: Callable

var _services: Dictionary = {}  # StringName -> Object


## Host: end this match and play another ruleset with everyone in the session.
## `next_ruleset` is a name in rulesets/ or the path of a ruleset scene. False,
## and nothing changes, when it is missing or no ruleset, when a journey is
## already under way, and on a client. After true this match is played until
## the next physics tick, and then every module gets its teardown.
func travel(next_ruleset: String) -> bool:
	return on_travel.is_valid() and bool(on_travel.call(next_ruleset))


## This peer leaves the session and goes back to the start menu (a headless
## peer exits). On the host that ends the session for everyone in it. This
## match is played until the next physics tick, and then every module gets
## its teardown.
func leave() -> void:
	if on_leave.is_valid():
		on_leave.call()


## Offer an object under a name. Other modules look it up and duck-type it.
func provide(service_name: StringName, provider: Object) -> void:
	_services[service_name] = provider


func withdraw(service_name: StringName) -> void:
	_services.erase(service_name)


## Returns null when no module provides the service. Callers must cope.
func service(service_name: StringName) -> Object:
	var found: Variant = _services.get(service_name)
	if found == null or not is_instance_valid(found):
		return null
	return found


func service_names() -> Array:
	return _services.keys()


## The nodes of a group in the level, such as every `pad`; none without a level.
func markers(group: StringName) -> Array[Node]:
	var found: Array[Node] = []
	var arena := service(&"arena")
	if arena != null:
		found.assign(arena.markers(group))
	return found


## Where this player's feet are, or null when they have no kolver.
## modules/kolvers/kolvers.gd moves them.
func feet(peer: int) -> Variant:
	var kolvers := service(&"kolvers")
	return kolvers.position_of(peer) if kolvers != null else null


## Everybody who has a kolver, as rows for the core: peer, x, y and z of the feet, and
## then their bonus `key` when you name one.
func everybody(key: StringName = &"") -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	var kolvers := service(&"kolvers")
	if kolvers == null:
		return rows
	for peer: int in kolvers.peer_ids():
		var at: Variant = kolvers.position_of(peer)
		if at is Vector3:
			rows.append_array([peer, at.x, at.y, at.z])
			if key != &"":
				rows.append(bonus(peer, key))
	return rows


## A bonus of a player, or of the team (owner 0), such as `loop.sprong`: 0.0 when
## nobody gave one. modules/waarden/waarden.gd holds them.
func bonus(owner_id: int, key: StringName) -> float:
	var mods := service(&"mods")
	return float(mods.total(owner_id, key)) if mods != null else 0.0


## The bonuses that the core names in `told`, as a row for it. The first _ of a name
## is the dot of its key: `bouw_toren_tempo` is bouw.toren_tempo. With a `prefix` a
## name is what comes after that in the key.
func bonuses(owner_id: int, told: String, prefix := "") -> PackedFloat64Array:
	var row := PackedFloat64Array()
	for named in Kern.names(told):
		row.append(bonus(owner_id, StringName(prefix + named if prefix != "" else ".".join(named.split("_", true, 1)))))
	return row


## Host: `source` gives these bonuses, {key: bonus}, and no longer what it gave
## before. {} ends it.
func grant(owner_id: int, source: StringName, values: Dictionary) -> void:
	var mods := service(&"mods")
	if mods != null:
		mods.set_source(owner_id, source, values)


## What the team has to spend: INF when nothing keeps a purse, and then all is free.
## modules/schatkist/schatkist.gd keeps it.
func coins() -> float:
	var treasury := service(&"treasury")
	return float(treasury.coins()) if treasury != null else INF


## Host: takes `cost` out of the purse. False, and nothing taken, when there is not enough.
func pay(cost: int) -> bool:
	var treasury := service(&"treasury")
	return treasury == null or cost <= 0 or bool(treasury.spend(cost))


## Host: puts `amount` in the purse. `reason` and `at` tell the screens why and where.
func earn(amount: int, reason: StringName, at: Variant = null) -> void:
	var treasury := service(&"treasury")
	if treasury != null and amount > 0:
		treasury.add(amount, reason, at)


## Whether the team may use what has this id, such as a tower. True when no module
## keeps anything locked; modules/aanwas/aanwas.gd does.
func unlocked(id: String) -> bool:
	var progress := service(&"progress")
	return progress == null or bool(progress.unlocked(id))
