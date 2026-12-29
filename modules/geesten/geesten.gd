extends "res://core/module.gd"
## The spirits. They come down a road (a Pad in the level) toward what they
## are after. The host simulates them; every peer sees them.
##
## A spirit is a distance along its road plus a sideways offset within the
## road's width: no physics body moves it. Kinds are GeestSoort resources in
## `soorten`, each with a scene for its looks.
##
## The rules for walking, being hit, burning and bursting are Slarp, in
## slarp/geesten/ (class SlarpMobs, `_core`). This script gives the core the
## exports below, the roads and the balls, and passes its events on to the bus,
## the clients and the bodies (geest.gd).
##
## Service "mobs":
##   kinds() -> Array[String]           info(kind) -> {id, label, hp, speed, reward, steals, icon,
##                                      toughness, push_resistance, trick}
##   kind_of(id) -> String              "" when unknown
##   spawn(kind, lane = 0, hp_scale = 1.0, distance = 0.0) -> id, or -1   (host)
##                                      distance: metres along the road where it appears
##   stand(kind, lane, distance, offset = 0.0, hp_scale = 1.0) -> id, or -1   (host)
##                                      a spirit that stands at that place of its road (metres
##                                      along it, metres right of its middle) and does not walk
##                                      it: a target for a training ground. Knocked, pushed or
##                                      pulled away it rests `post_rest_seconds` and walks back.
##                                      It does not sway and never reaches the market.
##   ids() -> Array[int]                alive_count() -> int
##   position_of(id) -> Vector3 (middle of its body) or null
##   progress_of(id) -> float           metres along its road, -1.0 when unknown
##   hp_of(id), max_hp_of(id) -> float
##   in_range(center, radius) -> Array[int]      seen from above
##   first_in_range(center, radius) -> id        furthest along its road, or -1
##   damage(id, amount, by = 0, source = &"", from = null)    (host) from: where the hit
##                                      came from (a Vector3), for a kind with a shield;
##                                      without it the shield does nothing
##   push(id, metres, by = 0)                    (host) back down the road; negative pulls forward
##   pull(center, radius, metres, by = 0)        (host) every spirit within radius, seen from
##                                               above, toward center over suck_seconds
##   slow(id, factor, seconds)                   (host) strongest wins
##   ward(id, factor, seconds)                   (host) a veil: whatever has a source that
##                                               begins with "toren." does this share of its
##                                               damage. A ball does not care. Strongest wins
##   shield(id, factor, seconds)                 (host) whatever hurts it, ball or tower, does
##                                               `factor` of its damage meanwhile
##   burn(id, dps, seconds, by = 0, source = "bal.vuur")  (host) damage a second;
##                                               strongest wins
##   clear()                                     (host) no rewards, no events
##  For who gives a kind its trick (modules/streken):
##   pace(id, factor, seconds)                   (host) it walks at this share of its speed;
##                                               0 stands, above 1 hurries. The last call counts
##   stray(id, offset)                           (host) it is this far from its place on the
##                                               road, in metres in the world; Vector3.ZERO is
##                                               back on it. Balls and towers find it there
##   stray_of(id) -> Vector3                     road_position_of(id) -> Vector3 or null (its
##                                               place on the road, at the ground)
##   act(id, name)                               (host) what its body does, one of ACTS; &""
##                                               is walking
##   act_of(id) -> StringName
##   face(id, point)                             (host) it looks at a point (a Vector3), or
##                                               null: along its road again
##   carry(id, stof)                             (host) what it holds: one of STOFFEN or ""
##   carried_by(id) -> String                    standing(id) -> bool
##   lane_of(id) -> int                          the road it walks
## A spirit's trick lives in the state stream (act, offset, facing, burden), so
## whoever joins late sees it too.
##
## Uses services "arena" (the pads), "balls" (ball hits, host: ball_ids,
## ball_position, ball_velocity, ball_mass, deflect_ball, remove_ball),
## "stroke" (boost, host) and "mods" ("slag.schade", "slag.doorslag",
## "slag.inslag" a fraction on the impact radius, "slag.zuig" a fraction on the
## pull of an impact, and the spirits on a ball, below; owner the striker).
## Bus: emits "mob.spawned" {id, kind, pos}, "mob.hit" {id, kind, pos, amount,
## by, source, left}, "mob.died" {id, kind, pos, by, source, reward},
## "mob.leaked" {id, kind, pos, steals}, "mob.pushed" {id, pos, metres} and
## "mob.impact" {pos, radius, by, smak} and, for a direct hit of a struck ball
## and just before its "mob.hit", "mob.struck" {id, pos, by, stroke, amount,
## flown, rolled, heat}, and on every peer "mob.blocked" {id, kind, pos, by,
## amount} (a shield took most of a hit), "mob.burning" {id, pos, seconds, by},
## "mob.arc" {id, from, pos, by, amount} (lightning jumped to it), "mob.burst"
## {pos, radius, by, amount} and "mob.chained" {ball, pos, to, by, left}.
## Listens to
## "arena.loaded", "stroke.struck" (who struck which ball), "ball.landed"
## (host) and "match.reset" (the host clears).
## Net: set "geesten" (spawn and despawn, current state for late joiners),
## stream "geesten.state" (id, distance, offset, hp, flags and act for every
## spirit, and where it strays and looks when it does),
## events "geesten:fx" (hits and pushes, batched), "geesten:end" (died or
## leaked, just before the despawn) and "geesten:impact".
##
## Ball hits (host): every ball that moves fast enough, or touched nothing since
## its stroke, is swept against every spirit's Raak cylinder (road to head, so
## rolling balls bowl). smak = mass * speed.
## Damage = smak * damage_per_smak * (1 + slag.schade of the striker) * boost.damage. With more smak than the spirit's toughness *
## boost.pass the ball goes on through, losing some speed, and bowls the spirit
## back; otherwise it bounces off, keeping bounce * boost.rebound of its speed.
## One ball hits one spirit at most once per hit_cooldown. A ball that comes
## off a spirit slower than min_hit_speed is spent: falling on, it hurts
## nothing until it is struck again.
##
## The boost is what the stroke makes of the ball, asked from service "stroke"
## (boost(ball)) at every hit. Without that service every factor is 1 and no
## ball makes an impact.
##
## Impact (host): a ball whose stroke has a boost.impact above 0 explodes at
## its first touch after the stroke, whichever comes first of a "ball.landed"
## (anything solid) and a spirit, however soft the touch and whether or not a
## spirit is near. The ball is gone with it: it is removed from service "balls".
## A stroke without one (impact 0, a kind nobody knows, no stroke service)
## never explodes and keeps its ball.
## The impact has the smak of that touch. It pulls every spirit within
## suck_radius toward the point for suck_seconds: along its road toward the
## road point nearest the impact and sideways toward it, never past it. Then it hurts every spirit
## within impact_radius: smak * damage_per_smak * (1 + slag.schade) *
## impact_share * boost.impact, falling off to impact_edge of that at the rim,
## source "slag.inslag". A spirit hit directly takes the greater of the hit and
## its impact, not both: the impact only adds what the hit fell short of it. A
## ball that touches a spirit slower than min_hit_speed explodes without a hit.
##
## What a player's bonuses put on a ball (host; read from "mods" at the hit):
##   bal.vuur    the hit burns on for this share of its damage, over burn_seconds
##   bal.vorst   slows by this share, for frost_seconds
##   bal.barn    lightning jumps to this many others within arc_reach, each time
##               the nearest one it has not had, for arc_share of the damage before
##   slag.ketting  a direct kill turns the ball to the next spirit within
##               chain_reach, this many times a stroke. A stroke with an impact
##               ends at its first touch, so it has no chain
##   slag.jacht  a kill by this player (not by a tower) bursts for this share of
##               the victim's full health, within hunt_reach. A burst can set
##               off the next, at most hunt_depth deep and hunts_per_tick a tick
## Burning, lightning and bursts carry nothing on themselves, and a spirit dies
## once, so all of it ends.
##
## A shield: a kind with `front_share` below 1 takes only that share of a hit
## from the front. From the side, from behind, from above and from anything
## with no direction (an impact, fire, lightning) it takes all.

