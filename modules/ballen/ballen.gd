extends "res://core/module.gd"
## Balls: rigid bodies simulated by the host, mirrored on clients. Each kind
## of ball is a scene; its mass, bounce, damping, size and look are edited
## there.
##
## Service "balls":
##   spawn_ball(position, velocity, kind = "", spin = 0.0) -> id   (host)
##   strike_ball(id, velocity, spin = 0.0)                         (host)
##     spin  1: topspin, already rolling when it lands, so it runs on
##           0: none, loses speed where it lands
##          -1: backspin, bites and stops
##   nearest_ball(position, radius) -> id, or -1        never a loose one, see below
##   ball_position(id) -> Vector3 or null
##   ball_velocity(id) -> Vector3 or null                          (host)
##   ball_mass(id) -> float or null    in kilos
##   deflect_ball(id, velocity)                                    (host)
##     changes its course without a new stroke: it bounced off or went through
##   remove_ball(id)                                               (host)
##   ball_ids() -> Array, ball_count() -> int
##   ball_kind(id) -> String      its name in `kinds`, "" for no such ball
##   is_loose(id) -> bool         shot, not to be played; see below
##   ball_in_play(id) -> bool     struck, and not come to rest since
##   ball_flown(id) -> float      metres through the air since its last stroke
##   ball_rolled(id) -> float     metres over the ground since its last stroke
##   ball_speed(id) -> float      m/s, as this peer saw it move; 0 when it is
##                                not in play
##   set_heat(id, heat)           looks, on this peer only: 0 cold, 1 coloured,
##                                2 glowing, 3 blazing; the ball's node `Gloed`
##                                says how that looks
##   ball_heat(id) -> float
## Bus: reacts to "world.blast" on the host, and to "stroke.struck" {ball} on
## a client, which is how it knows that a ball starts anew. Emits "ball.landed" {ball, pos,
## vel, mass} on the host when a live ball first touches something solid: vel
## is its velocity just before the touch.
##
## A ball is live from a stroke (strike_ball, or spawn_ball with a velocity)
## until that first touch. Rolling or bouncing on after it does not count
## again; the next stroke makes it live once more.
##
## A ball is in play from a stroke until it has lain still for
## `rest_seconds`. Meanwhile every peer measures how far it flew and rolled:
## it rolls when layer WORLD is within `ground_margin` under it. The host takes
## its speed over the last physics tick. A client measures the positions it
## sees, so its numbers are only for looks; those move once per drawn frame, so
## it takes the speed over the last SEEN_TICKS.
##
## Two metas on the root of a ball's scene, both optional:
##   life_seconds   the ball goes by itself this long after it was made
##   loose          true: shot, not to be played. nearest_ball() passes it by,
##                  it opens no gate (modules/veldtocht) and it does not count for `max_balls`
##
## Every ball body carries the meta "ball_id", so whatever a ball touches can
## tell which ball it was without knowing this module.

const Layers = preload("res://core/layers.gd")
const SyncedBodies = preload("res://core/net/synced_bodies.gd")

## Physics ticks over which a client takes a ball's speed. A frame may show no
## step or several at once; over this many that evens out.
const SEEN_TICKS := 6

## Ball scenes by name. The first one is used when a kind is not known.
@export var kinds: Dictionary[String, PackedScene] = {}
## The oldest ball goes when there are more than this.
@export var max_balls := 200
@export_group("Coming to rest")
## Below this speed a ball on the ground is braked, so it stops instead of creeping.
@export var rest_speed := 0.7
@export var rest_damp := 2.5
## A struck ball slower than this for `rest_seconds` is no longer in play.
@export var still_speed := 0.15
@export var rest_seconds := 0.4
@export_group("Distance")
## A ball with ground within this many metres under it rolls; higher up it flies.
@export_range(0.0, 0.5, 0.01) var ground_margin := 0.08
@export_group("Reactions")
## How hard a blast throws a ball, as a factor on the blast's own speed.
@export var blast_gain := 1.3
@export_group("Network")
## Position updates per second. Read once, when the match starts.
@export var send_hz := 20.0

var _sync: SyncedBodies
var _order: Array[int] = []  # host: spawn order, oldest first
var _live: Dictionary = {}     # host: id -> velocity last tick, for balls not yet landed
var _life: Dictionary = {}     # host: id -> seconds left, for balls that go by themselves
var _runs: Dictionary = {}     # id -> Run, for balls in play


