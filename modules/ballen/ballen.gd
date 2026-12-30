extends "res://core/module.gd"
## Balls: simulated by the host, mirrored on clients. Each kind of ball is a
## scene; its mass, bounce, damping, size and look are edited there.
##
## What a stroke, a blast and time do to a ball is in the core
## (slarp/ballen/ballen.slarp), as part of `ctx.physics`. This module makes the
## balls, tells the core the numbers below and passes on what it answers.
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
##   ball_radius(id) -> float     in metres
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
##   balls_in_play() -> PackedFloat64Array   every ball in play, three numbers
##                                each: id, metres rolled and m/s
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
## sees, so its numbers are only for looks.
##
## Two metas on the root of a ball's scene, both optional:
##   life_seconds   the ball goes by itself this long after it was made
##   loose          true: shot, not to be played. nearest_ball() passes it by,
##                  it opens no gate (modules/veldtocht) and it does not count for `max_balls`
##
## Every ball body carries the meta "ball_id", so whatever a ball touches can
## tell which ball it was without knowing this module.

const SyncedBodies = preload("res://core/net/synced_bodies.gd")

## Pieces of a level that answer a ball, as bouwdoos/etensbel.gd and praatvat.gd:
## when one comes within `reach` of ear(), every peer calls strike().
const BELL_GROUP := &"balbel"

## What the core tells, as in slarp/ballen/ballen.slarp: eight numbers each.
const LANDED := 0
const EVENT_WIDTH := 8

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
var _core: RefCounted  # the core's physics, with the balls in it


func _module_setup() -> void:
	_core = ctx.physics.core
	_sync = SyncedBodies.new()
	_sync.name = "Sync"
	add_child(_sync)
	_sync.configure(ctx, self, &"ballen", _make, send_hz, false)
	_sync.came.connect(_on_came)
	_sync.went.connect(func(id: int) -> void: _core.forget(id))
	ctx.physics.ticked.connect(_on_ticked)
	ctx.bus.on(&"world.blast", _on_blast)
	ctx.bus.on(&"stroke.struck", _on_struck)
	ctx.provide(&"balls", self)
	_core.set_rules(Kern.row(self, _core.rule_names()))


# --- service ---------------------------------------------------------------

func spawn_ball(at: Vector3, velocity: Vector3, kind: String = "", spin: float = 0.0) -> int:
	if not ctx.net.is_host():
		return -1
	var id := _sync.spawn({"pos": at, "vel": velocity, "kind": kind})
	if _sync.body(id) == null:
		return -1
	if velocity != Vector3.ZERO:
		_core.strike(id, velocity, spin)
	return id


func strike_ball(id: int, velocity: Vector3, spin: float = 0.0) -> void:
	_core.strike(id, velocity, spin)


func deflect_ball(id: int, velocity: Vector3) -> void:
	_core.deflect(id, velocity)


func ball_in_play(id: int) -> bool:
	return _core.playing(id)


func ball_flown(id: int) -> float:
	return _core.flown(id)


func ball_rolled(id: int) -> float:
	return _core.rolled(id)


func ball_speed(id: int) -> float:
	return _core.speed(id)


func balls_in_play() -> PackedFloat64Array:
	return _core.in_play()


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
	return _core.nearest(at, radius)


func is_loose(id: int) -> bool:
	var ball := _sync.body(id)
	return ball != null and bool(ball.get_meta(&"loose", false))


func ball_position(id: int) -> Variant:
	return _sync.position_of(id)


func ball_velocity(id: int) -> Variant:
	return _core.velocity(id)


func ball_mass(id: int) -> Variant:
	var ball := _sync.body(id) as RigidBody3D
	return ball.mass if ball != null else null


func ball_radius(id: int) -> float:
	var ball := _sync.body(id)
	return float(ball.get_meta(&"radius", 0.16)) if ball != null else 0.0


func remove_ball(id: int) -> void:
	if ctx.net.is_host() and _sync.bodies.has(id):
		_sync.despawn(id)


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


# --- with the core ---------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_core.set_rules(Kern.row(self, _core.rule_names()))
	if not ctx.net.is_host():
		var seen := PackedFloat64Array()
		for id: int in _sync.bodies:
			var at: Vector3 = _sync.bodies[id].global_position
			seen.append_array([id, at.x, at.y, at.z])
		_core.follow(seen, delta)
		_ring_bells()


func _on_came(id: int, ball: Node3D) -> void:
	var rigid := ball as RigidBody3D
	var told := Kern.row({
		"radius": ball.get_meta(&"radius", 0.16), "damp": rigid.linear_damp if rigid != null else 0.0,
		"loose": is_loose(id), "life": ball.get_meta(&"life_seconds", 0.0),
	}, _core.kind_names())
	_follow_events(_core.ball(id, _sync.mover(id), told, ball.global_position))


func _on_ticked(events: PackedFloat64Array) -> void:
	_follow_events(events)
	_ring_bells()


## Strikes each bell of the level that a ball has come to.
func _ring_bells() -> void:
	for bell in ctx.markers(BELL_GROUP):
		if _core.came_near(bell.ear(), bell.reach):
			bell.strike()


func _follow_events(events: PackedFloat64Array) -> void:
	for k in range(0, events.size(), EVENT_WIDTH):
		var id := int(events[k + 1])
		if int(events[k]) == LANDED:
			ctx.bus.emit(&"ball.landed", {
				"ball": id, "pos": Vector3(events[k + 2], events[k + 3], events[k + 4]),
				"vel": Vector3(events[k + 5], events[k + 6], events[k + 7]), "mass": ball_mass(id),
			})
		else:
			_sync.despawn(id)


## A client learns here that a ball starts anew; the host knew when it struck.
func _on_struck(data: Dictionary) -> void:
	if not ctx.net.is_host():
		_core.struck(int(data.get("ball", -1)))


func _on_blast(data: Dictionary) -> void:
	if ctx.net.is_host():
		_core.blast(data["pos"], data["radius"], data["speed"])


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
	for child in ball.get_children():
		var collider := child as CollisionShape3D
		if collider != null and collider.shape is SphereShape3D:
			ball.set_meta(&"radius", (collider.shape as SphereShape3D).radius)
	return ball
