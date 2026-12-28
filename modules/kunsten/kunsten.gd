extends "res://core/module.gd"
## The arts of getting about: the vaulting pole, riding a ball and the stroke
## that sends a friend flying.
##
## The pole (E, for everyone): planted a little ahead, it throws the kolver
## `vault_height` metres up and at least `vault_forward` m/s on: about six
## metres far, or up a wall of three metres from standing. What speed the
## kolver has it keeps, and `speed_to_height` of the energy of that speed
## becomes height on top. It needs ground within reach of the pole, from the
## ground or from the air, so it chains with a hop, a blast and a slope. When a
## wall stops the kolver on its way up, the pole pushes it on over the edge.
## Then it rests for `vault_seconds`. "loop.polsstok" v: (1 + v) times as high,
## and 1 + v times as soon ready.
##
## Balrijden ("kunst.balrijden" 1 or more): a Drijfslag (`ride_kind`) while
## crouched takes the kolver along on the ball. See balrit.gd for how it goes.
## The host keeps the ball under the rider, so whatever stands in the way is
## hit by it.
##
## Meeslag: a stroke at a friend who crouches within `friend_reach` is not for
## a ball but for them, and off they go. Crouching is how a friend says yes.
## "kunst.meeslag" v: (1 + v) times as hard, by who strikes.
##
## Who decides: a kolver is moved by its own peer, as the kolvers module has
## it, so a vault and a ride begin at the key press, with no wait for the
## host. The host is told; it lets every peer see a vault only when that pole
## could have rested, binds the ball of a ride, and decides every meeslag.
##
## Uses services "kolvers" (motion_local, local_aim, launch_local, carry_local,
## position_of, velocity_of, crouched_of, drawn_position_of, part_of ...),
## "stroke" (predict: how a ball leaves), "balls" (deflect_ball on the host;
## show_ball(id, on) when it has that: the rider sees their own ball instead of
## the late one) and "mods", per peer. All optional: without one, that art is
## off or plain.
## Service "arts":
##   vault() -> bool          the local kolver plants its pole now; false when
##                            the pole rests, or finds no ground
##   state() -> {pole_left, pole_total, riding}   of the local player: seconds
##                            until the pole is ready, of how many, and whether
##                            they ride a ball
##   takes_stroke(peer, kind, power, yaw, pitch) -> bool   (host) asked by the
##                            slag module: true when that stroke was a meeslag
## Bus: emits "arts.vault" {peer, pos (of the pole's foot)}, "arts.ride" {peer,
## pos} and "arts.launched" {peer, pos, by} on every peer, and for the local
## player "arts.denied" {peer, left}. Reacts to "stroke.swung", "stroke.denied",
## "stroke.struck", "kolver.dazed" and "match.reset".
## Net: "kunsten:vault" and "kunsten:ride" (to the host), "kunsten:vaulted",
## "kunsten:riding" and "kunsten:launched" (to all), "kunsten:fly" (to the one
## who flies).
## Key: E (kunsten_polsstok).

const InputUtil = preload("res://core/input_util.gd")
const Layers = preload("res://core/layers.gd")
const Balrit = preload("res://modules/kunsten/balrit.gd")

@export_group("Polsstok")
## Metres a vault lifts a kolver who stands still.
@export_range(0.5, 10.0, 0.1) var vault_height := 3.5
## The least speed forward it gives, in m/s. More speed than this is kept.
@export_range(0.0, 20.0, 0.1) var vault_forward := 5.2
## Share of the energy of the kolver's speed that is added as height. The speed
## itself is kept: a good run is worth it.
@export_range(0.0, 1.0, 0.01) var speed_to_height := 0.35
## No vault goes higher than this, in metres.
@export_range(1.0, 30.0, 0.5) var vault_highest := 11.0
## Share of the height left when the pole stands in the bog.
@export_range(0.0, 1.0, 0.05) var vault_in_bog := 0.6
## Seconds before the pole can be planted again.
@export_range(0.0, 30.0, 0.1) var vault_seconds := 5.0
## Metres ahead of the feet where the pole is planted.
@export_range(0.0, 4.0, 0.1) var plant_ahead := 1.4
## How far below the feet the pole still finds the ground, in metres.
@export_range(0.0, 4.0, 0.1) var plant_below := 1.9
## Seconds the pole still pushes a kolver on when a wall stopped them.
@export_range(0.0, 3.0, 0.05) var push_seconds := 1.0
## Below this speed a kolver vaults where they push or look, not where they
## drift, in m/s.
@export_range(0.0, 10.0, 0.1) var aim_below := 2.5