const Layers = preload("res://core/layers.gd")
const Core := &"SlarpMobs"
const Geest = preload("res://modules/geesten/geest.gd")
const Soort = preload("res://modules/geesten/geest_soort.gd")

const END_DIED := 0
const END_LEAKED := 1
const FX_HIT := 0
const FX_PUSH := 1
const FX_STRUCK := 2
const FX_BLOCKED := 3
const FX_BURNING := 4
const FX_ARC := 5
const FX_BURST := 6
const FX_CHAINED := 7
## The core's events, twelve numbers each. The same list, with what the numbers
## are, is at `tell!` in slarp/geesten/wereld.slarp.
enum Event { HIT, PUSHED, STRUCK, BLOCKED, BURNING, ARCED, BURST, CHAINED, IMPACTED, DIED, LEAKED, TURNED, GONE }
const EVENT_WIDTH := 12
## Numbers per spirit from `_core.view`: id, origin (3), yaw, flags, act, burden, health.
const VIEW_WIDTH := 9
## Metres between the points of a road that the core gets.
const ROAD_STEP := 0.1
## The boost of a ball without a stroke.
const PLAIN_BOOST := {"kind": "", "damage": 1.0, "pass": 1.0, "rebound": 1.0, "impact": 0.0,
		"flown": 0.0, "rolled": 0.0, "heat": 0.0}
## What a body can do. The place in the list crosses the network: add at the end.
const ACTS: Array[StringName] = [&"", &"loer", &"sprong", &"grijp", &"staar", &"stamp", &"zwaai", &"roep", &"draag"]
## What a spirit can hold. The place in the list crosses the network.
const STOFFEN: Array[String] = ["", "ijzer", "turf", "barnsteen"]

