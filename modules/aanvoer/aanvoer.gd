extends "res://core/module.gd"
## The supply. Towers eat balls of a stof (iron, peat, amber); this module
## makes those balls come out of the ground, sees them reach a tower, and runs
## the mills that strike them on.
##
## While this module is in a ruleset the towers need food. Without it they work
## for nothing.
##
## Veins: every Ader in the level (group "ader") puts out a ball of its stof
## each `every_seconds`, until `ready_max` lie around it. A tower with role
## "gat" near it makes it faster.
##
## Feeding (host): a ball of a stof that comes within the mouth of a tower that
## eats it is gone and counts as food. How far it came from where a kolver
## struck it makes it worth more: `raak` once, `verre` from `far_metres`,
## `kanjer` from `kanjer_metres`. The ball is looked at a little ahead of where
## it is, so it is eaten before it bounces off the tower, or explodes there.
##
## Mills (host): a tower with role "molen" catches any ball of a stof in its
## mouth, holds it, and strikes it to the hungriest tower that eats it. When
## that one is out of its reach, or behind something, the ball goes to the next
## mill on the shortest way there. A tower with role "schuur" does the same and
## also takes what nobody needs now. Balls on their way are counted, so not
## every mill feeds the same tower. A mill's ball counts once, however far.
##
## Uses services "arena" (markers "ader"), "balls" (ball_ids, ball_kind,
## ball_position, ball_velocity, ball_in_play, spawn_ball, remove_ball),
## "towers" (ids, info, feed), "kolvers" (kolver_count, peer_ids, position_of)
## and "mods":
##   voer.waarde   a ball this kolver struck is worth this much more
##   voer.ver      distances count this much longer
##   voer.delen    this share also goes to towers within `share_metres`
##   voer.rondje   feeding makes kolvers near the tower this much faster
##   ziel.voer     a spirit beaten with the ball puts so many shots in the
##                 nearest hungry tower
##   molen.tempo, molen.bereik     of the mill's builder and the team
##   molen.drijf, molen.boog       1: the team's mills strike flat, or high
## Service "supply":
##   stoffen() -> Array[Dictionary]  [{id, label, colour, icon}]
##   stof_of(ball) -> String         "" when a ball is no stof
##   veins() -> Array[Dictionary]    [{stof, pos, ready, ready_max}]
##   demand() -> Dictionary          stof -> how many balls the towers have room for (host)
##   held(tower) -> int              balls in a mill
##   routes(pos, height, metres) -> Array[Dictionary]  [{id, pos, clear}] the
##                                   mills and mouths a mill at pos would reach
## Bus: emits "supply.ball" {ball, stof, pos}, "relay.caught" {id, stof, held},
## "relay.struck" {id, ball, stof, from, to, held} on every peer. The food
## itself is "tower.fed" of the towers. Reacts to "stroke.struck" (who struck
## a ball, and where), "mob.died", "tower.*", "structure.*" and "match.reset".
## Net: events "aanvoer:ball", "aanvoer:caught", "aanvoer:struck".

const Layers = preload("res://core/layers.gd")
const Worp = preload("res://modules/aanvoer/worp.gd")

const RAAK := &"raak"
const VERRE := &"verre"
const KANJER := &"kanjer"

## Everything towers can eat.
@export var stoffen_lijst: Array[Stof] = []

@export_group("Distance")
## From so many metres a stroke is a "verre raak".
@export_range(1.0, 200.0, 1.0) var far_metres := 30.0
@export_range(1.0, 20.0, 0.25) var far_worth := 2.0
## From so many metres it is a "kanjer".
@export_range(1.0, 300.0, 1.0) var kanjer_metres := 60.0
@export_range(1.0, 20.0, 0.25) var kanjer_worth := 3.0
## A ball is looked at this many ticks ahead of where it is.
@export_range(0.0, 5.0, 0.1) var look_ahead := 1.6

