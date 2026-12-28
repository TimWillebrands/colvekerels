extends "res://core/module.gd"
## The spirits. They come down a road (a Pad in the level) toward what they
## are after. The host simulates them; every peer sees them.
##
## A spirit is a distance along its road plus a sideways offset within the
## road's width: no physics body moves it. Kinds are GeestSoort resources in
## `soorten`, each with a scene for its looks.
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
## Uses services "arena" (the pads), "balls" (ball hits, host), "stroke"
## (boost, host) and "mods"
## ("slag.schade", "slag.doorslag", "slag.inslag" a fraction on the impact
## radius, "slag.zuig" a fraction on the pull of an impact, and the spirits on
## a ball, below; owner the striker).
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
## Ball hits (host): every ball that moves fast enough is swept against every
## spirit's Raak cylinder (road to head, so rolling balls bowl), and the Raak
## area reports what touches it. smak =
## mass * speed. Damage = smak * damage_per_smak * (1 + slag.schade of the
## striker) * boost.damage. With more smak than the spirit's toughness *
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
const Geest = preload("res://modules/geesten/geest.gd")
const Soort = preload("res://modules/geesten/geest_soort.gd")

const END_DIED := 0
const END_LEAKED := 1
const FX_HIT := 0
const FX_PUSH := 1
const FX_STRUCK := 2
## What a ball does when no stroke says otherwise.
const PLAIN_BOOST := {"kind": "", "damage": 1.0, "pass": 1.0, "rebound": 1.0, "impact": 0.0,
		"flown": 0.0, "rolled": 0.0, "heat": 0.0}
const PER_PACKET := 48
const FX_BLOCKED := 3
const FX_BURNING := 4
const FX_ARC := 5
const FX_BURST := 6
const FX_CHAINED := 7
## What a body can do. The place in the list crosses the network: add at the end.
const ACTS: Array[StringName] = [&"", &"loer", &"sprong", &"grijp", &"staar", &"stamp", &"zwaai", &"roep", &"draag"]
## What a spirit can hold. The place in the list crosses the network.
const STOFFEN: Array[String] = ["", "ijzer", "turf", "barnsteen"]
const FLAG_COLD := 1
const FLAG_WARDED := 2
const FLAG_BURNING := 4
const FLAG_STRAYS := 8
const FLAG_FACES := 16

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

var _by_id: Dictionary = {}     # kind id -> Soort
var _geesten: Dictionary = {}   # id -> Geest, alive only
var _pads: Array[Node] = []
var _set: RefCounted
var _striker: Dictionary = {}   # host: ball id -> peer who struck it last
var _armed: Dictionary = {}     # host: ball id -> true from its stroke until it first touches something
var _spent: Dictionary = {}     # host: ball id -> true once a spirit stopped it
var _impacts: Array[Dictionary] = []  # host: pulled in, not yet hurt: {pos, radius, amount, by, struck, had, at}
var _ball_last: Dictionary = {} # host: ball id -> position last tick
var _cooldown: Dictionary = {}  # host: Vector2i(ball, spirit) -> seconds when it may hit again
var _fx_out: Array = []
# Where every spirit is, packed for the range queries towers make every tick.
# Refilled on the first query after anything moved, spawned or went.
var _cache_dirty := true
var _cache_ids := PackedInt32Array()
var _cache_x := PackedFloat32Array()
var _cache_z := PackedFloat32Array()
var _cache_d := PackedFloat32Array()
var _chains: Dictionary = {}    # host: ball id -> times it turned to a next spirit
var _hunts: Array[Dictionary] = []  # host: bursts to come: {pos, amount, by, depth, at}
var _hunt_deep := 0             # host: how deep the burst is that hurts now
var _fx_accum := 0.0
var _clock := 0.0


func _module_setup() -> void:
	for soort in soorten:
		if soort != null and soort.id != "":
			_by_id[soort.id] = soort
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
	var geest: Geest = _geesten.get(id)
	return geest.centre if geest != null and geest.pad != null else null


func progress_of(id: int) -> float:
	var geest: Geest = _geesten.get(id)
	return geest.d if geest != null else -1.0


func hp_of(id: int) -> float:
	var geest: Geest = _geesten.get(id)
	return geest.hp if geest != null else 0.0


func max_hp_of(id: int) -> float:
	var geest: Geest = _geesten.get(id)
	return geest.max_hp if geest != null else 0.0


func in_range(center: Vector3, radius: float) -> Array[int]:
	_fill_cache()
	var found: Array[int] = []
	var reach := radius * radius
	for index in _cache_ids.size():
		var dx := _cache_x[index] - center.x
		var dz := _cache_z[index] - center.z
		if dx * dx + dz * dz <= reach:
			found.append(_cache_ids[index])
	return found


func first_in_range(center: Vector3, radius: float) -> int:
	_fill_cache()
	var best := -1
	var best_d := -INF
	var reach := radius * radius
	for index in _cache_ids.size():
		var dx := _cache_x[index] - center.x
		var dz := _cache_z[index] - center.z
		if dx * dx + dz * dz <= reach and _cache_d[index] > best_d:
			best_d = _cache_d[index]
			best = _cache_ids[index]
	return best


