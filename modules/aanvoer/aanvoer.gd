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
## The rules are in the core: slarp/aanvoer/ (`_core`). This script tells it the
## numbers of the editor, the towers and where the balls are, asks the physics
## whether a flight is clear, and does what its events say.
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


const RAAK := &"raak"
const VERRE := &"verre"
const KANJER := &"kanjer"
## In the order of the core.
const CALLS: Array[StringName] = [RAAK, VERRE, KANJER]
## What the core tells: one of these and twelve numbers.
enum Event { TOWERS, GIVE, TAKE, WHO, FEED, SHARE, ROUND, QUICK, SLOW, CAUGHT, LOOK, STRIKE, SOUL }
const EVENT_WIDTH := 13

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

## What slows a ball in the air, and what pulls it down.
var damp := 0.12 + float(ProjectSettings.get_setting("physics/3d/default_linear_damp", 0.1))
var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))

var _core := Kern.make(&"SlarpSupply")
var _stoffen: Array[String] = [""]     # the core knows a stof by its index
var _numbers: Dictionary[String, int] = {}   # that index, for the stoffen of this module
var _roles := Kern.names(_core.role_names())
var _veins: Array[Node3D] = []         # the markers, in the order of the core
var _busy := false                     # host: a tick of the core is running

# every peer
var _shown_held: Dictionary = {}       # mill -> int


func _module_setup() -> void:
	for stof in stoffen_lijst:
		if stof != null and stof.id != "":
			_numbers[stof.id] = _number(stof.id)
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
	var balls := _balls()
	var kind := str(balls.ball_kind(ball)) if balls != null else ""
	return kind if _numbers.has(kind) else ""


func veins() -> Array[Dictionary]:
	var balls := _balls()
	if ctx.net.is_host() and balls != null and not _busy:
		_see_balls(balls)
	var out: Array[Dictionary] = []
	for index in _veins.size():
		if is_instance_valid(_veins[index]):
			var marker := _veins[index]
			if ctx.net.is_host():
				_act(_core.look_over(index))
			out.append({
				"stof": str(marker.get("stof")), "pos": marker.global_position,
				"ready": _core.ready(index), "ready_max": int(marker.get("ready_max")),
			})
	return out


func demand() -> Dictionary:
	var out := {}
	var pairs: PackedFloat64Array = _core.demand()
	for at in range(0, pairs.size(), 2):
		out[_stoffen[int(pairs[at])]] = pairs[at + 1]
	return out


func held(tower: int) -> int:
	return int(_shown_held.get(tower, 0))


func routes(pos: Vector3, height: float, metres: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var towers := ctx.service(&"towers")
	if towers == null:
		return out
	_tell_numbers()
	var flights: PackedFloat64Array = _core.survey(pos, height, metres, _tower_rows(towers))
	for at in range(0, flights.size(), EVENT_WIDTH):
		var id := int(flights[at + 2])
		out.append({"id": id, "pos": towers.info(id)["pos"], "clear": _clear_flight(flights, at) > 0.0})
	return out


func debug_text() -> String:
	var full := 0
	for id: int in _shown_held:
		full += int(_shown_held[id])
	return "aanvoer: %d veins, %d mouths, %d held" % [_veins.size(), _core.mouths(), full]


# --- input for the core ------------------------------------------------------

func _tell_numbers() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))
	var kolvers := ctx.service(&"kolvers")
	var players := int(kolvers.kolver_count()) if kolvers != null and kolvers.has_method("kolver_count") else 1
	_core.set_team(players, _mod(0, &"molen.drijf") > 0.0, _mod(0, &"molen.boog") > 0.0)


func _find_veins() -> void:
	_veins.clear()
	_core.forget_veins()
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return
	for marker: Node in arena.markers(&"ader"):
		if marker is Node3D and _numbers.has(str(marker.get("stof"))):
			_veins.append(marker)
	_tell_veins()


## Told when the core asks for the towers, four times a second.
func _tell_veins() -> void:
	for index in _veins.size():
		var there := is_instance_valid(_veins[index])
		var marker := _veins[index] if there else null
		var at := marker.global_position if there else Vector3.ZERO
		_core.set_vein(index, Kern.row({
			"x": at.x, "y": at.y, "z": at.z, "there": there,
			"stof": _numbers.get(str(marker.get("stof")), 0) if there else 0,
			"every_seconds": marker.get("every_seconds") if there else 0.0,
			"ready_max": marker.get("ready_max") if there else 0,
			"spread": marker.get("spread") if there else 0.0,
			"ready_at_start": marker.get("ready_at_start") if there else 0,
		}, _core.vein_names()))


