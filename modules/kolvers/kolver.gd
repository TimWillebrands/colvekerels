extends CharacterBody3D
## One kolver: the root of kolver.tscn. The owning peer simulates it; everyone
## else sees a puppet that replays received states a little in the past.
##
## How a kolver looks, how the camera sits and how it moves are all edited in
## the scene. This script expects these nodes:
##   Rig          follows the body, smoothed between physics ticks
##   Rig/Lijf     turns with the aim; everything visible goes in here
##   Rig/Lijf/Jas takes the player's colour (optional)
##   Rig/Kijker   camera pivot at eye height; removed for other players

const Layers = preload("res://core/layers.gd")
const Net = preload("res://core/net/net.gd")
const Track = preload("res://core/net/track.gd")

const DELAY_TICKS := 6.0

@export_group("Ground")
@export var ground_speed := 7.0
@export var ground_accel := 10.0
@export var friction := 6.0
## Below this speed friction grips as if moving this fast, so stops are crisp.
@export var stop_speed := 2.0
@export_group("Air")
@export var air_accel := 12.0
## How much speed can be added along the wish direction in the air. Low
## values give air strafing: steering without speeding up.
@export var air_cap := 1.2
@export var jump_speed := 6.5
@export var gravity := 18.0
@export_group("Body")
## Height of the eyes above the feet: where aiming starts.
@export var eye_height := 1.5
## Height of the middle of the body: where a blast pushes.
@export var center_height := 0.9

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

var _rig: Node3D
var _visual: Node3D
var _pivot: Node3D
var _launch_grace := 0.0
var _previous := Vector3.ZERO
var _current := Vector3.ZERO


## Called before the kolver enters the tree.
func setup(p_peer: int, p_local: bool, p_net: Net, headless: bool, color: Color) -> void:
	peer_id = p_peer
	is_local = p_local
	net = p_net
	collision_layer = Layers.KOLVER if is_local else 0
	collision_mask = Layers.WORLD if is_local else 0
	# The engine interpolates physics bodies between ticks. Nodes that are
	# placed every frame, like the rig and remote kolvers, must opt out.
	if not is_local:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rig = get_node("Rig")
	_rig.top_level = true
	_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_visual = _rig.get_node("Lijf")

	var coat := _visual.get_node_or_null("Jas") as MeshInstance3D
	if coat != null:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.9
		coat.material_override = material

	_pivot = _rig.get_node_or_null("Kijker")
	if _pivot == null:
		return
	if is_local and not headless:
		for arm in _pivot.find_children("*", "SpringArm3D", true, false):
			(arm as SpringArm3D).add_excluded_object(get_rid())
	else:
		_pivot.free()
		_pivot = null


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
		"origin": global_position + Vector3.UP * eye_height,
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
	if not is_local or brain == null:
		return
	var intent: Dictionary = brain.sample()
	yaw = brain.yaw
	pitch = brain.pitch
	var move: Vector2 = intent.get("move", Vector2.ZERO)
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, -move.y)
	var wish_amount := minf(wish.length(), 1.0)
	var wish_dir := wish.normalized() if wish_amount > 0.001 else Vector3.ZERO
	var wish_speed := ground_speed * wish_amount

	_launch_grace = maxf(_launch_grace - delta, 0.0)
	if is_on_floor() and _launch_grace <= 0.0:
		_apply_friction(delta)
		_accelerate(wish_dir, wish_speed, ground_accel, wish_speed, delta)
		if intent.get("jump", false):
			velocity.y = jump_speed
	else:
		# Quake-style air control: little speed can be added along the wish
		# direction, but it can be added sideways, which is what air strafing is.
		_accelerate(wish_dir, wish_speed, air_accel, minf(wish_speed, air_cap), delta)
		velocity.y -= gravity * delta
	move_and_slide()

	if global_position.y < -30.0:
		global_position = spawn_position
		velocity = Vector3.ZERO
	_previous = _current
	_current = global_position


func _process(_delta: float) -> void:
	if is_local:
		_rig.global_position = _previous.lerp(_current, Engine.get_physics_interpolation_fraction())
		if brain != null:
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
	var control := maxf(speed, stop_speed)
	var keep := maxf(speed - control * friction * delta, 0.0) / speed
	velocity.x *= keep
	velocity.z *= keep
