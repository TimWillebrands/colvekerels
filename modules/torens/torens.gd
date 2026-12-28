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
## holds its numbers and the sockets on its sides (toren.gd). The rules of
## where a tower may stand are the exports below.
##
## Towers are a host-owned set that every peer and late joiner sees. Only the
## host deals damage. Every peer aims the heads from its own view of the
## spirits; the host sends one small event when a tower acts, and every peer
## flies the projectile or blows the gust. Projectiles are visuals; the damage
## lands on the host when its own copy arrives.
##
## Towers eat (toren.gd, "Food"). The aanvoer module sees a ball reach one and
## calls feed(); every act costs a shot (host_act). Empty means stopped. In a
## ruleset without the service "supply" nobody eats and everything works.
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
##   request_sell(id)                any peer; refunds sell_refund of what was paid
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
##                which it catches a ball, mouth_top: metres above its foot, role, relay:
##                {range, seconds, hold, height, haste}}
##   feed(id, stof, balls, by, metres = 0.0, call = &"raak") -> bool   (host) that many
##                balls' worth of food; false when it does not eat that or is full
##   hungry() -> Array[int]        ready towers that are empty now
##   sleep(id, seconds)            (host) it does nothing for so long
## Bus, every peer: emits "tower.built" {id, kind, pos, by} (scaffold up),
##   "tower.ready" {id, kind, pos, by}, "tower.sold" {id, kind, pos, refund, by},
##   "tower.fired" {id, kind, pos, target}, "tower.fed" {id, kind, stof, by,
##   shots, metres, call, pos}, "tower.hungry" {id, kind, pos, stof} when one
##   runs empty and "tower.slept" {id, kind, pos, seconds}. Local only: "tower.denied"
##   {kind, reason}, "towers.mode" {kind}. Reacts to "match.reset" (the host
##   removes every tower; no refund). Leaves build mode on "structures.mode"
##   with a kind, and on "relay.struck" and "relay.caught" it shows the mill.
## Mods read per tower, owner = its builder: bouw.korting, bouw.tempo,
##   bouw.toren_schade/_bereik/_tempo, toren.schade/.bereik/.tempo,
##   toren.<kind>.schade/.bereik/.tempo/.kracht, toren.nood and toren.vang;
##   of the team: toren.lading (holds more), toren.rantsoen (more shots from a
##   ball), toren.honger (each act costs more); toren.meesterstuk of a builder
##   counts for the tower they built last; voer.gloei of who fed it.
## Net: set "torens"; events torens:build, torens:sell (to the host),
##   torens:denied (to one peer), torens:ready, torens:act, torens:sold
##   torens:fed, torens:hungry, torens:slept (to everyone).
## Keys: X (torens_verkoop), and in build mode left and right mouse
##   (torens_plaats, torens_terug), which it swallows so no stroke or blast
##   goes off. Choosing a kind is the build menu's.

const Aansluiting = preload("res://modules/bouwsels/aansluiting.gd")
const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Layers = preload("res://core/layers.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")
const TorenBasis = preload("res://modules/torens/toren.gd")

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

var _set: ReplicatedSet
var _towers: Dictionary = {}  # id -> TorenBasis
var _protos: Dictionary = {}  # kind id -> TorenBasis, never in the tree
var _scenes: Dictionary = {}  # kind id -> PackedScene
var _bodies: Dictionary = {}  # kind id -> {shape, xf}: the space it takes (_body_of)
var _order: Array[String] = []
var _shots: Array[Dictionary] = []
var _last_built: Dictionary = {}  # peer -> the id of the tower they built last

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
	ctx.bus.on(&"match.reset", _on_reset)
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
	for kind in _order:
		var proto: TorenBasis = _protos[kind]
		out.append({
			"id": kind,
			"label": proto.label,
			"description": proto.description,
			"category": proto.category,
			"cost": cost_for(kind, me),
			"base_cost": proto.cost,
			"range": proto.attack_range * maxf(1.0 + _bonus(me, kind, "bereik"), 0.1),
			"unlocked": _unlocked(kind),
			"icon": proto.icon,
		})
	return out


