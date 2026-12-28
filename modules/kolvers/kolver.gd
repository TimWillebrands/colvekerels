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
## run-up. `config` is derived in one place, _derive_config(), from the base
## tuning, the `Tuning` the kolvers module hands over and the ground.
##
## Jumps in the air: `tuning.air_jumps` of them between two landings, each a
## new press of the jump key. A press just above the ground is left alone, for
## it is meant for the next hop.
##
## A carrier (a zipline, say) can take the local kolver over: anything with
## carry(state, delta) -> {pos, vel, done}, asked once per tick instead of
## SUCC. The kolver moves to `pos` and stops at solid things; being blocked or
## `done` gives it back to SUCC with `vel`. While carried it is in the air.

const Layers = preload("res://core/layers.gd")
const Net = preload("res://core/net/net.gd")
const Track = preload("res://core/net/track.gd")

const DELAY_TICKS := 6.0
## How fast the body squashes on the ground, in whole heights per second.
const SQUASH_SPEED := 6.0
## How fast the figure sinks into the bog and comes out, in metres per second.
const SINK_SPEED := 1.2
const VOID_Y := -30.0
const BOG_GROUP := &"drassig"
## How far above and below the feet the ground is looked for.
const GROUND_PROBE_UP := 0.25
const GROUND_PROBE_DOWN := 0.3
## Metres a carried kolver may fall short of where it is taken before it
## counts as blocked.
const CARRY_SLACK := 0.01
## The node under Rig/Lijf that is the figure.
const FIGURE := "Figuur"
## How fast the figure turns to its mirror and back, in turns of the way per
## second.
const MIRROR_SPEED := 8.0
const MIRROR_LIGHT := "Spiegellicht"

## What the kolvers module sets on top of the base tuning. Bonuses are
## fractions ("mods"); the bog shares say what is left in the bog.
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

## Local: bonuses and bog shares; see retune().
var tuning := Tuning.new()
## Local: pieces that make ground firm, anything with covers(point, margin).
var firm_ground: Array = []
## Local: the kolver stands in the bog now.
var in_bog := false
## Local: what carries the kolver now, or null.
var carrier: Object
## Local: jumped in the air just now.
signal air_jumped
var _air_jumps_left := 0
var _jump_was_held := false

var _lijf: Node3D
## The figure under Rig/Lijf when it can move, or null.
var _figure: Node3D
var _dazed := false
## What is known of the player, for a figure that shows it.
var _traits: Dictionary = {}
## The figure faces the kolver's own camera: see mirror().
var _mirrored := false
## The tuning this kolver started with; `config` is a copy that is derived
## from it, the bonuses and the ground.
var _base_config: SUCCConfig


## Called before the kolver enters the tree.
func setup(p_peer: int, p_local: bool, p_net: Net, headless: bool) -> void:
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
	_adopt(_lijf.get_node_or_null(FIGURE) as Node3D)
	# Our own copy, so bonuses for one kolver never touch the shared resource.
	if config != null:
		_base_config = config
		config = config.duplicate() as SUCCConfig

	var rig := get_node_or_null("CameraRig")
	if rig != null and (headless or not is_local):
		rig.free()


func _ready() -> void:
	super()
	if camera_rig != null and camera_rig.camera != null:
		camera_rig.camera.current = true


## Local: new bonuses and bog shares.
func retune(next: Tuning) -> void:
	tuning = next
	_derive_config()


## The one place that turns the base tuning, the bonuses and the ground under
## the feet into the `config` SUCC moves with.
func _derive_config() -> void:
	if _base_config == null or config == null:
		return
	var speed := 1.0 + clampf(tuning.speed_bonus, -0.5, 2.0)
	var jump := 1.0 + clampf(tuning.jump_bonus, -0.5, 2.0)
	var ground := 1.0
	if in_bog:
		ground = minf(tuning.bog_speed * (1.0 + maxf(tuning.bog_bonus, 0.0)), 1.0)
		jump *= tuning.bog_jump
	config.max_speed = _base_config.max_speed * speed * ground
	config.jump_height = _base_config.jump_height * jump
	# Below stop_speed friction takes a fixed bite each tick, bigger than what
	# acceleration toward a slow run gives back. Scaled with the ground, the
	# bog is the same run, only slower.
	config.stop_speed = _base_config.stop_speed * ground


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
## the kolver came down.
func launch(velocity_change: Vector3, cancel_fall: bool = false) -> void:
	if cancel_fall and velocity.y < 0.0:
		velocity.y = 0.0
	add_impulse(velocity_change)