@export_group("Veins")
## Every kolver past the first makes every vein this much faster.
@export_range(0.0, 2.0, 0.05) var haste_per_extra_player := 0.3
## However many gaten stand near it, a vein gets no faster than this much.
@export_range(0.0, 10.0, 0.1) var haste_max := 2.0
## A ball that rolls this far from its vein before anyone has struck it is
## gone, and the vein gives another: a vein on a slope never floods the level.
@export_range(1.0, 60.0, 0.5) var stray_metres := 7.0

@export_group("Mills")
## Metres per second over the ground of an ordinary stroke of a mill.
@export_range(5.0, 80.0, 0.5) var relay_speed := 21.0
## The same for molen.drijf (flat and hard) and molen.boog (high).
@export_range(5.0, 80.0, 0.5) var drijf_speed := 34.0
@export_range(5.0, 80.0, 0.5) var boog_speed := 16.0
## Seconds in the air on top of what the speed asks for: more is higher.
@export_range(0.0, 5.0, 0.05) var relay_lift := 0.6
@export_range(0.0, 5.0, 0.05) var drijf_lift := 0.12
@export_range(0.0, 5.0, 0.05) var boog_lift := 1.6
## A mill that finds something in the way tries a flight this much longer.
@export_range(0.0, 5.0, 0.1) var second_try := 1.4
## What one more mill on the way counts for, against a tower that is fuller.
@export_range(0.0, 1.0, 0.01) var hop_price := 0.08
## A ball that lies still is picked up by a mill from this much further, so a
## mill beside a vein empties all of it.
@export_range(0.0, 10.0, 0.1) var lying_reach := 2.2
## Metres from the middle of a mill where a struck ball starts.
@export_range(0.0, 5.0, 0.1) var tee_out := 1.7

@export_group("Helping")
## Metres around a fed tower in which voer.delen finds others.
@export_range(0.0, 40.0, 0.5) var share_metres := 8.0
## Metres around a fed tower in which kolvers get voer.rondje, and for how long.
@export_range(0.0, 60.0, 0.5) var round_metres := 12.0
@export_range(0.0, 60.0, 0.5) var round_seconds := 6.0
## Metres in which ziel.voer looks for a hungry tower.
@export_range(0.0, 200.0, 1.0) var soul_metres := 45.0

## Seconds between two looks at which towers there are.
const REFRESH := 0.25
## Seconds a way between two mills is trusted before it is looked at again.
const TRUST := 6.0
## Balls that lie still are looked at once in so many ticks.
const STILL_TICKS := 12


## A place where a ball can go: a tower that eats, or a mill.
class Mouth:
	var id := -1
	var stof := ""
	var role := ""
	var by := 0
	var pos := Vector3.ZERO
	var radius := 2.0
	var top := 5.0
	var height := 3.0
	var food := 0.0
	var food_max := 0.0
	var per_ball := 1.0
	var reach := 0.0
	var seconds := 1.0
	var hold := 0
	var tee := 2.0
	var haste := 0.0
	var at_work := true


## A vein of the level and when it gives again.
class Vein:
	var marker: Node3D
	var clock := 0.0
	var fresh := true
	var balls: Array[int] = []  # host: what it gave and nobody has struck


var _by_id: Dictionary = {}        # stof id -> Stof
var _veins: Array[Vein] = []

# host
var _mouths: Dictionary = {}       # tower id -> Mouth
var _due := 0.0                    # until the next refresh
var _now := 0.0
var _tick := 0
var _struck: Dictionary = {}       # ball -> {by, from, mill, to, until}
var _held: Dictionary = {}         # mill -> Array of stof ids
var _ready_at: Dictionary = {}     # mill -> when it may strike again
var _coming: Dictionary = {}       # tower -> Array of times at which a ball is lost
var _ways: Dictionary = {}         # Vector2i(from, to) -> {seconds, until}
var _rounds: Dictionary = {}       # peer -> when their speed ends