func request_build(kind: String, pos: Vector3, yaw: float) -> void:
	ctx.net.send_to_host(&"torens:build", {"kind": kind, "pos": pos, "yaw": yaw})


func request_sell(id: int) -> void:
	ctx.net.send_to_host(&"torens:sell", {"id": id})


func can_place(kind: String, pos: Vector3, yaw := 0.0) -> Dictionary:
	var verdict := _evaluate(kind, pos, yaw, ctx.net.local_id(), 0.0)
	return {"ok": verdict["ok"], "reason": verdict["reason"]}


func snap(kind: String, aim: Dictionary) -> Dictionary:
	var proto: TorenBasis = _protos.get(kind)
	var kolvers := ctx.service(&"kolvers")
	var feet: Variant = kolvers.position_of(ctx.net.local_id()) if kolvers != null else null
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
	var verdict := _evaluate(kind, point, yaw, ctx.net.local_id(), 0.0)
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
	return "{torens_verkoop} Verkopen voor %d" % roundi(int((_set.items.get(_aimed, {}) as Dictionary).get("paid", 0)) * sell_refund)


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
	return {
		"id": id, "kind": tower.id, "label": tower.label, "pos": tower.global_position, "by": tower.builder,
		"ready": tower.is_ready, "kills": tower.kills, "damage": tower.damage_done,
		"stof": tower.stof, "load": tower.food, "load_max": tower.load_max(),
		"shots_per_ball": tower.shots_per_ball, "asleep": tower.asleep_left, "awake": tower.awake(),
		"height": tower.height,
		"mouth": tower.footprint_radius + tower.catch_margin * (1.0 + _mod(tower.builder, &"toren.vang")),
		"mouth_top": tower.height + tower.catch_above,
		"role": tower.role,
		"relay": {
			"range": tower.relay_range, "seconds": tower.relay_seconds, "hold": tower.hold,
			"height": tower.relay_height, "haste": tower.vein_haste,
		},
	}


func feed(id: int, stof: String, balls: float, by: int, metres := 0.0, call: StringName = &"raak") -> bool:
	var tower: TorenBasis = _towers.get(id)
	if not ctx.net.is_host() or tower == null or not tower.is_ready or not tower.eats() or tower.stof != stof:
		return false
	var worth := tower.shots_per_ball * maxf(1.0 + team_bonus(&"toren.rantsoen"), 0.1)
	var most := tower.load_max()
	if balls <= 0.0 or tower.food + worth * minf(balls, 1.0) * room_for > most:
		return false
	var shots := minf(worth * balls, most - tower.food)
	var glow := _mod(by, &"voer.gloei") if by > 0 and call != &"raak" else 0.0
	ctx.net.broadcast(&"torens:fed", {
		"id": id, "kind": tower.id, "stof": stof, "by": by, "shots": shots, "load": tower.food + shots,
		"metres": metres, "call": String(call), "glow": glow, "pos": tower.global_position,
	})
	return true


func hungry() -> Array[int]:
	var out: Array[int] = []
	for id: int in _towers:
		var tower: TorenBasis = _towers[id]
		if tower.is_ready and tower.is_empty():
			out.append(id)
	return out


func sleep(id: int, seconds: float) -> void:
	var tower: TorenBasis = _towers.get(id)
	if ctx.net.is_host() and tower != null and tower.is_ready and seconds > tower.asleep_left:
		ctx.net.broadcast(&"torens:slept", {"id": id, "kind": tower.id, "pos": tower.global_position, "seconds": seconds})


## What a kind costs this peer, after their discount.
func cost_for(kind: String, peer: int) -> int:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return 0
	var discount := clampf(_mod(peer, &"bouw.korting"), 0.0, 0.9)
	return maxi(roundi(proto.cost * (1.0 - discount)), 0)