func damage(id: int, amount: float, by: int = 0, source: StringName = &"", from: Variant = null) -> void:
	if not ctx.net.is_host() or amount <= 0.0:
		return
	var geest: Geest = _geesten.get(id)
	if geest == null or geest.ending:
		return
	var tower := String(source).begins_with("toren.")
	if tower and geest.ward_left > 0.0:
		amount *= geest.ward_factor
	if geest.shield_left > 0.0:
		amount *= geest.shield_factor
		if amount <= 0.0:
			_tell([FX_BLOCKED, id, 0.0, by])
			return
	if from is Vector3 and geest.shields(from):
		amount *= geest.soort.front_share
		_tell([FX_BLOCKED, id, amount, by])
	geest.hp = maxf(geest.hp - amount, 0.0)
	geest.hit_fx(amount)
	_fx_out.append([FX_HIT, id, amount, by, String(source), geest.hp])
	ctx.bus.emit(&"mob.hit", {
		"id": id, "kind": geest.soort.id, "pos": geest.centre, "amount": amount,
		"by": by, "source": source, "left": geest.hp,
	})
	if geest.hp <= 0.0 and not geest.ending:
		if not tower:
			_plan_hunt(geest, by)
		_end(geest, END_DIED, by, source)


func ward(id: int, factor: float, seconds: float) -> void:
	var geest: Geest = _geesten.get(id)
	if geest == null or not ctx.net.is_host() or seconds <= 0.0:
		return
	factor = clampf(factor, 0.0, 1.0)
	if geest.ward_left <= 0.0 or factor < geest.ward_factor - 0.001:
		geest.ward_factor = factor
		geest.ward_left = seconds
	elif absf(factor - geest.ward_factor) <= 0.001:
		geest.ward_left = maxf(geest.ward_left, seconds)
	geest.warded = true


func shield(id: int, factor: float, seconds: float) -> void:
	var geest: Geest = _geesten.get(id)
	if geest != null and ctx.net.is_host():
		geest.shield_factor = clampf(factor, 0.0, 1.0)
		geest.shield_left = maxf(seconds, 0.0)


func burn(id: int, dps: float, seconds: float, by: int = 0, source: StringName = &"bal.vuur") -> void:
	var geest: Geest = _geesten.get(id)
	if geest == null or geest.ending or not ctx.net.is_host() or dps <= 0.0 or seconds <= 0.0:
		return
	if geest.burn_left > 0.0 and dps < geest.burn_dps - 0.001:
		return
	if geest.burn_left <= 0.0:
		geest.burn_next = burn_every
	geest.burn_dps = dps
	geest.burn_left = seconds
	geest.burn_by = by
	geest.burn_source = source
	geest.burning = true
	_tell([FX_BURNING, id, seconds, by])


# --- service: what a trick needs --------------------------------------------

func pace(id: int, factor: float, seconds: float) -> void:
	var geest: Geest = _geesten.get(id)
	if geest != null and ctx.net.is_host():
		geest.pace_factor = maxf(factor, 0.0)
		geest.pace_left = maxf(seconds, 0.0)


func stray(id: int, offset: Vector3) -> void:
	var geest: Geest = _geesten.get(id)
	if geest != null and ctx.net.is_host():
		geest.stray = offset


func stray_of(id: int) -> Vector3:
	var geest: Geest = _geesten.get(id)
	return geest.stray if geest != null else Vector3.ZERO


func road_position_of(id: int) -> Variant:
	var geest: Geest = _geesten.get(id)
	if geest == null or geest.pad == null:
		return null
	return geest.origin_at(geest.d, geest.o) - Vector3.UP * geest.soort.hover_height


func act(id: int, what: StringName) -> void:
	var geest: Geest = _geesten.get(id)
	if geest == null or not ctx.net.is_host():
		return
	if not ACTS.has(what):
		push_error("[geesten] no act '%s'" % what)
		return
	geest.act = what


func act_of(id: int) -> StringName:
	var geest: Geest = _geesten.get(id)
	return geest.act if geest != null else &""


func face(id: int, point: Variant) -> void:
	var geest: Geest = _geesten.get(id)
	if geest == null or not ctx.net.is_host():
		return
	geest.faces = point is Vector3
	if geest.faces:
		var to: Vector3 = (point as Vector3) - geest.centre
		if to.x * to.x + to.z * to.z > 0.0001:
			geest.face_yaw = atan2(to.x, to.z)


func carry(id: int, stof: String) -> void:
	var geest: Geest = _geesten.get(id)
	if geest != null and ctx.net.is_host():
		geest.burden = maxi(STOFFEN.find(stof), 0)


func carried_by(id: int) -> String:
	var geest: Geest = _geesten.get(id)
	return STOFFEN[geest.burden] if geest != null else ""


func lane_of(id: int) -> int:
	var geest: Geest = _geesten.get(id)
	return geest.lane if geest != null else 0


func standing(id: int) -> bool:
	var geest: Geest = _geesten.get(id)
	return geest != null and geest.stands


func push(id: int, metres: float, _by: int = 0) -> void:
	if not ctx.net.is_host():
		return
	var geest: Geest = _geesten.get(id)
	if geest == null or geest.ending:
		return
	var taken := metres * (1.0 - geest.soort.push_resistance)
	if metres >= 0.0:
		# One that stands takes the push in full: it walks back by itself.
		if not geest.stands:
			taken = minf(taken, geest.walked * push_share)
		if taken < 0.05:
			return
		geest.walked = 0.0
	# A negative push pulls forward, uncapped. No game rule does that; tests
	# use it to bring a spirit to the market without waiting.
	geest.slide_d += taken
	_fx_out.append([FX_PUSH, id, taken])
	ctx.bus.emit(&"mob.pushed", {"id": id, "pos": geest.centre, "metres": taken})