# every peer
var _shown_held: Dictionary = {}   # mill -> int


func _module_setup() -> void:
	for stof in stoffen_lijst:
		if stof != null:
			_by_id[stof.id] = stof
	ctx.net.on_event(&"aanvoer:ball", func(_sender: int, data: Variant) -> void:
		ctx.bus.emit(&"supply.ball", data as Dictionary))
	ctx.net.on_event(&"aanvoer:caught", _on_caught)
	ctx.net.on_event(&"aanvoer:struck", _on_relayed)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.bus.on(&"stroke.struck", _host_on_struck)
	ctx.bus.on(&"mob.died", _host_on_died)
	ctx.bus.on(&"match.reset", _on_reset)
	for event: StringName in [&"tower.built", &"tower.ready", &"tower.sold", &"structure.built", &"structure.removed"]:
		ctx.bus.on(event, _on_world_changed)
	ctx.bus.on(&"tower.sold", func(data: Dictionary) -> void:
		_shown_held.erase(int(data.get("id", -1))))
	ctx.provide(&"supply", self)
	_find_veins()


# --- service ---------------------------------------------------------------

func stoffen() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for stof in stoffen_lijst:
		if stof != null:
			out.append({"id": stof.id, "label": stof.label, "colour": stof.colour, "icon": stof.icon})
	return out


func stof_of(ball: int) -> String:
	var balls := ctx.service(&"balls")
	if balls == null or not balls.has_method("ball_kind"):
		return ""
	var kind := str(balls.ball_kind(ball))
	return kind if _by_id.has(kind) else ""


func veins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for vein in _veins:
		if is_instance_valid(vein.marker):
			out.append({
				"stof": str(vein.marker.get("stof")), "pos": vein.marker.global_position,
				"ready": _lying(vein), "ready_max": int(vein.marker.get("ready_max")),
			})
	return out


func demand() -> Dictionary:
	var out := {}
	for id: int in _mouths:
		var mouth: Mouth = _mouths[id]
		if mouth.stof != "":
			out[mouth.stof] = float(out.get(mouth.stof, 0.0)) + maxf(mouth.food_max - _expected(mouth), 0.0) / mouth.per_ball
	return out


func held(tower: int) -> int:
	return int(_shown_held.get(tower, 0))


