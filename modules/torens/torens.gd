extends "res://core/module.gd"
## Towers: built anywhere on open ground, not on a grid. Take up a kind
## (select(), which the build menu calls): a see-through ghost of it follows
## the ground you aim at, with its reach as a ring, green where it may stand
## and red with the reason where not. Aim at a free edge of a deck (or any
## free "rand" socket) and the tower stands flush against it, turned with it.
## Left mouse builds, right mouse leaves. X sells the tower you look at. A new
## tower stands in a scaffold for a few seconds, then works on its own.
##
## The kinds are scenes in `tower_scenes` (pijltoren.tscn, windmolen.tscn,
## ijspegeltoren.tscn), in the order the build menu lists them; each scene
## holds its numbers and the sockets on its sides (toren.gd). The numbers of
## where a tower may stand are the exports below.
##
## The rules are in the core: slarp/torens/ (class SlarpTowers, `_core`). This
## script tells it the numbers of the editor, the bonuses, the spirits and what
## lies where a tower would stand, and does what its events say.
##
## Towers are a host-owned set that every peer and late joiner sees. Only the
## host deals damage. The core of every peer aims the heads from its own view of
## the spirits; the host sends one small event when a tower acts, and every peer
## flies the projectile or blows the gust. The damage lands on the host when its
## own copy arrives.
##
## Towers eat (toren.gd, "Food"). The aanvoer module sees a ball reach one and
## calls feed(); every act costs a shot. Empty means stopped. In a ruleset
## without the service "supply" nobody eats and everything works.
##
## Uses "supply" (only whether it is there), "kolvers" (aim, positions), "arena" (markers pad, bouwverbod),
## "structures" (join, to stand flush against a socket), "mobs"
## (targets, damage, push, slow), "mods" (bonuses), "treasury" (spend, add)
## and "progress" (unlocked). Every one of them may be missing.
##
## Service "towers":
##   kinds() -> Array[Dictionary]  [{id, label, description, category, cost, base_cost, range, unlocked, icon}]
##                                 cost: what the local player pays; range: with their bonuses
##   request_build(kind, pos, yaw)   any peer; the host checks again and builds or denies
##   request_sell(id)                any peer; refunds sell_refund of what was paid. The
##                                 host denies it to who stands further than sell_reach
##   can_place(kind, pos, yaw = 0) -> {ok, reason}   for the local player; reason is Dutch
##   snap(kind, aim) -> {pos, yaw, on_socket, ok, reason}   where a tower would go
##                                 for an aim {origin, dir} (kolvers.local_aim()):
##                                 flush against a free socket near it, or on
##                                 the ground, facing the builder; judged for
##                                 the local player
##   select(kind) / selected()       local build mode; "" leaves it
##   ids() -> Array[int], count() -> int
##   info(id) -> {id, kind, label, pos, by, ready, kills, damage, stof, load, load_max,
##                shots_per_ball, asleep, awake, height, mouth: metres from its middle in
##                which it catches a ball, mouth_top: metres above its foot, role, berth:
##                Transform3D or null (where a plane lies on it, its nose along +Z), relay:
##                {range, seconds, hold, height, haste}}
##   feed(id, stof, balls, by, metres = 0.0, call = &"raak") -> bool   (host) that many
##                balls' worth of food; false when it does not eat that or is full
##   hungry() -> Array[int]        ready towers that are empty now
##   sleep(id, seconds)            (host) it does nothing for so long
##   shots() -> Array[Dictionary]  [{id, kind, pos, mass}]: what is in the air, on any peer
## Bus, every peer: emits "tower.built" {id, kind, pos, by} (scaffold up),
##   "tower.ready" {id, kind, pos, by}, "tower.sold" {id, kind, pos, refund, by},
##   "tower.fired" {id, kind, pos, target}, "tower.fed" {id, kind, stof, by,
##   shots, metres, call, pos}, "tower.hungry" {id, kind, pos, stof} when one
##   runs empty, "tower.slept" {id, kind, pos, seconds} and "tower.shoved" {kind, pos,
##   radius, speed}: it blew or burst there, and kolvers feel it. Local only: "tower.denied"
##   {kind, reason}, "towers.mode" {kind}. Reacts to "match.reset" (the host
##   removes every tower; no refund). Leaves build mode on "structures.mode"
##   with a kind, on "relay.struck" and "relay.caught" it shows the mill, and on
##   "plane.out" and "plane.ready" {tower} whether a plane lies on a sling.
## Mods read per tower, owner = its builder: bouw.korting, bouw.tempo,
##   bouw.toren_schade, bouw.toren_bereik, bouw.toren_tempo, toren.schade/
##   .bereik/.tempo, toren.<kind>.schade/.bereik/.tempo/.kracht, toren.nood and
##   toren.vang; of the team: toren.lading (holds more), toren.rantsoen (more
##   shots from a ball), toren.honger (each act costs more), toren.eed (every
##   shot chills and bursts a little); toren.meesterstuk of a builder counts for
##   the tower they built last; voer.gloei of who fed it. The core names them:
##   `Team`, `Player` and `Kind` in slarp/torens/toren.slarp.
## Net: set "torens"; events torens:build, torens:sell (to the host),
##   torens:denied (to one peer), torens:ready, torens:act, torens:sold
##   torens:fed, torens:hungry, torens:slept (to everyone).
## Keys: X (torens_verkoop), and in build mode left and right mouse
##   (torens_plaats, torens_terug), which it swallows so no stroke or blast
##   goes off. Choosing a kind is the build menu's.

const Aansluiting = preload("res://bouwdoos/aansluiting.gd")
const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Layers = preload("res://core/layers.gd")
const Loper = preload("res://core/loper.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")
const Schim = preload("res://sfeer/schim.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")
const TorenBasis = preload("res://modules/torens/toren.gd")

## The core's events, ten numbers each. The same list, with what the numbers
## are, is at `tell!` in slarp/torens/torens.slarp.
enum Event { LOOK, READY, ACT, HUNGRY, LEFT, GUSTED, FLARED, HURT, CHILLED, PUSHED, BURNED, JUMPED, LANDED }
const EVENT_WIDTH := 10
## Numbers per tower from `_core.view`: id, built, awake, heading, wound up.
const VIEW_WIDTH := 5
## Numbers per shot from `_core.flights`: id, where it is, and the kind of its tower.
const FLIGHT_WIDTH := 5
## Why a tower may not stand somewhere, in the order of the core
## (bouwplaats.slarp).
const REASONS: Array[String] = [
	"", "Nog op slot", "Te weinig duiten", "Te ver weg", "Niet op de weg", "Hier mag niet gebouwd worden",
	"Te dicht bij een andere toren", "Hier is geen grond", "Te steil", "Te oneffen", "Niet op een dak",
	"Daar staat iets in de weg", "Er staat iemand in de weg",
]