func pull(center: Vector3, radius: float, metres: float, _by: int = 0) -> void:
	if not ctx.net.is_host() or metres <= 0.0:
		return
	var seconds := maxf(suck_seconds, 0.01)
	for id in in_range(center, radius):
		var geest: Geest = _geesten.get(id)
		if geest == null or geest.ending or geest.pad == null:
			continue
		var at: float = geest.pad.nearest_offset(center)
		geest.pull_d = at
		geest.pull_o = (center - geest.pad.point_at(at)).dot(geest.pad.side_at(at))
		geest.pull_left = seconds
		geest.pull_rate = metres * (1.0 - geest.soort.push_resistance) / seconds


func slow(id: int, factor: float, seconds: float) -> void:
	if not ctx.net.is_host():
		return
	var geest: Geest = _geesten.get(id)
	factor = clampf(factor, 0.0, 1.0)
	if geest == null or factor >= 1.0 or seconds <= 0.0:
		return
	if geest.slow_left <= 0.0 or factor < geest.slow_factor - 0.001:
		geest.slow_factor = factor
		geest.slow_left = seconds
	elif absf(factor - geest.slow_factor) <= 0.001:
		geest.slow_left = maxf(geest.slow_left, seconds)
	geest.cold = true


func clear() -> void:
	if not ctx.net.is_host():
		return
	_fx_out.clear()
	_impacts.clear()
	_hunts.clear()
	for id: int in _geesten.keys():
		_set.despawn(id)


func debug_text() -> String:
	return "geesten: %d" % _geesten.size()


func _fill_cache() -> void:
	if not _cache_dirty:
		return
	_cache_dirty = false
	var count := _geesten.size()
	_cache_ids.resize(count)
	_cache_x.resize(count)
	_cache_z.resize(count)
	_cache_d.resize(count)
	var index := 0
	for id: int in _geesten:
		var geest: Geest = _geesten[id]
		_cache_ids[index] = id
		_cache_x[index] = geest.centre.x
		_cache_z[index] = geest.centre.z
		_cache_d[index] = geest.d
		index += 1


# --- host simulation -------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.net.is_host():
		return
	_clock += delta
	_cache_dirty = true
	var leaked: Array[Geest] = []
	for id: int in _geesten:
		var geest: Geest = _geesten[id]
		if geest.pad == null:
			geest.pad = _pad(geest.lane)
			if geest.pad == null:
				continue
		_step(geest, delta)
		if geest.d >= geest.pad.length() and not geest.stands:
			leaked.append(geest)
	for geest in leaked:
		if not geest.ending:
			_end(geest, END_LEAKED, 0, &"")
	_burn_all(delta)
	_hunt_due()
	_hurt_due()
	_test_balls()
	_fx_accum += delta
	if _fx_accum >= 1.0 / maxf(fx_hz, 1.0):
		_fx_accum = 0.0
		_flush_fx()


func _step(geest: Geest, delta: float) -> void:
	var soort := geest.soort
	geest.prev_d = geest.d
	geest.prev_o = geest.o
	geest.t += delta
	if geest.slow_left > 0.0:
		geest.slow_left -= delta
		if geest.slow_left <= 0.0:
			geest.slow_factor = 1.0
			geest.cold = false
	geest.shield_left = maxf(geest.shield_left - delta, 0.0)
	if geest.ward_left > 0.0:
		geest.ward_left -= delta
		if geest.ward_left <= 0.0:
			geest.ward_factor = 1.0
			geest.warded = false
	var hurry := 1.0
	if geest.pace_left > 0.0:
		geest.pace_left -= delta
		hurry = geest.pace_factor
	var step_length := soort.speed * geest.slow_factor * hurry * delta
	var stride := step_length * geest.surge_at(geest.t)
	if geest.stands:
		stride = _to_post(geest, step_length, delta)
	geest.d += stride
	geest.walked += absf(stride)
	# A push slides it back smoothly: each tick a share of what is left.
	var share := 1.0 - exp(-delta / maxf(slide_seconds, 0.01))
	if absf(geest.slide_d) > 0.0005:
		var back := geest.slide_d * share
		geest.d -= back
		geest.slide_d -= back
	var half: float = maxf(geest.pad.width * 0.5 - geest.radius * 0.6, 0.0)
	if absf(geest.slide_o) > 0.0005:
		var aside := geest.slide_o * share
		geest.base_o = clampf(geest.base_o + aside, -half, half)
		geest.slide_o -= aside
	if geest.pull_left > 0.0:
		# Toward the impact at an even pace; walking on does not carry it past.
		var reach := geest.pull_rate * minf(delta, geest.pull_left)
		geest.pull_left -= delta
		var to := Vector2(geest.pull_d - geest.d, clampf(geest.pull_o, -half, half) - geest.base_o)
		var step := to if to.length() <= reach else to.normalized() * reach
		geest.d += step.x
		geest.base_o += step.y
	geest.d = maxf(geest.d, 0.0)
	# One that is up to something stands or goes straight.
	var sway := 0.0 if geest.stands or geest.act != &"" else geest.sway_at(geest.t)
	geest.sway_now = move_toward(geest.sway_now, sway, 3.0 * delta) if not geest.stands else 0.0
	sway = geest.sway_now
	geest.o = clampf(geest.base_o + sway, -half, half)
	geest.prev_stray = geest.shown_stray
	geest.shown_stray = geest.stray
	geest.centre = geest.origin_at(geest.d, geest.o) + geest.stray + Vector3.UP * geest.centre_height