## The kinds of spirit (named soorten because kinds() is the service call).
## Waves ask for them by id.
@export var soorten: Array[Soort] = []
## No more spirits than this at once; spawn returns -1 past it.
@export var max_spirits := 300

@export_group("Ball hits")
## Damage per unit of smak (ball mass times speed). A full clay drive is about 192 smak.
@export var damage_per_smak := 0.3
## Balls slower than this, in m/s, do nothing.
@export var min_hit_speed := 4.0
## Share of a spirit's toughness, in smak, that a ball loses going through it.
## With 0.5 a full drive goes through five kaasdieven in a row.
@export_range(0.0, 2.0, 0.05) var pass_cost := 1.0
## Share of its speed a ball keeps when it bounces off.
@export_range(0.0, 1.0, 0.05) var bounce := 0.45
## Metres a spirit is bowled back per unit of smak of a ball that goes through.
@export var knock_per_smak := 0.012
## Metres a spirit staggers back per unit of smak of a ball that bounces off.
@export var stagger_per_smak := 0.004
## Seconds before the same ball can hit the same spirit again.
@export var hit_cooldown := 0.3
## Radius of a ball for the sweep test, in metres.
@export var ball_radius := 0.16
## Mass used when a ball's body cannot be found.
@export var default_ball_mass := 4.0

@export_group("Impact")
## Metres around the impact, seen from above, within which spirits are hurt.
## slag.inslag of the striker adds a fraction.
@export var impact_radius := 3.5
## Share of a direct hit's damage that the impact does at its middle.
@export_range(0.0, 2.0, 0.05) var impact_share := 0.6
## Share of the impact's damage left at its rim; it falls off linearly.
@export_range(0.0, 1.0, 0.05) var impact_edge := 0.3
## Metres around the impact, seen from above, within which spirits are pulled in.
@export var suck_radius := 6.0
## Metres a spirit is pulled toward the impact, before its kind's push
## resistance; never past the impact. slag.zuig of the striker adds a fraction.
@export var suck_metres := 3.0
## Seconds the pull takes; the impact hurts when it is over.
@export var suck_seconds := 0.3

@export_group("Spirits on the ball")
## Seconds that "bal.vuur" burns on.
@export var burn_seconds := 4.0
## Seconds between two bites of a fire.
@export_range(0.1, 2.0, 0.05) var burn_every := 0.5
## Seconds that "bal.vorst" slows.
@export var frost_seconds := 2.5
## Metres that the lightning of "bal.barn" jumps.
@export var arc_reach := 6.0
## Share of the damage left after each jump.
@export_range(0.0, 1.0, 0.05) var arc_share := 0.5
## Most jumps, whatever the bonuses say.
@export_range(1, 20) var arc_most := 8
## Metres within which "slag.ketting" finds the next spirit.
@export var chain_reach := 14.0
## Speed of a ball that turns to the next spirit, at least, in m/s.
@export var chain_speed := 24.0
## Metres around the victim that "slag.jacht" hurts.
@export var hunt_reach := 3.5
## How many bursts deep one kill can go.
@export_range(1, 10) var hunt_depth := 4
## Seconds between a kill and its burst.
@export var hunt_seconds := 0.12
## Bursts worked out in one physics tick; the rest wait for the next.
@export_range(1, 20) var hunts_per_tick := 4

@export_group("Pushes")
## A push or a knock slides the spirit over roughly this many seconds.
@export var slide_seconds := 0.22
## Pushes take back at most this share of the road a spirit has walked on its
## own since it was last pushed. Mills side by side, or a mill and a chill,
## slow a file down; they cannot hold it in place.
@export_range(0.05, 1.0, 0.05) var push_share := 0.4

@export_group("Standing")
## Seconds a spirit that stands at a post (stand()) stays where a knock, a
## push or a pull left it, before it walks back.
@export_range(0.0, 10.0, 0.1) var post_rest_seconds := 1.0

@export_group("Network")
## State updates per second. Read once, when the match starts.
@export var send_hz := 20.0
## Clients draw spirits this many host ticks in the past.
@export var delay_ticks := 7.0
## Hits and pushes are sent to clients this often, batched.
@export var fx_hz := 20.0

## The core aims a chained ball with it.
var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))

var _core: RefCounted           # SlarpMobs: the state of every spirit
var _by_id: Dictionary = {}     # kind id -> Soort
var _kinds: Array[Soort] = []   # the same; the core knows a kind by its index
var _geesten: Dictionary = {}   # id -> Geest, alive only
var _pads: Array[Pad] = []
var _pads_moved := true         # the core needs them again
var _set: RefCounted
var _names: Array[StringName] = []  # sources of damage and kinds of stroke; the core knows them by index
# The order of the numbers in the core's rows. Rules and kinds: names of exports.
var _rule_names: PackedStringArray
var _kind_names: PackedStringArray
var _bonus_names: PackedStringArray
var _birth_names: PackedStringArray
var _touch_names: PackedStringArray
var _kind_turn := 0
var _fx_out: Array = []
var _fx_accum := 0.0