## What a ball did since its last stroke.
class Run:
	var last: Vector3
	var flown := 0.0
	var rolled := 0.0
	var still := 0.0
	var speed := 0.0
	var _ways: Array[float] = []  # metres in each of the last ticks

	func _init(at: Vector3) -> void:
		last = at

	## It came `way` metres this tick: its speed over at most `ticks` ticks.
	func pace(way: float, delta: float, ticks: int) -> void:
		_ways.append(way)
		if _ways.size() > ticks:
			_ways.pop_front()
		var sum := 0.0
		for step in _ways:
			sum += step
		speed = sum / (delta * _ways.size())


func _module_setup() -> void:
	_sync = SyncedBodies.new()
	_sync.name = "Sync"
	add_child(_sync)
	_sync.configure(ctx.net, self, &"ballen", _make, send_hz, false)
	ctx.bus.on(&"world.blast", _on_blast)
	ctx.bus.on(&"stroke.struck", _on_struck)
	ctx.provide(&"balls", self)


# --- service ---------------------------------------------------------------

func spawn_ball(at: Vector3, velocity: Vector3, kind: String = "", spin: float = 0.0) -> int:
	if not ctx.net.is_host():
		return -1
	var id := _sync.spawn({"pos": at, "vel": velocity, "kind": kind})
	var ball := _sync.body(id) as RigidBody3D
	if ball == null:
		return -1
	ball.angular_velocity = _spin_for(ball, velocity, spin)
	if velocity != Vector3.ZERO:
		_live[id] = velocity
		_runs[id] = Run.new(at)
	if ball.has_meta(&"life_seconds"):
		_life[id] = float(ball.get_meta(&"life_seconds"))
	if not is_loose(id):
		_order.append(id)
	while _order.size() > max_balls:
		_forget(_order[0])
	return id


func strike_ball(id: int, velocity: Vector3, spin: float = 0.0) -> void:
	var ball := _sync.body(id) as RigidBody3D
	if ball == null:
		return
	ball.sleeping = false
	ball.linear_velocity = velocity
	ball.angular_velocity = _spin_for(ball, velocity, spin)
	_live[id] = velocity
	_runs[id] = Run.new(ball.global_position)


func deflect_ball(id: int, velocity: Vector3) -> void:
	var ball := _sync.body(id) as RigidBody3D
	if ball == null or not ctx.net.is_host():
		return
	ball.sleeping = false
	ball.linear_velocity = velocity


func ball_in_play(id: int) -> bool:
	return _runs.has(id)


func ball_flown(id: int) -> float:
	var run: Run = _runs.get(id)
	return run.flown if run != null else 0.0


func ball_rolled(id: int) -> float:
	var run: Run = _runs.get(id)
	return run.rolled if run != null else 0.0


func ball_speed(id: int) -> float:
	var run: Run = _runs.get(id)
	return run.speed if run != null else 0.0


func set_heat(id: int, heat: float) -> void:
	var look := _look_of(id)
	if look != null:
		look.call(&"set_heat", heat)


func ball_heat(id: int) -> float:
	var look := _look_of(id)
	return float(look.get(&"heat")) if look != null else 0.0


## The node of a ball that shows its heat, or null.
func _look_of(id: int) -> Node:
	var ball := _sync.body(id)
	var look := ball.get_node_or_null(^"Gloed") if ball != null else null
	return look if look != null and look.has_method(&"set_heat") else null


func nearest_ball(at: Vector3, radius: float) -> int:
	var best := -1
	var best_distance := radius
	for id: int in _sync.bodies:
		var node: Node3D = _sync.bodies[id]
		if is_loose(id):
			continue
		var distance := node.global_position.distance_to(at)
		if distance <= best_distance:
			best_distance = distance
			best = id
	return best


func is_loose(id: int) -> bool:
	var ball := _sync.body(id)
	return ball != null and bool(ball.get_meta(&"loose", false))


func ball_position(id: int) -> Variant:
	return _sync.position_of(id)


func ball_velocity(id: int) -> Variant:
	var ball := _sync.body(id) as RigidBody3D
	if ball == null:
		return null
	return ball.linear_velocity


func ball_mass(id: int) -> Variant:
	var ball := _sync.body(id) as RigidBody3D
	return ball.mass if ball != null else null


func remove_ball(id: int) -> void:
	if ctx.net.is_host() and _sync.bodies.has(id):
		_forget(id)


## Shows or hides a ball on this peer only, as when its owner rides it and
## sees one of their own instead.
func show_ball(id: int, on: bool) -> void:
	var ball := _sync.body(id)
	if ball != null:
		ball.visible = on


func ball_ids() -> Array:
	return _sync.bodies.keys()


func ball_count() -> int:
	return _sync.bodies.size()


func ball_kind(id: int) -> String:
	var ball := _sync.body(id)
	return str(ball.get_meta(&"ball_kind", "")) if ball != null else ""


func debug_text() -> String:
	return "balls: %d" % ball_count()


# --- every peer: how far and how fast a struck ball came ---------------------