## The tower kinds, in the order the build menu lists them. Each is a scene
## whose root extends toren.gd.
@export var tower_scenes: Array[PackedScene] = []
## Shown around a tower while it is being built. Scaled to the tower's size.
@export var scaffold_scene: PackedScene

@export_group("Where a tower may stand")
## How far from the builder a tower may be placed, in metres, seen from above.
@export_range(1.0, 60.0, 0.5) var reach := 14.0
## Extra metres the host allows, because it sees a client's kolver a moment late.
@export_range(0.0, 10.0, 0.1) var reach_slack := 2.0
## Metres between a tower's footprint and the edge of a road.
@export_range(0.0, 5.0, 0.05) var road_margin := 0.3
## Metres between the footprints of two towers.
@export_range(0.0, 5.0, 0.05) var tower_gap := 0.2
## The ground under a tower may be this steep, in degrees, and no steeper.
@export_range(0.0, 45.0, 0.5) var max_slope_deg := 10.0
## The ground under the footprint may differ this much in height, in metres.
@export_range(0.0, 2.0, 0.05) var max_step := 0.35
## Ground higher than this above the road is a roof or a wall top, in metres.
@export_range(0.0, 20.0, 0.1) var max_ground_height := 1.2
## A tower's Vorm is shrunk by this many metres on its sides and top before
## checking that nothing stands where it would, so a deck may lie flush
## against it.
@export_range(0.0, 0.3, 0.005) var overlap_margin := 0.05

@export_group("Selling")
## The share of what was paid that selling gives back.
@export_range(0.0, 1.0, 0.05) var sell_refund := 0.7
## How close a kolver must be to the tower it sells, in metres.
@export_range(1.0, 40.0, 0.5) var sell_reach := 9.0

@export_group("Food")
## A far ball (voer.gloei) makes a tower work this much faster while it glows.
@export_range(0.0, 3.0, 0.05) var glow_haste := 0.5
## It takes a ball when there is room for at least this share of it.
@export_range(0.0, 1.0, 0.05) var room_for := 0.5
## What a new tower holds, against its own `balls_at_start`: 0 is empty, so it
## has to be fed before it does anything. A level that teaches feeding uses it.
@export_range(0.0, 3.0, 0.05) var food_at_start := 1.0

@export_group("Placing feel")
## How quickly the ghost glides to the aimed point (per second). Higher is snappier.
@export_range(1.0, 60.0, 0.5) var ghost_glide := 16.0
## How far the aim looks for ground, in metres.
@export_range(5.0, 200.0, 1.0) var aim_distance := 60.0
@export var ok_color := Color("8fb84a")
@export var bad_color := Color("c8372d")
## The ring around the tower you look at.
@export var select_color := Color("ffb84a")

var _core: RefCounted         # SlarpTowers: what every tower does, and the shots in the air
var _set: ReplicatedSet
var _towers: Dictionary = {}  # id -> TorenBasis
var _protos: Dictionary = {}  # kind id -> TorenBasis, never in the tree
var _scenes: Dictionary = {}  # kind id -> PackedScene
var _bodies: Dictionary = {}  # kind id -> {shape, xf}: the space it takes (_body_of)
var _order: Array[String] = []  # the core knows a kind by its place in it
var _stoffen: Array[String] = [""]  # and what is eaten by its place in this
var _shots: Dictionary = {}  # id of a shot in the air -> how it looks; empty when headless
var _known: Dictionary = {}  # peer -> true: whose bonuses the core has
var _retold := 0

var _selected := ""
var _ghost: TorenBasis
var _ghost_material: StandardMaterial3D
var _ghost_ring: Node3D
var _ghost_label: Label3D
var _ghost_target := Vector3.ZERO
var _ghost_yaw := 0.0
var _ghost_verdict: Dictionary = {}
var _ghost_fresh := true
var _aimed := -1
var _aimed_ring: Node3D
var _aimed_label: Label3D


func _module_setup() -> void:
	_core = Kern.make(&"SlarpTowers")
	if _core == null:
		return
	InputUtil.ensure_key(&"torens_verkoop", KEY_X)
	InputUtil.ensure_mouse(&"torens_plaats", MOUSE_BUTTON_LEFT)
	InputUtil.ensure_mouse(&"torens_terug", MOUSE_BUTTON_RIGHT)
	InputUtil.ensure_pad(&"torens_verkoop", JOY_BUTTON_X)
	InputUtil.ensure_pad(&"torens_plaats", Pad.TRIGGER_RIGHT)
	InputUtil.ensure_pad(&"torens_terug", Pad.TRIGGER_LEFT)
	for scene in tower_scenes:
		if scene == null:
			continue
		var made := scene.instantiate() as TorenBasis
		if made == null:
			push_error("[torens] the root of %s does not extend toren.gd" % scene.resource_path)
			continue
		_protos[made.id] = made
		_scenes[made.id] = scene
		_bodies[made.id] = _body_of(made)
		_order.append(made.id)
	_tell_rules()
	_know(0)
	_set = ctx.net.create_set(&"torens", _on_spawn, _on_despawn, _refresh)
	ctx.net.on_event(&"torens:build", _host_on_build)
	ctx.net.on_event(&"torens:sell", _host_on_sell)
	ctx.net.on_event(&"torens:denied", _on_denied)
	ctx.net.on_event(&"torens:ready", _on_ready)
	ctx.net.on_event(&"torens:act", _on_act)
	ctx.net.on_event(&"torens:sold", _on_sold)
	ctx.net.on_event(&"torens:fed", _on_fed)
	ctx.net.on_event(&"torens:hungry", _on_hungry)
	ctx.net.on_event(&"torens:slept", _on_slept)
	ctx.bus.on(&"relay.struck", func(data: Dictionary) -> void: _on_relay(data, true))
	ctx.bus.on(&"relay.caught", func(data: Dictionary) -> void: _on_relay(data, false))
	ctx.bus.on(&"plane.out", func(data: Dictionary) -> void: _on_plane(data, false))
	ctx.bus.on(&"plane.ready", func(data: Dictionary) -> void: _on_plane(data, true))
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.bus.on(&"mods.changed", func(_data: Dictionary) -> void: _known.clear())
	ctx.bus.on(&"structures.mode", func(data: Dictionary) -> void:
		if str(data.get("kind", "")) != "":
			select(""))
	ctx.provide(&"towers", self)


func _module_teardown() -> void:
	for kind: String in _protos:
		(_protos[kind] as Node).free()
	_protos.clear()