func _module_setup() -> void:
	if not ClassDB.class_exists(Core):
		push_error("[geesten] no library for this system in addons/slarp: there will be no spirits")
		return
	_core = ClassDB.instantiate(Core)
	_rule_names = _asked(_core.rule_names())
	_kind_names = _asked(_core.kind_names())
	_bonus_names = _asked(_core.bonus_names())
	_birth_names = _asked(_core.birth_names())
	_touch_names = _asked(_core.touch_names())
	for source in _asked(_core.source_names()):
		_names.append(StringName(source))
	_core.set_rules(_row_of(self, _rule_names))
	for soort in soorten:
		if soort != null and soort.id != "" and not _by_id.has(soort.id):
			_by_id[soort.id] = soort
			_core.set_kind(_kinds.size(), _row_of(soort, _kind_names))
			_kinds.append(soort)
	_set = ctx.net.create_set(&"geesten", _on_spawn, _on_despawn, _refresh)
	ctx.net.stream_down(&"geesten.state", send_hz, _encode, _decode)
	ctx.net.on_event(&"geesten:fx", _on_fx)
	ctx.net.on_event(&"geesten:end", _on_end)
	ctx.net.on_event(&"geesten:impact", _on_impact)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.bus.on(&"stroke.struck", _on_struck)
	ctx.bus.on(&"ball.landed", _on_landed)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.provide(&"mobs", self)


func _module_start() -> void:
	if _core != null:
		_find_pads()


# --- service ---------------------------------------------------------------

func kinds() -> Array[String]:
	var found: Array[String] = []
	for soort in soorten:
		if soort != null:
			found.append(soort.id)
	return found


func info(kind: String) -> Dictionary:
	var soort: Soort = _by_id.get(kind)
	if soort == null:
		return {}
	return {
		"id": soort.id, "label": soort.label, "hp": soort.hp, "speed": soort.speed,
		"reward": soort.reward, "steals": soort.steals, "icon": soort.icon,
		"toughness": soort.toughness, "push_resistance": soort.push_resistance, "trick": soort.trick,
	}


func kind_of(id: int) -> String:
	var geest: Geest = _geesten.get(id)
	return geest.soort.id if geest != null else ""


func spawn(kind: String, lane: int = 0, hp_scale: float = 1.0, distance: float = 0.0) -> int:
	if not ctx.net.is_host() or _geesten.size() >= max_spirits:
		return -1
	var soort: Soort = _by_id.get(kind)
	var pad := _pad(lane)
	if soort == null or soort.scene == null or pad == null:
		return -1
	var half: float = pad.width * 0.5 * soort.spread
	var health := maxf(soort.hp * hp_scale, 1.0)
	return _set.spawn({
		"k": kind, "l": lane, "d": clampf(distance, 0.0, maxf(pad.length() - 0.5, 0.0)), "o": randf_range(-half, half),
		"hp": health, "mhp": health, "s": randf() * TAU,
	})


func stand(kind: String, lane: int, distance: float, offset: float = 0.0, hp_scale: float = 1.0) -> int:
	if not ctx.net.is_host() or _geesten.size() >= max_spirits:
		return -1
	var soort: Soort = _by_id.get(kind)
	var pad := _pad(lane)
	if soort == null or soort.scene == null or pad == null:
		return -1
	var health := maxf(soort.hp * hp_scale, 1.0)
	# Short of the road's end: the end is where a spirit leaves with a cheese.
	var at := clampf(distance, 0.0, maxf(pad.length() - 0.5, 0.0))
	return _set.spawn({
		"k": kind, "l": lane, "d": at, "o": offset, "hp": health, "mhp": health,
		"s": randf() * TAU, "post": true,
	})


func ids() -> Array[int]:
	var found: Array[int] = []
	found.assign(_geesten.keys())
	return found


func alive_count() -> int:
	return _geesten.size()


func position_of(id: int) -> Variant:
	return _core.position_of(id)


func progress_of(id: int) -> float:
	return _core.progress_of(id)


func hp_of(id: int) -> float:
	return _core.hp_of(id)


func max_hp_of(id: int) -> float:
	var geest: Geest = _geesten.get(id)
	return geest.max_hp if geest != null else 0.0


func in_range(center: Vector3, radius: float) -> Array[int]:
	var found: Array[int] = []
	found.assign(Array(_core.in_range(center, radius)))
	return found


func first_in_range(center: Vector3, radius: float) -> int:
	return _core.first_in_range(center, radius)


func damage(id: int, amount: float, by: int = 0, source: StringName = &"", from: Variant = null) -> void:
	if not ctx.net.is_host() or amount <= 0.0:
		return
	var tower := _is_tower(source)
	if by != 0 and not tower:
		_know(by)
	var aimed := from is Vector3
	_tell(_core.damage(id, amount, by, _number(source), tower, aimed, from if aimed else Vector3.ZERO))


func ward(id: int, factor: float, seconds: float) -> void:
	if ctx.net.is_host():
		_core.ward(id, factor, seconds)