## Host: every fire bites once per burn_every.
func _burn_all(delta: float) -> void:
	for id: int in _geesten.keys():
		var geest: Geest = _geesten.get(id)
		if geest == null or geest.burn_left <= 0.0:
			continue
		geest.burn_left -= delta
		geest.burn_next -= delta
		var over := geest.burn_left <= 0.0
		if geest.burn_next <= 0.0 or over:
			var bite := geest.burn_dps * (burn_every - maxf(geest.burn_next, 0.0))
			geest.burn_next += burn_every
			if over:
				geest.burning = false
			damage(id, bite, geest.burn_by, geest.burn_source)


## Host: a spirit that a player with slag.jacht beat will burst.
func _plan_hunt(geest: Geest, by: int) -> void:
	var share := _mod(by, &"slag.jacht")
	if share <= 0.0 or by == 0 or _hunt_deep >= hunt_depth:
		return
	_hunts.append({"pos": geest.centre, "amount": geest.max_hp * share, "by": by,
			"depth": _hunt_deep + 1, "at": _clock + maxf(hunt_seconds, 0.0)})


func _hunt_due() -> void:
	var left := hunts_per_tick
	while left > 0 and not _hunts.is_empty() and float(_hunts[0]["at"]) <= _clock:
		left -= 1
		var hunt: Dictionary = _hunts.pop_front()
		var at: Vector3 = hunt["pos"]
		_tell([FX_BURST, at, hunt_reach, hunt["by"], hunt["amount"]])
		_hunt_deep = int(hunt["depth"])
		for id in in_range(at, hunt_reach):
			damage(id, float(hunt["amount"]), int(hunt["by"]), &"slag.jacht")
		_hunt_deep = 0


## Host: what the striker's spirits add to a direct hit of a ball.
func _ball_spirits(geest: Geest, amount: float, by: int) -> void:
	var id := geest.id
	var at := geest.centre
	var fire := _mod(by, &"bal.vuur")
	if fire > 0.0:
		burn(id, amount * fire / maxf(burn_seconds, 0.1), burn_seconds, by)
	var frost := _mod(by, &"bal.vorst")
	if frost > 0.0:
		slow(id, 1.0 - minf(frost, 0.95), frost_seconds)
	var jumps := mini(roundi(_mod(by, &"bal.barn")), arc_most)
	var had := {id: true}
	for jump in jumps:
		amount *= arc_share
		var next := _nearest(at, arc_reach, had)
		if next < 0:
			return
		had[next] = true
		var to: Vector3 = (_geesten[next] as Geest).centre
		_tell([FX_ARC, next, at, to, by, amount])
		damage(next, amount, by, &"bal.barn")
		at = to


## Host: after a kill the ball turns to the next spirit, if its striker may
## still do that with this stroke.
func _chain(ball_id: int, body: RigidBody3D, at: Vector3, by: int) -> void:
	var most := roundi(_mod(by, &"slag.ketting"))
	var used: int = _chains.get(ball_id, 0)
	if used >= most:
		return
	var balls := ctx.service(&"balls")
	if balls == null or balls.ball_position(ball_id) == null or not balls.has_method("deflect_ball"):
		return
	var next := _nearest(at, chain_reach, {})
	if next < 0:
		return
	_chains[ball_id] = used + 1
	_spent.erase(ball_id)
	_cooldown.erase(Vector2i(ball_id, next))
	var target: Geest = _geesten[next]
	var from: Vector3 = balls.ball_position(ball_id)
	var speed := maxf(body.linear_velocity.length() if body != null else 0.0, chain_speed)
	var seconds := from.distance_to(target.centre) / speed
	# Lead it, and hold it up against gravity on the way.
	var lead := target.centre
	if target.pad != null and not target.stands:
		lead += (target.pad.forward_at(target.d) as Vector3) * target.soort.speed * target.slow_factor * seconds
	var fall := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var velocity := (lead - from) / maxf(seconds, 0.02) + Vector3.UP * fall * seconds * 0.5
	balls.deflect_ball(ball_id, velocity)
	_tell([FX_CHAINED, ball_id, from, target.centre, by, most - used - 1])


## The spirit nearest to a point within `reach`, not one of `had`; or -1.
func _nearest(at: Vector3, reach: float, had: Dictionary) -> int:
	var best := -1
	var best_far := reach * reach
	for id: int in _geesten:
		var geest: Geest = _geesten[id]
		if had.has(id) or geest.ending or geest.pad == null:
			continue
		var far := geest.centre.distance_squared_to(at)
		if far <= best_far:
			best_far = far
			best = id
	return best


func _mod(owner_id: int, key: StringName) -> float:
	var mods := ctx.service(&"mods")
	return float(mods.total(owner_id, key)) if mods != null and mods.has_method("total") else 0.0


## Host: how far a spirit that stands walks along its road this tick: toward
## its post and no further, once nothing moves it and it has rested. Brings it
## back sideways too.
func _to_post(geest: Geest, most: float, delta: float) -> float:
	if absf(geest.slide_d) > 0.01 or absf(geest.slide_o) > 0.01 or geest.pull_left > 0.0:
		geest.rest_left = post_rest_seconds
		return 0.0
	if geest.rest_left > 0.0:
		geest.rest_left -= delta
		return 0.0
	geest.base_o = move_toward(geest.base_o, geest.post_o, most)
	return clampf(geest.post_d - geest.d, -most, most)