# --- service ---------------------------------------------------------------

func kinds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var me := ctx.net.local_id()
	_know(me)
	for index in _order.size():
		var kind := _order[index]
		var proto: TorenBasis = _protos[kind]
		out.append({
			"id": kind,
			"label": proto.label,
			"description": proto.description,
			"category": proto.category,
			"cost": cost_for(kind, me),
			"base_cost": proto.cost,
			"range": _core.reach_for(proto.attack_range, index, me),
			"unlocked": _unlocked(kind),
			"icon": proto.icon,
		})
	return out


func request_build(kind: String, pos: Vector3, yaw: float) -> void:
	ctx.net.send_to_host(&"torens:build", {"kind": kind, "pos": pos, "yaw": yaw})


func request_sell(id: int) -> void:
	ctx.net.send_to_host(&"torens:sell", {"id": id})


func can_place(kind: String, pos: Vector3, yaw := 0.0) -> Dictionary:
	var verdict := _evaluate(kind, pos, yaw, ctx.net.local_id())
	return {"ok": verdict["ok"], "reason": verdict["reason"]}


func snap(kind: String, aim: Dictionary) -> Dictionary:
	var proto: TorenBasis = _protos.get(kind)
	var feet: Variant = ctx.feet(ctx.net.local_id())
	if proto == null or aim.is_empty() or not (feet is Vector3):
		return {"pos": Vector3.ZERO, "yaw": 0.0, "on_socket": false, "ok": false, "reason": ""}
	var joined := _join(proto, aim)
	var on_socket := not joined.is_empty()
	var point: Vector3
	var yaw := 0.0
	if on_socket:
		var xf: Transform3D = joined["xf"]
		point = xf.origin
		yaw = atan2(xf.basis.z.x, xf.basis.z.z)
	else:
		point = _aimed_ground(aim, feet)
		var toward: Vector3 = (feet as Vector3) - point
		if Vector2(toward.x, toward.z).length_squared() > 0.01:
			yaw = atan2(toward.x, toward.z)
	var verdict := _evaluate(kind, point, yaw, ctx.net.local_id())
	var pos: Vector3 = verdict["pos"] if verdict["ok"] else point
	return {"pos": pos, "yaw": yaw, "on_socket": on_socket, "ok": verdict["ok"], "reason": verdict["reason"]}


func select(kind: String) -> void:
	if kind != "" and not _protos.has(kind):
		return
	if kind != "" and not _unlocked(kind):
		ctx.bus.emit(&"tower.denied", {"kind": kind, "reason": "Nog op slot"})
		kind = ""
	if kind == _selected:
		return
	_selected = kind
	_rebuild_ghost()
	ctx.bus.emit(&"towers.mode", {"kind": _selected})


## What the player may do with the tower they look at, "" for nothing. An
## action between braces is drawn as its key (sfeer/papier/toetsregel.gd).
func hint() -> String:
	if _selected != "" or _aimed < 0 or not _towers.has(_aimed):
		return ""
	return "{torens_verkoop} Verkopen voor %d" % _core.refund(int((_set.items.get(_aimed, {}) as Dictionary).get("paid", 0)))


func selected() -> String:
	return _selected


func ids() -> Array[int]:
	var out: Array[int] = []
	for id: int in _towers:
		out.append(id)
	return out


func count() -> int:
	return _towers.size()


func info(id: int) -> Dictionary:
	var tower: TorenBasis = _towers.get(id)
	if tower == null:
		return {}
	var state := _state(tower)
	return {
		"id": id, "kind": tower.id, "label": tower.label, "pos": tower.global_position, "by": tower.builder,
		"ready": state["ready"] > 0.0, "kills": int(state["kills"]), "damage": state["damage"],
		"stof": tower.stof, "load": state["load"], "load_max": state["load_max"],
		"shots_per_ball": tower.shots_per_ball, "asleep": state["asleep"], "awake": state["awake"] > 0.0,
		"height": tower.height, "mouth": state["mouth"], "mouth_top": state["mouth_top"],
		"role": tower.role, "berth": tower.berth(),
		"relay": {
			"range": tower.relay_range, "seconds": tower.relay_seconds, "hold": tower.hold,
			"height": tower.relay_height, "haste": tower.vein_haste,
		},
	}


func feed(id: int, stof: String, balls: float, by: int, metres := 0.0, call: StringName = &"raak") -> bool:
	var tower: TorenBasis = _towers.get(id)
	if not ctx.net.is_host() or tower == null:
		return false
	_know(by)
	var goes_in: PackedFloat64Array = _core.feed(id, _stof(stof), balls, by, call != &"raak")
	if goes_in.is_empty():
		return false
	ctx.net.broadcast(&"torens:fed", {
		"id": id, "kind": tower.id, "stof": stof, "by": by, "shots": goes_in[0], "load": goes_in[1],
		"metres": metres, "call": String(call), "glow": goes_in[2], "pos": tower.global_position,
	})
	return true


func shots() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var flights: PackedFloat64Array = _core.flights()
	for at in range(0, flights.size(), FLIGHT_WIDTH):
		var kind: String = _order[int(flights[at + 4])]
		found.append({
			"id": int(flights[at]), "kind": kind, "pos": Vector3(flights[at + 1], flights[at + 2], flights[at + 3]),
			"mass": float(_protos[kind].get(&"shot_mass")),
		})
	return found


func hungry() -> Array[int]:
	var out: Array[int] = []
	out.assign(Array(_core.hungry()))
	return out


func sleep(id: int, seconds: float) -> void:
	if ctx.net.is_host() and _core.drowsy(id, seconds):
		var tower: TorenBasis = _towers[id]
		ctx.net.broadcast(&"torens:slept", {"id": id, "kind": tower.id, "pos": tower.global_position, "seconds": seconds})


## What a kind costs this peer, after their discount.
func cost_for(kind: String, peer: int) -> int:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return 0
	_know(peer)
	return _core.price(proto.cost, peer)


## Seconds the scaffold stands for this peer's build of this kind.
func build_seconds_for(kind: String, peer: int) -> float:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return 0.0
	_know(peer)
	return _core.building_seconds(proto.build_seconds, peer)


func debug_text() -> String:
	var mode := " placing %s" % _selected if _selected != "" else ""
	return "towers: %d, shots %d%s" % [_towers.size(), _core.flying(), mode]


# --- input for the core ----------------------------------------------------

func _tell_rules() -> void:
	# Can anybody bring food here? Without that nobody hungers.
	_core.set_rules(ctx.service(&"supply") != null, Kern.row(self, _core.rule_names()))