func shield(id: int, factor: float, seconds: float) -> void:
	if ctx.net.is_host():
		_core.shield(id, factor, seconds)


func burn(id: int, dps: float, seconds: float, by: int = 0, source: StringName = &"bal.vuur") -> void:
	if ctx.net.is_host():
		_tell(_core.burn(id, dps, seconds, by, _number(source), _is_tower(source)))


# --- service: what a trick needs --------------------------------------------

func pace(id: int, factor: float, seconds: float) -> void:
	if ctx.net.is_host():
		_core.pace(id, factor, seconds)


func stray(id: int, offset: Vector3) -> void:
	if ctx.net.is_host():
		_core.stray(id, offset)


func stray_of(id: int) -> Vector3:
	var offset: Variant = _core.stray_of(id)
	return offset if offset != null else Vector3.ZERO


func road_position_of(id: int) -> Variant:
	return _core.road_position_of(id)


func act(id: int, what: StringName) -> void:
	if not ctx.net.is_host():
		return
	if not ACTS.has(what):
		push_error("[geesten] no act '%s'" % what)
		return
	_core.act(id, ACTS.find(what))


func act_of(id: int) -> StringName:
	return ACTS[mini(_core.act_of(id), ACTS.size() - 1)]


func face(id: int, point: Variant) -> void:
	if ctx.net.is_host():
		_core.face(id, point is Vector3, point if point is Vector3 else Vector3.ZERO)


func carry(id: int, stof: String) -> void:
	if ctx.net.is_host():
		_core.carry(id, maxi(STOFFEN.find(stof), 0))


func carried_by(id: int) -> String:
	return STOFFEN[mini(_core.carried_by(id), STOFFEN.size() - 1)]


func lane_of(id: int) -> int:
	var geest: Geest = _geesten.get(id)
	return geest.lane if geest != null else 0


func standing(id: int) -> bool:
	var geest: Geest = _geesten.get(id)
	return geest != null and geest.stands


func push(id: int, metres: float, _by: int = 0) -> void:
	if ctx.net.is_host():
		_tell(_core.push(id, metres))


func pull(center: Vector3, radius: float, metres: float, _by: int = 0) -> void:
	if ctx.net.is_host():
		_core.pull(center, radius, metres)


func slow(id: int, factor: float, seconds: float) -> void:
	if ctx.net.is_host():
		_core.slow(id, factor, seconds)


func clear() -> void:
	if not ctx.net.is_host():
		return
	_fx_out.clear()
	_core.calm()
	for id: int in _geesten.keys():
		_set.despawn(id)


func debug_text() -> String:
	return "geesten: %d" % _geesten.size()


# --- input for the core ----------------------------------------------------

## Splits a list of names from the core: "(a b c)".
func _asked(names: String) -> PackedStringArray:
	return names.trim_prefix("(").trim_suffix(")").split(" ")


## A row of numbers for the core: the properties of an Object, or the values of a
## Dictionary, with these names.
func _row_of(from: Variant, names: PackedStringArray) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	for key in names:
		row.append(float(from[key]))
	return row


## The index of a source of damage or a kind of stroke. Adds a new one.
func _number(source: StringName) -> int:
	var at := _names.find(source)
	if at < 0:
		at = _names.size()
		_names.append(source)
	return at


func _is_tower(source: StringName) -> bool:
	return String(source).begins_with("toren.")


## Host: gives the core the current bonuses of this player.
func _know(peer: int) -> void:
	var mods := ctx.service(&"mods")
	if mods == null or not mods.has_method("total"):
		return
	var row := PackedFloat64Array()
	for key in _bonus_names:
		row.append(float(mods.total(peer, StringName(key.replace("_", ".")))))
	_core.set_bonus(peer, row)


## Lets a change in the inspector work while the game runs. One kind a tick, so
## a change to a kind can take as many ticks as there are kinds.
func _refresh_rules() -> void:
	_core.set_rules(_row_of(self, _rule_names))
	if not _kinds.is_empty():
		_kind_turn = (_kind_turn + 1) % _kinds.size()
		_core.set_kind(_kind_turn, _row_of(_kinds[_kind_turn], _kind_names))


## Measures the roads for the core, if they changed.
func _keep_roads() -> void:
	if _pads.is_empty() or not _pads.all(is_instance_valid):
		_find_pads()
	if not _pads_moved:
		return
	_pads_moved = false
	_core.forget_roads()
	for pad in _pads:
		var total := pad.length()
		var steps := maxi(ceili(total / ROAD_STEP), 1)
		var points := PackedFloat64Array()
		for step in steps + 1:
			var point := pad.point_at(total * step / steps)
			points.append(point.x)
			points.append(point.y)
			points.append(point.z)
		_core.add_road(pad.lane, pad.width, total, pad.on_hills(), points)


# --- host ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null or _core == null or not ctx.net.is_host():
		return
	_refresh_rules()
	if not _geesten.is_empty():
		_keep_roads()
	_tell(_core.step(delta))
	_test_balls(delta)
	_fx_accum += delta
	if _fx_accum >= 1.0 / maxf(fx_hz, 1.0):
		_fx_accum = 0.0
		_flush_fx()


