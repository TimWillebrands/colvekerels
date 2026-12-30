extends "res://core/loper.gd"
## One kolver: the root of kolver.tscn. The owning peer simulates it; everyone
## else sees a puppet that replays received states a little in the past.
##
## The core moves it (slarp/kolver/), by the numbers in the `config` resource: how
## it runs, jumps and crouches, and how far the camera sits. Another one, from
## lopen/, changes the whole feel. This script tells the core how the kolver stands
## and what the brain wants, and shows what comes of it; blik.gd smooths that.
##
## Its body is an upright cylinder, as wide and high as `config` says: the flat
## bottom holds on to stairs going down, where a capsule rolls off the edge and
## flies, and unlike a box it has no corners that turn into walls.
##
## How a kolver looks is edited in the scene. This script expects these nodes:
##   Rig          follows the body, smoothed between ticks and on stairs (blik.gd)
##   Rig/Lijf     everything visible goes in here; it is squashed to crouch
##   Rig/Lijf/Figuur  the figure: the blank doll until set_look() swaps it
##                for another (a class's)
##   CameraRig    the camera; removed for other players
##
## A figure that moves has show_motion() and gesture(), like figuur.gd: the
## kolver tells it every frame how it moves, on every peer. A figure without
## them stands still and is only squashed to crouch. A figure with
## show_traits(), like pop.gd, is told what is known of its player (taken,
## shows, face, hat) with show_traits() here; a new figure is told again.
##
## The ground: each tick the local kolver looks at what it stands on. A body
## in group "drassig" that no piece in `firm_ground` covers is bog. In the bog
## run speed and jump height drop, and a landing keeps only a share of the
## run-up. The `Tuning` the kolvers module hands over says how much.
##
## Jumps in the air: `tuning.air_jumps` of them between two landings, each a
## new press of the jump key. A press just above the ground is left alone, for
## it is meant for the next hop.
##
## A carrier (a zipline, say) can take the local kolver over: anything with
## carry(state, delta) -> {pos, vel, done}, asked once per tick. The kolver moves
## to `pos` and stops at solid things; being blocked or `done` lets go of it with
## `vel`. While carried it is in the air.
##
## A mind (the local player's own, on its way as a spirit or in a plane) can leave
## the body: anything with gaze() -> Transform3D, where the camera is then and what
## it looks at, and look(turn), which gets the mouse. The body stays behind on its
## knees: it can be pushed, but nobody steers it. See `mind`.

const Context = preload("res://core/context.gd")
const Net = preload("res://core/net/net.gd")
const Track = preload("res://core/net/track.gd")
const Natuur = preload("res://core/natuur.gd")
const Kijker = preload("res://modules/kolvers/kijker.gd")
const Blik = preload("res://modules/kolvers/blik.gd")

## What it is on: nothing, a floor that holds it, or a slope it slides off.
enum FloorType { NONE, FLOOR, RAMP }

const DELAY_TICKS := 6.0
## How fast the body squashes on the ground, in whole heights per second.
const SQUASH_SPEED := 6.0
## How fast the figure sinks into the bog and comes out, in metres per second.
const SINK_SPEED := 1.2
const BOG_GROUP := &"drassig"
## The node under Rig/Lijf that is the figure.
const FIGURE := "Figuur"
## How fast the figure turns to its mirror and back, in turns of the way per
## second.
const MIRROR_SPEED := 8.0
const MIRROR_LIGHT := "Spiegellicht"

## What the kolvers module sets on top of `config`; the core reads it by these
## names. Bonuses are fractions ("mods"); the bog shares say what is left in the
## bog.
class Tuning:
	## loop.snelheid: more run speed.
	var speed_bonus := 0.0
	## loop.sprong: more jump height.
	var jump_bonus := 0.0
	## loop.luchtsprong: jumps in the air between two landings.
	var air_jumps := 0
	## Falling this close above the ground a press of the jump key waits for
	## the landing, in metres.
	var air_jump_floor := 0.6
	## loop.dras: raises the bog's share of run speed, up to all of it.
	var bog_bonus := 0.0
	## Share of run speed left in the bog.
	var bog_speed := 1.0
	## Share of jump height left in the bog.
	var bog_jump := 1.0
	## Share of horizontal speed kept when landing in the bog.
	var bog_landing_keep := 1.0
	## Share of its hold on the ground that a kolver has who was pushed off
	## balance.
	var reel_grip := 0.15