## Lets a change in the inspector work while the game runs: the numbers of one
## tower a tick, so it can take as many ticks as there are towers.
func _retell() -> void:
	_retold = (_retold + 1) % _towers.size()
	var tower: TorenBasis = _towers.values()[_retold]
	_core.retell(tower.tower_id, _stof(tower.stof), Kern.row(tower, _core.body_names()), _work_of(tower))


## The exports that belong to what this tower does.
func _work_of(tower: TorenBasis) -> PackedFloat64Array:
	if tower.craft() == TorenBasis.Craft.NOTHING:
		return PackedFloat64Array()
	return Kern.row(tower, _core.work_names(tower.craft()))


## The place of something to eat in `_stoffen`. Adds a new one.
func _stof(named: String) -> int:
	if not _stoffen.has(named):
		_stoffen.append(named)
	return _stoffen.find(named)


## Gives the core the bonuses of this player, and those of the team and the
## kinds, unless it has them already.
func _know(peer: int) -> void:
	if _known.is_empty():
		_core.set_team(ctx.bonuses(0, _core.team_names()))
		for index in _order.size():
			_core.set_kind(index, ctx.bonuses(0, _core.kind_names(), "toren.%s." % _order[index]))
	if not _known.has(peer):
		_known[peer] = true
		_core.set_player(peer, ctx.bonuses(peer, _core.player_names()))


## The spirits as they are now: id, middle of the body, metres along the road.
func _spirits() -> PackedFloat64Array:
	var row := PackedFloat64Array()
	var mobs := ctx.service(&"mobs")
	if mobs == null or not mobs.has_method("position_of"):
		return row
	for id: int in mobs.ids():
		var at: Variant = mobs.position_of(id)
		if at != null:
			row.append(id)
			row.append(at.x)
			row.append(at.y)
			row.append(at.z)
			row.append(mobs.progress_of(id))
	return row


## What the core knows of a tower, by its own names.
func _state(tower: TorenBasis) -> Dictionary:
	_know(tower.builder)
	var state := {}
	var row: PackedFloat64Array = _core.state_of(tower.tower_id)
	var names := Kern.names(_core.state_names())
	for index in names.size():
		state[names[index]] = row[index]
	return state


func food_of(id: int) -> float:
	return _core.food_of(id)


func set_food(id: int, shots: float) -> void:
	_core.fed(id, shots, 0.0)


# --- the core's tick, on every peer ------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null or _core == null or (_towers.is_empty() and _core.flying() == 0):
		return
	_tell_rules()
	if not _towers.is_empty():
		_retell()
	for tower: TorenBasis in _towers.values():
		_know(tower.builder)
	var events: PackedFloat64Array = _core.step(delta, ctx.net.is_host(), _spirits())
	while _do(events):
		events = _core.go_on(_spirits())
	if not ctx.headless:
		_draw(delta)


## Does what the core says, in order. True when it waits for a new look at the
## spirits.
func _do(events: PackedFloat64Array) -> bool:
	for at in range(0, events.size(), EVENT_WIDTH):
		var a := int(events[at + 1])
		var b := int(events[at + 2])
		var c := int(events[at + 3])
		var pos := Vector3(events[at + 4], events[at + 5], events[at + 6])
		var x := events[at + 7]
		var y := events[at + 8]
		var z := events[at + 9]
		match int(events[at]):
			Event.LOOK:
				return true
			Event.READY:
				if _set.items.has(a):
					ctx.net.broadcast(&"torens:ready", {"id": a})
			Event.ACT:
				ctx.net.broadcast(&"torens:act", {"t": a, "m": b, "p": pos, "d": x, "k": c, "g": y, "l": z})
			Event.HUNGRY:
				var tower: TorenBasis = _towers.get(a)
				if tower != null:
					ctx.net.broadcast(&"torens:hungry", {
						"id": a, "kind": tower.id, "pos": tower.global_position, "stof": tower.stof,
					})
			Event.LEFT:
				_play(a, pos, 0.0)
				_launch(b, _towers.get(a), Vector3(x, y, z), pos)
			Event.GUSTED:
				_play(a, pos, x)
				if _towers.has(a):
					_shove(_towers[a], pos, x)
			Event.FLARED:
				_play(a, pos, 0.0)
			Event.HURT:
				_hurt(a, b, c, x, int(y), pos if z > 0.0 else null)
			Event.CHILLED:
				_order_mobs(&"slow", [a, x, y])
			Event.PUSHED:
				_order_mobs(&"push", [a, x, b])
			Event.BURNED:
				_order_mobs(&"burn", [a, x, y, b, StringName("toren." + _order[c])])
			Event.JUMPED:
				if _shots.has(a):
					_flash(Vector3(x, y, z), pos, _shots[a]["jump_color"])
			Event.LANDED:
				_end_shot(a, pos)
				var struck: TorenBasis = _protos[_order[b]]
				_shove(struck, pos, float(struck.get(&"splash_radius")))
	return false


## Host: damage from a tower. The core counts what became of it.
func _hurt(spirit: int, by: int, kind: int, amount: float, tower: int, from: Variant) -> void:
	var mobs := ctx.service(&"mobs")
	if mobs == null:
		return
	var before: float = mobs.hp_of(spirit)
	mobs.damage(spirit, amount, by, StringName("toren." + _order[kind]), from)
	_core.dealt(tower, amount, before, mobs.hp_of(spirit))


## Every peer: what bursts or blows here throws who stands there.
func _shove(tower: TorenBasis, pos: Vector3, radius: float) -> void:
	if tower.shove > 0.0 and radius > 0.0:
		ctx.bus.emit(&"tower.shoved", {"kind": tower.id, "pos": pos, "radius": radius, "speed": tower.shove})


func _order_mobs(what: StringName, values: Array) -> void:
	var mobs := ctx.service(&"mobs")
	if mobs != null and mobs.has_method(what):
		mobs.callv(what, values)


## Every peer: a tower does what it does. Says so, for sound and effects.
func _play(id: int, target: Vector3, reach_now: float) -> void:
	var tower: TorenBasis = _towers.get(id)
	if tower != null:
		ctx.bus.emit(&"tower.fired", {"id": id, "kind": tower.id, "pos": tower.global_position, "target": target})
		tower.play_effect(reach_now)


## Shows the towers and the shots in the air as the core has them.
func _draw(delta: float) -> void:
	var rows: PackedFloat64Array = _core.view()
	for at in range(0, rows.size(), VIEW_WIDTH):
		var tower: TorenBasis = _towers.get(int(rows[at]))
		if tower != null:
			tower.draw(rows[at + 1], rows[at + 2] > 0.0, rows[at + 3], rows[at + 4], delta)
	var flights: PackedFloat64Array = _core.flights()
	for at in range(0, flights.size(), FLIGHT_WIDTH):
		var shot: Dictionary = _shots.get(int(flights[at]), {})
		var node: Node3D = shot.get("node")
		if node != null:
			var now := Vector3(flights[at + 1], flights[at + 2], flights[at + 3])
			_face(node, now - node.global_position)
			node.global_position = now


