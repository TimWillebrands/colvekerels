extends SUCC
## One kolver: the root of kolver.tscn. The owning peer simulates it; everyone
## else sees a puppet that replays received states a little in the past.
##
## Movement is SUCC (addons/SUCC), a Quake and Source style controller. How a
## kolver runs, jumps, crouches and how far the camera sits is in the `config`
## resource; another preset from addons/SUCC/resources/ changes the whole feel.
## This script feeds SUCC from the brain and from our own network streams, so
## SUCC itself never reads the keyboard, the mouse or Godot's multiplayer.
##
## How a kolver looks is edited in the scene. This script expects these nodes:
##   Collision    the body's shape; SUCC sets its height
##   Rig          follows the body, smoothed between ticks and on stairs
##   Rig/Lijf     everything visible goes in here; it is squashed to crouch
##   Rig/Lijf/Jas takes the player's colour (optional)
##   CameraRig    the camera; removed for other players
## set_look() swaps what is under Rig/Lijf for another figure (a class's
## model) and adds a small marker in the player's colour above the head.
##
## A figure that moves has show_motion() and gesture(), like figuur.gd: the
## kolver tells it every frame how it moves, on every peer. A figure without
## them stands still and is only squashed to crouch.

const Layers = preload("res://core/layers.gd")
const Net = preload("res://core/net/net.gd")
const Track = preload("res://core/net/track.gd")

const DELAY_TICKS := 6.0
## How fast the body squashes on the ground, in whole heights per second.
const SQUASH_SPEED := 6.0
const VOID_Y := -30.0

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

var _lijf: Node3D
## The figure under Rig/Lijf when it can move, or null.
var _figure: Node3D
var _color := Color.GRAY
## The tuning this kolver started with; `config` is a copy that bonuses change.
var _base_config: SUCCConfig


## Called before the kolver enters the tree.
func setup(p_peer: int, p_local: bool, p_net: Net, headless: bool, color: Color) -> void:
	peer_id = p_peer
	is_local = p_local
	net = p_net
	collision_layer = Layers.KOLVER if is_local else 0
	collision_mask = Layers.WORLD if is_local else 0
	# The engine interpolates physics bodies between ticks. Remote kolvers are
	# placed every frame and must opt out.
	if not is_local:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lijf = get_node("Rig/Lijf")
	_color = color
	# Our own copy, so bonuses for one kolver never touch the shared resource.
	if config != null:
		_base_config = config
		config = config.duplicate() as SUCCConfig

	var coat := _lijf.get_node_or_null("Jas") as MeshInstance3D
	if coat != null:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.9
		coat.material_override = material

	var rig := get_node_or_null("CameraRig")
	if rig != null and (headless or not is_local):
		rig.free()


func _ready() -> void:
	super()
	if camera_rig != null and camera_rig.camera != null:
		camera_rig.camera.current = true


## Local: run speed and jump height as fractions on top of the base tuning.
func apply_bonuses(speed_bonus: float, jump_bonus: float) -> void:
	if _base_config == null or config == null:
		return
	config.max_speed = _base_config.max_speed * (1.0 + clampf(speed_bonus, -0.5, 2.0))
	config.jump_height = _base_config.jump_height * (1.0 + clampf(jump_bonus, -0.5, 2.0))


## Replace the figure under Rig/Lijf with an instance of `scene` (a model that
## faces +Z, feet at its origin), with a marker in the seat colour above it.
## `marker_height` is where the marker floats. A null scene keeps the figure.
func set_look(scene: PackedScene, marker_height: float = 2.05) -> void:
	if scene == null or _lijf == null:
		return
	var made := scene.instantiate() as Node3D
	if made == null:
		return
	for child in _lijf.get_children():
		_lijf.remove_child(child)
		child.queue_free()
	made.name = "Figuur"
	# Models face +Z; a kolver looks along -Z.
	made.rotation.y = PI
	_lijf.add_child(made)
	_figure = made if made.has_method(&"show_motion") and made.has_method(&"gesture") else null
	var marker := MeshInstance3D.new()
	marker.name = "Kenteken"
	var mesh := SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.18
	mesh.radial_segments = 8
	mesh.rings = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = _color
	material.roughness = 0.6
	mesh.material = material
	marker.mesh = mesh
	marker.position = Vector3(0.0, marker_height, 0.0)
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Others need to see whose figure this is; your own marker would sit in your view.
	marker.visible = not is_local
	_lijf.add_child(marker)


## Make the figure do something once, such as "slag". False when it cannot.
func gesture(gesture_name: StringName) -> bool:
	return _figure != null and bool(_figure.gesture(gesture_name))


## The figure when it can move, or null (tests and tools).
func figure() -> Node3D:
	return _figure


## Whether the kolver stands on something, on any peer.
func on_floor() -> bool:
	return floor_type != FloorType.NONE if is_local else net_on_floor