## Every ball of a stof as it is now, in the nine numbers of `see-balls!`.
func _see_balls(balls: Object) -> void:
	var rows := PackedFloat64Array()
	for ball: int in balls.ball_ids():
		var stof: int = _numbers.get(balls.ball_kind(ball), 0)
		if stof == 0:
			continue
		var at: Variant = balls.ball_position(ball)
		if not (at is Vector3):
			continue
		var place: Vector3 = at
		var velocity: Vector3 = balls.ball_velocity(ball)
		rows.append_array([ball, stof, place.x, place.y, place.z, velocity.x, velocity.y, velocity.z,
				1.0 if balls.ball_in_play(ball) else 0.0])
	_core.see_balls(rows)


func _tower_rows(towers: Object) -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	for id: int in towers.ids():
		var info: Dictionary = towers.info(id)
		var pos: Vector3 = info["pos"]
		var by := int(info.get("by", 0))
		var relay: Dictionary = info.get("relay", {})
		rows.append_array(Kern.row({
			"id": id, "x": pos.x, "y": pos.y, "z": pos.z, "by": by,
			"stof": _number(str(info.get("stof", ""))), "role": _roles.find(str(info.get("role", ""))),
			"ready": bool(info.get("ready", false)), "awake": bool(info.get("awake", true)),
			"height": info.get("height", 3.0), "mouth": info.get("mouth", 2.5), "mouth_top": info.get("mouth_top", 5.0),
			"load": info.get("load", 0.0), "load_max": info.get("load_max", 0.0),
			"shots_per_ball": info.get("shots_per_ball", 1),
			"range": relay.get("range", 0.0), "seconds": relay.get("seconds", 1.0), "hold": relay.get("hold", 0),
			"tee": relay.get("height", 2.0), "haste": relay.get("haste", 0.0),
			"bereik": _mod(by, &"molen.bereik"), "tempo": _mod(by, &"molen.tempo"),
		}, _core.tower_names()))
	return rows


## The core's number for a stof; a tower may eat one that is not in the list.
func _number(stof: String) -> int:
	if not _stoffen.has(stof):
		_stoffen.append(stof)
	return _stoffen.find(stof)


# --- host --------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.net.is_host():
		return
	var balls := _balls()
	if balls == null:
		return
	_tell_numbers()
	_see_balls(balls)
	_busy = true
	_core.tick(delta)
	var events: PackedFloat64Array = _core.next()
	while not events.is_empty():
		_act(events)
		events = _core.next()
	_busy = false


## Does what the core says, in order, and answers what it asks.
func _act(events: PackedFloat64Array) -> void:
	var balls := _balls()
	var towers := ctx.service(&"towers")
	for at in range(0, events.size(), EVENT_WIDTH):
		var a := int(events[at + 1])
		var b := int(events[at + 2])
		var c := events[at + 3]
		var by := int(events[at + 4])
		match int(events[at]) as Event:
			Event.TOWERS:
				_tell_veins()
				_core.set_towers(_tower_rows(towers) if towers != null else PackedFloat64Array())
			Event.GIVE:
				_give(a, balls)
			Event.TAKE:
				balls.remove_ball(a)
			Event.WHO:
				_core.set_bonus(_bonus_row(a))
			Event.FEED:
				var fed := towers != null and bool(towers.feed(a, _stoffen[b], c, by, events[at + 5], CALLS[int(events[at + 6])]))
				_act(_core.fed(fed, float(towers.info(a).get("load", 0.0)) if fed else 0.0))
			Event.SHARE:
				towers.feed(a, _stoffen[b], c, by)
			Event.ROUND:
				_act(_core.round(_kolver_rows()))
			Event.QUICK:
				_set_round(a, {"loop.snelheid": events[at + 2]})
			Event.SLOW:
				_set_round(a, {})
			Event.CAUGHT:
				ctx.net.broadcast(&"aanvoer:caught", {"id": a, "stof": _stoffen[b], "held": int(c)})
			Event.LOOK:
				_core.looked(a, b, _clear_flight(events, at))
			Event.STRIKE:
				var from := _place(events, at + 4)
				var ball := int(balls.spawn_ball(from, _place(events, at + 7), _stoffen[b]))
				if ball >= 0:
					_core.sent(ball)
					ctx.net.broadcast(&"aanvoer:struck", {
						"id": a, "ball": ball, "stof": _stoffen[b], "from": from, "to": _place(events, at + 10), "held": int(c),
					})
			Event.SOUL:
				if towers != null and towers.feed(a, _stoffen[b], c, by):
					_core.filled(a, events[at + 5])