@export var config: KolverLoop

## Set it before the kolver enters the tree.
var physics: Natuur
var peer_id := 0
var is_local := false
var net: Net
## Local only. Anything with yaw, pitch, look(relative) and sample().
var brain: RefCounted
var yaw := 0.0
var pitch := 0.0
var spawn_position := Vector3.ZERO
## Remote only: the newest state received for this kolver.
var net_state: Dictionary = {}
var track := Track.new()

## How far a stroke is wound up, 0 to 1. Local: set by the kolvers module.
## Remote: received with the state.
var windup := 0.0
## Remote only: whether the kolver stood on something in the newest state.
var net_on_floor := true
## Remote only: whether the kolver stood in the bog in the newest state.
var net_in_bog := false
## Metres the figure sinks into the bog, so everyone sees who is stuck. Looks
## only; set by the kolvers module on every peer.
var bog_sink := 0.0

## Local: bonuses and bog shares.
var tuning := Tuning.new()
## Local: pieces that make ground firm, anything with covers(point, margin).
var firm_ground: Array = []
## Local: how the kolver stands since its last tick.
var floor_type := FloorType.NONE
## Which way what it is on faces; up in the air.
var ground_normal := Vector3.UP
## The kolver stands in the bog now.
var in_bog := false
## Where the player wants to go: level, and as long as the speed they want.
var move_dir := Vector3.ZERO
## What carries the kolver now, or null.
var carrier: Object
## Local: what the player looks through instead of the eyes of the kolver, or null.
var mind: Object
## Seconds the view takes to a mind that left, and back.
var mind_seconds := 0.35
## Local: jumped in the air just now, from where it still is.
signal air_jumped
## Newest known, on any peer.
var crouched := false

var _state: Dictionary = {}       # what the core gave at the last tick, by name
var _push := Vector3.ZERO         # velocity from outside, for the next tick
var _reel := 0.0                  # seconds that push takes its footing away
var _away := 0.0                  # how far the view is on its way to the mind, 0 to 1
var _gaze := Transform3D.IDENTITY # what the mind saw last
var _view: Blik
var _camera: Kijker
var _rig: Node3D
var _lijf: Node3D
## The figure under Rig/Lijf when it can move, or null.
var _figure: Node3D
var _dazed := false
## What is known of the player, for a figure that shows it.
var _traits: Dictionary = {}
## The figure faces the kolver's own camera: see mirror().
var _mirrored := false


## Called before the kolver enters the tree.
func setup(p_peer: int, p_local: bool, ctx: Context) -> void:
	peer_id = p_peer
	is_local = p_local
	net = ctx.net
	physics = ctx.physics
	# _view places what is seen, every frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body_width = config.width
	body_height = config.stand_height
	_view = Blik.new(config)
	_rig = get_node("Rig")
	_lijf = get_node("Rig/Lijf")
	_adopt(_lijf.get_node_or_null(FIGURE) as Node3D)
	var camera := get_node_or_null("CameraRig") as Kijker
	if camera != null and (ctx.headless or not is_local):
		camera.free()
	elif camera != null:
		_camera = camera
		_camera.physics = physics
		_camera.distance = config.third_person_distance


func _ready() -> void:
	_rig.top_level = true
	if _camera != null:
		_camera.camera.current = true


func _enter_tree() -> void:
	if is_local:
		physics.add_walker(self)


func _exit_tree() -> void:
	if is_local:
		physics.remove_walker(self)