func _end(geest: Geest, how: int, by: int, source: StringName) -> void:
	var id := geest.id
	_flush_fx()
	_geesten.erase(id)
	_cache_dirty = true
	var payload := [id, how, by, String(source)]
	ctx.net.broadcast(&"geesten:end", payload, false)
	# Drawn a fraction of a tick behind; go where it really is before going.
	geest.place(geest.d, geest.o, 0.0, false)
	_announce_end(geest, how, by, source)
	_set.despawn(id)


func _test_balls() -> void:
	var balls := ctx.service(&"balls")
	if balls == null or not balls.has_method("ball_ids") or not balls.has_method("ball_position"):
		return
	var seen := {}
	var fast := min_hit_speed / float(Engine.physics_ticks_per_second)
	for ball_id: int in balls.ball_ids():
		var found: Variant = balls.ball_position(ball_id)
		if found == null:
			continue
		var now: Vector3 = found
		var before: Vector3 = _ball_last.get(ball_id, now)
		_ball_last[ball_id] = now
		seen[ball_id] = true
		if before.distance_squared_to(now) < fast * fast:
			continue
		var middle := (before + now) * 0.5
		var half_span := before.distance_to(now) * 0.5
		for id: int in _geesten.keys():
			var geest: Geest = _geesten.get(id)
			if geest == null or geest.ending:
				continue
			var reach := geest.radius + ball_radius
			# Cheap rejection from above before the exact test.
			var dx := geest.centre.x - middle.x
			var dz := geest.centre.z - middle.z
			if dx * dx + dz * dz > (half_span + reach) * (half_span + reach):
				continue
			var closest := Geometry3D.get_closest_points_between_segments(before, now, geest.axis_bottom(), geest.axis_top())
			if closest[0].distance_squared_to(closest[1]) <= reach * reach:
				_ball_touch(geest, ball_id, null)
	for ball_id: int in _ball_last.keys():
		if not seen.has(ball_id):
			_ball_last.erase(ball_id)
			_striker.erase(ball_id)
			_armed.erase(ball_id)
			_spent.erase(ball_id)
			_chains.erase(ball_id)
	if _cooldown.size() > 512:
		for key: Vector2i in _cooldown.keys():
			if float(_cooldown[key]) < _clock:
				_cooldown.erase(key)


## Host: a ball touched a spirit. Decides through or off, damage and knock.
func _ball_touch(geest: Geest, ball_id: int, body: RigidBody3D) -> void:
	if geest.ending or geest.pad == null or _spent.has(ball_id):
		return
	var balls := ctx.service(&"balls")
	if balls == null or balls.ball_position(ball_id) == null:
		return  # it exploded earlier this tick
	var key := Vector2i(ball_id, geest.id)
	if float(_cooldown.get(key, -1.0)) > _clock:
		return
	if body == null:
		body = _ball_body(ball_id)
	var velocity := Vector3.ZERO
	if body != null:
		velocity = body.linear_velocity
	elif balls.has_method("ball_velocity"):
		var found: Variant = balls.ball_velocity(ball_id)
		velocity = found if found is Vector3 else Vector3.ZERO
	var speed := velocity.length()
	var mass := body.mass if body != null else default_ball_mass
	var smak := mass * speed
	# On the road under the ball, not at the height where it touched.
	var touched: Vector3 = body.global_position if body != null else geest.centre
	touched.y = geest.pad.point_at(geest.d).y
	if speed < min_hit_speed:
		_first_touch(ball_id, touched, smak)
		return
	_cooldown[key] = _clock + hit_cooldown
	var striker: int = _striker.get(ball_id, 0)
	var mods := ctx.service(&"mods")
	var bonus := 0.0
	var spared := 0.0
	if mods != null and mods.has_method("total"):
		bonus = float(mods.total(striker, &"slag.schade"))
		spared = clampf(float(mods.total(striker, &"slag.doorslag")), 0.0, 1.0)
	var boost := _boost(ball_id)
	var amount := smak * damage_per_smak * maxf(1.0 + bonus, 0.1) * float(boost["damage"])
	var direction := velocity / speed
	var soort := geest.soort
	var toughness := soort.toughness * float(boost["pass"])
	var came_from := geest.centre - direction * 4.0
	var shielded := geest.shields(came_from)
	if shielded:
		toughness *= soort.front_toughness
	var knock: float
	if smak > toughness:
		var left := smak - toughness * pass_cost * (1.0 - spared)
		velocity = direction * maxf(left / mass, min_hit_speed * 0.5)
		knock = smak * knock_per_smak
	else:
		var ball_at: Vector3 = body.global_position if body != null else geest.centre - direction * geest.radius
		# Off the side of the cylinder: away from the nearest point of its axis.
		var axis := Geometry3D.get_closest_point_to_segment(ball_at, geest.axis_bottom(), geest.axis_top())
		var normal := (ball_at - axis)
		normal = normal.normalized() if normal.length_squared() > 0.0001 else -direction
		if velocity.dot(normal) < 0.0:
			velocity = (velocity - 2.0 * velocity.dot(normal) * normal) * bounce * float(boost["rebound"])
		if velocity.length() < min_hit_speed:
			_spent[ball_id] = true
		knock = smak * stagger_per_smak
	knock *= 1.0 - soort.push_resistance
	var forward: Vector3 = geest.pad.forward_at(geest.d)
	var side: Vector3 = geest.pad.side_at(geest.d)
	geest.slide_d -= direction.dot(forward) * knock
	geest.slide_o += direction.dot(side) * knock * 0.6
	if body != null:
		body.linear_velocity = velocity
	elif balls.has_method("deflect_ball"):
		balls.deflect_ball(ball_id, velocity)
	if str(boost["kind"]) != "":
		var told := [FX_STRUCK, geest.id, striker, boost["kind"], amount, boost["flown"], boost["rolled"], boost["heat"]]
		_fx_out.append(told)
		_tell_struck(geest, told)
	var at := geest.centre
	damage(geest.id, amount, striker, &"bal", came_from)
	# What came through: an impact makes up for what a shield held back.
	var had := amount * (soort.front_share if shielded else 1.0)
	_ball_spirits(geest, had, striker)
	var beaten := geest.ending
	_first_touch(ball_id, touched, smak, geest.id, had)
	if beaten:
		_chain(ball_id, body, at, striker)