## A vein gives a ball: it drops on the ground near the marker.
func _give(vein: int, balls: Object) -> void:
	if not is_instance_valid(_veins[vein]):
		return
	var at: Vector3 = _core.drop_at(vein, randf(), randf_range(0.0, 1.0))
	var hit := ctx.physics.ray(at + Vector3.UP * 2.0, at + Vector3.DOWN * 4.0)
	if not hit.is_empty():
		at = hit["position"]
	at += Vector3.UP * 0.4
	var stof := str(_veins[vein].get("stof"))
	var ball := int(balls.spawn_ball(at, Vector3.ZERO, stof))
	if ball >= 0:
		_core.gave(vein, ball)
		_see_balls(balls)  # it is there now, and an old one may have gone
		ctx.net.broadcast(&"aanvoer:ball", {"ball": ball, "stof": stof, "pos": at})


func _bonus_row(peer: int) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	for key in Kern.names(_core.bonus_names()):
		row.append(_mod(peer, StringName(key.replace("_", "."))))
	return row


## Peer, x, y and z of every kolver.
func _kolver_rows() -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	var kolvers := ctx.service(&"kolvers")
	if ctx.service(&"mods") == null or kolvers == null or not kolvers.has_method("peer_ids"):
		return rows
	for peer: int in kolvers.peer_ids():
		var feet: Variant = kolvers.position_of(peer)
		if feet is Vector3:
			rows.append_array([peer, feet.x, feet.y, feet.z])
	return rows


## A round for everyone: this kolver runs faster, or no longer.
func _set_round(peer: int, bonus: Dictionary) -> void:
	var mods := ctx.service(&"mods")
	if mods != null:
		mods.set_source(peer, &"aanvoer.rondje", bonus)


func _host_on_struck(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var ball := int(data.get("ball", -1))
	var at: Variant = _balls().ball_position(ball) if stof_of(ball) != "" else null
	if at is Vector3:
		_core.struck(ball, int(data.get("peer", 0)), at)


## ziel.voer: a spirit beaten with the ball feeds the nearest hungry tower.
func _host_on_died(data: Dictionary) -> void:
	var by := int(data.get("by", 0))
	var at: Variant = data.get("pos")
	if ctx.net.is_host() and by > 0 and at is Vector3:
		_act(_core.soul(at, _mod(by, &"ziel.voer"), by, str(data.get("source", "")).begins_with("toren.")))


# --- the physics: is a flight clear? -----------------------------------------

## Seconds of the first flight of a LOOK that nothing is in the way of, or -1.
func _clear_flight(events: PackedFloat64Array, at: int) -> float:
	var from := _place(events, at + 7)
	var to := _place(events, at + 10)
	for seconds: float in [events[at + 3], events[at + 4]]:
		if _clear(_core.path(from, to, seconds), int(events[at + 1]), int(events[at + 2])):
			return seconds
	return -1.0


## Looks along a path in short straight pieces, past the towers at its ends.
func _clear(path: PackedFloat64Array, own: int, goal: int) -> bool:
	var ways := PackedFloat64Array()
	for at in range(3, path.size(), 3):
		ways.append_array(path.slice(at - 3, at + 3))
	var hits := ctx.physics.rays(ways)
	for at in range(0, hits.size(), 7):
		if hits[at] < 0.0:
			continue
		var tower := int(ctx.physics.body_of(int(hits[at])).get_meta(&"tower_id", -1))
		if tower < 0 or (tower != own and tower != goal):
			return false
		if tower == goal:
			return true
	return true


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
	_core.changed()


func _on_reset(_data: Dictionary) -> void:
	_shown_held.clear()
	var over: PackedFloat64Array = _core.reset()
	if not ctx.net.is_host():
		return
	_act(over)
	var balls := _balls()
	if balls != null:
		for ball: int in balls.ball_ids():
			if stof_of(ball) != "":
				balls.remove_ball(ball)


# --- helpers -------------------------------------------------------------------

## Null when there are no balls that can be of a stof.
func _balls() -> Object:
	var balls := ctx.service(&"balls")
	return balls if balls != null and balls.has_method("ball_kind") else null


func _mod(owner_id: int, key: StringName) -> float:
	var mods := ctx.service(&"mods")
	if mods == null or not mods.has_method("total"):
		return 0.0
	return float(mods.total(owner_id, key))


func _place(row: PackedFloat64Array, at: int) -> Vector3:
	return Vector3(row[at], row[at + 1], row[at + 2])