## Seconds the scaffold stands for this peer's build of this kind.
func build_seconds_for(kind: String, peer: int) -> float:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return 0.0
	return proto.build_seconds / maxf(1.0 + _mod(peer, &"bouw.tempo"), 0.1)


func debug_text() -> String:
	var mode := " placing %s" % _selected if _selected != "" else ""
	return "towers: %d, shots %d%s" % [_towers.size(), _shots.size(), mode]


# --- numbers for towers ----------------------------------------------------

## A tower's number with its bonuses: base * (1 + builder's bouw.toren_<key>
## + team's toren.<key> + toren.<kind>.<key>).
func boosted(tower: TorenBasis, key: String, base: float) -> float:
	var bonus := _bonus(tower.builder, tower.id, key)
	if key == "schade" and int(_last_built.get(tower.builder, -1)) == tower.tower_id:
		bonus += _mod(tower.builder, &"toren.meesterstuk")
	var out := base * maxf(1.0 + bonus, 0.1)
	return out * tower.pace() if key == "tempo" else out


## A bonus of the whole team, whoever built the tower.
func team_bonus(key: StringName) -> float:
	return _mod(0, key)


func owner_bonus(owner_id: int, key: StringName) -> float:
	return _mod(owner_id, key)


## Can anybody bring food here? Without that nobody hungers.
func has_supply() -> bool:
	return ctx.service(&"supply") != null


## The kind's own bonus, such as toren.windmolen.kracht.
func kind_bonus(tower: TorenBasis, key: String) -> float:
	return _mod(0, StringName("toren.%s.%s" % [tower.id, key]))


func mobs_service() -> Object:
	var found := ctx.service(&"mobs")
	if found == null or not found.has_method("position_of"):
		return null
	return found


func _bonus(builder: int, kind: String, key: String) -> float:
	return _mod(builder, StringName("bouw.toren_" + key)) \
		+ _mod(0, StringName("toren." + key)) \
		+ _mod(0, StringName("toren.%s.%s" % [kind, key]))


func _mod(owner_id: int, key: StringName) -> float:
	var mods := ctx.service(&"mods")
	if mods == null or not mods.has_method("total"):
		return 0.0
	return float(mods.total(owner_id, key))


func _unlocked(kind: String) -> bool:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return false
	if proto.unlocked_from_start:
		return true
	var progress := ctx.service(&"progress")
	if progress == null or not progress.has_method("unlocked"):
		return true
	return bool(progress.unlocked(kind))


# --- where a tower may stand -------------------------------------------------

## {ok, reason, pos} for a tower of `kind` at pos, turned `yaw` around Y:
## pos is set on the ground when ok. `slack` widens the reach.
func _evaluate(kind: String, pos: Vector3, yaw: float, peer: int, slack: float) -> Dictionary:
	var proto: TorenBasis = _protos.get(kind)
	if proto == null:
		return _no("Onbekende toren")
	if not _unlocked(kind):
		return _no("Nog op slot")
	var treasury := ctx.service(&"treasury")
	if treasury != null and treasury.has_method("coins") and int(treasury.coins()) < cost_for(kind, peer):
		return _no("Te weinig duiten")
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		var seen: Variant = kolvers.position_of(peer)
		if seen is Vector3 and _flat(seen - pos).length() > reach + slack:
			return _no("Te ver weg")
	var radius: float = proto.footprint_radius
	var arena := ctx.service(&"arena")
	var pads: Array = arena.markers(&"pad") if arena != null else []
	var on_roof := _on_build_roof(pos)
	for pad: Node in pads:
		if not on_roof and pad.has_method("covers") and pad.covers(pos, radius + road_margin):
			return _no("Niet op de weg")
	if arena != null:
		for verbod: Node in arena.markers(&"bouwverbod"):
			if _inside_verbod(verbod, pos, radius):
				return _no("Hier mag niet gebouwd worden")
	for id: int in _towers:
		var other: TorenBasis = _towers[id]
		if _flat(other.global_position - pos).length() < radius + other.footprint_radius + tower_gap:
			return _no("Te dicht bij een andere toren")
	var ground := _ground(pos, radius, pads)
	if not ground["ok"]:
		return ground
	var at: Vector3 = ground["pos"]
	var blocked := _blocked(kind, Transform3D(Basis(Vector3.UP, yaw), at))
	if blocked != "":
		return _no(blocked)
	return {"ok": true, "reason": "", "pos": at}