@export_group("The pole in sight")
## The pole: a model standing on its foot at the origin.
@export var pole_scene: PackedScene
## Its length in metres.
@export var pole_length := 3.4
## Seconds its foot stays planted, and seconds the kolver holds on to it after.
@export var planted_seconds := 0.32
@export var held_seconds := 0.75
## Seconds a vault of another player is shown later, because their figure is
## drawn that much in the past.
@export_range(0.0, 0.5, 0.01) var others_late := 0.1

@export_group("Balrijden")
## The stroke whose ball can be ridden.
@export var ride_kind := "drijf"
## The slowest and the fastest a ride begins, in m/s: a kolver is heavy.
@export var ride_start := Vector2(11.0, 26.0)
## A rolling ball slower than this ends the ride.
@export var ride_slowest := 4.5
## The ride ends after this many seconds.
@export var ride_seconds := 7.0
## Share of its speed the rolling ball loses per second.
@export_range(0.0, 2.0, 0.01) var ride_drag := 0.16
## Degrees per second a sideways key bends the way.
@export_range(0.0, 360.0, 1.0) var ride_steer := 65.0
@export var ride_gravity := 18.0
## Speed upward when jumping off, in m/s.
@export var ride_jump := 7.0
## How high the feet are above the ground: the size of the ball.
@export_range(0.1, 1.0, 0.01) var ride_height := 0.34
## The ball the rider sees underfoot when the real one comes late.
@export var ridden_ball: PackedScene

@export_group("Meeslag")
## How near a crouching friend must be, in metres.
@export var friend_reach := 2.2
## Their speed at the weakest and at the fullest wind-up, in m/s.
@export var friend_speed := Vector2(9.0, 19.0)
## How steeply they leave, in degrees, by kind of stroke.
@export var friend_loft: Dictionary[String, float] = {"drijf": 30.0, "boog": 60.0, "rol": 14.0}
## How much looking up or down adds to that: 1 is all of it.
@export_range(0.0, 1.0, 0.05) var friend_pitch := 0.5

var _now := 0.0
var _pole_ready := 0.0
var _pole_wait := 0.0
## The way over the edge the pole still pushes: {dir, speed, until}, or empty.
var _push := {}
var _rit: Balrit
## The ball of the local ride, as the host named it, or -1.
var _rit_ball := -1
## The rider's own ball, on a client.
var _own_ball: Node3D
var _host_pole: Dictionary = {}  # host: peer -> when its pole is ready
var _host_asked: Dictionary = {}  # host: peer -> when it asked for a ride
var _host_rides: Dictionary = {}  # host: peer -> ball id
var _poles: Dictionary = {}  # peer -> {node, foot, dir, age}


func _module_setup() -> void:
	InputUtil.ensure_key(&"kunsten_polsstok", KEY_E)
	InputUtil.ensure_pad(&"kunsten_polsstok", JOY_BUTTON_RIGHT_STICK)
	ctx.net.on_event(&"kunsten:vault", _host_on_vault)
	ctx.net.on_event(&"kunsten:ride", _host_on_ride)
	ctx.net.on_host_event(&"kunsten:vaulted", _on_vaulted)
	ctx.net.on_host_event(&"kunsten:riding", _on_riding)
	ctx.net.on_host_event(&"kunsten:launched", _on_launched)
	ctx.net.on_host_event(&"kunsten:fly", _on_fly)
	ctx.bus.on(&"stroke.swung", _on_swung)
	ctx.bus.on(&"stroke.denied", _on_denied)
	ctx.bus.on(&"stroke.struck", _on_struck)
	ctx.bus.on(&"kolver.dazed", _on_dazed)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.provide(&"arts", self)


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_left.connect(_host_on_left)


