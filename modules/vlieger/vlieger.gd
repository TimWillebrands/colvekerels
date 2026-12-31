extends "res://core/module.gd"
## A plane you fly yourself. A tower with role "vlieger" is a sling with a plane on it.
## When a ball of turf that a player struck rolls against it, that player's mind goes to
## the plane, the sling throws it up, and they fly: the mouse says where to, the button
## shoots hail, and whatever it runs into, spirit or wall, it bursts there. Letting go
## (right mouse button) bursts it where it is. The body stays behind on its knees. Then
## the sling winds back for `rewind_seconds`.
##
## It dives faster and climbs slower than it cruises, and a fast crash is a hard one. It
## has fuel for `fuel_seconds`; without it, or further than `leash` from its sling, the
## nose drops. When the body is dazed it flies on with nobody in it.
##
## The walls round a level, which nobody sees (the bodies in a map named `border`), are
## for who walks. The plane goes through them, over the land that is only there to look
## at, and bursts on that as on any other ground.
##
## A mill's stroke is nobody's: a ball that a mill passed on launches nothing, or it
## would take a mind along that is busy elsewhere.
##
## Hail is loose balls (`pellet_ball` of the balls module), worth what the kind of stroke
## `pellet_kind` says, so the bonuses of the pilot's own strokes count for it.
##
## Who decides: the host says which ball launches which plane, counts the hail and makes
## it, and deals the damage of the crash. How the plane flies and what it runs into is
## its pilot's (as a kolver is); the core does that too (slarp/vlieger/). Everybody else
## sees it a moment later.
##
## Uses services "towers" (ids, info), "balls" (ball_ids, ball_kind, ball_position,
## is_loose, ball_in_play, remove_ball, spawn_ball), "kolvers" (send_mind,
## call_mind_back) and "mobs" (in_range, position_of, blast).
## Service "planes":
##   state() -> Dictionary       of the local player's plane: {pos, yaw, pitch, speed,
##                               fuel, shots}, or {} when they fly none
##   wait(tower) -> float        seconds until that sling is ready; 0 when it is
##   sling(tower) -> Dictionary  {fuel, left, total}: the ball that launches its plane and
##                               how long it still winds back; {} for any other tower
##   steer(yaw, pitch), shoot() -> bool     for the local player's plane
## Bus, on every peer: "plane.launched" {peer, tower, pos}, "plane.crashed" {peer, tower,
## pos, seconds}, "plane.out" {tower} when a sling is empty (also for who comes late) and
## "plane.ready" {tower, pos}; "mind.left" and "mind.back" {peer, what,
## pos} with what = "vlieger"; "stroke.struck" {peer, ball, kind, power, share, by_mind}
## for hail. Reacts to "stroke.struck", "relay.struck" and "match.reset".
## Net: "vlieger:nee", "vlieger:schot" and "vlieger:klap" (to the host), "vlieger:start",
## "vlieger:hagel", "vlieger:weg", "vlieger:klaar" and "vlieger:stand" (from it), and
## streams "vlieger.up" and "vlieger.down".

const Toestel = preload("res://modules/vlieger/toestel.gd")

const WHAT := "vlieger"
const ROLE := "vlieger"
## The level group of the ground (Veld).
const FIELDS := &"veld"
## Bytes of a plane in a stream: its peer and eight numbers.
const POSE_BYTES := 4 + 8 * 4

@export_group("Flight")
## The speed its screw keeps up, and the slowest and fastest it flies, in m/s.
@export_range(1.0, 100.0, 0.5) var cruise_speed := 21.0
@export_range(1.0, 100.0, 0.5) var least_speed := 12.0
@export_range(1.0, 150.0, 0.5) var most_speed := 42.0
## The speed the sling gives it.
@export_range(1.0, 100.0, 0.5) var launch_speed := 28.0
## The most degrees a second that it turns, and how eagerly it does that when it is
## nearly there.
@export_range(10.0, 720.0, 5.0) var turn_deg := 115.0
@export_range(0.5, 20.0, 0.1) var settle := 4.5
## What a dive straight down adds to its speed each second, in m/s, and what part of the
## way back to its cruising speed it goes in a second.
@export_range(0.0, 40.0, 0.5) var dive_gain := 14.0
@export_range(0.0, 5.0, 0.05) var trim := 0.55
## How far it banks in a turn, and the steepest it climbs or dives, in degrees.
@export_range(0.0, 90.0, 1.0) var bank_deg := 55.0
@export_range(10.0, 89.0, 1.0) var steepest_deg := 80.0