func _unlocked(kind: String) -> bool:
	var proto: TorenBasis = _protos.get(kind)
	return proto != null and (proto.unlocked_from_start or ctx.unlocked(kind))


# --- where a tower may stand -------------------------------------------------

## {ok, reason, pos} for a tower of `kind` at pos, turned `yaw` around Y:
## pos is set on the ground when ok. `late`: the host judges a client's request,
## whose kolver it sees a moment late.
func _evaluate(kind: String, pos: Vector3, yaw: float, peer: int, late := false) -> Dictionary:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return _no("Onbekende toren")
	_tell_rules()
	_know(peer)
	var why: int = _core.spot(Kern.row(_spot(proto, pos, peer, late), _core.spot_names()))
	if why != 0:
		return _no(REASONS[why])
	var ground := _survey(kind, pos, yaw, proto.footprint_radius)
	why = _core.ground(ground)
	if why != 0:
		return _no(REASONS[why])
	return {"ok": true, "reason": "", "pos": Vector3(pos.x, ground[1], pos.z)}


func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "pos": Vector3.ZERO}


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## What the services know of a place, by the names of the core's `Spot`.
func _spot(proto: TorenBasis, pos: Vector3, peer: int, late: bool) -> Dictionary:
	var seen: Variant = ctx.feet(peer)
	var road := INF
	for pad in ctx.markers(&"pad"):
		if pad.has_method("distance_to"):
			road = minf(road, pad.distance_to(pos) - pad.width * 0.5)
	return {
		"x": pos.x, "y": pos.y, "z": pos.z, "radius": proto.footprint_radius,
		"cost": proto.cost, "by": peer, "unlocked": _unlocked(proto.id),
		"coins": ctx.coins(),
		"away": _flat(seen - pos).length() if seen is Vector3 else 0.0, "late": late,
		"road": road, "ban": _ban_edge(pos), "roof": _on_build_roof(pos),
	}


## Metres to the edge of the nearest place where nobody may build.
func _ban_edge(pos: Vector3) -> float:
	var edge := INF
	for verbod in ctx.markers(&"bouwverbod"):
		if verbod is Node3D and "radius" in verbod:
			edge = minf(edge, _flat((verbod as Node3D).global_position - pos).length() - float(verbod.get("radius")))
		elif verbod.has_method("contains") and bool(verbod.contains(pos)):
			edge = -INF
	return edge


## True on a roof, landing or wall top that the level opens for towers: a node
## in group "bouwdak" (bouwdoos/bouwdak.gd) whose covers(pos) says so.
func _on_build_roof(pos: Vector3) -> bool:
	return ctx.markers(&"bouwdak").any(func(roof: Node) -> bool: return roof.covers(pos))


## The height of the road that is nearest, seen from above; 0 without one.
func _road_height(pos: Vector3) -> float:
	var nearest := INF
	var height := 0.0
	for pad in ctx.markers(&"pad"):
		if pad.has_method("nearest_offset") and pad.distance_to(pos) < nearest:
			nearest = pad.distance_to(pos)
			height = pad.point_at(pad.nearest_offset(pos)).y
	return height


## A step aside, too small to see, for a ray that hit a seam in the ground.
const SEAM := Vector3(0.011, 0.0, 0.007)


## The one place where building asks the physics: what lies under a footprint and
## what is in the way there, as a row for `_core.ground`. The core says where to
## feel. For each point: hit, height, how upright, a tower or not (so the second
## number is the height of the middle); then the road's height, a build roof or
## not, something solid and a kolver in the way.
func _survey(kind: String, pos: Vector3, yaw: float, radius: float) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	var points: PackedFloat64Array = _core.feelers(pos, radius)
	for index in range(0, points.size(), 3):
		var at := Vector3(points[index], points[index + 1], points[index + 2])
		var hit := ctx.physics.ray(at + Vector3.UP * 2.5, at + Vector3.DOWN * 6.0)
		if hit.is_empty():
			# A ray exactly along the seam of two triangles can slip through.
			at += SEAM
			hit = ctx.physics.ray(at + Vector3.UP * 2.5, at + Vector3.DOWN * 6.0)
		if hit.is_empty():
			row.append_array([0.0, 0.0, 0.0, 0.0])
			continue
		var tower: bool = hit["collider"].has_meta(&"tower_id")
		row.append_array([1.0, hit["position"].y, hit["normal"].y, float(tower)])
	var middle := Vector3(pos.x, row[1], pos.z)
	row.append(_road_height(pos))
	row.append(float(_on_build_roof(middle)))
	var body: Dictionary = _bodies[kind]
	var solid := false
	var kolver := false
	for found in ctx.physics.overlaps(body["shape"], Transform3D(Basis(Vector3.UP, yaw), middle) * (body["xf"] as Transform3D), Layers.WORLD | Layers.KOLVER):
		if found is Loper:
			kolver = true
		else:
			solid = true
	row.append(float(solid))
	row.append(float(kolver))
	return row


## The space a tower takes, in tower space, for _survey: its Vorm (a box
## or a cylinder) overlap_margin smaller on its sides and top, with its
## bottom 0.25 m up so the ground under it does not count. Without such a
## Vorm, an upright cylinder of footprint_radius and height. {shape, xf}.
func _body_of(proto: TorenBasis) -> Dictionary:
	const LIFT := 0.25
	var margin := overlap_margin
	var vorm := proto.get_node_or_null(^"Vorm") as CollisionShape3D
	var shape: Shape3D = vorm.shape if vorm != null else null
	if shape is BoxShape3D:
		var size := (shape as BoxShape3D).size
		var box := BoxShape3D.new()
		box.size = Vector3(size.x - margin * 2.0, size.y - LIFT - margin, size.z - margin * 2.0).max(Vector3.ONE * 0.05)
		return {"shape": box, "xf": vorm.transform * Transform3D(Basis.IDENTITY, Vector3.UP * (LIFT - margin) * 0.5)}
	if shape is CylinderShape3D:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = maxf((shape as CylinderShape3D).radius - margin, 0.05)
		cylinder.height = maxf((shape as CylinderShape3D).height - LIFT - margin, 0.05)
		return {"shape": cylinder, "xf": vorm.transform * Transform3D(Basis.IDENTITY, Vector3.UP * (LIFT - margin) * 0.5)}
	var stand_in := CylinderShape3D.new()
	stand_in.radius = proto.footprint_radius
	stand_in.height = maxf(proto.height - 0.3, 0.2)
	return {"shape": stand_in, "xf": Transform3D(Basis.IDENTITY, Vector3.UP * (LIFT + stand_in.height * 0.5))}