func _module_teardown() -> void:
	if ctx.net.peer_left.is_connected(_host_on_left):
		ctx.net.peer_left.disconnect(_host_on_left)


# --- service ---------------------------------------------------------------

func state() -> Dictionary:
	return {"pole_left": maxf(_pole_ready - _now, 0.0), "pole_total": _pole_wait, "riding": _rit != null}


func vault() -> bool:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return false
	var motion: Dictionary = kolvers.motion_local()
	if motion.is_empty() or kolvers.carried_local():
		return false
	if _now < _pole_ready:
		_deny()
		return false
	var vel: Vector3 = motion["vel"]
	var level := Vector3(vel.x, 0.0, vel.z)
	var way := _way(kolvers, level, motion["wish"])
	var found: Variant = _plant(motion["pos"], way)
	if found == null:
		_deny()
		return false

	var me := ctx.net.local_id()
	var better := maxf(1.0 + _mod(me, &"loop.polsstok"), 0.25)
	var gravity := _gravity(kolvers)
	var rising := maxf(vel.y, 0.0)
	var energy := (level.length_squared() + rising * rising) / (2.0 * gravity)
	var share := vault_in_bog if kolvers.on_bog_local() else 1.0
	var height := minf(vault_height * better * share + energy * speed_to_height, vault_highest)
	var speed := maxf(level.length(), vault_forward * sqrt(better))
	var wanted := way * speed + Vector3.UP * sqrt(2.0 * gravity * height)
	kolvers.launch_local(wanted - vel)
	_push = {"dir": way, "speed": speed, "until": _now + push_seconds}
	_pole_wait = vault_seconds / better
	_pole_ready = _now + _pole_wait

	ctx.net.send_to_host(&"kunsten:vault", [found, way])
	_show_vault(me, found, way, 0.0)
	return true


## Host: whether a stroke is for a friend who crouches in front of `peer_id`.
## Then they fly, and no ball is struck.
func takes_stroke(peer_id: int, kind: String, power: float, yaw: float, pitch: float) -> bool:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not ctx.net.is_host():
		return false
	var from: Variant = kolvers.position_of(peer_id)
	if from == null:
		return false
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var friend := 0
	var nearest := friend_reach
	for other: int in kolvers.peer_ids():
		if other == peer_id or not kolvers.crouched_of(other):
			continue
		var offset: Vector3 = kolvers.position_of(other) - (from as Vector3)
		if offset.length() <= nearest and Vector3(offset.x, 0.0, offset.z).dot(forward) > 0.0:
			nearest = offset.length()
			friend = other
	if friend == 0:
		return false
	var loft := clampf(deg_to_rad(float(friend_loft.get(kind, 30.0))) + pitch * friend_pitch, deg_to_rad(5.0), deg_to_rad(80.0))
	var speed := lerpf(friend_speed.x, friend_speed.y, clampf(power, 0.0, 1.0)) * maxf(1.0 + _mod(peer_id, &"kunst.meeslag"), 0.0)
	ctx.net.send_to(friend, &"kunsten:fly", (forward * cos(loft) + Vector3.UP * sin(loft)) * speed)
	ctx.net.broadcast(&"kunsten:launched", {"peer": friend, "pos": kolvers.position_of(friend), "by": peer_id})
	return true


func debug_text() -> String:
	return "arts: pole %.1f s%s" % [state()["pole_left"], ", riding" if _rit != null else ""]


# --- the pole, on the peer whose kolver it is ----------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"kunsten_polsstok"):
		vault()