func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "pos": Vector3.ZERO}


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _inside_verbod(verbod: Node, pos: Vector3, radius: float) -> bool:
	if verbod is Node3D and "radius" in verbod:
		var middle := (verbod as Node3D).global_position
		return _flat(middle - pos).length() <= float(verbod.get("radius")) + radius
	return verbod.has_method("contains") and bool(verbod.contains(pos))


## True on a roof, landing or wall top that the level opens for towers: a node
## in group "bouwdak" (bouwdoos/bouwdak.gd) whose covers(pos) says so.
func _on_build_roof(pos: Vector3) -> bool:
	var arena := ctx.service(&"arena")
	if arena == null:
		return false
	return arena.markers(&"bouwdak").any(func(roof: Node) -> bool: return roof.covers(pos))


## A step aside, too small to see, for a ray that hit a seam in the ground.
const SEAM := Vector3(0.011, 0.0, 0.007)


## Looks straight down at the middle and four points of the footprint.
func _ground(pos: Vector3, radius: float, pads: Array) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var lowest := INF
	var highest := -INF
	var middle_y := 0.0
	var min_up := cos(deg_to_rad(max_slope_deg))
	var points: Array[Vector3] = [Vector3.ZERO]
	for index in 4:
		var angle := TAU * index / 4.0 + PI / 4.0
		points.append(Vector3(sin(angle), 0.0, cos(angle)) * radius * 0.85)
	for index in points.size():
		var at := pos + points[index]
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 6.0, Layers.WORLD)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			# A ray exactly along the seam of two triangles can slip through.
			query.from += SEAM
			query.to += SEAM
			hit = space.intersect_ray(query)
		if hit.is_empty():
			return _no("Hier is geen grond")
		var collider: Object = hit["collider"]
		if collider != null and collider.has_meta(&"tower_id"):
			return _no("Te dicht bij een andere toren")
		var normal: Vector3 = hit["normal"]
		if normal.y < min_up:
			return _no("Te steil")
		var y: float = (hit["position"] as Vector3).y
		lowest = minf(lowest, y)
		highest = maxf(highest, y)
		if index == 0:
			middle_y = y
	if highest - lowest > max_step:
		return _no("Te oneffen")
	var reference := 0.0
	if not pads.is_empty() and pads[0].has_method("nearest_offset"):
		reference = (pads[0].point_at(pads[0].nearest_offset(pos)) as Vector3).y
	if middle_y - reference > max_ground_height and not _on_build_roof(Vector3(pos.x, middle_y, pos.z)):
		return _no("Niet op een dak")
	return {"ok": true, "reason": "", "pos": Vector3(pos.x, middle_y, pos.z)}


## A Dutch reason when level geometry, a piece or a kolver stands where a
## tower of `kind` at xf would.
func _blocked(kind: String, xf: Transform3D) -> String:
	var body: Dictionary = _bodies[kind]
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body["shape"]
	query.transform = xf * (body["xf"] as Transform3D)
	query.collision_mask = Layers.WORLD | Layers.KOLVER
	var hits := get_world_3d().direct_space_state.intersect_shape(query, 8)
	var reason := ""
	for hit in hits:
		var collider: Object = hit["collider"]
		if collider is CollisionObject3D and ((collider as CollisionObject3D).collision_layer & Layers.KOLVER) != 0:
			reason = "Er staat iemand in de weg"
		else:
			return "Daar staat iets in de weg"
	return reason


