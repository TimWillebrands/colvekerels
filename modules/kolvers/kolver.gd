extends CharacterBody3D
## One kolver. The owning peer simulates it; everyone else sees a puppet that
## replays received states a little in the past.

const Layers = preload("res://core/layers.gd")
const Net = preload("res://core/net/net.gd")
const Track = preload("res://core/net/track.gd")
const Tuning = preload("res://core/tuning.gd")

const DELAY_TICKS := 6.0
const EYE_HEIGHT := 1.5
const CENTER_HEIGHT := 0.9

var peer_id := 0
var is_local := false
var cfg: Tuning.Section
var net: Net
## Local only. Anything with yaw, pitch, look(relative) and sample().
var brain: RefCounted
var yaw := 0.0
var pitch := 0.0
var spawn_position := Vector3.ZERO
## Remote only: the newest state received for this kolver.
var net_state: Dictionary = {}
var track := Track.new()

var _rig: Node3D     # visual and camera, smoothed between physics ticks
var _visual: Node3D
var _pivot: Node3D
var _launch_grace := 0.0
var _previous := Vector3.ZERO
var _current := Vector3.ZERO


func setup(p_peer: int, p_local: bool, p_cfg: Tuning.Section, p_net: Net, headless: bool, color: Color) -> void:
	peer_id = p_peer
	is_local = p_local
	cfg = p_cfg
	net = p_net
	collision_layer = Layers.KOLVER if is_local else 0
	collision_mask = Layers.WORLD if is_local else 0

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = CENTER_HEIGHT
	add_child(shape)

	# The engine interpolates physics bodies between ticks. Nodes that are
	# placed every frame, like the rig and remote kolvers, must opt out.
	if not is_local:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rig = Node3D.new()
	_rig.top_level = true
	_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_rig)
	_visual = Node3D.new()
	_rig.add_child(_visual)
	_part(Vector3(0, 1.05, 0), Vector3(0.55, 0.7, 0.32), color)                    # coat
	_part(Vector3(0, 1.6, 0), Vector3(0.34, 0.34, 0.34), Color("e8c39e"))          # head
	_part(Vector3(0, 1.82, 0), Vector3(0.44, 0.12, 0.44), Color("26262b"))         # hat
	_part(Vector3(-0.14, 0.35, 0), Vector3(0.2, 0.7, 0.24), Color("3a3f4b"))       # legs
	_part(Vector3(0.14, 0.35, 0), Vector3(0.2, 0.7, 0.24), Color("3a3f4b"))
	_part(Vector3(0.42, 0.75, -0.25), Vector3(0.07, 0.07, 1.1), Color("6b4a2f"))   # the kolf

	if is_local and not headless:
		_pivot = Node3D.new()
		_pivot.position.y = EYE_HEIGHT
		_rig.add_child(_pivot)
		var arm := SpringArm3D.new()
		arm.spring_length = cfg.num("camera_distance", 4.5)
		arm.collision_mask = Layers.WORLD
		arm.margin = 0.2
		arm.position = Vector3(0.6, 0.3, 0)
		arm.add_excluded_object(get_rid())
		_pivot.add_child(arm)
		var camera := Camera3D.new()
		camera.fov = 80.0
		camera.far = 600.0
		arm.add_child(camera)
		camera.make_current()


func _ready() -> void:
	_previous = global_position
	_current = global_position
	_rig.global_position = global_position


## Local: add velocity from outside, such as a blast.
func launch(velocity_change: Vector3) -> void:
	velocity += velocity_change
	_launch_grace = 0.2


func aim() -> Dictionary:
	var direction := Basis(Vector3.UP, yaw) * (Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD)
	return {
		"origin": global_position + Vector3.UP * EYE_HEIGHT,
		"dir": direction, "yaw": yaw, "pitch": pitch,
	}


## Remote: a state arrived for this kolver, stamped in host ticks.
func receive_state(tick: float, at: Vector3, moving: Vector3, facing: float, looking: float) -> void:
	net_state = {"pos": at, "vel": moving, "yaw": facing, "pitch": looking}
	track.push(tick, at, Quaternion(Vector3.UP, facing), moving)


func known_position() -> Vector3:
	if is_local or net_state.is_empty():
		return global_position
	return net_state["pos"]


func _physics_process(delta: float) -> void:
	if not is_local:
		return
	var intent: Dictionary = brain.sample()
	yaw = brain.yaw
	pitch = brain.pitch
	var move: Vector2 = intent.get("move", Vector2.ZERO)
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, -move.y)
	var wish_amount := minf(wish.length(), 1.0)
	var wish_dir := wish.normalized() if wish_amount > 0.001 else Vector3.ZERO
	var wish_speed := cfg.num("ground_speed", 7.0) * wish_amount

	_launch_grace = maxf(_launch_grace - delta, 0.0)
	if is_on_floor() and _launch_grace <= 0.0:
		_apply_friction(delta)
		_accelerate(wish_dir, wish_speed, cfg.num("ground_accel", 10.0), wish_speed, delta)
		if intent.get("jump", false):
			velocity.y = cfg.num("jump_speed", 6.5)
	else:
		# Quake-style air control: little speed can be added along the wish
		# direction, but it can be added sideways, which is what air strafing is.
		var cap := minf(wish_speed, cfg.num("air_cap", 1.2))
		_accelerate(wish_dir, wish_speed, cfg.num("air_accel", 12.0), cap, delta)
		velocity.y -= cfg.num("gravity", 18.0) * delta
	move_and_slide()

	if global_position.y < -30.0:
		global_position = spawn_position
		velocity = Vector3.ZERO
	_previous = _current
	_current = global_position


func _process(_delta: float) -> void:
	if is_local:
		_rig.global_position = _previous.lerp(_current, Engine.get_physics_interpolation_fraction())
		_visual.rotation.y = brain.yaw
		if _pivot != null:
			_pivot.rotation = Vector3(brain.pitch, brain.yaw, 0.0)
		return
	var found := track.sample(net.host_tick() - DELAY_TICKS)
	if found.is_empty():
		_rig.global_position = global_position
		return
	global_position = found[0]
	_rig.global_position = found[0]
	_visual.quaternion = found[1]


func _accelerate(direction: Vector3, wish_speed: float, accel: float, cap: float, delta: float) -> void:
	var add := cap - velocity.dot(direction)
	if add <= 0.0:
		return
	velocity += direction * minf(accel * wish_speed * delta, add)


func _apply_friction(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 0.05:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var control := maxf(speed, cfg.num("stop_speed", 2.0))
	var keep := maxf(speed - control * cfg.num("friction", 6.0) * delta, 0.0) / speed
	velocity.x *= keep
	velocity.z *= keep


func _part(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = center
	_visual.add_child(part)