## Where a tower with `proto`'s sockets joins a free socket near the aim
## ("structures".join), {xf, target}; {} when there is none or no service.
func _join(proto: TorenBasis, aim: Dictionary) -> Dictionary:
	var structures := ctx.service(&"structures")
	if structures == null or not structures.has_method("join"):
		return {}
	return structures.join(proto.sockets(), aim)


# --- host --------------------------------------------------------------------

func _host_on_build(sender: int, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var request: Dictionary = data
	var kind := str(request.get("kind", ""))
	var pos: Variant = request.get("pos")
	if not (pos is Vector3):
		return
	var yaw := float(request.get("yaw", 0.0))
	var verdict := _evaluate(kind, pos, yaw, sender, sender != ctx.net.local_id())
	var cost := cost_for(kind, sender)
	if verdict["ok"] and not ctx.pay(cost):
		verdict = _no("Te weinig duiten")
	if not verdict["ok"]:
		ctx.net.send_to(sender, &"torens:denied", {"kind": kind, "reason": verdict["reason"]})
		return
	var seconds := build_seconds_for(kind, sender)
	_set.spawn({
		"kind": kind, "pos": verdict["pos"], "yaw": yaw,
		"by": sender, "paid": cost, "total": seconds, "left": seconds, "ready": false,
	})


func _host_on_sell(sender: int, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var id := int((data as Dictionary).get("id", -1))
	var tower: TorenBasis = _towers.get(id)
	if tower == null or not _set.items.has(id):
		return
	if not _may_sell(id, sender):
		ctx.net.send_to(sender, &"torens:denied", {"kind": tower.id, "reason": "Te ver weg"})
		return
	var refund: int = _core.refund(int((_set.items[id] as Dictionary).get("paid", 0)))
	ctx.earn(refund, &"toren.verkoop", tower.global_position)
	ctx.net.broadcast(&"torens:sold", {
		"id": id, "kind": tower.id, "pos": tower.global_position, "refund": refund, "by": sender,
	})
	_set.despawn(id)


## Whether this player stands close enough. Nobody is too far when no module knows
## where players are.
func _may_sell(id: int, peer: int) -> bool:
	var feet: Variant = ctx.feet(peer)
	_tell_rules()
	return not (feet is Vector3) or _core.may_sell(id, feet, peer != ctx.net.local_id())


## What a late joiner has to know.
func _refresh(id: int, data: Dictionary) -> Dictionary:
	var current := data.duplicate()
	var tower: TorenBasis = _towers.get(id)
	if tower != null:
		var state := _state(tower)
		current["left"] = state["left"]
		current["ready"] = state["ready"] > 0.0
		current["kills"] = int(state["kills"])
		current["damage"] = state["damage"]
		current["load"] = state["load"]
		current["sleep"] = state["asleep"]
	current["late"] = true
	return current


func _on_reset(_data: Dictionary) -> void:
	_core.forget_shots()
	for shot: int in _shots.keys():
		_free_shot(shot)
	if ctx.net.is_host():
		for id: int in _set.items.keys():
			_set.despawn(id)


# --- every peer --------------------------------------------------------------

func _on_spawn(id: int, data: Dictionary) -> void:
	var kind := str(data.get("kind", ""))
	if not _scenes.has(kind):
		push_error("[torens] unknown tower kind '%s'" % kind)
		return
	var scene: PackedScene = _scene_of(kind)
	var tower := scene.instantiate() as TorenBasis
	tower.setup(self, id, data)
	tower.name = "TorenBasis%d" % id
	var pos: Vector3 = data.get("pos", Vector3.ZERO)
	var yaw := float(data.get("yaw", 0.0))
	tower.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	_tell_rules()
	_core.add(Kern.row(tower.measures().merged({
		"id": id, "kind": _order.find(kind), "by": tower.builder, "x": pos.x, "y": pos.y, "z": pos.z, "yaw": yaw,
		"stof": _stof(tower.stof), "total": data.get("total", tower.build_seconds),
		"left": data.get("left", data.get("total", tower.build_seconds)), "ready": data.get("ready", false),
		"kills": data.get("kills", 0), "damage": data.get("damage", 0.0),
		"load": data.get("load", -1.0), "sleep": data.get("sleep", 0.0),
	}), _core.birth_names()), Kern.row(tower, _core.body_names()), tower.craft(), _work_of(tower))
	add_child(tower)
	_towers[id] = tower
	if not bool(data.get("late", false)):
		ctx.bus.emit(&"tower.built", {"id": id, "kind": kind, "pos": pos, "by": tower.builder})


func _on_despawn(id: int) -> void:
	var tower: TorenBasis = _towers.get(id)
	_towers.erase(id)
	_core.remove(id)
	if tower != null:
		Aansluiting.strip(tower)  # its joins end now, not when the frame does
		tower.queue_free()
	if _aimed == id:
		_aimed = -1


func _on_ready(_sender: int, data: Variant) -> void:
	var id := int((data as Dictionary).get("id", -1))
	var tower: TorenBasis = _towers.get(id)
	if tower == null or not _core.finish(id):
		return
	if _set.items.has(id):
		(_set.items[id] as Dictionary)["ready"] = true
	tower.finish()
	ctx.bus.emit(&"tower.ready", {"id": id, "kind": tower.id, "pos": tower.global_position, "by": tower.builder})


func _on_act(_sender: int, data: Variant) -> void:
	var act: Dictionary = data
	var tower: TorenBasis = _towers.get(int(act.get("t", -1)))
	if tower == null:
		return
	_do(_core.acted(tower.tower_id, int(act.get("m", -1)), act.get("p", tower.global_position), float(act.get("d", 0.0)),
			int(act.get("k", 0)), float(act.get("g", 0.0)), float(act.get("l", 0.0))))
	tower.play_act(float(act.get("d", 0.0)))


func _on_fed(_sender: int, data: Variant) -> void:
	var fed: Dictionary = data
	var tower: TorenBasis = _towers.get(int(fed.get("id", -1)))
	if tower == null:
		return
	_core.fed(tower.tower_id, float(fed.get("load", 0.0)), float(fed.get("glow", 0.0)))
	fed = fed.duplicate()
	fed["call"] = StringName(str(fed.get("call", "raak")))
	ctx.bus.emit(&"tower.fed", fed)


func _on_hungry(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"tower.hungry", data as Dictionary)


func _on_slept(_sender: int, data: Variant) -> void:
	var slept: Dictionary = data
	var tower: TorenBasis = _towers.get(int(slept.get("id", -1)))
	if tower == null:
		return
	_core.slept(tower.tower_id, float(slept.get("seconds", 0.0)))
	ctx.bus.emit(&"tower.slept", slept)


func _on_relay(data: Dictionary, struck: bool) -> void:
	var tower: TorenBasis = _towers.get(int(data.get("id", -1)))
	if tower != null:
		tower.show_relay(data.get("to", tower.global_position), int(data.get("held", 0)), struck)


func _on_plane(data: Dictionary, here: bool) -> void:
	var tower: TorenBasis = _towers.get(int(data.get("tower", -1)))
	if tower != null:
		tower.show_plane(here)


func _on_sold(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"tower.sold", data as Dictionary)


func _on_denied(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"tower.denied", data as Dictionary)


func _scene_of(kind: String) -> PackedScene:
	return _scenes.get(kind)


# --- how shots look ----------------------------------------------------------

## A shot leaves a tower's head. The core flies it; this is its picture.
func _launch(id: int, tower: TorenBasis, from: Vector3, aim: Vector3) -> void:
	if ctx.headless or tower == null:
		return
	var shot := {
		"impact_size": float(tower.get("impact_size")), "impact_color": tower.get("impact_color"),
		"jump_color": tower.get("jump_color"),
	}
	var scene: PackedScene = tower.get("projectile_scene")
	if scene != null:
		var node := scene.instantiate() as Node3D
		add_child(node)
		node.global_position = from
		_face(node, aim - from)
		node.reset_physics_interpolation()
		shot["node"] = node
	_shots[id] = shot


func _end_shot(id: int, at: Vector3) -> void:
	var shot: Dictionary = _shots.get(id, {})
	if float(shot.get("impact_size", 0.0)) > 0.0:
		_puff(at, float(shot["impact_size"]), shot["impact_color"])
	_free_shot(id)


## A crooked line of light that is gone at once.
func _flash(from: Vector3, to: Vector3, color: Color) -> void:
	const PIECES := 7
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(color.r * 2.5, color.g * 2.5, color.b * 2.5, 1.0)
	var way := to - from
	var side := way.cross(Vector3.UP).normalized() if way.cross(Vector3.UP).length() > 0.01 else Vector3.RIGHT
	var up := side.cross(way).normalized()
	var points := PackedVector3Array([from])
	for index in range(1, PIECES):
		var off := (side * randf_range(-1.0, 1.0) + up * randf_range(-1.0, 1.0)) * minf(way.length() * 0.09, 0.6)
		points.append(from + way * float(index) / PIECES + off)
	points.append(to)
	var mesh := ImmediateMesh.new()
	for face: Vector3 in [side, up]:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
		for index in points.size():
			var width := 0.07 * (1.0 - 0.6 * float(index) / PIECES)
			mesh.surface_add_vertex(points[index] + face * width)
			mesh.surface_add_vertex(points[index] - face * width)
		mesh.surface_end()
	var flash := MeshInstance3D.new()
	flash.mesh = mesh
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	flash.top_level = true
	add_child(flash)
	var tween := flash.create_tween()
	tween.tween_property(material, "albedo_color:a", 0.0, 0.22).set_ease(Tween.EASE_IN)
	tween.tween_callback(flash.queue_free)


func _free_shot(id: int) -> void:
	var node: Node3D = (_shots.get(id, {}) as Dictionary).get("node")
	if node != null and is_instance_valid(node):
		node.queue_free()
	_shots.erase(id)


func _face(node: Node3D, direction: Vector3) -> void:
	if direction.length_squared() < 0.000001:
		return
	var up := Vector3.UP if absf(direction.normalized().y) < 0.98 else Vector3.RIGHT
	node.global_basis = Basis.looking_at(direction, up, true)


func _puff(at: Vector3, size: float, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.7)
	var puff := MeshInstance3D.new()
	puff.mesh = mesh
	puff.material_override = material
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(puff)
	puff.global_position = at
	puff.scale = Vector3.ONE * size * 0.3
	var tween := puff.create_tween()
	tween.set_parallel(true)
	tween.tween_property(puff, "scale", Vector3.ONE * size, 0.22).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.3)
	tween.chain().tween_callback(puff.queue_free)


# --- local: build mode, the ghost, selling -----------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if _selected != "":
		if event.is_action_pressed(&"torens_plaats"):
			_place()
			get_viewport().set_input_as_handled()
		elif event.is_action_released(&"torens_plaats"):
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"torens_terug"):
			select("")
			get_viewport().set_input_as_handled()
		elif event.is_action_released(&"torens_terug"):
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"torens_verkoop"):
		if _aimed >= 0:
			request_sell(_aimed)
			get_viewport().set_input_as_handled()