## The space a tower takes, in tower space, for _blocked: its Vorm (a box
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
	var slack := reach_slack if sender != ctx.net.local_id() else 0.0
	var yaw := float(request.get("yaw", 0.0))
	var verdict := _evaluate(kind, pos, yaw, sender, slack)
	var cost := cost_for(kind, sender)
	if verdict["ok"]:
		var treasury := ctx.service(&"treasury")
		if treasury != null and treasury.has_method("spend") and cost > 0 and not bool(treasury.spend(cost)):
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
	var paid := int((_set.items[id] as Dictionary).get("paid", 0))
	var refund := roundi(paid * sell_refund)
	var treasury := ctx.service(&"treasury")
	if treasury != null and treasury.has_method("add") and refund > 0:
		treasury.add(refund, &"toren.verkoop", tower.global_position)
	ctx.net.broadcast(&"torens:sold", {
		"id": id, "kind": tower.id, "pos": tower.global_position, "refund": refund, "by": sender,
	})
	_set.despawn(id)


## Host: a tower's scaffold time is over.
func host_tower_built(tower: TorenBasis) -> void:
	if _set.items.has(tower.tower_id):
		ctx.net.broadcast(&"torens:ready", {"id": tower.tower_id})


## Host: a tower decided to act on a spirit (or -1 for no single one).
## Every peer plays it; the effect comes after `delay` seconds.
func host_act(tower: TorenBasis, target: int, delay: float) -> void:
	var seen := tower.global_position
	var service := mobs_service()
	if target >= 0 and service != null:
		var found: Variant = service.position_of(target)
		if found is Vector3:
			seen = found
	var fed := tower.eats() and not tower.is_empty()
	if fed:
		tower.food = maxf(tower.food - maxf(1.0 + team_bonus(&"toren.honger"), 0.1), 0.0)
	ctx.net.broadcast(&"torens:act", {
		"t": tower.tower_id, "m": target, "p": seen, "d": delay,
		"k": tower.kills, "g": tower.damage_done, "l": tower.food,
	})
	if fed and tower.is_empty():
		ctx.net.broadcast(&"torens:hungry", {
			"id": tower.tower_id, "kind": tower.id, "pos": tower.global_position, "stof": tower.stof,
		})


## Host: damage from a tower, counted for info().
func host_damage(tower: TorenBasis, target: int, amount: float) -> void:
	_deal(tower.tower_id, tower.id, tower.builder, target, amount)


## Where a shield sees the shot of this tower come from: its muzzle; null for
## what drops from above or jumps over.
func _hit_from(tower_id: int) -> Variant:
	var tower: TorenBasis = _towers.get(tower_id)
	if tower == null:
		return null
	var arc: Variant = tower.get("arc_height")
	var jumps: Variant = tower.get("jumps")
	if (arc != null and float(arc) >= 4.0) or (jumps != null and int(jumps) > 0):
		return null
	return tower.global_position + Vector3.UP * tower.height


func _deal(tower_id: int, kind: String, by: int, target: int, amount: float) -> void:
	var service := mobs_service()
	if service == null or not service.has_method("damage") or amount <= 0.0:
		return
	var before := float(service.hp_of(target)) if service.has_method("hp_of") else 0.0
	if before <= 0.0 and service.has_method("hp_of"):
		return
	service.damage(target, amount, by, StringName("toren." + kind), _hit_from(tower_id))
	var after := float(service.hp_of(target)) if service.has_method("hp_of") else before
	var tower: TorenBasis = _towers.get(tower_id)
	if tower != null:
		tower.damage_done += minf(amount, before) if before > 0.0 else amount
		if before > 0.0 and after <= 0.0:
			tower.kills += 1