## Host: a ball touched something. The first time since its stroke it explodes
## there, if the stroke makes an impact, and is gone. `struck` is the spirit it
## hit directly, for `had` damage, or -1.
func _first_touch(ball_id: int, at: Vector3, smak: float, struck: int = -1, had: float = 0.0) -> void:
	if not _armed.erase(ball_id):
		return
	var factor := float(_boost(ball_id)["impact"])
	if factor <= 0.0:
		return
	_impact(at, smak, _striker.get(ball_id, 0), factor, struck, had)
	var balls := ctx.service(&"balls")
	if balls != null and balls.has_method("remove_ball"):
		balls.remove_ball(ball_id)


## Host: the explosion of a stroke. Pulls now, hurts when the pull is over.
## `factor` is the stroke's boost.impact.
func _impact(at: Vector3, smak: float, by: int, factor: float, struck: int, had: float) -> void:
	var mods := ctx.service(&"mods")
	var wider := 0.0
	var harder := 0.0
	var stronger := 0.0
	if mods != null and mods.has_method("total"):
		wider = float(mods.total(by, &"slag.inslag"))
		harder = float(mods.total(by, &"slag.schade"))
		stronger = float(mods.total(by, &"slag.zuig"))
	var radius := impact_radius * maxf(1.0 + wider, 0.1)
	pull(at, suck_radius, suck_metres * maxf(1.0 + stronger, 0.0), by)
	_impacts.append({
		"pos": at, "radius": radius, "by": by, "struck": struck, "had": had, "at": _clock + maxf(suck_seconds, 0.0),
		"amount": smak * damage_per_smak * maxf(1.0 + harder, 0.1) * impact_share * factor,
	})
	ctx.net.broadcast(&"geesten:impact", [at, radius, by, smak])


func _hurt_due() -> void:
	for index in range(_impacts.size() - 1, -1, -1):
		var impact: Dictionary = _impacts[index]
		if float(impact["at"]) > _clock:
			continue
		_impacts.remove_at(index)
		var at: Vector3 = impact["pos"]
		var radius: float = impact["radius"]
		for id in in_range(at, radius):
			var geest: Geest = _geesten.get(id)
			if geest == null:
				continue
			var off := Vector2(geest.centre.x - at.x, geest.centre.z - at.z).length() / radius
			var amount := float(impact["amount"]) * lerpf(1.0, impact_edge, clampf(off, 0.0, 1.0))
			if id == int(impact["struck"]):
				amount -= float(impact["had"])
			damage(id, amount, int(impact["by"]), &"slag.inslag")


## Host: what the stroke this ball is in makes of it.
func _boost(ball_id: int) -> Dictionary:
	var stroke := ctx.service(&"stroke")
	if stroke == null or not stroke.has_method("boost"):
		return PLAIN_BOOST
	return (stroke.boost(ball_id) as Dictionary).merged(PLAIN_BOOST)


## Every peer: a struck ball hit this spirit; `told` is an FX_STRUCK entry.
func _tell_struck(geest: Geest, told: Array) -> void:
	ctx.bus.emit(&"mob.struck", {
		"id": geest.id, "pos": geest.centre, "by": int(told[2]), "stroke": str(told[3]),
		"amount": float(told[4]), "flown": float(told[5]), "rolled": float(told[6]), "heat": float(told[7]),
	})


func _ball_body(ball_id: int) -> RigidBody3D:
	var balls := ctx.service(&"balls")
	if balls == null:
		return null
	var found: Variant = balls.ball_position(ball_id)
	if found == null:
		return null
	var sphere := SphereShape3D.new()
	sphere.radius = 0.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, found)
	query.collision_mask = Layers.BODY
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 8):
		var collider: Object = hit.get("collider")
		if collider is RigidBody3D and int(collider.get_meta(&"ball_id", -1)) == ball_id:
			return collider
	return null


func _on_raak(body: Node3D, geest: Geest) -> void:
	if ctx == null or not ctx.net.is_host() or not (body is RigidBody3D) or not body.has_meta(&"ball_id"):
		return
	_ball_touch(geest, int(body.get_meta(&"ball_id")), body)