func _place() -> void:
	if _ghost_verdict.is_empty():
		_update_target()
	if not _ghost_verdict.get("ok", false):
		ctx.bus.emit(&"tower.denied", {"kind": _selected, "reason": str(_ghost_verdict.get("reason", "Hier niet"))})
		return
	request_build(_selected, _ghost_verdict["pos"], _ghost_yaw)
	select("")


func _process(delta: float) -> void:
	if ctx == null or ctx.headless:
		return
	if _selected != "" and _ghost != null:
		_update_target()
		var ok: bool = _ghost_verdict.get("ok", false)
		var shown := _ghost_target
		if _ghost_fresh or _ghost.global_position.distance_to(shown) > 8.0:
			_ghost.global_position = shown
			_ghost_fresh = false
		else:
			_ghost.global_position = _ghost.global_position.lerp(shown, 1.0 - exp(-ghost_glide * delta))
		_ghost.rotation.y = lerp_angle(_ghost.rotation.y, _ghost_yaw, 1.0 - exp(-ghost_glide * delta))
		var color := ok_color if ok else bad_color
		_ghost_material.albedo_color = Color(color, Schim.ALPHA)
		var me := ctx.net.local_id()
		_set_ring(_ghost_ring, _proto_range(_selected, me), color)
		_ghost_ring.global_position = _ghost.global_position + Vector3.UP * 0.06
		var proto: TorenBasis = _protos[_selected]
		_ghost_label.global_position = _ghost.global_position + Vector3.UP * (proto.height + 0.9)
		if ok:
			_ghost_label.text = "%s · %d duiten" % [proto.label, cost_for(_selected, me)]
		else:
			_ghost_label.text = str(_ghost_verdict.get("reason", ""))
		_ghost_label.modulate = Color("f4ecd6") if ok else Color("ff9b8a")
		_show_aimed(-1)
	else:
		_show_aimed(_find_aimed())