func _test_balls(delta: float) -> void:
	var balls := ctx.service(&"balls")
	if balls == null or not balls.has_method("ball_ids") or not balls.has_method("ball_position"):
		return
	var rows := PackedFloat64Array()
	for ball: int in balls.ball_ids():
		var at: Variant = balls.ball_position(ball)
		if at != null:
			rows.append(ball)
			rows.append(at.x)
			rows.append(at.y)
			rows.append(at.z)
	var pairs: PackedFloat64Array = _core.touches(rows, delta)
	for index in range(0, pairs.size(), 2):
		_ball_touch(balls, int(pairs[index]), int(pairs[index + 1]))


## Host: a ball touched a spirit.
func _ball_touch(balls: Object, ball: int, id: int) -> void:
	var at: Variant = balls.ball_position(ball)
	if at == null:
		return  # it exploded earlier this tick
	var velocity: Variant = balls.ball_velocity(ball) if balls.has_method("ball_velocity") else null
	if velocity == null:
		velocity = Vector3.ZERO
	var mass: Variant = balls.ball_mass(ball) if balls.has_method("ball_mass") else null
	_know(_core.striker_of(ball))
	var touch := _boost(ball)
	touch["stroke"] = _number(StringName(str(touch["kind"])))
	touch.merge({
		"ball": ball, "spirit": id, "mass": mass if mass != null else default_ball_mass,
		"x": at.x, "y": at.y, "z": at.z, "vx": velocity.x, "vy": velocity.y, "vz": velocity.z,
	}, true)
	_tell(_core.hit(_row_of(touch, _touch_names)))


## Host: the boost of the stroke that this ball is in.
func _boost(ball: int) -> Dictionary:
	var stroke := ctx.service(&"stroke")
	if stroke == null or not stroke.has_method("boost"):
		return PLAIN_BOOST.duplicate()
	return (stroke.boost(ball) as Dictionary).merged(PLAIN_BOOST)


## Host: passes on the core's events, in order.
func _tell(events: PackedFloat64Array) -> void:
	for at in range(0, events.size(), EVENT_WIDTH):
		var id := int(events[at + 1])
		var by := int(events[at + 2])
		var source := _names[int(events[at + 3])]
		var amount := events[at + 4]
		var pos := Vector3(events[at + 5], events[at + 6], events[at + 7])
		var more := Vector3(events[at + 8], events[at + 9], events[at + 10])
		match int(events[at]):
			Event.HIT:
				_share([FX_HIT, id, amount, by, String(source), events[at + 11]], pos)
			Event.PUSHED:
				_share([FX_PUSH, id, amount], pos)
			Event.STRUCK:
				_share([FX_STRUCK, id, by, String(source), amount, events[at + 8], events[at + 9], events[at + 10]], pos)
			Event.BLOCKED:
				_share([FX_BLOCKED, id, amount, by], pos)
			Event.BURNING:
				_share([FX_BURNING, id, amount, by], pos)
			Event.ARCED:
				_share([FX_ARC, id, more, pos, by, amount], pos)
			Event.BURST:
				_share([FX_BURST, pos, events[at + 8], by, amount], pos)
			Event.CHAINED:
				_share([FX_CHAINED, id, pos, more, by, int(amount)], pos)
			Event.IMPACTED:
				ctx.net.broadcast(&"geesten:impact", [pos, events[at + 8], by, amount])
			Event.DIED:
				_end(id, END_DIED, by, source, pos)
			Event.LEAKED:
				_end(id, END_LEAKED, 0, &"", pos)
			Event.TURNED:
				var balls := ctx.service(&"balls")
				if balls != null and balls.has_method("deflect_ball"):
					balls.deflect_ball(id, pos)
			Event.GONE:
				var balls := ctx.service(&"balls")
				if balls != null and balls.has_method("remove_ball"):
					balls.remove_ball(id)


## Host: handles an effect here and queues it for the clients.
func _share(entry: Array, pos: Vector3) -> void:
	_fx_out.append(entry)
	_hear(entry, pos)


func _flush_fx() -> void:
	if _fx_out.is_empty():
		return
	ctx.net.broadcast(&"geesten:fx", _fx_out, false)
	_fx_out = []


func _end(id: int, how: int, by: int, source: StringName, pos: Vector3) -> void:
	var geest: Geest = _geesten.get(id)
	if geest == null:
		return  # a listener to an earlier event called clear()
	_flush_fx()
	_forget(id)
	ctx.net.broadcast(&"geesten:end", [id, how, by, String(source)], false)
	_announce_end(geest, how, by, source, pos)
	_set.despawn(id)


func _forget(id: int) -> void:
	_geesten.erase(id)
	_core.remove(id)


# --- every peer ------------------------------------------------------------

