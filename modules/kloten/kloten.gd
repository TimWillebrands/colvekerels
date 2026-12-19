extends "res://core/module.gd"
## Balls: rigid bodies simulated by the host, mirrored on clients.
##
## Service "balls":
##   spawn_ball(position, velocity, kind = "klei", spin = 0.0) -> id   (host)
##   strike_ball(id, velocity, spin = 0.0)                             (host)
##     spin  1: topspin, already rolling when it lands, so it runs on
##           0: none, loses speed where it lands
##          -1: backspin, bites and stops
##   nearest_ball(position, radius) -> id, or -1
##   ball_position(id) -> Vector3 or null
##   ball_ids() -> Array, ball_count() -> int
## Bus: reacts to "world.blast" on the host.

const Layers = preload("res://core/layers.gd")
const SyncedBodies = preload("res://core/net/synced_bodies.gd")

const KIND_COLORS := {"klei": Color("e8dcc4"), "ijzer": Color("5b6068")}

var _sync: SyncedBodies
var _order: Array[int] = []  # host: spawn order, oldest first
var _materials: Dictionary = {}


func _module_setup() -> void:
	_sync = SyncedBodies.new()
	_sync.name = "Sync"
	add_child(_sync)
	_sync.configure(ctx.net, self, &"kloten", _make_body, _make_puppet, cfg.num("send_hz", 20.0), false)
	ctx.bus.on(&"world.blast", _on_blast)
	ctx.provide(&"balls", self)


# --- service ---------------------------------------------------------------

func spawn_ball(at: Vector3, velocity: Vector3, kind: String = "klei", spin: float = 0.0) -> int:
	if not ctx.net.is_host():
		return -1
	var id := _sync.spawn({"pos": at, "vel": velocity, "kind": kind})
	var ball := _sync.body(id) as RigidBody3D
	if ball != null:
		ball.angular_velocity = _spin_for(velocity, spin)
	_order.append(id)
	_enforce_cap()
	return id


func strike_ball(id: int, velocity: Vector3, spin: float = 0.0) -> void:
	var ball := _sync.body(id) as RigidBody3D
	if ball == null:
		return
	ball.sleeping = false
	ball.linear_velocity = velocity
	ball.angular_velocity = _spin_for(velocity, spin)


## The spin of a ball that rolls along the ground at this velocity, scaled.
func _spin_for(velocity: Vector3, spin: float) -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	return Vector3.UP.cross(flat) / cfg.num("radius", 0.16) * spin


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


func ball_ids() -> Array:
	return _sync.bodies.keys()


func ball_count() -> int:
	return _sync.bodies.size()


func debug_text() -> String:
	return "balls: %d" % ball_count()


# --- host simulation -------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not ctx.net.is_host():
		return
	var rest_speed := cfg.num("rest_speed", 0.7)
	var damp := cfg.num("linear_damp", 0.12)
	var rest_damp := cfg.num("rest_damp", 2.5)
	var lost: Array[int] = []
	for id: int in _sync.bodies:
		var ball := _sync.bodies[id] as RigidBody3D
		if ball.global_position.y < -30.0:
			lost.append(id)
			continue
		if ball.sleeping:
			continue
		# Rolling resistance: a slow ball on the ground stops instead of creeping.
		var slow := ball.linear_velocity.length() < rest_speed and absf(ball.linear_velocity.y) < 0.3
		ball.linear_damp = rest_damp if slow else damp
	for id in lost:
		_order.erase(id)
		_sync.despawn(id)


func _enforce_cap() -> void:
	var cap := int(cfg.num("max_balls", 200.0))
	while _order.size() > cap:
		var oldest: int = _order.pop_front()
		_sync.despawn(oldest)


func _on_blast(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var origin: Vector3 = data["pos"]
	var radius: float = data["radius"]
	var speed: float = data["speed"]
	var gain := cfg.num("blast_gain", 1.3)
	for id: int in _sync.bodies:
		var ball := _sync.bodies[id] as RigidBody3D
		var offset := ball.global_position - origin
		var distance := offset.length()
		if distance > radius:
			continue
		var direction := offset / distance if distance > 0.01 else Vector3.UP
		ball.sleeping = false
		ball.linear_velocity += direction * speed * gain * (1.0 - distance / radius)


# --- factories -------------------------------------------------------------

func _make_body(_id: int, data: Dictionary) -> RigidBody3D:
	var kind := str(data.get("kind", "klei"))
	var kinds: Dictionary = cfg.value("kinds", {})
	var spec: Dictionary = kinds.get(kind, {})
	var radius := cfg.num("radius", 0.16)

	var ball := RigidBody3D.new()
	ball.mass = float(spec.get("mass", 4.0))
	ball.continuous_cd = true
	ball.collision_layer = Layers.BODY
	ball.collision_mask = Layers.WORLD | Layers.BODY
	ball.linear_damp = cfg.num("linear_damp", 0.12)
	ball.angular_damp = cfg.num("angular_damp", 0.4)
	var surface := PhysicsMaterial.new()
	surface.bounce = cfg.num("bounce", 0.45)
	surface.friction = cfg.num("friction", 0.7)
	ball.physics_material_override = surface

	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	ball.add_child(shape)
	ball.add_child(_make_visual(kind, radius))
	return ball


func _make_puppet(_id: int, data: Dictionary) -> Node3D:
	var puppet := Node3D.new()
	puppet.add_child(_make_visual(str(data.get("kind", "klei")), cfg.num("radius", 0.16)))
	return puppet


## The ball is the only round thing in the world.
func _make_visual(kind: String, radius: float) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	if not _materials.has(kind):
		var material := StandardMaterial3D.new()
		material.albedo_color = KIND_COLORS.get(kind, Color.WHITE)
		material.roughness = 0.35
		_materials[kind] = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _materials[kind]
	return visual