## Replace the figure under Rig/Lijf with an instance of `scene` (a model that
## faces +Z, feet at its origin). A null scene keeps the figure.
func set_look(scene: PackedScene) -> void:
	if scene == null or _lijf == null:
		return
	var made := scene.instantiate() as Node3D
	if made == null:
		return
	var worn_out := _lijf.get_node_or_null(FIGURE)
	if worn_out != null:
		_lijf.remove_child(worn_out)
		worn_out.queue_free()
	made.name = FIGURE
	# Models face +Z; a kolver looks along -Z.
	made.rotation.y = PI
	_lijf.add_child(made)
	_adopt(made)


## What is known of this kolver's player, for a figure that shows it: see
## pop.gd. Adds to what was said before; a key said again replaces it.
func show_traits(traits: Dictionary) -> void:
	_traits.merge(traits, true)
	_tell_traits()


## Local looks only: turn the figure to face the kolver's own camera, as in
## a mirror, so its player sees its face; false turns it back. The kolver
## itself keeps looking where it looked. Meanwhile the light "Spiegellicht"
## before its face is on, so the face shows in a level with the sun behind it.
func mirror(on: bool) -> void:
	_mirrored = on
	var light := _lijf.get_node_or_null(MIRROR_LIGHT) as Node3D if _lijf != null else null
	if light != null:
		light.visible = on


## Looks only: the kolver is dazed, or no longer. A new figure is told again.
func show_dazed(on: bool) -> void:
	_dazed = on
	if _figure != null and _figure.has_method(&"show_dazed"):
		_figure.call(&"show_dazed", on)


func _adopt(figure: Node3D) -> void:
	_figure = figure if figure != null and figure.has_method(&"show_motion") and figure.has_method(&"gesture") else null
	_tell_traits()
	if _dazed:
		show_dazed(true)


func _tell_traits() -> void:
	var figure := _lijf.get_node_or_null(FIGURE) if _lijf != null else null
	if figure != null and figure.has_method(&"show_traits"):
		figure.call(&"show_traits", _traits)


## Make the figure do something once, such as "slag". False when it cannot.
func gesture(gesture_name: StringName) -> bool:
	return _figure != null and bool(_figure.gesture(gesture_name))


## The figure when it can move, or null (tests and tools).
func figure() -> Node3D:
	return _figure


## Whether the kolver stands on something, on any peer. Carried is in the air.
func on_floor() -> bool:
	if is_local:
		return carrier == null and floor_type != FloorType.NONE
	return net_on_floor


## Whether the kolver stands in the bog, on any peer.
func in_bog_now() -> bool:
	return in_bog if is_local else net_in_bog


## Local: add velocity from outside, such as a blast. With `cancel_fall` a
## downward speed is zeroed first, so a launch throws as high however fast
## the kolver came down. With `reel` it loses its footing for that many seconds
## on the ground, and slides on. Who is carried feels nothing of it, also not later.
func launch(velocity_change: Vector3, cancel_fall: bool = false, reel: float = 0.0) -> void:
	if cancel_fall and velocity.y < 0.0:
		velocity.y = 0.0
	_push += velocity_change
	_reel = maxf(_reel, reel)


## Puts it somewhere else at once.
func teleport(to: Transform3D) -> void:
	global_transform = to
	_push = Vector3.ZERO
	_reel = 0.0


## Local: how fast it runs now, with its bonuses and the bog, in metres per second.
func run_speed() -> float:
	return physics.core.run_speed(_rules(), _stand())


func aim() -> Dictionary:
	var direction := Basis(Vector3.UP, yaw) * (Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD)
	return {
		"origin": global_position + Vector3.UP * eye_height(),
		"dir": direction, "yaw": yaw, "pitch": pitch,
	}


## Local: bring the view this many times nearer; 1 is as it was.
func zoom_to(times: float) -> void:
	if _camera != null:
		_camera.zoom_to(times)


## How many times nearer the view is now.
func zoom() -> float:
	return _camera.zoom if _camera != null else 1.0


## Height of the eyes above the feet: where aiming starts.
func eye_height() -> float:
	return config.crouch_view_offset if crouched else config.standing_view_offset


## Height of the middle of the body: where a blast pushes.
func center_height() -> float:
	return (config.crouch_height if crouched else config.stand_height) * 0.5