## Emits the bus event of an entry of "geesten:fx". `pos` is where it happened;
## on a client, where it draws the spirit.
func _hear(entry: Array, pos: Vector3) -> void:
	match int(entry[0]):
		FX_BURST:
			ctx.bus.emit(&"mob.burst", {"pos": entry[1], "radius": entry[2], "by": entry[3], "amount": entry[4]})
			return
		FX_CHAINED:
			ctx.bus.emit(&"mob.chained", {"ball": entry[1], "pos": entry[2], "to": entry[3], "by": entry[4], "left": entry[5]})
			return
		FX_ARC:
			ctx.bus.emit(&"mob.arc", {"id": entry[1], "from": entry[2], "pos": entry[3], "by": entry[4], "amount": entry[5]})
			return
	var id := int(entry[1])
	var geest: Geest = _geesten.get(id)
	if geest == null:
		return
	match int(entry[0]):
		FX_HIT:
			geest.hit_fx(float(entry[2]))
			ctx.bus.emit(&"mob.hit", {
				"id": id, "kind": geest.soort.id, "pos": pos, "amount": float(entry[2]),
				"by": int(entry[3]), "source": StringName(entry[4]), "left": float(entry[5]),
			})
		FX_PUSH:
			ctx.bus.emit(&"mob.pushed", {"id": id, "pos": pos, "metres": float(entry[2])})
		FX_STRUCK:
			ctx.bus.emit(&"mob.struck", {
				"id": id, "pos": pos, "by": int(entry[2]), "stroke": str(entry[3]),
				"amount": float(entry[4]), "flown": float(entry[5]), "rolled": float(entry[6]), "heat": float(entry[7]),
			})
		FX_BLOCKED:
			ctx.bus.emit(&"mob.blocked", {"id": id, "kind": geest.soort.id, "pos": pos, "by": entry[3], "amount": entry[2]})
		FX_BURNING:
			ctx.bus.emit(&"mob.burning", {"id": id, "pos": pos, "seconds": entry[2], "by": entry[3]})


func _process(delta: float) -> void:
	if ctx == null or _core == null or _geesten.is_empty():
		return
	var host: bool = ctx.net.is_host()
	if not host:
		_refresh_rules()
	_keep_roads()
	var at: float = Engine.get_physics_interpolation_fraction() if host else ctx.net.host_tick() - delay_ticks
	var rows: PackedFloat64Array = _core.view(host, at)
	for index in range(0, rows.size(), VIEW_WIDTH):
		var geest: Geest = _geesten.get(int(rows[index]))
		if geest == null:
			continue
		geest.show_state(int(rows[index + 5]), ACTS[mini(int(rows[index + 6]), ACTS.size() - 1)],
				mini(int(rows[index + 7]), STOFFEN.size() - 1), rows[index + 8])
		geest.place(Vector3(rows[index + 1], rows[index + 2], rows[index + 3]), rows[index + 4], delta)


func _on_spawn(id: int, data: Dictionary) -> void:
	var kind := str(data.get("k", ""))
	var soort: Soort = _by_id.get(kind)
	if soort == null or soort.scene == null:
		push_error("[geesten] unknown kind '%s'" % kind)
		return
	var geest := soort.scene.instantiate() as Geest
	if geest == null:
		push_error("[geesten] the scene of '%s' needs modules/geesten/geest.gd on its root" % kind)
		return
	geest.id = id
	geest.soort = soort
	geest.lane = int(data.get("l", 0))
	geest.phase = float(data.get("s", 0.0))
	geest.visuals = not ctx.headless
	geest.hp = float(data.get("hp", soort.hp))
	geest.max_hp = float(data.get("mhp", soort.hp))
	geest.stands = bool(data.get("post", false))
	geest.act = data.get("a", &"")
	geest.burden = int(data.get("b", 0))
	geest.visible = false
	geest.name = "Geest%d" % id
	add_child(geest)
	geest.raak.collision_layer = Layers.MOB
	geest.raak.collision_mask = 0
	geest.raak.monitoring = false
	_keep_roads()
	var strays: Vector3 = data.get("st", Vector3.ZERO)
	_core.set_kind(_kinds.find(soort), _row_of(soort, _kind_names))
	_core.add(_row_of({
		"id": id, "kind": _kinds.find(soort), "lane": geest.lane, "d": data.get("d", 0.0), "o": data.get("o", 0.0),
		"hp": geest.hp, "max_hp": geest.max_hp, "phase": geest.phase, "stands": geest.stands,
		"act": maxi(ACTS.find(geest.act), 0), "burden": geest.burden,
		"stray_x": strays.x, "stray_y": strays.y, "stray_z": strays.z,
		"radius": geest.radius, "middle": geest.centre_height, "bottom": geest.hit_bottom, "top": geest.hit_top,
	}, _birth_names))
	if not ctx.net.is_host():
		_core.appeared(id, float(ctx.net.host_tick()))
	_geesten[id] = geest
	var at: Variant = _core.position_of(id)
	if at == null:
		at = Vector3.ZERO
	else:
		geest.global_position = at - Vector3.UP * geest.centre_height
	ctx.bus.emit(&"mob.spawned", {"id": id, "kind": kind, "pos": at})