func _refresh(id: int, data: Dictionary) -> Dictionary:
	var current := data.duplicate()
	var tower: TorenBasis = _towers.get(id)
	if tower != null:
		current["left"] = tower.build_left
		current["ready"] = tower.is_ready
		current["kills"] = tower.kills
		current["damage"] = tower.damage_done
		current["load"] = tower.food
		current["sleep"] = tower.asleep_left
	current["late"] = true
	return current


func _on_reset(_data: Dictionary) -> void:
	for shot in _shots:
		_free_shot_node(shot)
	_shots.clear()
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
	tower.transform = Transform3D(Basis(Vector3.UP, float(data.get("yaw", 0.0))), pos)
	add_child(tower)
	_towers[id] = tower
	_last_built[tower.builder] = id
	if tower.is_ready:
		tower.finish()
	if not bool(data.get("late", false)):
		ctx.bus.emit(&"tower.built", {"id": id, "kind": kind, "pos": pos, "by": tower.builder})


func _on_despawn(id: int) -> void:
	var tower: TorenBasis = _towers.get(id)
	_towers.erase(id)
	if tower != null:
		Aansluiting.strip(tower)  # its joins end now, not when the frame does
		tower.queue_free()
	if _aimed == id:
		_aimed = -1


func _on_ready(_sender: int, data: Variant) -> void:
	var id := int((data as Dictionary).get("id", -1))
	var tower: TorenBasis = _towers.get(id)
	if tower == null or tower.is_ready:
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
	if not ctx.net.is_host():
		tower.kills = int(act.get("k", tower.kills))
		tower.damage_done = float(act.get("g", tower.damage_done))
		tower.food = float(act.get("l", tower.food))
	tower.play_act(int(act.get("m", -1)), act.get("p", tower.global_position), float(act.get("d", 0.0)))


func _on_fed(_sender: int, data: Variant) -> void:
	var fed: Dictionary = data
	var tower: TorenBasis = _towers.get(int(fed.get("id", -1)))
	if tower == null:
		return
	tower.food = float(fed.get("load", tower.food))
	tower.glow_left = maxf(tower.glow_left, float(fed.get("glow", 0.0)))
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
	tower.asleep_left = maxf(tower.asleep_left, float(slept.get("seconds", 0.0)))
	ctx.bus.emit(&"tower.slept", slept)


func _on_relay(data: Dictionary, struck: bool) -> void:
	var tower: TorenBasis = _towers.get(int(data.get("id", -1)))
	if tower != null:
		tower.show_relay(data.get("to", tower.global_position), int(data.get("held", 0)), struck)


func _on_sold(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"tower.sold", data as Dictionary)


func _on_denied(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"tower.denied", data as Dictionary)


func _scene_of(kind: String) -> PackedScene:
	return _scenes.get(kind)


## Every peer: say a tower fired, for sound and effects.
func announce_fired(tower: TorenBasis, target: Vector3) -> void:
	ctx.bus.emit(&"tower.fired", {"id": tower.tower_id, "kind": tower.id, "pos": tower.global_position, "target": target})


# --- projectiles -------------------------------------------------------------