## Remote: a state arrived for this kolver, stamped in host ticks.
func receive_state(tick: float, at: Vector3, moving: Vector3, facing: float, looking: float, crouching: bool, standing: bool = true, wound: float = 0.0, sunk: bool = false) -> void:
	net_state = {"pos": at, "vel": moving, "yaw": facing, "pitch": looking}
	crouched = crouching
	net_on_floor = standing
	net_in_bog = sunk
	windup = wound
	track.push(tick, at, Quaternion(Vector3.UP, facing), moving)


func known_position() -> Vector3:
	if is_local or net_state.is_empty():
		return global_position
	return net_state["pos"]


# --- a tick ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_local or brain == null:
		return
	var wish: Dictionary = brain.sample() if mind == null else {"crouch": on_floor()}
	yaw = brain.yaw
	pitch = brain.pitch
	basis = Basis(Vector3.UP, yaw)
	_view.follow(global_position)
	if carrier != null:
		_ride(wish, delta)
	else:
		_walk(wish, delta)


## One tick on its own legs.
func _walk(wish: Dictionary, delta: float) -> void:
	var core := physics.solid()
	var rules := _rules()
	var move: Vector2 = wish.get("move", Vector2.ZERO)
	var row: PackedFloat64Array = core.walk(rules, _stand(), Kern.row({
		"aside": move.x, "ahead": move.y, "yaw": yaw, "jump": wish.get("jump", false),
		"crouch": wish.get("crouch", false), "sprint": wish.get("sprint", false),
		"push_x": _push.x, "push_y": _push.y, "push_z": _push.z, "reel": _reel, "dt": delta,
	}, core.wish_names()))
	var told := Kern.read(core.told_names(), row, _state.size())
	_push = Vector3.ZERO
	_reel = 0.0
	move_dir = Vector3(told["wish_x"], 0.0, told["wish_z"])
	if told["air_jumped"] > 0.0:
		air_jumped.emit()
	_take(row)
	var soft := floor_type == FloorType.FLOOR \
			and _is_bog(int(told["under"]), Vector3(told["under_x"], told["under_y"], told["under_z"]))
	if soft != in_bog:
		_take(core.wade(rules, _stand(), soft))
	_after(told, delta)


## One tick in the hands of the carrier.
func _ride(wish: Dictionary, delta: float) -> void:
	_push = Vector3.ZERO
	_reel = 0.0
	var answer: Variant = null
	if is_instance_valid(carrier) and carrier.has_method(&"carry"):
		answer = carrier.call(&"carry", {
			"pos": global_position, "vel": velocity, "move": wish.get("move", Vector2.ZERO),
			"jump": wish.get("jump", false), "crouch": wish.get("crouch", false),
			"yaw": yaw, "pitch": pitch,
		}, delta)
	if not (answer is Dictionary):
		carrier = null
		return
	var core := physics.solid()
	var to: Vector3 = answer.get("pos", global_position)
	var speed: Vector3 = answer.get("vel", velocity)
	var row: PackedFloat64Array = core.led(_rules(), _stand(), Kern.row({
		"x": to.x, "y": to.y, "z": to.z, "vx": speed.x, "vy": speed.y, "vz": speed.z,
		"jump": wish.get("jump", false),
	}, core.lead_names()))
	var told := Kern.read(core.told_names(), row, _state.size())
	_take(row)
	if told["blocked"] > 0.0 or bool(answer.get("done", false)):
		carrier = null
	_after(told, delta)


func _after(told: Dictionary, delta: float) -> void:
	_view.tick(global_position, told, crouched, Vector2(velocity.x, velocity.z).length(), delta)
	if told["fell"] > 0.0:
		carrier = null
		velocity = Vector3.ZERO
		teleport(Transform3D(basis, spawn_position))


## The numbers it moves by, for the core.
func _rules() -> PackedFloat64Array:
	var row := PackedFloat64Array()
	for key in Kern.names(physics.core.kolver_rule_names()):
		row.append(float((config if key in config else tuning)[key]))
	return row