## Local: add velocity from outside, such as a blast.
func launch(velocity_change: Vector3) -> void:
	add_impulse(velocity_change)


func aim() -> Dictionary:
	var direction := Basis(Vector3.UP, yaw) * (Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD)
	return {
		"origin": global_position + Vector3.UP * eye_height(),
		"dir": direction, "yaw": yaw, "pitch": pitch,
	}


## Height of the eyes above the feet: where aiming starts.
func eye_height() -> float:
	return config.crouch_view_offset if crouched else config.standing_view_offset


## Height of the middle of the body: where a blast pushes.
func center_height() -> float:
	return (config.crouch_height if crouched else config.stand_height) * 0.5


## Remote: a state arrived for this kolver, stamped in host ticks.
func receive_state(tick: float, at: Vector3, moving: Vector3, facing: float, looking: float, crouching: bool, standing: bool = true, wound: float = 0.0) -> void:
	net_state = {"pos": at, "vel": moving, "yaw": facing, "pitch": looking}
	crouched = crouching
	net_on_floor = standing
	windup = wound
	track.push(tick, at, Quaternion(Vector3.UP, facing), moving)


func known_position() -> Vector3:
	if is_local or net_state.is_empty():
		return global_position
	return net_state["pos"]


# --- SUCC hooks ------------------------------------------------------------

func _is_simulating() -> bool:
	return is_local and brain != null


## False also for our own kolver: the kolvers module owns the mouse, and looking
## goes through the brain. This keeps SUCC from handling either.
func _is_local_viewer() -> bool:
	return false


## SUCC resizes boxes and capsules only. A kolver is a cylinder: its flat bottom
## holds on to stairs going down, where a capsule rolls off the edge and flies,
## and unlike a box it has no corners that turn into walls.
func _apply_collider_size(height: float) -> void:
	super(height)
	if collision != null and collision.shape is CylinderShape3D:
		(collision.shape as CylinderShape3D).height = height


## SUCC looks for the top of a step half a body ahead of the contact. On treads
## shallower than that it finds the step after it, calls it too high and stops
## dead. When the ray lands higher than the contact, look right behind the edge.
func _step_landing_ray(landing: KinematicCollision3D, motion: Vector3) -> Dictionary:
	var found := super(landing, motion)
	var edge := landing.get_position()
	if found.is_empty() or (found["position"] as Vector3).y <= edge.y + FLOOR_COL_MARGIN:
		return found
	var above := edge + motion.normalized() * FLOOR_COL_MARGIN + Vector3.UP * FLOOR_COL_MARGIN
	var query := PhysicsRayQueryParameters3D.create(
			above, above + Vector3.DOWN * FLOOR_COL_MARGIN * 2.0, collision_mask, [get_rid()])
	var near := get_world_3d().direct_space_state.intersect_ray(query)
	return found if near.is_empty() else near


## Going down stairs at an angle, the body can still graze the edge it just left.
## SUCC takes that edge for a steep slope and lets go of the stairs. Move clear
## of it and look down once more.
func _step_down() -> bool:
	if super():
		return true
	if is_on_floor() or velocity.y > 0.0:
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3.DOWN * config.step_height, hit):
		return false
	var away := Vector3(hit.get_normal().x, 0.0, hit.get_normal().z).normalized() * FLOOR_COL_MARGIN
	if away.is_zero_approx() or test_move(global_transform, away):
		return false
	var before := global_position
	global_position += away
	if super():
		return true
	global_position = before
	return false


func _physics_process(delta: float) -> void:
	if not _is_simulating():
		return
	command = _command_from(brain.sample())
	yaw = command.yaw
	pitch = command.pitch
	super(delta)
	if global_position.y < VOID_Y:
		velocity = Vector3.ZERO
		teleport(Transform3D(basis, spawn_position))


func _command_from(intent: Dictionary) -> SUCCInput:
	var move: Vector2 = intent.get("move", Vector2.ZERO)
	var input := SUCCInput.new()
	input.move = Vector2(move.x, -move.y)
	input.jump = intent.get("jump", false)
	input.crouch = intent.get("crouch", false)
	input.sprint = intent.get("sprint", false)
	input.yaw = brain.yaw
	input.pitch = brain.pitch
	return input


func _process(delta: float) -> void:
	if _is_simulating():
		# Turn every frame, not every tick, so looking around has no lag.
		_set_yaw(brain.yaw)
		if camera_rig != null:
			camera_rig.pitch = brain.pitch
	elif not is_local:
		var found := track.sample(net.host_tick() - DELAY_TICKS)
		if not found.is_empty():
			global_position = found[0]
			basis = Basis(found[1] as Quaternion)
	_squash(delta)
	_move_figure(delta)
	super(delta)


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