## Every peer: a shot leaves a tower's head. It homes on the spirit and lands
## after the time a straight flight would take. On the host it then hurts.
func launch_shot(tower: TorenBasis, target: int, from: Vector3, fallback: Vector3) -> void:
	var service := mobs_service()
	var aim := fallback
	if service != null and target >= 0:
		var found: Variant = service.position_of(target)
		if found is Vector3:
			aim = found
	announce_fired(tower, aim)
	var speed: float = tower.get("projectile_speed") if "projectile_speed" in tower else 40.0
	var shot := {
		"tower": tower.tower_id, "kind": tower.id, "by": tower.builder,
		"target": target, "from": from, "aim": aim, "t": 0.0,
		"total": maxf(from.distance_to(aim) / maxf(speed, 1.0), 0.05),
		"arc": float(tower.get("arc_height")) if "arc_height" in tower else 0.0,
	}
	if ctx.net.is_host() and tower.has_method("shot_numbers"):
		shot["numbers"] = tower.shot_numbers()
	if int(tower.get("jumps") if "jumps" in tower else 0) > 0:
		shot["jump"] = tower.jump_numbers()
	if not ctx.headless:
		shot["impact_size"] = float(tower.get("impact_size")) if "impact_size" in tower else 0.0
		shot["impact_color"] = tower.get("impact_color") if "impact_color" in tower else Color.WHITE
		var scene: PackedScene = tower.get("projectile_scene") if "projectile_scene" in tower else null
		if scene != null:
			var node := scene.instantiate() as Node3D
			add_child(node)
			node.global_position = from
			_face(node, aim - from)
			node.reset_physics_interpolation()
			shot["node"] = node
	_shots.append(shot)


func _physics_process(delta: float) -> void:
	if ctx == null or _shots.is_empty():
		return
	var service := mobs_service()
	var index := 0
	while index < _shots.size():
		var shot := _shots[index]
		var target: int = shot["target"]
		if service != null and target >= 0:
			var found: Variant = service.position_of(target)
			if found is Vector3:
				shot["aim"] = found
		shot["t"] = float(shot["t"]) + delta
		var part := clampf(float(shot["t"]) / float(shot["total"]), 0.0, 1.0)
		var from: Vector3 = shot["from"]
		var aim: Vector3 = shot["aim"]
		var at := from.lerp(aim, part) + Vector3.UP * float(shot["arc"]) * 4.0 * part * (1.0 - part)
		var node: Node3D = shot.get("node")
		if node != null:
			_face(node, at - node.global_position)
			node.global_position = at
		if part >= 1.0:
			_land(shot)
			_shots.remove_at(index)
		else:
			index += 1


func _land(shot: Dictionary) -> void:
	if ctx.net.is_host() and shot.has("numbers") and int(shot["target"]) >= 0:
		var numbers: Dictionary = shot["numbers"]
		var target: int = shot["target"]
		_deal(int(shot["tower"]), str(shot["kind"]), int(shot["by"]), target, float(numbers["damage"]))
		var factor := float(numbers.get("chill", 1.0))
		var service := mobs_service()
		if factor < 1.0 and service != null and service.has_method("slow"):
			service.slow(target, factor, float(numbers.get("chill_seconds", 0.0)))
		# A shot that bursts also hurts whoever stands beside where it lands,
		# even when the spirit it was meant for is gone by then.
		var splash := float(numbers.get("splash", 0.0))
		if splash > 0.0 and service != null and service.has_method("in_range"):
			var share := float(numbers["damage"]) * float(numbers.get("splash_share", 0.0))
			for other: int in service.in_range(shot["aim"], splash):
				if other != target:
					_deal(int(shot["tower"]), str(shot["kind"]), int(shot["by"]), other, share)
	if shot.has("jump"):
		_jump(shot)
	_free_shot_node(shot)
	if not ctx.headless and float(shot.get("impact_size", 0.0)) > 0.0:
		_puff(shot["aim"], float(shot["impact_size"]), shot["impact_color"])