@export_group("Fuel")
@export var fuel := "turf"
## Seconds that one ball of it lasts.
@export_range(1.0, 120.0, 0.5) var fuel_seconds := 14.0
## How far the nose hangs down without it, in degrees.
@export_range(0.0, 80.0, 1.0) var droop_deg := 32.0
## Metres from its sling where the fuel does not reach any more.
@export_range(20.0, 1000.0, 5.0) var leash := 170.0
## Seconds the plane still lies there while the mind of its pilot comes.
@export_range(0.0, 3.0, 0.05) var hold_seconds := 0.6
@export_range(0.0, 300.0, 1.0) var rewind_seconds := 22.0

@export_group("Hail")
@export_range(0, 200) var pellets := 26
## Seconds between two, while the button is held.
@export_range(0.02, 2.0, 0.01) var pellet_pause := 0.12
@export_range(10.0, 300.0, 1.0) var pellet_speed := 85.0
## The pipe hardly turns: no pellet goes more degrees than this beside the nose.
@export_range(0.0, 60.0, 0.5) var aim_deg := 12.0
## The ball that it is, by its name in the balls module, and the stroke that says what it
## is worth.
@export var pellet_ball := "hagel"
@export var pellet_kind := "hagel"
## Where it leaves, in metres ahead of and above the middle of the plane.
@export var muzzle := Vector2(1.0, 0.2)
## Metres ahead where hail crosses the middle of the view.
@export_range(5.0, 200.0, 1.0) var meet_at := 45.0

@export_group("Crash")
## Damage in the middle at cruising speed, and how far it reaches.
@export_range(0.0, 2000.0, 5.0) var crash_damage := 170.0
@export_range(0.5, 30.0, 0.1) var crash_radius := 5.5
## The share of that for a slow and for a fast one.
@export_range(0.0, 3.0, 0.05) var crash_least := 0.6
@export_range(0.0, 3.0, 0.05) var crash_most := 1.6
## How near the plane has to come to a spirit, and how thick it is for a wall.
@export_range(0.1, 5.0, 0.05) var touch := 1.3
@export_range(0.05, 2.0, 0.05) var girth := 0.35
## The name of the map in a level that holds the unseen walls round it.
@export var border := &"Rand"
## Lower than this, in metres, it bursts wherever it is: in the sea, or past all land.
@export_range(-100.0, 0.0, 0.5) var deepest := -4.0

@export_group("View")
## Metres that the view hangs behind and above the plane.
@export var view_back := 5.0
@export var view_above := 1.5
## Seconds it stays to see the crash.
@export_range(0.0, 5.0, 0.05) var after_seconds := 1.0
## What flies, for everybody to see.
@export var plane_scene: PackedScene
@export var title := "Vlieger"
@export var keys := "{LMB} Hagel  ·  {RMB} Laat hem barsten"

@export_group("Network")
@export var send_hz := 20.0
## How much too soon a pellet may reach the host.
@export_range(0.0, 1.0, 0.01) var early_seconds := 0.1
## Metres a pilot may be from where the host last heard of the plane.
@export_range(1.0, 100.0, 1.0) var reach_slack := 20.0
## A plane that nobody hears of for so long is gone.
@export_range(5.0, 300.0, 1.0) var lost_seconds := 45.0

var _core := Kern.make(&"SlarpPlanes")
var _probe := SphereShape3D.new()
var _owners: Dictionary = {}   # host: ball -> who struck it last
var _planes: Dictionary = {}   # every peer: peer -> {tower, node, pos, yaw, pitch, roll, speed, fuel, heard}
var _waits: Dictionary = {}    # every peer: tower -> seconds until its plane is back
## The local player's plane: {tower, home, row (the core's), held, shots, shots_total, wait,
## yaw, pitch (where its pilot looks), hold, mind, after}; empty when they fly none.
var _mine := {}