func routes(pos: Vector3, height: float, metres: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var towers := ctx.service(&"towers")
	if towers == null:
		return out
	for id: int in towers.ids():
		var info: Dictionary = towers.info(id)
		if str(info.get("stof", "")) == "" and str(info.get("role", "")) in ["", "gat"]:
			continue
		var there: Vector3 = info["pos"]
		if _flat(there - pos).length() > metres:
			continue
		var target := there + Vector3.UP * _aim_height(float(info.get("height", 3.0)), str(info.get("role", "")))
		out.append({"id": id, "pos": there, "clear": _flight(pos, height, target, -1, id) > 0.0})
	return out


func debug_text() -> String:
	var full := 0
	for id: int in _shown_held:
		full += int(_shown_held[id])
	return "aanvoer: %d veins, %d mouths, %d held" % [_veins.size(), _mouths.size(), full]


# --- host: every tick --------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.net.is_host():
		return
	_now += delta
	_tick += 1
	_due -= delta
	if _due <= 0.0:
		_due = REFRESH
		_refresh_mouths()
		_end_rounds()
	_run_veins(delta)
	_sweep(delta)
	_run_mills()


func _refresh_mouths() -> void:
	var towers := ctx.service(&"towers")
	var seen: Dictionary = {}
	if towers != null:
		for id: int in towers.ids():
			var info: Dictionary = towers.info(id)
			var stof := str(info.get("stof", ""))
			var role := str(info.get("role", ""))
			if not bool(info.get("ready", false)) or (stof == "" and role == ""):
				continue
			var mouth: Mouth = _mouths.get(id)
			if mouth == null:
				mouth = Mouth.new()
				mouth.id = id
				_mouths[id] = mouth
			seen[id] = true
			var relay: Dictionary = info.get("relay", {})
			mouth.stof = stof
			mouth.role = role
			mouth.by = int(info.get("by", 0))
			mouth.pos = info["pos"]
			mouth.radius = float(info.get("mouth", 2.5))
			mouth.top = float(info.get("mouth_top", 5.0))
			mouth.height = float(info.get("height", 3.0))
			mouth.food = float(info.get("load", 0.0))
			mouth.food_max = float(info.get("load_max", 0.0))
			mouth.per_ball = maxf(float(info.get("shots_per_ball", 1)), 1.0)
			mouth.reach = float(relay.get("range", 0.0)) * maxf(1.0 + _mod(mouth.by, &"molen.bereik"), 0.1)
			mouth.seconds = float(relay.get("seconds", 1.0)) / maxf(1.0 + _mod(mouth.by, &"molen.tempo"), 0.1)
			mouth.hold = int(relay.get("hold", 0))
			mouth.tee = float(relay.get("height", 2.0))
			mouth.haste = float(relay.get("haste", 0.0))
			mouth.at_work = bool(info.get("awake", true))
	for id: int in _mouths.keys():
		if not seen.has(id):
			_mouths.erase(id)
			_held.erase(id)
			_ready_at.erase(id)
			_coming.erase(id)


# --- host: veins --------------------------------------------------------------

func _find_veins() -> void:
	_veins.clear()
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return
	for marker: Node in arena.markers(&"ader"):
		if marker is Node3D and _by_id.has(str(marker.get("stof"))):
			var vein := Vein.new()
			vein.marker = marker
			_veins.append(vein)


func _run_veins(delta: float) -> void:
	var balls := ctx.service(&"balls")
	if balls == null or not balls.has_method("ball_kind"):
		return
	for vein in _veins:
		if not is_instance_valid(vein.marker):
			continue
		if vein.fresh:
			vein.fresh = false
			for index in mini(int(vein.marker.get("ready_at_start")), int(vein.marker.get("ready_max"))):
				_give(vein, balls)
			continue
		vein.clock += delta * _haste_of(vein.marker)
		var every := maxf(float(vein.marker.get("every_seconds")), 0.1)
		if vein.clock < every:
			continue
		if _lying(vein) >= int(vein.marker.get("ready_max")):
			vein.clock = every  # the next comes as soon as one is taken
			continue
		vein.clock -= every
		_give(vein, balls)


func _haste_of(marker: Node3D) -> float:
	var players := 1
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null and kolvers.has_method("kolver_count"):
		players = maxi(int(kolvers.kolver_count()), 1)
	var more := 0.0
	for id: int in _mouths:
		var mouth: Mouth = _mouths[id]
		if mouth.role == "gat" and _flat(mouth.pos - marker.global_position).length() <= mouth.reach:
			more += mouth.haste
	return (1.0 + haste_per_extra_player * float(players - 1)) * (1.0 + minf(more, haste_max))


## Balls a vein gave that still lie ready beside it. What strayed too far goes.
func _lying(vein: Vein) -> int:
	var balls := ctx.service(&"balls")
	if balls == null:
		return 0
	var middle := vein.marker.global_position
	var far := maxf(stray_metres, float(vein.marker.get("spread")) + 1.0)
	var kept: Array[int] = []
	for ball in vein.balls:
		var at: Variant = balls.ball_position(ball)
		if not (at is Vector3) or _struck.has(ball):
			continue
		if _flat((at as Vector3) - middle).length() > far:
			balls.remove_ball(ball)
			continue
		kept.append(ball)
	vein.balls = kept
	return kept.size()


func _give(vein: Vein, balls: Object) -> void:
	var marker := vein.marker
	var angle := randf() * TAU
	var out := Vector3(sin(angle), 0.0, cos(angle)) * float(marker.get("spread")) * sqrt(randf_range(0.1, 1.0))
	var at := marker.global_position + out
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 4.0, Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		at = hit["position"]
	at += Vector3.UP * 0.4
	var stof := str(marker.get("stof"))
	var ball := int(balls.spawn_ball(at, Vector3.ZERO, stof))
	if ball >= 0:
		vein.balls.append(ball)
		ctx.net.broadcast(&"aanvoer:ball", {"ball": ball, "stof": stof, "pos": at})


# --- host: a ball reaches a mouth ----------------------------------------------

func _host_on_struck(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var ball := int(data.get("ball", -1))
	var balls := ctx.service(&"balls")
	if balls == null or stof_of(ball) == "":
		return
	var at: Variant = balls.ball_position(ball)
	if at is Vector3:
		_struck[ball] = {"by": int(data.get("peer", 0)), "from": at, "mill": -1, "to": -1, "until": 0.0}


func _sweep(delta: float) -> void:
	var balls := ctx.service(&"balls")
	if balls == null or not balls.has_method("ball_kind"):
		return
	var here: Dictionary = {}
	for ball: int in balls.ball_ids():
		var stof := stof_of(ball)
		if stof == "":
			continue
		here[ball] = true
		if _mouths.is_empty() or (not balls.ball_in_play(ball) and (ball + _tick) % STILL_TICKS != 0):
			continue
		var at: Variant = balls.ball_position(ball)
		var velocity: Variant = balls.ball_velocity(ball)
		if not (at is Vector3):
			continue
		var next: Vector3 = at
		if velocity is Vector3:
			next += (velocity as Vector3) * delta * look_ahead
		_offer(balls, ball, stof, at, next, balls.ball_in_play(ball))
	for ball: int in _struck.keys():
		if not here.has(ball):
			_struck.erase(ball)


## The first mouth between `from` and `to` that takes this ball gets it.
func _offer(balls: Object, ball: int, stof: String, from: Vector3, to: Vector3, moving: bool) -> void:
	var known: Dictionary = _struck.get(ball, {})
	var own := int(known.get("mill", -1))
	var bound := int(known.get("to", -1))
	if bound >= 0 and float(known.get("until", 0.0)) < _now:
		bound = -1  # it missed: whoever is near may have it
		own = -1
	for id: int in _mouths:
		var mouth: Mouth = _mouths[id]
		var wider := lying_reach if not moving and mouth.role != "" else 0.0
		if id == own or not _passes(mouth, from, to, wider):
			continue
		if mouth.stof == stof:
			if _eat(mouth, stof, known):
				_struck.erase(ball)
				balls.remove_ball(ball)
				return
		elif mouth.role == "molen" or mouth.role == "schuur":
			if bound >= 0 and bound != id:
				continue
			var store: Array = _held.get_or_add(id, [])
			if store.size() >= mouth.hold:
				continue
			store.append(stof)
			_struck.erase(ball)
			balls.remove_ball(ball)
			ctx.net.broadcast(&"aanvoer:caught", {"id": id, "stof": stof, "held": store.size()})
			return


## Does the way from `from` to `to` come through this mouth, an upright
## cylinder around the tower?
func _passes(mouth: Mouth, from: Vector3, to: Vector3, wider: float) -> bool:
	var a := _flat(from - mouth.pos)
	var way := _flat(to - from)
	var part := 0.0
	if way.length_squared() > 0.0001:
		part = clampf(-a.dot(way) / way.length_squared(), 0.0, 1.0)
	if (a + way * part).length() > mouth.radius + wider:
		return false
	var y := lerpf(from.y, to.y, part) - mouth.pos.y
	return y > -0.6 and y < mouth.top


func _eat(mouth: Mouth, stof: String, known: Dictionary) -> bool:
	var towers := ctx.service(&"towers")
	if towers == null:
		return false
	var by := int(known.get("by", 0))
	var struck := by > 0 and int(known.get("mill", -1)) < 0
	var metres := 0.0
	var call := RAAK
	var worth := 1.0
	if struck:
		metres = _flat(mouth.pos - (known["from"] as Vector3)).length() * (1.0 + _mod(by, &"voer.ver"))
		if metres >= kanjer_metres:
			call = KANJER
			worth = kanjer_worth
		elif metres >= far_metres:
			call = VERRE
			worth = far_worth
		worth *= maxf(1.0 + _mod(by, &"voer.waarde"), 0.1)
	if not towers.feed(mouth.id, stof, worth, by, metres, call):
		return false
	mouth.food = float(towers.info(mouth.id).get("load", mouth.food))
	_arrived(mouth.id)
	if struck:
		_share(towers, mouth, worth * _mod(by, &"voer.delen"), by)
		_round(mouth.pos, _mod(by, &"voer.rondje"))
	return true


func _share(towers: Object, fed: Mouth, worth: float, by: int) -> void:
	if worth <= 0.0:
		return
	for id: int in _mouths:
		var mouth: Mouth = _mouths[id]
		if id != fed.id and mouth.stof != "" and _flat(mouth.pos - fed.pos).length() <= share_metres:
			towers.feed(id, mouth.stof, worth, by)


## A round for everyone: kolvers near the tower run faster for a while.
func _round(at: Vector3, bonus: float) -> void:
	var mods := ctx.service(&"mods")
	var kolvers := ctx.service(&"kolvers")
	if bonus <= 0.0 or mods == null or kolvers == null or not kolvers.has_method("peer_ids"):
		return
	for peer: int in kolvers.peer_ids():
		var feet: Variant = kolvers.position_of(peer)
		if feet is Vector3 and (feet as Vector3).distance_to(at) <= round_metres:
			if not _rounds.has(peer):
				mods.set_source(peer, &"aanvoer.rondje", {"loop.snelheid": bonus})
			_rounds[peer] = _now + round_seconds


func _end_rounds() -> void:
	var mods := ctx.service(&"mods")
	for peer: int in _rounds.keys():
		if float(_rounds[peer]) <= _now:
			_rounds.erase(peer)
			if mods != null:
				mods.set_source(peer, &"aanvoer.rondje", {})


## ziel.voer: a spirit beaten with the ball feeds the nearest hungry tower.
func _host_on_died(data: Dictionary) -> void:
	if not ctx.net.is_host() or str(data.get("source", "")).begins_with("toren."):
		return
	var by := int(data.get("by", 0))
	var shots := _mod(by, &"ziel.voer") if by > 0 else 0.0
	var towers := ctx.service(&"towers")
	var at: Variant = data.get("pos")
	if shots <= 0.0 or towers == null or not (at is Vector3):
		return
	var best: Mouth = null
	var best_way := soul_metres
	for id: int in _mouths:
		var mouth: Mouth = _mouths[id]
		if mouth.stof == "" or mouth.food + shots > mouth.food_max:
			continue
		var way := _flat(mouth.pos - (at as Vector3)).length()
		if way < best_way:
			best_way = way
			best = mouth
	if best != null and towers.feed(best.id, best.stof, shots / best.per_ball, by):
		best.food += shots


# --- host: mills ---------------------------------------------------------------

func _run_mills() -> void:
	for id: int in _held:
		var store: Array = _held[id]
		if store.is_empty() or float(_ready_at.get(id, 0.0)) > _now:
			continue
		var mill: Mouth = _mouths.get(id)
		if mill == null or not mill.at_work:
			continue
		var sent := false
		for index in store.size():
			var stof := str(store[index])
			if store.find(stof) != index:
				continue  # the same stof has no better way than the first one
			var way := _route(mill, stof)
			if way.is_empty():
				continue
			store.remove_at(index)
			_relay(mill, stof, way, store.size())
			sent = true
			break
		# Without work it looks again soon, not every tick.
		_ready_at[id] = _now + (mill.seconds if sent else 0.4)


## Where a mill sends a ball of this stof: {to: Mouth, seconds, final} or {}.
## Looks from mill to mill, nearest first, and takes the tower that is emptiest
## for the fewest strokes.
func _route(mill: Mouth, stof: String) -> Dictionary:
	var best := {}
	var best_score := INF
	var first: Dictionary = {mill.id: {}}  # mill -> the first step towards it
	var line: Array[Mouth] = [mill]
	var depth: Dictionary = {mill.id: 0}
	while not line.is_empty():
		var at: Mouth = line.pop_front()
		for id: int in _mouths:
			var mouth: Mouth = _mouths[id]
			if id == at.id or _flat(mouth.pos - at.pos).length() > at.reach:
				continue
			var eats := mouth.stof == stof
			var passes := mouth.role == "molen" and not first.has(id) and (_held.get(id, []) as Array).size() < mouth.hold
			if not eats and not passes:
				continue
			var expected := _expected(mouth)
			if eats and expected + mouth.per_ball * 0.5 > mouth.food_max:
				continue
			var seconds := _way(at, mouth)
			if seconds <= 0.0:
				continue
			var step: Dictionary = first[at.id] if at.id != mill.id else {"to": mouth, "seconds": seconds}
			if eats:
				var score := expected / maxf(mouth.food_max, 1.0) + hop_price * float(depth[at.id])
				if score < best_score:
					best_score = score
					best = {"to": step["to"], "seconds": step["seconds"], "final": id}
			else:
				first[id] = step
				depth[id] = int(depth[at.id]) + 1
				line.append(mouth)
	if best.is_empty() and mill.role == "molen":
		return _surplus(mill)
	return best


## Nobody is hungry: the nearest barn with room takes it.
func _surplus(mill: Mouth) -> Dictionary:
	var best := {}
	var best_way := mill.reach
	for id: int in _mouths:
		var mouth: Mouth = _mouths[id]
		if mouth.role != "schuur" or (_held.get(id, []) as Array).size() + (_coming.get(id, []) as Array).size() >= mouth.hold:
			continue
		var way := _flat(mouth.pos - mill.pos).length()
		if way > best_way:
			continue
		var seconds := _way(mill, mouth)
		if seconds > 0.0:
			best_way = way
			best = {"to": mouth, "seconds": seconds, "final": id}
	return best


func _relay(mill: Mouth, stof: String, way: Dictionary, left: int) -> void:
	var balls := ctx.service(&"balls")
	var to: Mouth = way["to"]
	var target := to.pos + Vector3.UP * _aim_height(to.height, to.role)
	var from := _tee(mill.pos, mill.tee, target)
	var seconds: float = way["seconds"]
	var velocity := Worp.velocity(from, target, seconds, _damp(), _gravity())
	var ball := int(balls.spawn_ball(from, velocity, stof))
	if ball < 0:
		return
	_struck[ball] = {"by": mill.by, "from": from, "mill": mill.id, "to": to.id, "until": _now + seconds + 0.6}
	(_coming.get_or_add(int(way["final"]), []) as Array).append(_now + seconds + 3.0)
	ctx.net.broadcast(&"aanvoer:struck", {
		"id": mill.id, "ball": ball, "stof": stof, "from": from, "to": to.pos, "held": left,
	})


## What a tower will hold when everything under way has come, in shots.
func _expected(mouth: Mouth) -> float:
	var coming: Array = _coming.get(mouth.id, [])
	while not coming.is_empty() and float(coming[0]) < _now:
		coming.pop_front()
	return mouth.food + mouth.per_ball * coming.size()


func _arrived(id: int) -> void:
	var coming: Array = _coming.get(id, [])
	if not coming.is_empty():
		coming.pop_front()


## Seconds a ball flies from one to the other, or -1 when something is in the
## way. Remembered for a while; anything built or sold forgets it.
func _way(from: Mouth, to: Mouth) -> float:
	var key := Vector2i(from.id, to.id)
	var known: Dictionary = _ways.get(key, {})
	if not known.is_empty() and float(known["until"]) > _now:
		return known["seconds"]
	var target := to.pos + Vector3.UP * _aim_height(to.height, to.role)
	var seconds := _flight(from.pos, from.tee, target, from.id, to.id)
	_ways[key] = {"seconds": seconds, "until": _now + TRUST}
	return seconds


func _flight(foot: Vector3, tee: float, target: Vector3, own: int, goal: int) -> float:
	var from := _tee(foot, tee, target)
	var metres := _flat(target - from).length()
	var speed := relay_speed
	var lift := relay_lift
	if _mod(0, &"molen.drijf") > 0.0:
		speed = drijf_speed
		lift = drijf_lift
	elif _mod(0, &"molen.boog") > 0.0:
		speed = boog_speed
		lift = boog_lift
	var seconds := lift + metres / speed
	for attempt in 2:
		if _clear(from, target, seconds, own, goal):
			return seconds
		seconds += second_try
	return -1.0


## Looks along the path in short straight pieces.
func _clear(from: Vector3, target: Vector3, seconds: float, own: int, goal: int) -> bool:
	const PIECES := 14
	var space := get_world_3d().direct_space_state
	var damp := _damp()
	var gravity := _gravity()
	var velocity := Worp.velocity(from, target, seconds, damp, gravity)
	var at := from
	for index in PIECES:
		var next := Worp.point(from, velocity, seconds * float(index + 1) / PIECES, damp, gravity)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, next, Layers.WORLD))
		if not hit.is_empty():
			var body: Object = hit["collider"]
			var tower := int(body.get_meta(&"tower_id", -1)) if body != null else -1
			if tower < 0 or (tower != own and tower != goal):
				return false
			if tower == goal:
				return true
		at = next
	return true


