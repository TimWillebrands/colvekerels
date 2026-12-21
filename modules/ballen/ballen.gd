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
##   nearest_ball(position, radius) -> id, or -1
##   ball_position(id) -> Vector3 or null
##   ball_velocity(id) -> Vector3 or null                          (host)
##   remove_ball(id)                                               (host)
##   ball_ids() -> Array, ball_count() -> int
## Bus: reacts to "world.blast" on the host. Emits "ball.landed" {ball, pos,
## vel, mass} on the host when a live ball first touches something solid: vel
## is its velocity just before the touch.
##
## A ball is live from a stroke (strike_ball, or spawn_ball with a velocity)
## until that first touch. Rolling or bouncing on after it does not count
## again; the next stroke makes it live once more.
##
## Every ball body carries the meta "ball_id", so whatever a ball touches can
## tell which ball it was without knowing this module.

const SyncedBodies = preload("res://core/net/synced_bodies.gd")

## Ball scenes by name. The first one is used when a kind is not known.
@export var kinds: Dictionary[String, PackedScene] = {}
## The oldest ball goes when there are more than this.
@export var max_balls := 200
@export_group("Coming to rest")
## Below this speed a ball on the ground is braked, so it stops instead of creeping.
@export var rest_speed := 0.7
@export var rest_damp := 2.5
@export_group("Reactions")
## How hard a blast throws a ball, as a factor on the blast's own speed.
@export var blast_gain := 1.3
@export_group("Network")
## Position updates per second. Read once, when the match starts.
@export var send_hz := 20.0

var _sync: SyncedBodies
var _order: Array[int] = []  # host: spawn order, oldest first
var _live: Dictionary = {}     # host: id -> velocity last tick, for balls not yet landed


func _module_setup() -> void:
	_sync = SyncedBodies.new()
	_sync.name = "Sync"
	add_child(_sync)
	_sync.configure(ctx.net, self, &"ballen", _make, send_hz, false)
	ctx.bus.on(&"world.blast", _on_blast)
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


func nearest_ball(at: Vector3, radius: float) -> int:
	var best := -1
	var best_distance := radius
	for id: int in _sync.bodies:
		var node: Node3D = _sync.bodies[id]
		var distance := node.global_position.distance_to(at)
		if distance <= best_distance:
			best_distance = distance
			best = id
	return best


func ball_position(id: int) -> Variant:
	return _sync.position_of(id)


func ball_velocity(id: int) -> Variant:
	var ball := _sync.body(id) as RigidBody3D
	if ball == null:
		return null
	return ball.linear_velocity


func remove_ball(id: int) -> void:
	if ctx.net.is_host() and _sync.bodies.has(id):
		_forget(id)


func ball_ids() -> Array:
	return _sync.bodies.keys()


func ball_count() -> int:
	return _sync.bodies.size()


func debug_text() -> String:
	return "balls: %d" % ball_count()


# --- host simulation -------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if ctx == null or not ctx.net.is_host():
		return
	var lost: Array[int] = []
	for id: int in _sync.bodies:
		var ball := _sync.bodies[id] as RigidBody3D
		if ball == null:
			continue
		if ball.global_position.y < -30.0:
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
	_live.erase(id)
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
	var scene: PackedScene = kinds.get(str(data.get("kind", "")))
	if scene == null and not kinds.is_empty():
		scene = kinds.values()[0]
	if scene == null:
		push_error("[ballen] no ball scenes set in 'kinds'")
		return null
	var ball := scene.instantiate() as Node3D
	ball.set_meta(&"ball_id", id)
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