func _module_setup() -> void:
	ctx.net.on_event(&"vlieger:nee", _host_on_no)
	ctx.net.on_event(&"vlieger:schot", _host_on_shot)
	ctx.net.on_event(&"vlieger:klap", _host_on_crash)
	ctx.net.on_host_event(&"vlieger:start", _on_start)
	ctx.net.on_host_event(&"vlieger:hagel", _on_pellet)
	ctx.net.on_host_event(&"vlieger:weg", _on_gone)
	ctx.net.on_host_event(&"vlieger:klaar", _on_ready)
	ctx.net.on_host_event(&"vlieger:stand", _on_all)
	ctx.net.stream_up(&"vlieger.up", send_hz, _encode_own, _decode_from_pilot)
	ctx.net.stream_down(&"vlieger.down", send_hz, _encode_all, _decode_all)
	ctx.net.on_joined(_host_on_joined)
	ctx.net.on_left(_host_on_left)
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void:
		if ctx.net.is_host():
			_owners[int(data.get("ball", -1))] = int(data.get("peer", 0)))
	ctx.bus.on(&"relay.struck", func(data: Dictionary) -> void: _owners.erase(int(data.get("ball", -1))))
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.provide(&"planes", self)
	_tell_rules()


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_tell_rules()
	if ctx.net.is_host():
		_host_tick(delta)
	for tower: int in _waits:
		_waits[tower] = maxf(_waits[tower] - delta, 0.0)
	if not _mine.is_empty():
		_fly(delta)


func _process(delta: float) -> void:
	for peer: int in _planes:
		var plane: Dictionary = _planes[peer]
		plane["heard"] += delta
		var node: Toestel = plane["node"]
		if node == null:
			continue
		node.speed = plane["speed"]
		node.burning = plane["fuel"] > 0.0
		if peer == ctx.net.local_id():
			# Between two ticks it is where it goes.
			node.follow(plane["pos"], plane["yaw"], plane["pitch"], plane["roll"], 0.0, delta * 3.0)
		else:
			node.follow(plane["pos"], plane["yaw"], plane["pitch"], plane["roll"], minf(plane["heard"], 0.3), delta)


func _tell_rules() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))


# --- service ---------------------------------------------------------------------------

func state() -> Dictionary:
	if _mine.is_empty() or _mine["after"] >= 0.0:
		return {}
	var plane: Dictionary = _planes[ctx.net.local_id()]
	return {"pos": plane["pos"], "yaw": plane["yaw"], "pitch": plane["pitch"], "speed": plane["speed"], "fuel": plane["fuel"], "shots": _mine["shots"]}


func wait(tower: int) -> float:
	return _waits.get(tower, 0.0)


func sling(tower: int) -> Dictionary:
	var towers := ctx.service(&"towers")
	if towers == null or towers.info(tower).get("role", "") != ROLE:
		return {}
	return {"fuel": fuel, "left": rewind_seconds if _flown_from(tower) else wait(tower), "total": rewind_seconds}


func _flown_from(tower: int) -> bool:
	return _planes.values().any(func(plane: Dictionary) -> bool: return plane["tower"] == tower)


func steer(yaw: float, pitch: float) -> void:
	if not _mine.is_empty():
		_mine["yaw"] = wrapf(yaw, -PI, PI)
		_mine["pitch"] = clampf(pitch, deg_to_rad(-steepest_deg), deg_to_rad(steepest_deg))


func shoot() -> bool:
	if _mine.is_empty() or not _mine["mind"] or _mine["hold"] > 0.0 or _mine["after"] >= 0.0 or _mine["shots"] <= 0 or _mine["wait"] > 0.0:
		return false
	_mine["shots"] -= 1
	_mine["wait"] += pellet_pause
	var plane: Dictionary = _planes[ctx.net.local_id()]
	var how := Basis.from_euler(Vector3(plane["pitch"], plane["yaw"], 0.0))
	var from: Vector3 = plane["pos"] - how.z * muzzle.x + how.y * muzzle.y
	var view := gaze()
	var at: Vector3 = view.origin - view.basis.z * meet_at
	ctx.net.send_to_host(&"vlieger:schot", [from, _core.aimed(plane["yaw"], plane["pitch"], at - from)])
	return true