func _flush_fx() -> void:
	if _fx_out.is_empty():
		return
	ctx.net.broadcast(&"geesten:fx", _fx_out, false)
	_fx_out = []


## Host: one entry for every peer, this one at once.
func _tell(entry: Array) -> void:
	_fx_out.append(entry)
	_hear(entry)


## Every peer: a spirit's own events, from an entry of "geesten:fx".
func _hear(entry: Array) -> void:
	match int(entry[0]):
		FX_BURST:
			ctx.bus.emit(&"mob.burst", {"pos": entry[1], "radius": entry[2], "by": entry[3], "amount": entry[4]})
		FX_CHAINED:
			ctx.bus.emit(&"mob.chained", {"ball": entry[1], "pos": entry[2], "to": entry[3], "by": entry[4], "left": entry[5]})
		FX_ARC:
			ctx.bus.emit(&"mob.arc", {"id": entry[1], "from": entry[2], "pos": entry[3], "by": entry[4], "amount": entry[5]})
		FX_BLOCKED, FX_BURNING:
			var geest: Geest = _geesten.get(int(entry[1]))
			if geest == null:
				return
			if int(entry[0]) == FX_BLOCKED:
				ctx.bus.emit(&"mob.blocked", {"id": geest.id, "kind": geest.soort.id, "pos": geest.shield_at(),
						"by": entry[3], "amount": entry[2]})
			else:
				ctx.bus.emit(&"mob.burning", {"id": geest.id, "pos": geest.centre, "seconds": entry[2], "by": entry[3]})


# --- every peer ------------------------------------------------------------

func _process(delta: float) -> void:
	if ctx == null:
		return
	if ctx.net.is_host():
		var fraction := Engine.get_physics_interpolation_fraction()
		for id: int in _geesten:
			var geest: Geest = _geesten[id]
			geest.drawn_stray = geest.prev_stray.lerp(geest.shown_stray, fraction)
			geest.place(lerpf(geest.prev_d, geest.d, fraction), lerpf(geest.prev_o, geest.o, fraction), delta, false)
		return
	var render_tick := ctx.net.host_tick() - delay_ticks
	_cache_dirty = true
	for id: int in _geesten:
		var geest: Geest = _geesten[id]
		if geest.pad == null:
			geest.pad = _pad(geest.lane)
			if geest.pad == null:
				continue
		var at := geest.sample(render_tick)
		geest.d = at.x
		geest.o = at.y
		geest.drawn_stray = geest.stray
		geest.place(at.x, at.y, delta, true)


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
	geest.d = float(data.get("d", 0.0))
	geest.o = float(data.get("o", 0.0))
	geest.base_o = geest.o
	geest.prev_d = geest.d
	geest.prev_o = geest.o
	geest.hp = float(data.get("hp", soort.hp))
	geest.max_hp = float(data.get("mhp", soort.hp))
	geest.stands = bool(data.get("post", false))
	geest.post_d = geest.d
	geest.post_o = geest.o
	geest.act = data.get("a", &"")
	geest.stray = data.get("st", Vector3.ZERO)
	geest.shown_stray = geest.stray
	geest.prev_stray = geest.stray
	geest.drawn_stray = geest.stray
	geest.burden = int(data.get("b", 0))
	geest.pad = _pad(geest.lane)
	geest.visible = false
	geest.name = "Geest%d" % id
	add_child(geest)
	var raak := geest.raak
	raak.collision_layer = Layers.MOB
	raak.collision_mask = Layers.BODY
	raak.monitoring = ctx.net.is_host()
	if ctx.net.is_host():
		raak.body_entered.connect(_on_raak.bind(geest))
	else:
		geest.push_sample(ctx.net.host_tick(), geest.d, geest.o, geest.stray)
	_geesten[id] = geest
	_cache_dirty = true
	if geest.pad != null:
		geest.centre = geest.origin_at(geest.d, geest.o) + geest.stray + Vector3.UP * geest.centre_height
		geest.place(geest.d, geest.o, 0.0, false)
	ctx.bus.emit(&"mob.spawned", {"id": id, "kind": kind, "pos": geest.centre})


func _on_despawn(id: int) -> void:
	var geest: Geest = _geesten.get(id)
	_geesten.erase(id)
	_cache_dirty = true
	if geest != null and not geest.ending:
		geest.queue_free()


func _refresh(id: int, data: Dictionary) -> Dictionary:
	var geest: Geest = _geesten.get(id)
	if geest == null:
		return data
	var fresh := data.duplicate()
	fresh["d"] = geest.d
	fresh["o"] = geest.o
	fresh["hp"] = geest.hp
	fresh["a"] = geest.act
	fresh["st"] = geest.stray
	fresh["b"] = geest.burden
	return fresh


func _on_fx(_sender: int, payload: Variant) -> void:
	for entry: Array in payload:
		if int(entry[0]) >= FX_BLOCKED:
			_hear(entry)
			continue
		var geest: Geest = _geesten.get(int(entry[1]))
		if geest == null:
			continue
		if int(entry[0]) == FX_HIT:
			geest.hp = float(entry[5])
			geest.hit_fx(float(entry[2]))
			ctx.bus.emit(&"mob.hit", {
				"id": geest.id, "kind": geest.soort.id, "pos": geest.centre, "amount": float(entry[2]),
				"by": int(entry[3]), "source": StringName(entry[4]), "left": geest.hp,
			})
		elif int(entry[0]) == FX_STRUCK:
			_tell_struck(geest, entry)
		else:
			ctx.bus.emit(&"mob.pushed", {"id": geest.id, "pos": geest.centre, "metres": float(entry[2])})