## Where a vault goes: on with a run, else where the player pushes, else where
## they look.
func _way(kolvers: Object, level: Vector3, wish: Vector3) -> Vector3:
	if level.length() >= aim_below:
		return level.normalized()
	if Vector3(wish.x, 0.0, wish.z).length() > 0.1:
		return Vector3(wish.x, 0.0, wish.z).normalized()
	return Basis(Vector3.UP, float(kolvers.local_aim().get("yaw", 0.0))) * Vector3.FORWARD


## Where the foot of the pole finds ground, or null. A wall nearer than
## `plant_ahead` has it stand before the wall.
func _plant(feet: Vector3, way: Vector3) -> Variant:
	var space := get_world_3d().direct_space_state
	var waist := feet + Vector3.UP
	var ahead := plant_ahead
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(waist, waist + way * plant_ahead, Layers.WORLD))
	if not wall.is_empty():
		ahead = maxf(waist.distance_to(wall["position"]) - 0.15, 0.0)
	# At the edge of a roof there is nothing ahead: then right below.
	for distance: float in [ahead, 0.0]:
		var top := waist + way * distance
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * (1.0 + plant_below), Layers.WORLD))
		if not ground.is_empty():
			return ground["position"]
	return null


## A wall took the kolver's speed on the way up: over the edge the pole gives
## it back. Whoever pushes the other way is let go.
func _push_on(kolvers: Object) -> void:
	if _push.is_empty():
		return
	var motion: Dictionary = kolvers.motion_local()
	var way: Vector3 = _push["dir"]
	var began := float(_push["until"]) - push_seconds
	if motion.is_empty() or _now > float(_push["until"]) or kolvers.carried_local() \
			or (motion["wish"] as Vector3).dot(way) < -0.1 or (motion["on_floor"] and _now > began + 0.1):
		_push = {}
		return
	var vel: Vector3 = motion["vel"]
	if Vector2(vel.x, vel.z).length() < float(_push["speed"]) * 0.5 and _now > began + 0.05:
		kolvers.launch_local(way * (float(_push["speed"]) - vel.dot(way)))


func _deny() -> void:
	ctx.bus.emit(&"arts.denied", {"peer": ctx.net.local_id(), "left": state()["pole_left"]})


func _gravity(kolvers: Object) -> float:
	var kolver: Node3D = kolvers.local_kolver()
	var config: Variant = kolver.get(&"config") if kolver != null else null
	return maxf(float(config.gravity), 1.0) if config != null else 18.0


# --- the pole, for everyone -----------------------------------------------------

func _host_on_vault(sender: int, data: Variant) -> void:
	if not (data is Array) or (data as Array).size() != 2 or not (data[0] is Vector3) or not (data[1] is Vector3):
		return
	# A little early counts: the way here takes longer one time than another.
	if _now < float(_host_pole.get(sender, 0.0)) - 0.3:
		return
	_host_pole[sender] = _now + vault_seconds / maxf(1.0 + _mod(sender, &"loop.polsstok"), 0.25)
	ctx.net.broadcast(&"kunsten:vaulted", [sender, data[0], data[1]])


func _on_vaulted(_sender: int, data: Variant) -> void:
	var peer_id: int = data[0]
	if peer_id != ctx.net.local_id():
		_show_vault(peer_id, data[1], data[2], others_late)


func _show_vault(peer_id: int, foot: Vector3, way: Vector3, late: float) -> void:
	ctx.bus.emit(&"arts.vault", {"peer": peer_id, "pos": foot})
	_drop_pole(peer_id)
	if ctx.headless or pole_scene == null:
		return
	var pole := pole_scene.instantiate() as Node3D
	pole.top_level = true
	pole.visible = false
	pole.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(pole)
	_poles[peer_id] = {"node": pole, "foot": foot, "dir": way, "age": -late}


func _drop_pole(peer_id: int) -> void:
	if _poles.has(peer_id):
		(_poles[peer_id]["node"] as Node).queue_free()
		_poles.erase(peer_id)