func _measure(delta: float) -> void:
	if _runs.is_empty() or delta <= 0.0:
		return
	var space := get_world_3d().direct_space_state
	var ticks := 1 if ctx.net.is_host() else SEEN_TICKS
	for id: int in _runs.keys():
		var ball := _sync.body(id)
		if ball == null:
			_runs.erase(id)
			continue
		var run: Run = _runs[id]
		var at := ball.global_position
		var way := run.last.distance_to(at)
		run.last = at
		run.pace(way, delta, ticks)
		var down := Vector3.DOWN * (float(ball.get_meta(&"radius", 0.16)) + ground_margin)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + down, Layers.WORLD)).is_empty():
			run.flown += way
		else:
			run.rolled += way
		run.still = run.still + delta if way < still_speed * delta else 0.0
		if run.still >= rest_seconds:
			_runs.erase(id)


## A client learns here that a ball starts anew; the host knew when it struck.
func _on_struck(data: Dictionary) -> void:
	var id := int(data.get("ball", -1))
	var ball := _sync.body(id)
	if not ctx.net.is_host() and ball != null:
		_runs[id] = Run.new(ball.global_position)


# --- host simulation -------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_measure(delta)
	if not ctx.net.is_host():
		return
	var lost: Array[int] = []
	for id: int in _life:
		_life[id] -= delta
		if _life[id] <= 0.0:
			lost.append(id)
	for id: int in _sync.bodies:
		var ball := _sync.bodies[id] as RigidBody3D
		if ball == null:
			continue
		if ball.global_position.y < -30.0:
			if not lost.has(id):
				lost.append(id)
			continue
		if _live.has(id):
			_live[id] = ball.linear_velocity
		if ball.sleeping:
			continue
		var slow := ball.linear_velocity.length() < rest_speed and absf(ball.linear_velocity.y) < 0.3
		var rolling_damp: float = ball.get_meta(&"rolling_damp", 0.0)
		ball.linear_damp = rest_damp if slow else rolling_damp
	for id in lost:
		_forget(id)


func _forget(id: int) -> void:
	_order.erase(id)
	_life.erase(id)
	_live.erase(id)
	_runs.erase(id)
	_sync.despawn(id)


## Host: a ball's first touch with something solid after a stroke. Signals
## come after the physics step, so _live still holds the velocity from before it.
func _on_touch(_other: Node, id: int) -> void:
	if not _live.has(id):
		return
	var ball := _sync.body(id) as RigidBody3D
	var velocity: Vector3 = _live[id]
	_live.erase(id)
	if ball != null:
		ctx.bus.emit(&"ball.landed", {"ball": id, "pos": ball.global_position, "vel": velocity, "mass": ball.mass})


func _on_blast(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var origin: Vector3 = data["pos"]
	var radius: float = data["radius"]
	var speed: float = data["speed"]
	for id: int in _sync.bodies:
		var ball := _sync.bodies[id] as RigidBody3D
		if ball == null:
			continue
		var offset := ball.global_position - origin
		var distance := offset.length()
		if distance > radius:
			continue
		var direction := offset / distance if distance > 0.01 else Vector3.UP
		ball.sleeping = false
		ball.linear_velocity += direction * speed * blast_gain * (1.0 - distance / radius)


## The spin of a ball that rolls along the ground at this velocity, scaled.
func _spin_for(ball: RigidBody3D, velocity: Vector3, spin: float) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var radius: float = ball.get_meta(&"radius", 0.16)
	return Vector3.UP.cross(flat) / radius * spin


# --- factory ---------------------------------------------------------------

func _make(id: int, data: Dictionary) -> Node3D:
	var kind := str(data.get("kind", ""))
	if not kinds.has(kind) and not kinds.is_empty():
		kind = kinds.keys()[0]
	var scene: PackedScene = kinds.get(kind)
	if scene == null:
		push_error("[ballen] no ball scenes set in 'kinds'")
		return null
	var ball := scene.instantiate() as Node3D
	ball.set_meta(&"ball_id", id)
	ball.set_meta(&"ball_kind", kind)
	var rigid := ball as RigidBody3D
	if rigid != null:
		# Remember what the scene says, since damping changes as a ball slows.
		rigid.set_meta(&"rolling_damp", rigid.linear_damp)
		if ctx.net.is_host():
			rigid.contact_monitor = true
			rigid.max_contacts_reported = maxi(rigid.max_contacts_reported, 1)
			rigid.body_entered.connect(_on_touch.bind(id))
		for child in rigid.get_children():
			var collider := child as CollisionShape3D
			if collider != null and collider.shape is SphereShape3D:
				rigid.set_meta(&"radius", (collider.shape as SphereShape3D).radius)
	return ball