## Lightning: from the spirit that was hit to the nearest one that was not yet,
## and on. Every peer looks for itself and draws it; the host's hurts.
func _jump(shot: Dictionary) -> void:
	var service := mobs_service()
	if service == null or not service.has_method("in_range"):
		return
	var jump: Dictionary = shot["jump"]
	var numbers: Dictionary = shot.get("numbers", {})
	var amount := float(numbers.get("damage", 0.0))
	var had: Dictionary = {int(shot["target"]): true}
	var at: Vector3 = shot["aim"]
	if not ctx.headless:
		_flash(shot["from"], at, jump["color"])
	for step in int(jump["jumps"]):
		var next := -1
		var next_at := Vector3.ZERO
		var nearest := INF
		for id: int in service.in_range(at, float(jump["range"])):
			var seen: Variant = service.position_of(id)
			if had.has(id) or not (seen is Vector3):
				continue
			var way := at.distance_to(seen)
			if way < nearest:
				nearest = way
				next = id
				next_at = seen
		if next < 0:
			return
		had[next] = true
		amount *= float(jump["share"])
		if ctx.net.is_host():
			_deal(int(shot["tower"]), str(shot["kind"]), int(shot["by"]), next, amount)
		if not ctx.headless:
			_flash(at, next_at, jump["color"])
		at = next_at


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


func _free_shot_node(shot: Dictionary) -> void:
	var node: Node3D = shot.get("node")
	if node != null and is_instance_valid(node):
		node.queue_free()
	shot.erase("node")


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
		_ghost_material.albedo_color = Color(color, 0.5)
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
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * aim_distance, Layers.WORLD)
	var hit := space.intersect_ray(query)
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
		var down := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, feet.y + 6.0, point.z), Vector3(point.x, feet.y - 20.0, point.z), Layers.WORLD)
		var ground := space.intersect_ray(down)
		if not ground.is_empty():
			point.y = (ground["position"] as Vector3).y
	return point


func _proto_range(kind: String, peer: int) -> float:
	var proto: TorenBasis = _protos.get(kind)
	return proto.attack_range * maxf(1.0 + _bonus(peer, kind, "bereik"), 0.1) if proto != null else 0.0


func _rebuild_ghost() -> void:
	if ctx.headless:
		return
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if _ghost_ring == null:
		_ghost_ring = _make_ring()
		_ghost_label = _make_label()
		_ghost_material = StandardMaterial3D.new()
		_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		_ghost_material.roughness = 1.0
		_ghost_material.emission_enabled = false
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
	var query := PhysicsRayQueryParameters3D.create(origin, origin + (aim["dir"] as Vector3) * (sell_reach + 6.0), Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return -1
	var found := -1
	var collider: Object = hit["collider"]
	if collider != null and collider.has_meta(&"tower_id"):
		found = int(collider.get_meta(&"tower_id"))
	elif collider != null and collider.has_meta(&"structure_id"):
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
	if found < 0 or not _towers.has(found):
		return -1
	var tower: TorenBasis = _towers[found]
	if _flat(tower.global_position - (feet as Vector3)).length() > sell_reach:
		return -1
	return found


func _show_aimed(id: int) -> void:
	_aimed = id
	if id < 0:
		if _aimed_ring != null:
			_aimed_ring.visible = false
			_aimed_label.visible = false
		return
	if _aimed_ring == null:
		_aimed_ring = _make_ring()
		_aimed_label = _make_label()
	var tower: TorenBasis = _towers[id]
	_aimed_ring.visible = true
	_aimed_label.visible = true
	_set_ring(_aimed_ring, tower.reach(), select_color)
	_aimed_ring.global_position = tower.global_position + Vector3.UP * 0.06
	_aimed_label.global_position = tower.global_position + Vector3.UP * (tower.height + 0.9)
	var state := "" if tower.is_ready else " (in de steigers)"
	if tower.is_ready and tower.asleep_left > 0.0:
		state = " (slaapt)"
	var food := ""
	if tower.eats():
		food = "\n%s: %d van %d" % [tower.stof.capitalize(), floori(tower.food), roundi(tower.load_max())]
		if tower.is_empty():
			food = "\nLeeg. Wil %s." % tower.stof
	_aimed_label.text = "%s%s%s" % [tower.label, state, food]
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


func _make_label() -> Label3D:
	var label := Label3D.new()
	label.top_level = true
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 36
	Opschrift.dress(label)
	label.render_priority = 2
	label.outline_render_priority = 1
	add_child(label)
	return label