## The foot stays planted and the pole leans along with the hand; then the
## hand takes it along, foot trailing, and puts it away.
func _draw_poles(delta: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	for peer_id: int in _poles.keys():
		var pole: Dictionary = _poles[peer_id]
		pole["age"] += delta
		var age: float = pole["age"]
		var at: Variant = kolvers.drawn_position_of(peer_id) if kolvers != null else null
		if at == null or age > planted_seconds + held_seconds:
			_drop_pole(peer_id)
			continue
		var node: Node3D = pole["node"]
		node.visible = age >= 0.0
		var palm: Node3D = kolvers.part_of(peer_id, "HandL")
		var hand: Vector3 = palm.global_position if palm != null else (at as Vector3) + Vector3.UP * 1.1
		var foot: Vector3 = pole["foot"]
		var way: Vector3 = pole["dir"]
		var lean := (hand - foot).normalized() if hand.distance_to(foot) > 0.1 else Vector3.UP
		if age > planted_seconds or hand.distance_to(foot) > pole_length * 0.92:
			var since := clampf((age - planted_seconds) / 0.25, 0.0, 1.0)
			lean = lean.slerp((way * 0.75 + Vector3.UP * 0.65).normalized(), since) if lean.dot(way + Vector3.UP) > -0.9 else Vector3.UP
			foot = hand - lean * pole_length * 0.6
		var side := lean.cross(way if absf(lean.dot(way)) < 0.98 else Vector3.UP).normalized()
		var gone := clampf((planted_seconds + held_seconds - age) / 0.15, 0.05, 1.0)
		node.global_transform = Transform3D(Basis(side, lean, side.cross(lean)).scaled(Vector3.ONE * gone), hand + (foot - hand) * gone)


# --- riding a ball --------------------------------------------------------------

## The local player asked for a stroke: crouched, with the art, they go along,
## at once. The host hears of the ride before it hears of the stroke.
func _on_swung(data: Dictionary) -> void:
	var kolvers := ctx.service(&"kolvers")
	var strokes := ctx.service(&"stroke")
	var me := ctx.net.local_id()
	if int(data.get("peer", 0)) != me or str(data.get("kind", "")) != ride_kind or _rit != null \
			or _mod(me, &"kunst.balrijden") < 1.0 or kolvers == null or strokes == null or not kolvers.crouched_of(me):
		return
	var points: PackedVector3Array = strokes.predict(ride_kind, float(data.get("power", 1.0)))["points"]
	if points.size() < 2:
		return
	var leaves := (points[1] - points[0]) * float(Engine.physics_ticks_per_second)
	var rit := Balrit.new(self, leaves.normalized() * clampf(leaves.length(), ride_start.x, ride_start.y))
	if not kolvers.carry_local(rit):
		return
	_rit = rit
	_rit_ball = -1
	_push = {}
	ctx.net.send_to_host(&"kunsten:ride", true)
	if ridden_ball != null and not ctx.headless and not ctx.net.is_host():
		_own_ball = ridden_ball.instantiate() as Node3D
		_own_ball.top_level = true
		_own_ball.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_own_ball)


## The host did not take the stroke of this ride: there is no ball. A try too
## soon during a ride says nothing of it.
func _on_denied(_data: Dictionary) -> void:
	if _rit_ball < 0:
		_end_ride()


func _end_ride() -> void:
	if _rit == null:
		return
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.release_local(_rit)
	_rit = null
	_show_real_ball(true)
	_rit_ball = -1
	if _own_ball != null:
		_own_ball.queue_free()
		_own_ball = null
	ctx.net.send_to_host(&"kunsten:ride", false)


func _show_real_ball(on: bool) -> void:
	var balls := ctx.service(&"balls")
	if _rit_ball >= 0 and _own_ball != null and balls != null and balls.has_method(&"show_ball"):
		balls.show_ball(_rit_ball, on)