func aim() -> Dictionary:
	var direction := Basis(Vector3.UP, yaw) * (Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD)
	return {
		"origin": global_position + Vector3.UP * eye_height(),
		"dir": direction, "yaw": yaw, "pitch": pitch,
	}


## Local: bring the view this many times nearer; 1 is as it was.
func zoom_to(times: float) -> void:
	if camera_rig != null and camera_rig.has_method(&"zoom_to"):
		camera_rig.zoom_to(times)


## How many times nearer the view is now.
func zoom() -> float:
	return camera_rig.zoom if camera_rig != null and "zoom" in camera_rig else 1.0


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
	# Glue: with no jump height left, the jump key does nothing in the bog. A
	# jump of zero height would still lift the feet each tick, and the kolver
	# would skate over the bog on air speed.
	if in_bog and config.jump_height <= 0.0:
		command.jump = false
	yaw = command.yaw
	pitch = command.pitch
	_jump_in_air()
	if carrier != null:
		_ride(delta)
	else:
		var was_standing := floor_type == FloorType.FLOOR
		super(delta)
		_feel_ground(was_standing)
	if global_position.y < VOID_Y:
		carrier = null
		velocity = Vector3.ZERO
		teleport(Transform3D(basis, spawn_position))


## A fresh press of the jump key in the air is a jump there, while any is left.
func _jump_in_air() -> void:
	var pressed := command.jump and not _jump_was_held
	_jump_was_held = command.jump
	if carrier != null or floor_type != FloorType.NONE:
		_air_jumps_left = tuning.air_jumps
		return
	if not pressed or _air_jumps_left <= 0:
		return
	if velocity.y <= 0.0 and test_move(global_transform, Vector3.DOWN * tuning.air_jump_floor):
		return
	_air_jumps_left -= 1
	velocity.y = maxf(velocity.y, sqrt(2.0 * config.gravity * maxf(config.jump_height, 0.0)))
	air_jumped.emit()


## One tick in the hands of the carrier, instead of SUCC.
func _ride(delta: float) -> void:
	var answer: Variant = null
	if is_instance_valid(carrier) and carrier.has_method(&"carry"):
		answer = carrier.call(&"carry", {
			"pos": global_position, "vel": velocity,
			"move": Vector2(command.move.x, -command.move.y),
			"jump": command.jump, "crouch": command.crouch,
			"yaw": yaw, "pitch": pitch,
		}, delta)
	if not (answer is Dictionary):
		carrier = null
		return
	var target: Vector3 = answer.get("pos", global_position)
	velocity = answer.get("vel", velocity)
	# Clear the floor contact, so SUCC takes over in the air.
	_restore_floor_contact(false)
	floor_type = FloorType.NONE
	was_on_floor = false
	var blocked := false
	var hit := move_and_collide(target - global_position)
	if hit != null and hit.get_remainder().length() > CARRY_SLACK:
		blocked = true
		velocity = velocity.slide(hit.get_normal())
	if blocked or bool(answer.get("done", false)):
		carrier = null
	_feel_ground(false)
	# SUCC blends its view between its own ticks only; keep that going.
	_previous_physics_position = _current_physics_position
	_current_physics_position = global_position


## After a tick: whether the feet are in the bog now. Landing in it from the
## air keeps only a share of the horizontal speed, so a held jump cannot hop
## across. In the air the kolver is not in the bog.
func _feel_ground(was_standing: bool) -> void:
	var bog := floor_type == FloorType.FLOOR and _ground_is_bog()
	if bog and not was_standing:
		velocity.x *= tuning.bog_landing_keep
		velocity.z *= tuning.bog_landing_keep
	if bog != in_bog:
		in_bog = bog
		_derive_config()


func _ground_is_bog() -> bool:
	var feet := global_position
	var query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * GROUND_PROBE_UP,
			feet + Vector3.DOWN * GROUND_PROBE_DOWN, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var under := hit["collider"] as Node
	if under == null or not under.is_in_group(BOG_GROUP):
		return false
	for piece: Object in firm_ground:
		if is_instance_valid(piece) and bool(piece.call(&"covers", hit["position"])):
			return false
	return true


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
	_lijf.rotation.y = lerp_angle(_lijf.rotation.y, PI if _mirrored else 0.0, clampf(MIRROR_SPEED * delta, 0.0, 1.0))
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
	var sunk := -bog_sink if in_bog_now() else 0.0
	_lijf.position.y = move_toward(_lijf.position.y, sunk, SINK_SPEED * delta)