func debug_text() -> String:
	return "planes: %d in the air%s" % [_planes.size(), "" if state().is_empty() else ", mine %.0f m/s, %.1f s of fuel, %d hail" % [state()["speed"], state()["fuel"], _mine["shots"]]]


# --- the host --------------------------------------------------------------------------

func _host_tick(delta: float) -> void:
	var towers := ctx.service(&"towers")
	var balls := ctx.service(&"balls")
	if towers != null and balls != null:
		_host_look(towers, balls)
	var ended: PackedFloat64Array = _core.step(delta)
	for at in range(0, ended.size(), 2):
		var tower := int(ended[at])
		var peer := int(ended[at + 1])
		if peer == 0:
			ctx.net.broadcast(&"vlieger:klaar", tower)
		else:
			ctx.net.broadcast(&"vlieger:weg", [peer, tower, _planes[peer]["pos"] if _planes.has(peer) else Vector3.ZERO, rewind_seconds])


## Which struck ball of fuel lies against which sling.
func _host_look(towers: Object, balls: Object) -> void:
	var slings := PackedFloat64Array()
	for id: int in towers.ids():
		var info: Dictionary = towers.info(id)
		if info.get("role", "") == ROLE and info["ready"] and info["berth"] != null:
			var foot: Vector3 = info["pos"]
			slings.append_array([id, foot.x, foot.y, foot.z, info["mouth"], info["mouth_top"]])
	var rolling := PackedFloat64Array()
	for ball: int in _owners.keys():
		var at: Variant = balls.ball_position(ball)
		if not (at is Vector3) or not balls.ball_in_play(ball):
			_owners.erase(ball)
		elif not slings.is_empty() and balls.ball_kind(ball) == fuel:
			rolling.append_array([ball, _owners[ball], at.x, at.y, at.z])
	if rolling.is_empty():
		return
	var told: PackedFloat64Array = _core.arrive(rolling, slings)
	for at in range(0, told.size(), 3):
		var ball := int(told[at])
		var tower := int(told[at + 1])
		balls.remove_ball(ball)
		_owners.erase(ball)
		ctx.net.broadcast(&"vlieger:start", [int(told[at + 2]), tower, towers.info(tower)["berth"]])


## Their plane bursts, and no ball of theirs launches another.
func _host_on_left(peer: int) -> void:
	for ball: int in _owners.keys():
		if _owners[ball] == peer:
			_owners.erase(ball)
	_host_crash(peer, 0.0)


func _host_on_joined(peer: int) -> void:
	var flying: Array = []
	for other: int in _planes:
		flying.append([other, _planes[other]["tower"], _planes[other]["pos"]])
	ctx.net.send_to(peer, &"vlieger:stand", [_core.not_ready(), flying])


## Its pilot had a screen open or was away already: the ball comes back.
func _host_on_no(sender: int, _data: Variant) -> void:
	if not _core.flies(sender) or not _planes.has(sender):
		return
	_core.refuse(sender)
	if _core.flies(sender):
		return  # too late to say so
	var plane: Dictionary = _planes[sender]
	var towers := ctx.service(&"towers")
	var info: Dictionary = towers.info(plane["tower"]) if towers != null else {}
	var balls := ctx.service(&"balls")
	if not info.is_empty() and balls != null:
		var berth: Transform3D = info["berth"]
		var behind := (-berth.basis.z * Vector3(1, 0, 1)).normalized()
		balls.spawn_ball(info["pos"] + behind * (float(info["mouth"]) + 0.6) + Vector3.UP * 0.3, Vector3.ZERO, fuel)
	ctx.net.broadcast(&"vlieger:klaar", plane["tower"])


func _host_on_shot(sender: int, data: Variant) -> void:
	var balls := ctx.service(&"balls")
	if balls == null or not (data is Array) or (data as Array).size() != 2 or not (data[0] is Vector3) or not (data[1] is Vector3) \
			or not (data[0] as Vector3).is_finite() or not (data[1] as Vector3).is_finite() \
			or not _planes.has(sender) or (data[0] as Vector3).distance_to(_planes[sender]["pos"]) > reach_slack:
		return
	var left: int = _core.shoot(sender)
	if left < 0:
		return
	var plane: Dictionary = _planes[sender]
	var way: Vector3 = _core.aimed(plane["yaw"], plane["pitch"], data[1])
	var ball: int = balls.spawn_ball(data[0], way * pellet_speed, pellet_ball)
	ctx.net.broadcast(&"vlieger:hagel", [sender, ball])