func _draw_own_ball(delta: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	var at: Variant = kolvers.drawn_position_of(ctx.net.local_id()) if kolvers != null else null
	if at == null:
		return
	var speed: Vector3 = kolvers.velocity_of(ctx.net.local_id())
	_own_ball.global_position = (at as Vector3) + Vector3.DOWN * ride_height * 0.5
	var axis := Vector3.UP.cross(speed)
	if axis.length() > 0.1:
		_own_ball.global_basis = Basis(axis.normalized(), speed.length() / (ride_height * 0.5) * delta) * _own_ball.global_basis


func _host_on_ride(sender: int, data: Variant) -> void:
	if bool(data):
		if _mod(sender, &"kunst.balrijden") >= 1.0:
			_host_asked[sender] = _now
	else:
		_host_asked.erase(sender)
		_host_rides.erase(sender)


## A ball was struck. On the host it may be the one somebody goes along on.
func _on_struck(data: Dictionary) -> void:
	var peer_id := int(data.get("peer", 0))
	if not ctx.net.is_host() or str(data.get("kind", "")) != ride_kind or float(data.get("share", 1.0)) < 1.0 \
			or _now - float(_host_asked.get(peer_id, -100.0)) > 1.0:
		return
	_host_asked.erase(peer_id)
	_host_rides[peer_id] = int(data.get("ball", -1))
	ctx.net.broadcast(&"kunsten:riding", [peer_id, _host_rides[peer_id]])


func _on_riding(_sender: int, data: Variant) -> void:
	var peer_id: int = data[0]
	if peer_id == ctx.net.local_id() and _rit != null:
		_rit_ball = data[1]
		_show_real_ball(false)
	var kolvers := ctx.service(&"kolvers")
	var at: Variant = kolvers.position_of(peer_id) if kolvers != null else null
	ctx.bus.emit(&"arts.ride", {"peer": peer_id, "pos": at if at != null else Vector3.ZERO})


## Host: a ridden ball goes where its rider goes, under the feet.
func _host_keep_balls_under() -> void:
	var kolvers := ctx.service(&"kolvers")
	var balls := ctx.service(&"balls")
	if kolvers == null or balls == null:
		return
	for peer_id: int in _host_rides.keys():
		var at: Variant = balls.ball_position(_host_rides[peer_id])
		var rider: Variant = kolvers.position_of(peer_id)
		if at == null or rider == null:
			_host_rides.erase(peer_id)
			continue
		var behind := (rider as Vector3) + Vector3.DOWN * ride_height * 0.5 - (at as Vector3)
		balls.deflect_ball(_host_rides[peer_id], kolvers.velocity_of(peer_id) + (behind * 10.0).limit_length(20.0))


# --- meeslag --------------------------------------------------------------------

func _on_fly(_sender: int, data: Variant) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not (data is Vector3):
		return
	_end_ride()
	_push = {}
	kolvers.launch_local(data, true)


func _on_launched(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"arts.launched", data)


# --- every tick -----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_now += delta
	if ctx == null:
		return
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		_push_on(kolvers)
		# Over by itself, or blocked by a wall: the kolver let go then.
		if _rit != null and (_rit.over or not kolvers.carried_local()):
			_end_ride()
	if not _host_rides.is_empty():
		_host_keep_balls_under()


func _process(delta: float) -> void:
	if ctx == null:
		return
	if not _poles.is_empty():
		_draw_poles(delta)
	if _own_ball != null:
		_draw_own_ball(delta)


func _on_dazed(data: Dictionary) -> void:
	if int(data.get("peer", 0)) == ctx.net.local_id():
		_end_ride()


func _on_reset(_data: Dictionary) -> void:
	_end_ride()
	_push = {}
	_pole_ready = 0.0
	_host_pole.clear()


func _host_on_left(peer_id: int) -> void:
	_host_pole.erase(peer_id)
	_host_asked.erase(peer_id)
	_host_rides.erase(peer_id)


func _mod(peer_id: int, key: StringName) -> float:
	var mods := ctx.service(&"mods")
	return float(mods.total(peer_id, key)) if mods != null and mods.has_method("total") else 0.0