func _tee(foot: Vector3, height: float, target: Vector3) -> Vector3:
	var out := _flat(target - foot).normalized() * tee_out
	return foot + Vector3(out.x, height, out.y)


func _aim_height(height: float, role: String) -> float:
	return minf(height * 0.5, 1.2) if role != "" else minf(height * 0.6, 2.4)


func _damp() -> float:
	return 0.12 + float(ProjectSettings.get_setting("physics/3d/default_linear_damp", 0.1))


func _gravity() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


# --- every peer ----------------------------------------------------------------

func _on_caught(_sender: int, data: Variant) -> void:
	var caught: Dictionary = data
	_shown_held[int(caught["id"])] = int(caught["held"])
	ctx.bus.emit(&"relay.caught", caught)


func _on_relayed(_sender: int, data: Variant) -> void:
	var struck: Dictionary = data
	_shown_held[int(struck["id"])] = int(struck["held"])
	ctx.bus.emit(&"relay.struck", struck)


func _on_arena_loaded(_data: Dictionary) -> void:
	_find_veins()


func _on_world_changed(_data: Dictionary) -> void:
	_ways.clear()
	_due = 0.0


func _on_reset(_data: Dictionary) -> void:
	_mouths.clear()
	_held.clear()
	_ready_at.clear()
	_coming.clear()
	_ways.clear()
	_struck.clear()
	_shown_held.clear()
	var mods := ctx.service(&"mods")
	if ctx.net.is_host():
		for peer: int in _rounds:
			if mods != null:
				mods.set_source(peer, &"aanvoer.rondje", {})
		var balls := ctx.service(&"balls")
		if balls != null:
			for ball: int in balls.ball_ids():
				if stof_of(ball) != "":
					balls.remove_ball(ball)
	_rounds.clear()
	for vein in _veins:
		vein.clock = 0.0
		vein.fresh = true


# --- helpers -------------------------------------------------------------------

func _mod(owner_id: int, key: StringName) -> float:
	var mods := ctx.service(&"mods")
	if mods == null or not mods.has_method("total"):
		return 0.0
	return float(mods.total(owner_id, key))


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