func _host_on_crash(sender: int, data: Variant) -> void:
	if not (data is Array) or (data as Array).size() != 2 or not (data[0] is Vector3) or not (data[1] is float) or not is_finite(data[1]) or not _planes.has(sender):
		return
	var at: Vector3 = data[0]
	var last: Vector3 = _planes[sender]["pos"]
	if at.distance_to(last) <= reach_slack:
		_planes[sender]["pos"] = at
	_host_crash(sender, clampf(data[1], 0.0, most_speed))


func _host_crash(peer: int, speed: float) -> void:
	if not ctx.net.is_host() or not _planes.has(peer):
		return
	var told: PackedFloat64Array = _core.crash(peer, speed)
	if told.is_empty():
		return
	var at: Vector3 = _planes[peer]["pos"]
	var mobs := ctx.service(&"mobs")
	if mobs != null and speed > 0.0:
		mobs.blast(at, told[1], told[2], peer, &"vlieger")
	ctx.net.broadcast(&"vlieger:weg", [peer, int(told[0]), at, rewind_seconds])


# --- everybody ---------------------------------------------------------------------------

func _on_start(_sender: int, data: Variant) -> void:
	var peer: int = data[0]
	var tower: int = data[1]
	var berth: Transform3D = data[2]
	var way := berth.basis.z.normalized()
	var yaw := atan2(-way.x, -way.z)
	var pitch := asin(clampf(way.y, -1.0, 1.0))
	_put_in_the_air(peer, tower, berth.origin, yaw, pitch)
	ctx.bus.emit(&"plane.launched", {"peer": peer, "tower": tower, "pos": berth.origin})
	if peer == ctx.net.local_id() and not _board(tower, berth.origin, yaw, pitch):
		ctx.net.send_to_host(&"vlieger:nee")
		return
	ctx.bus.emit(&"mind.left", {"peer": peer, "what": WHAT, "pos": berth.origin})


func _put_in_the_air(peer: int, tower: int, at: Vector3, yaw: float, pitch: float) -> void:
	var node: Toestel = null
	if plane_scene != null and not ctx.headless:
		node = plane_scene.instantiate() as Toestel
		node.top_level = true
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(node)
		node.put(at, yaw, pitch, 0.0)
	_planes[peer] = {"tower": tower, "node": node, "pos": at, "yaw": yaw, "pitch": pitch, "roll": 0.0, "speed": 0.0, "fuel": fuel_seconds, "heard": 0.0}
	ctx.bus.emit(&"plane.out", {"tower": tower})


func _on_pellet(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"stroke.struck", {"peer": data[0], "ball": data[1], "kind": pellet_kind, "power": 1.0, "share": 1.0, "by_mind": true})


func _on_gone(_sender: int, data: Variant) -> void:
	var peer: int = data[0]
	_waits[int(data[1])] = float(data[3])
	if not _planes.has(peer):
		return
	if peer == ctx.net.local_id() and not _mine.is_empty() and _mine["after"] < 0.0:
		_mine["gaze"] = gaze()  # the view stays where it was
		_mine["after"] = after_seconds
	_drop(peer)
	ctx.bus.emit(&"plane.crashed", {"peer": peer, "tower": data[1], "pos": data[2], "seconds": data[3]})
	ctx.bus.emit(&"mind.back", {"peer": peer, "what": WHAT, "pos": data[2]})


func _on_ready(_sender: int, tower: Variant) -> void:
	_waits.erase(int(tower))
	for peer: int in _planes.keys():
		if _planes[peer]["tower"] == int(tower):
			_drop(peer)
	var towers := ctx.service(&"towers")
	var info: Dictionary = towers.info(int(tower)) if towers != null else {}
	if not info.is_empty():  # else it was sold while it wound back
		ctx.bus.emit(&"plane.ready", {"tower": int(tower), "pos": info["pos"]})