## Where the ghost goes for the local player's aim (snap()).
func _update_target() -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or _selected == "":
		_ghost_verdict = _no("")
		return
	var found := snap(_selected, kolvers.local_aim())
	_ghost_verdict = {"ok": found["ok"], "reason": found["reason"], "pos": found["pos"]}
	_ghost_target = found["pos"]
	_ghost_yaw = found["yaw"]


## The ground point an aim {origin, dir} meets, within reach of `feet`.
func _aimed_ground(aim: Dictionary, feet: Vector3) -> Vector3:
	var origin: Vector3 = aim["origin"]
	var direction: Vector3 = aim["dir"]
	var hit := ctx.physics.ray(origin, origin + direction * aim_distance)
	var point: Vector3
	if not hit.is_empty():
		point = hit["position"]
	elif direction.y < -0.01:
		point = origin + direction * (origin.y / -direction.y)
	else:
		point = origin + Vector3(direction.x, 0.0, direction.z).normalized() * reach
	var out := Vector3(point.x - feet.x, 0.0, point.z - feet.z)
	var limit := reach - 0.3
	if out.length() > limit:
		out = out.normalized() * limit
		point = Vector3(feet.x + out.x, point.y, feet.z + out.z)
		var ground := ctx.physics.ray(Vector3(point.x, feet.y + 6.0, point.z), Vector3(point.x, feet.y - 20.0, point.z))
		if not ground.is_empty():
			point.y = (ground["position"] as Vector3).y
	return point


func _proto_range(kind: String, peer: int) -> float:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return 0.0
	_know(peer)
	return _core.reach_for(proto.attack_range, _order.find(kind), peer)


func _rebuild_ghost() -> void:
	if ctx.headless:
		return
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if _ghost_ring == null:
		_ghost_ring = _make_ring()
		_ghost_label = Opschrift.floating(self)
		_ghost_material = Schim.material()
	_ghost_verdict = {}
	var showing := _selected != ""
	_ghost_ring.visible = showing
	_ghost_label.visible = showing
	if not showing:
		return
	var scene := _scene_of(_selected)
	_ghost = scene.instantiate() as TorenBasis
	_ghost.make_ghost(_ghost_material)
	_ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ghost.top_level = true
	add_child(_ghost)
	_ghost_fresh = true


## The tower the local player looks at and could sell, or -1.
func _find_aimed() -> int:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or _towers.is_empty():
		return -1
	var aim: Dictionary = kolvers.local_aim()
	var feet: Variant = kolvers.position_of(ctx.net.local_id())
	if aim.is_empty() or not (feet is Vector3):
		return -1
	var origin: Vector3 = aim["origin"]
	var hit := ctx.physics.ray(origin, origin + (aim["dir"] as Vector3) * (sell_reach + 6.0))
	if hit.is_empty():
		return -1
	var found := -1
	var collider: Object = hit["collider"]
	if collider.has_meta(&"tower_id"):
		found = int(collider.get_meta(&"tower_id"))
	elif collider.has_meta(&"structure_id"):
		return -1  # a piece beside the tower: X is for that one
	else:
		var point: Vector3 = hit["position"]
		var best := INF
		for id: int in _towers:
			var tower: TorenBasis = _towers[id]
			var gap := _flat(tower.global_position - point).length()
			if gap < tower.footprint_radius + 1.0 and gap < best:
				best = gap
				found = id
	return found if _towers.has(found) and _may_sell(found, ctx.net.local_id()) else -1


func _show_aimed(id: int) -> void:
	_aimed = id
	if id < 0:
		if _aimed_ring != null:
			_aimed_ring.visible = false
			_aimed_label.visible = false
		return
	if _aimed_ring == null:
		_aimed_ring = _make_ring()
		_aimed_label = Opschrift.floating(self)
	var tower: TorenBasis = _towers[id]
	_aimed_ring.visible = true
	_aimed_label.visible = true
	_set_ring(_aimed_ring, _core.reach_of(id), select_color)
	_aimed_ring.global_position = tower.global_position + Vector3.UP * 0.06
	_aimed_label.global_position = tower.global_position + Vector3.UP * (tower.height + 0.9)
	var known := _state(tower)
	var state := "" if known["ready"] > 0.0 else " (in de steigers)"
	if known["ready"] > 0.0 and known["asleep"] > 0.0:
		state = " (slaapt)"
	var food_line := ""
	if known["empty"] > 0.0:
		food_line = "\nLeeg. Wil %s." % tower.stof
	elif tower.stof != "" and ctx.service(&"supply") != null:
		food_line = "\n%s: %d van %d" % [tower.stof.capitalize(), floori(known["load"]), roundi(known["load_max"])]
	_aimed_label.text = "%s%s%s" % [tower.label, state, food_line]
	_aimed_label.modulate = Color("f4ecd6")


## A ring on the ground with a faint disc inside: a tower's reach.
func _make_ring() -> Node3D:
	var ring := Node3D.new()
	ring.name = "Bereik"
	ring.top_level = true
	ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var edge_material := StandardMaterial3D.new()
	edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var fill_material := edge_material.duplicate() as StandardMaterial3D
	var edge := MeshInstance3D.new()
	edge.name = "Rand"
	var torus := TorusMesh.new()
	torus.rings = 96
	torus.ring_segments = 4
	edge.mesh = torus
	edge.scale = Vector3(1.0, 0.25, 1.0)
	edge.material_override = edge_material
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(edge)
	var fill := MeshInstance3D.new()
	fill.name = "Vlak"
	var disc := CylinderMesh.new()
	disc.height = 0.02
	disc.radial_segments = 64
	disc.rings = 1
	fill.mesh = disc
	fill.material_override = fill_material
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(fill)
	add_child(ring)
	ring.set_meta(&"radius", -1.0)
	return ring


func _set_ring(ring: Node3D, radius: float, color: Color) -> void:
	var edge := ring.get_node(^"Rand") as MeshInstance3D
	var fill := ring.get_node(^"Vlak") as MeshInstance3D
	if not is_equal_approx(float(ring.get_meta(&"radius")), radius):
		ring.set_meta(&"radius", radius)
		var torus := edge.mesh as TorusMesh
		torus.inner_radius = maxf(radius - 0.09, 0.05)
		torus.outer_radius = radius + 0.09
		var disc := fill.mesh as CylinderMesh
		disc.top_radius = radius
		disc.bottom_radius = radius
	(edge.material_override as StandardMaterial3D).albedo_color = Color(color, 0.85)
	(fill.material_override as StandardMaterial3D).albedo_color = Color(color, 0.12)