func _on_impact(_sender: int, payload: Variant) -> void:
	ctx.bus.emit(&"mob.impact", {"pos": payload[0], "radius": payload[1], "by": payload[2], "smak": payload[3]})


func _on_end(_sender: int, payload: Variant) -> void:
	var geest: Geest = _geesten.get(int(payload[0]))
	if geest == null:
		return
	_geesten.erase(geest.id)
	_cache_dirty = true
	if int(payload[1]) == END_DIED:
		geest.hp = 0.0
	_announce_end(geest, int(payload[1]), int(payload[2]), StringName(payload[3]))


func _announce_end(geest: Geest, how: int, by: int, source: StringName) -> void:
	if how == END_DIED:
		ctx.bus.emit(&"mob.died", {
			"id": geest.id, "kind": geest.soort.id, "pos": geest.centre,
			"by": by, "source": source, "reward": geest.soort.reward,
		})
		geest.die_fx()
	else:
		ctx.bus.emit(&"mob.leaked", {
			"id": geest.id, "kind": geest.soort.id, "pos": geest.centre, "steals": geest.soort.steals,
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
		var ball := int(data.get("ball", -1))
		_striker[ball] = int(data.get("peer", 0))
		_armed[ball] = true
		_spent.erase(ball)
		_chains.erase(ball)


func _on_landed(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var velocity: Vector3 = data.get("vel", Vector3.ZERO)
	var smak := float(data.get("mass", default_ball_mass)) * velocity.length()
	_first_touch(int(data.get("ball", -1)), data.get("pos", Vector3.ZERO), smak)


func _on_reset(_data: Dictionary) -> void:
	clear()
	_striker.clear()
	_armed.clear()
	_spent.clear()
	_chains.clear()
	_cooldown.clear()


func _find_pads() -> void:
	_pads.clear()
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return
	for node: Variant in arena.markers(&"pad"):
		if node is Node and node.has_method("point_at"):
			_pads.append(node)
	_pads.sort_custom(func(a: Node, b: Node) -> bool: return int(a.get("lane")) < int(b.get("lane")))
	for id: int in _geesten:
		var geest: Geest = _geesten[id]
		if geest.pad == null or not is_instance_valid(geest.pad):
			geest.pad = _pad(geest.lane)


func _pad(lane: int) -> Node:
	for pad in _pads:
		if not is_instance_valid(pad):
			_find_pads()
			break
	if _pads.is_empty():
		_find_pads()
	for pad in _pads:
		if int(pad.get("lane")) == lane:
			return pad
	return _pads[0] if not _pads.is_empty() else null


# --- stream ----------------------------------------------------------------

func _encode() -> Array:
	var packets: Array = []
	var buffer := StreamPeerBuffer.new()
	var count := 0
	for id: int in _geesten:
		var geest: Geest = _geesten[id]
		buffer.put_u32(id)
		buffer.put_float(geest.d)
		buffer.put_16(int(clampf(geest.o * 1000.0, -32000.0, 32000.0)))
		buffer.put_float(geest.hp)
		var strays := not geest.stray.is_zero_approx()
		var flags := FLAG_COLD if geest.cold else 0
		flags |= FLAG_WARDED if geest.warded else 0
		flags |= FLAG_BURNING if geest.burning else 0
		flags |= FLAG_STRAYS if strays else 0
		flags |= FLAG_FACES if geest.faces else 0
		buffer.put_u8(flags)
		buffer.put_u8(ACTS.find(geest.act) | geest.burden << 5)
		if strays:
			for part in 3:
				buffer.put_16(int(clampf(geest.stray[part] * 500.0, -32000.0, 32000.0)))
		if geest.faces:
			buffer.put_u8(int(wrapf(geest.face_yaw, 0.0, TAU) / TAU * 255.0))
		count += 1
		if count == PER_PACKET:
			packets.append(buffer.data_array)
			buffer = StreamPeerBuffer.new()
			count = 0
	if count > 0:
		packets.append(buffer.data_array)
	return packets


func _decode(bytes: PackedByteArray, host_tick: int) -> void:
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	while buffer.get_available_bytes() >= 16:
		var id := buffer.get_u32()
		var at_d := buffer.get_float()
		var at_o := buffer.get_16() / 1000.0
		var health := buffer.get_float()
		var flags := buffer.get_u8()
		var doing := buffer.get_u8()
		var strays := Vector3.ZERO
		if flags & FLAG_STRAYS:
			for part in 3:
				strays[part] = buffer.get_16() / 500.0
		var looks := buffer.get_u8() / 255.0 * TAU if flags & FLAG_FACES else 0.0
		var geest: Geest = _geesten.get(id)
		if geest == null:
			continue
		geest.push_sample(float(host_tick), at_d, at_o, strays)
		geest.hp = health
		geest.cold = (flags & FLAG_COLD) != 0
		geest.warded = (flags & FLAG_WARDED) != 0
		geest.burning = (flags & FLAG_BURNING) != 0
		geest.faces = (flags & FLAG_FACES) != 0
		geest.face_yaw = looks
		geest.act = ACTS[mini(doing & 31, ACTS.size() - 1)]
		geest.burden = mini(doing >> 5, STOFFEN.size() - 1)