func _on_despawn(id: int) -> void:
	var geest: Geest = _geesten.get(id)
	_forget(id)
	if geest != null and not geest.ending:
		geest.queue_free()


func _refresh(id: int, data: Dictionary) -> Dictionary:
	var now: PackedFloat64Array = _core.state_of(id)
	if now.is_empty():
		return data
	var fresh := data.duplicate()
	fresh["d"] = now[0]
	fresh["o"] = now[1]
	fresh["hp"] = now[2]
	fresh["a"] = ACTS[int(now[3])]
	fresh["st"] = Vector3(now[4], now[5], now[6])
	fresh["b"] = int(now[7])
	return fresh


func _on_fx(_sender: int, payload: Variant) -> void:
	for entry: Array in payload:
		var pos := Vector3.ZERO
		if int(entry[0]) < FX_ARC:
			var id := int(entry[1])
			var here: Variant = _core.shield_position_of(id) if int(entry[0]) == FX_BLOCKED else _core.position_of(id)
			if here == null:
				continue
			pos = here
			if int(entry[0]) == FX_HIT:
				_core.wound(id, float(entry[5]))
		_hear(entry, pos)


func _on_impact(_sender: int, payload: Variant) -> void:
	ctx.bus.emit(&"mob.impact", {"pos": payload[0], "radius": payload[1], "by": payload[2], "smak": payload[3]})


func _on_end(_sender: int, payload: Variant) -> void:
	var id := int(payload[0])
	var geest: Geest = _geesten.get(id)
	if geest == null:
		return
	var here: Variant = _core.position_of(id)
	_forget(id)
	_announce_end(geest, int(payload[1]), int(payload[2]), StringName(payload[3]), here if here != null else geest.global_position)


func _announce_end(geest: Geest, how: int, by: int, source: StringName, pos: Vector3) -> void:
	# Drawn a fraction of a tick behind; go where it really is before going.
	geest.global_position = pos - Vector3.UP * geest.centre_height
	if how == END_DIED:
		ctx.bus.emit(&"mob.died", {
			"id": geest.id, "kind": geest.soort.id, "pos": pos,
			"by": by, "source": source, "reward": geest.soort.reward,
		})
		geest.die_fx()
	else:
		ctx.bus.emit(&"mob.leaked", {
			"id": geest.id, "kind": geest.soort.id, "pos": pos, "steals": geest.soort.steals,
		})
		geest.leak_fx(_prize() if geest.visuals else null)


## What a spirit that got through carries off, as the level's Have tells; or null.
func _prize() -> Node3D:
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return null
	for have: Variant in arena.markers(&"have"):
		if have is Have and (have as Have).taken != null:
			var prize := (have as Have).taken.instantiate() as Node3D
			if prize != null:
				prize.scale *= (have as Have).taken_scale
			return prize
	return null


func _on_arena_loaded(_data: Dictionary) -> void:
	_find_pads()


func _on_struck(data: Dictionary) -> void:
	if ctx.net.is_host():
		_core.struck(int(data.get("ball", -1)), int(data.get("peer", 0)))


func _on_landed(data: Dictionary) -> void:
	var ball := int(data.get("ball", -1))
	if not ctx.net.is_host() or not _core.armed(ball):
		return
	var velocity: Vector3 = data.get("vel", Vector3.ZERO)
	var smak := float(data.get("mass", default_ball_mass)) * velocity.length()
	_know(_core.striker_of(ball))
	_tell(_core.landed(ball, data.get("pos", Vector3.ZERO), smak, float(_boost(ball)["impact"])))


func _on_reset(_data: Dictionary) -> void:
	clear()
	_core.forget_balls()


func _find_pads() -> void:
	for pad in _pads:
		if is_instance_valid(pad):
			pad.laid.disconnect(_on_pad_moved)
			pad.curve_changed.disconnect(_on_pad_moved)
	_pads.clear()
	_pads_moved = true
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return
	for node: Variant in arena.markers(&"pad"):
		if node is Pad:
			_pads.append(node)
	_pads.sort_custom(func(a: Pad, b: Pad) -> bool: return a.lane < b.lane)
	for pad in _pads:
		pad.laid.connect(_on_pad_moved)
		pad.curve_changed.connect(_on_pad_moved)


func _on_pad_moved() -> void:
	_pads_moved = true


func _pad(lane: int) -> Pad:
	if _pads.is_empty() or not _pads.all(is_instance_valid):
		_find_pads()
	for pad in _pads:
		if pad.lane == lane:
			return pad
	return _pads[0] if not _pads.is_empty() else null


# --- stream ----------------------------------------------------------------

func _encode() -> Array:
	var packets: Array = []
	var bytes: PackedByteArray = _core.packet(0)
	while not bytes.is_empty():
		packets.append(bytes)
		bytes = _core.packet(packets.size())
	return packets


func _decode(bytes: PackedByteArray, host_tick: int) -> void:
	_core.receive(bytes, float(host_tick))