## How it stands, for the core. Its place and its velocity may have been set from
## outside since the last tick.
func _stand() -> PackedFloat64Array:
	var names: String = physics.core.kolver_state_names()
	if _state.is_empty():
		for key in Kern.names(names):
			_state[key] = 0.0
		_state["ny"] = 1.0
	var at := global_position
	_state.merge({"x": at.x, "y": at.y, "z": at.z, "vx": velocity.x, "vy": velocity.y, "vz": velocity.z}, true)
	return Kern.row(_state, names)


func _take(row: PackedFloat64Array) -> void:
	_state = Kern.read(physics.core.kolver_state_names(), row)
	global_position = Vector3(_state["x"], _state["y"], _state["z"])
	velocity = Vector3(_state["vx"], _state["vy"], _state["vz"])
	floor_type = int(_state["floor_type"]) as FloorType
	ground_normal = Vector3(_state["nx"], _state["ny"], _state["nz"])
	crouched = _state["crouched"] > 0.0
	in_bog = _state["bog"] > 0.0
	body_height = config.crouch_height if crouched else config.stand_height


## Is this body, touched there, bog that nothing firm covers?
func _is_bog(number: int, at: Vector3) -> bool:
	var under := physics.body_of(number)
	if under == null or not under.is_in_group(BOG_GROUP):
		return false
	for piece: Object in firm_ground:
		if is_instance_valid(piece) and bool(piece.call(&"covers", at)):
			return false
	return true


# --- a frame ---------------------------------------------------------------

func _process(delta: float) -> void:
	if is_local and brain != null:
		# Turn every frame, not every tick, so looking around has no lag.
		basis = Basis(Vector3.UP, brain.yaw)
	elif not is_local:
		var found := track.sample(net.host_tick() - DELAY_TICKS)
		if not found.is_empty():
			global_position = found[0]
			basis = Basis(found[1] as Quaternion)
	_squash(delta)
	_move_figure(delta)
	_lijf.rotation.y = lerp_angle(_lijf.rotation.y, PI if _mirrored else 0.0, clampf(MIRROR_SPEED * delta, 0.0, 1.0))
	_view.follow(global_position)
	var share := Engine.get_physics_interpolation_fraction()
	_rig.global_transform = Transform3D(global_basis, _view.figure(share))
	if _camera != null and brain != null:
		_view.ease_crouch(crouched, delta)
		_camera.pitch = brain.pitch
		_camera.place(_view.eyes(share), global_rotation.y)
		_follow_mind(delta)


## The view goes along with a mind that left, and comes back without it.
func _follow_mind(delta: float) -> void:
	if is_instance_valid(mind):
		_gaze = mind.call(&"gaze")
	_away = move_toward(_away, 1.0 if mind != null else 0.0, delta / maxf(mind_seconds, 0.001))
	if _away > 0.0:
		_camera.visit(_gaze, smoothstep(0.0, 1.0, _away))


## Tell the figure how the kolver moves, in the kolver's own frame.
func _move_figure(delta: float) -> void:
	if _figure == null:
		return
	var moving: Vector3 = velocity
	var looking := pitch
	if not is_local:
		moving = net_state.get("vel", Vector3.ZERO)
		looking = net_state.get("pitch", 0.0)
	var own := global_transform.basis.inverse() * moving
	_figure.show_motion(Vector2(own.x, -own.z), on_floor(), crouched, looking, windup, delta)


func _squash(delta: float) -> void:
	var target := config.crouch_height / config.stand_height if crouched else 1.0
	# A figure that crouches by itself is squashed only as far as it asks.
	if crouched and _figure != null and "crouch_squash" in _figure:
		target = clampf(float(_figure.get("crouch_squash")), target, 1.0)
	# A crouch in the air lifts the feet at once, so the body shrinks at once.
	var airborne := is_local and floor_type != FloorType.FLOOR
	_lijf.scale.y = target if airborne else move_toward(_lijf.scale.y, target, SQUASH_SPEED * delta)
	var sunk := -bog_sink if in_bog_now() else 0.0
	_lijf.position.y = move_toward(_lijf.position.y, sunk, SINK_SPEED * delta)