## Who comes late hears which slings are empty, and which planes are in the air.
func _on_all(_sender: int, data: Variant) -> void:
	var rows: PackedFloat64Array = data[0]
	for at in range(0, rows.size(), 2):
		if rows[at + 1] > 0.0:
			_waits[int(rows[at])] = rows[at + 1]
			ctx.bus.emit(&"plane.out", {"tower": int(rows[at])})
	for plane: Array in data[1]:
		_put_in_the_air(plane[0], plane[1], plane[2], 0.0, 0.0)


func _drop(peer: int) -> void:
	var node: Node = _planes[peer]["node"]
	if node != null:
		node.queue_free()
	_planes.erase(peer)


func _on_reset(_data: Dictionary) -> void:
	_core.reset()
	_owners.clear()
	_waits.clear()
	for peer: int in _planes.keys():
		_drop(peer)
	_go_home()


# --- the pilot ------------------------------------------------------------------------------

func _board(tower: int, home: Vector3, yaw: float, pitch: float) -> bool:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not _mine.is_empty() or (not ctx.headless and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		return false
	_mine = {"tower": tower, "home": home, "row": _core.launch(home, yaw, pitch), "held": true, "shots": pellets, "shots_total": pellets,
			"wait": 0.0, "yaw": yaw, "pitch": 0.0, "hold": hold_seconds, "mind": true, "after": -1.0, "gaze": Transform3D.IDENTITY}
	if not kolvers.send_mind(self):
		_mine = {}
		return false
	return true


func _fly(delta: float) -> void:
	if _mine["after"] >= 0.0:
		_mine["after"] -= delta
		if _mine["after"] < 0.0:
			_go_home()
		return
	_mine["wait"] = maxf(_mine["wait"] - delta, 0.0)
	_mine["hold"] -= delta
	if _mine["hold"] > 0.0:
		return
	var plane: Dictionary = _planes[ctx.net.local_id()]
	var home: Vector3 = _mine["home"]
	var from: Vector3 = plane["pos"]
	_mine["row"] = _core.fly(_mine["row"], Kern.row({"yaw": _mine["yaw"], "pitch": _mine["pitch"], "steered": _mine["mind"], "home_x": home.x, "home_z": home.z},
			_core.wish_names()), delta)
	var now := Kern.read(_core.plane_names(), _mine["row"])
	plane["pos"] = Vector3(now["x"], now["y"], now["z"])
	for part: String in ["yaw", "pitch", "roll", "speed", "fuel"]:
		plane[part] = now[part]
	plane["heard"] = 0.0
	var hit := _runs_into(from, plane["pos"])
	if hit != Vector3.INF:
		_crash(hit)
		return
	# A button that was held when it left has to be let go of first.
	var pressed := Input.is_action_pressed(&"slag_strike") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not pressed:
		_mine["held"] = false
	elif not _mine["held"]:
		shoot()


## What share of this way something of this radius can go, before it meets something solid
## that is not the border of the level.
func _free(radius: float, from: Vector3, way: Vector3) -> float:
	var share := ctx.physics.sweep(radius, from, way)
	if share >= 1.0:
		return 1.0
	_probe.radius = radius + 0.05
	var met := ctx.physics.overlaps(_probe, Transform3D(Basis.IDENTITY, from + way * share))
	return 1.0 if not met.is_empty() and met.all(_is_border) else share


func _is_border(body: Node3D) -> bool:
	var map := body.get_parent()
	return map != null and map.name == border and map.get_script() == null


## Whether this is below the land outside the border, which is not solid, or below all.
func _under(at: Vector3) -> bool:
	return at.y < deepest or ctx.markers(FIELDS).any(func(field: Node) -> bool: return not field.solid and field.has_ground(at) and at.y - girth < field.ground_at(at))


## Where on this way it meets something solid or a spirit, or INF.
func _runs_into(from: Vector3, to: Vector3) -> Vector3:
	var share := _free(girth, from, to - from)
	if share < 1.0:
		return from.lerp(to, share)
	if _under(to):
		return to
	var mobs := ctx.service(&"mobs")
	if mobs != null:
		for id: int in mobs.in_range(to, touch + from.distance_to(to)):
			var there: Variant = mobs.position_of(id)
			if there is Vector3:
				var near := Geometry3D.get_closest_point_to_segment(there, from, to)
				if near.distance_to(there) <= touch:
					return near
	return Vector3.INF


func _crash(at: Vector3) -> void:
	_mine["gaze"] = gaze()
	_mine["after"] = after_seconds
	var plane: Dictionary = _planes[ctx.net.local_id()]
	plane["pos"] = at
	ctx.net.send_to_host(&"vlieger:klap", [at, float(plane["speed"])])


func _go_home() -> void:
	if _mine.is_empty():
		return
	var away: bool = _mine["mind"]
	_mine = {}
	var kolvers := ctx.service(&"kolvers")
	if away and kolvers != null:
		kolvers.call_mind_back(self)


## What a mind is asked, see modules/kolvers/kolvers.gd: the view hangs behind the plane
## and looks where its pilot wants to go.
func gaze() -> Transform3D:
	if _mine["after"] >= 0.0 or not _planes.has(ctx.net.local_id()):
		return _mine["gaze"]
	var plane: Dictionary = _planes[ctx.net.local_id()]
	var node: Node3D = plane["node"]
	var middle: Vector3 = node.global_position if node != null else plane["pos"]
	var how := Basis.from_euler(Vector3(_mine["pitch"], _mine["yaw"], 0.0))
	var back := how.z * view_back + Vector3.UP * view_above
	return Transform3D(how, middle + back * _free(0.25, middle + Vector3.UP * 0.4, back))


func look(turn: Vector2) -> void:
	steer(_mine["yaw"] - turn.x, _mine["pitch"] - turn.y)


## Its pilot lets go: it bursts here.
func let_go() -> void:
	if _mine["after"] < 0.0 and _mine["hold"] <= 0.0:
		_crash(_planes[ctx.net.local_id()]["pos"])


## The body called: the plane goes on with nobody in it.
func recalled() -> void:
	if not _mine.is_empty():
		_mine["mind"] = false


func board() -> Dictionary:
	var plane: Dictionary = _planes.get(ctx.net.local_id(), {})
	return {"title": title, "keys": keys, "shots": _mine["shots"], "shots_total": _mine["shots_total"],
			"left": plane.get("fuel", 0.0), "total": fuel_seconds}


# --- where they are, from the pilot to the host and from there to everybody ---------------------

func _encode_own() -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	var me := ctx.net.local_id()
	if not _mine.is_empty() and _mine["after"] < 0.0 and _planes.has(me):
		_put_pose(buffer, me)
	return buffer.data_array


func _encode_all() -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	for peer: int in _planes:
		_put_pose(buffer, peer)
	return buffer.data_array


func _put_pose(buffer: StreamPeerBuffer, peer: int) -> void:
	var plane: Dictionary = _planes[peer]
	var at: Vector3 = plane["pos"]
	buffer.put_u32(peer)
	for number: float in [at.x, at.y, at.z, plane["yaw"], plane["pitch"], plane["roll"], plane["speed"], plane["fuel"]]:
		buffer.put_float(number)


func _decode_from_pilot(peer: int, bytes: PackedByteArray, _tick: int) -> void:
	_take_poses(bytes, peer)


func _decode_all(bytes: PackedByteArray, _tick: int) -> void:
	_take_poses(bytes, 0)


## `only`: whose pose this may be, or 0 for any but the local player's own.
func _take_poses(bytes: PackedByteArray, only: int) -> void:
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	while buffer.get_available_bytes() >= POSE_BYTES:
		var peer := buffer.get_u32()
		var row := PackedFloat32Array()
		for number in 8:
			row.append(buffer.get_float())
		var at := Vector3(row[0], row[1], row[2])
		if not _planes.has(peer) or peer == ctx.net.local_id() or (only != 0 and peer != only) or not Array(row).all(is_finite):
			continue
		var plane: Dictionary = _planes[peer]
		plane["pos"] = at
		plane["yaw"] = row[3]
		plane["pitch"] = row[4]
		plane["roll"] = row[5]
		plane["speed"] = row[6]
		plane["fuel"] = row[7]
		plane["heard"] = 0.0
