extends Node3D
## A kolver's figure that moves: a model with baked clips (art/, published
## with tools/publish_model.slarp) and an AnimationTree that mixes them. It is
## the root of the scenes in figuren/, each an inherited scene of one .glb;
## open one in the editor to see the clips and tune the mix.
##
## kolver.gd tells it every frame how the kolver moves (show_motion) and when
## it does something (gesture). The tree in the Beweging node does the rest:
##   lopen     standing <-> running, by speed; `tempo` scales the stride
##   sluipen   crouching <-> sneaking; `sluiptempo` scales the stride
##   hurken    upright <-> crouched
##   zweven    on the ground <-> in the air
##   spannen   the wind-up of a stroke, by how far it is wound; upper body only
##   slag, bouw  one-shot gestures, upper body only
## A gesture is the name of a OneShot node in the tree: add a clip and a
## OneShot with that name and gesture(name) plays it.
##
## After the tree has posed the model this script turns the hips towards
## where the kolver runs (the chest keeps facing forward), so strafing and
## backing up need no clips of their own, and leans chest and head with the
## look up or down. A dazed kolver's chest and head go round in it, and what
## `dazed_sign` holds turns around the head: show_dazed() says so.

@export_group("Running")
## The speed at which the running clip plays at its own pace, in m/s.
@export var run_speed := 7.0
## The speed at which the sneaking clip plays at its own pace, in m/s.
@export var sneak_speed := 2.8
## Slowest and fastest the stride may play, as a factor.
@export var min_tempo := 0.7
@export var max_tempo := 1.45
## Below this speed the figure stands still, in m/s.
@export var still_speed := 0.4
## Seconds to blend between standing and running.
@export_range(0.01, 1.0, 0.01) var move_blend := 0.14
## Seconds to blend between upright and crouched.
@export_range(0.01, 1.0, 0.01) var crouch_blend := 0.16
## Seconds to blend between ground and air.
@export_range(0.01, 1.0, 0.01) var air_blend := 0.12
## Seconds in the air before the air pose shows: stairs and small drops keep running.
@export_range(0.0, 0.5, 0.01) var air_delay := 0.08
@export_group("Turning the hips")
## The hips turn at most this far towards the way the kolver runs, in degrees.
@export_range(0.0, 90.0, 1.0) var max_hip_turn := 55.0
## Seconds for the hips to turn.
@export_range(0.01, 1.0, 0.01) var hip_turn_seconds := 0.12
## Running further sideways than this is running backwards, in degrees.
@export_range(90.0, 180.0, 1.0) var backward_angle := 112.0
@export_group("Looking")
## Share of the look up or down that leans the chest, and nods the head.
@export_range(0.0, 1.0, 0.01) var chest_lean := 0.3
@export_range(0.0, 1.0, 0.01) var head_nod := 0.35
@export_group("Stroke")
## Seconds the wind-up pose takes to follow the wind-up as it grows.
@export_range(0.0, 0.5, 0.01) var windup_rise := 0.06
## Seconds a full wind-up takes to drop when the stroke never comes.
@export_range(0.05, 2.0, 0.01) var windup_release := 0.35
## How the pose grows with the wind-up: 1 is even, lower shows it sooner.
@export_range(0.2, 2.0, 0.05) var windup_curve := 0.6
## Seconds the wind-up pose stays when a gesture starts, so that a stroke
## begins from it. Longer than the fade-in of the gesture's OneShot.
@export_range(0.0, 0.5, 0.01) var windup_hold := 0.12
## A gesture does not start again within this many seconds of itself.
@export_range(0.0, 1.0, 0.01) var gesture_gap := 0.25
@export_group("Dazed")
## How far the head and the chest of a dazed kolver go round, in degrees.
@export_range(0.0, 60.0, 1.0) var daze_head := 26.0
@export_range(0.0, 45.0, 1.0) var daze_chest := 11.0
## How many times a second they go round.
@export_range(0.1, 3.0, 0.05) var daze_turns := 0.9
## Seconds to get dazed, and to come round.
@export_range(0.01, 1.0, 0.01) var daze_blend := 0.2
## What circles the head meanwhile: a scene around its own origin.
@export var dazed_sign: PackedScene
## How far above the neck joint it circles.
@export_range(0.0, 1.0, 0.01) var dazed_sign_height := 0.3
@export_group("Body")
## Height left when crouched, as a share: the kolver squashes the figure this
## far on top of the crouch pose, to fit under what its body fits under.
@export_range(0.3, 1.0, 0.01) var crouch_squash := 0.86
## The joints this script turns after the clips, as paths from this node.
@export var hips_path := NodePath("Kolver/Heup")
@export var chest_path := NodePath("Kolver/Heup/Rug")
@export var head_path := NodePath("Kolver/Heup/Rug/Nek")
## The AnimationTree, as a path from this node.
@export var tree_path := NodePath("Beweging")

var _tree: AnimationTree
var _hips: Node3D
var _chest: Node3D
var _head: Node3D
var _move := 0.0
var _crouch := 0.0
var _air := 0.0
var _air_time := 0.0
var _windup := 0.0
## Seconds left of holding the wind-up under a gesture that just started.
var _hold := 0.0
var _turn := 0.0
var _backward := false
var _pitch := 0.0
var _dazed := false
var _daze := 0.0
var _daze_time := 0.0
var _sign: Node3D
var _gesture_at: Dictionary = {}  # gesture -> seconds since it last started
var _has: Dictionary = {}  # tree parameter -> bool


func _ready() -> void:
	_tree = get_node_or_null(tree_path) as AnimationTree
	_hips = get_node_or_null(hips_path) as Node3D
	_chest = get_node_or_null(chest_path) as Node3D
	_head = get_node_or_null(head_path) as Node3D
	if _tree == null:
		return
	_tree.active = true
	_tree.mixer_applied.connect(_after_clips)


## How the kolver moves now. `planar` is its velocity over the ground in its
## own frame: x to its right, y forward, in m/s. `pitch` is the look up (+) or
## down in radians, `windup` 0..1 how far a stroke is wound.
func show_motion(planar: Vector2, on_floor: bool, crouched: bool, pitch: float, windup: float, delta: float) -> void:
	if _tree == null:
		return
	var speed := planar.length()
	var moving := speed > still_speed
	_move = _toward(_move, 1.0 if moving else 0.0, delta, move_blend)
	_crouch = _toward(_crouch, 1.0 if crouched else 0.0, delta, crouch_blend)
	_air_time = 0.0 if on_floor else _air_time + delta
	_air = _toward(_air, 1.0 if _air_time > air_delay else 0.0, delta, air_blend)
	_pitch = pitch

	# Where the legs run to: forwards with the hips turned, or backwards.
	var angle := 0.0
	if moving:
		angle = rad_to_deg(atan2(planar.x, planar.y))
		var limit := backward_angle - (12.0 if _backward else 0.0)
		_backward = absf(angle) > limit
		if _backward:
			angle -= signf(angle) * 180.0
	var want := deg_to_rad(clampf(angle, -max_hip_turn, max_hip_turn)) * _move
	_turn = lerp_angle(_turn, want, clampf(delta / maxf(hip_turn_seconds, 0.001), 0.0, 1.0))

	var direction := -1.0 if _backward else 1.0
	_put(&"parameters/lopen/blend_amount", _move)
	_put(&"parameters/sluipen/blend_amount", _move)
	_put(&"parameters/tempo/scale", direction * clampf(speed / maxf(run_speed, 0.1), min_tempo, max_tempo))
	_put(&"parameters/sluiptempo/scale", direction * clampf(speed / maxf(sneak_speed, 0.1), min_tempo, max_tempo))
	_put(&"parameters/hurken/blend_amount", _crouch)
	_put(&"parameters/zweven/blend_amount", _air)

	# Up at once, down slowly: the stroke itself follows a moment after the
	# wind-up is let go, and the pose should still be there when it starts.
	var wound := clampf(windup, 0.0, 1.0)
	if wound >= _windup:
		_windup = _toward(_windup, wound, delta, windup_rise)
	elif _hold > 0.0:
		# A gesture is fading in over the pose; once it covers it, let go.
		_hold -= delta
		if _hold <= 0.0:
			_windup = wound
	else:
		_windup = maxf(_windup - delta / windup_release, wound)
	_put(&"parameters/spannen/blend_amount", pow(_windup, windup_curve))

	_daze = _toward(_daze, 1.0 if _dazed else 0.0, delta, daze_blend)
	_daze_time = _daze_time + delta if _daze > 0.0 else 0.0
	if _sign != null:
		_sign.rotation.y = -_daze_time * TAU * daze_turns

	for gesture: StringName in _gesture_at:
		_gesture_at[gesture] += delta


## Whether the kolver is dazed: it sways and sees things circle until told
## otherwise.
func show_dazed(on: bool) -> void:
	if on == _dazed:
		return
	_dazed = on
	if _sign != null:
		_sign.queue_free()
		_sign = null
	if on and dazed_sign != null and _head != null:
		_sign = dazed_sign.instantiate() as Node3D
		_head.add_child(_sign)
		_sign.position.y = dazed_sign_height


## Play a one-shot gesture: the name of a OneShot node in the tree.
## Returns false when the tree has none by that name, or it only just started.
func gesture(gesture_name: StringName) -> bool:
	if _tree == null:
		return false
	var request := StringName("parameters/%s/request" % gesture_name)
	if not _knows(request):
		return false
	if float(_gesture_at.get(gesture_name, INF)) < gesture_gap:
		return false
	_gesture_at[gesture_name] = 0.0
	_tree.set(request, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_hold = windup_hold
	return true


## True while the one-shot `gesture_name` plays.
func is_gesturing(gesture_name: StringName) -> bool:
	var active := StringName("parameters/%s/active" % gesture_name)
	return _tree != null and _knows(active) and bool(_tree.get(active))


## The names of the clips the model has.
func clips() -> PackedStringArray:
	var player: AnimationPlayer = null
	if _tree != null:
		player = _tree.get_node_or_null(_tree.anim_player) as AnimationPlayer
	return player.get_animation_list() if player != null else PackedStringArray()


## What the tree shows now, for tests and the debug overlay.
func state() -> Dictionary:
	return {"move": _move, "crouch": _crouch, "air": _air, "windup": _windup, "turn": _turn, "backward": _backward, "dazed": _daze}


func _after_clips() -> void:
	if _hips != null and absf(_turn) > 0.0005:
		var posed := _hips.basis
		# The model faces +Z and the kolver -Z: its right is the model's -X.
		_hips.basis = Basis(Vector3.UP, -_turn) * posed
		if _chest != null:
			_chest.basis = _hips.basis.inverse() * posed * _chest.basis
	var upright := 1.0 - 0.5 * _crouch
	if _chest != null and chest_lean > 0.0:
		_chest.basis = _chest.basis * Basis(Vector3.RIGHT, -_pitch * chest_lean * upright)
	if _head != null and head_nod > 0.0:
		_head.basis = _head.basis * Basis(Vector3.RIGHT, -_pitch * head_nod)
	if _daze > 0.0:
		var round := _daze_time * TAU * daze_turns
		var way := Vector3(cos(round), 0.0, sin(round))
		if _chest != null:
			_chest.basis = _chest.basis * Basis(way, deg_to_rad(daze_chest) * _daze)
		if _head != null:
			# The head comes a little after the chest.
			_head.basis = _head.basis * Basis(way.rotated(Vector3.UP, 0.7), deg_to_rad(daze_head) * _daze)


func _toward(from: float, to: float, delta: float, seconds: float) -> float:
	return move_toward(from, to, delta / maxf(seconds, 0.001))


func _put(parameter: StringName, value: float) -> void:
	if _knows(parameter):
		_tree.set(parameter, value)


## Whether the tree has this parameter; a tree may leave nodes out.
func _knows(parameter: StringName) -> bool:
	if not _has.has(parameter):
		var found := false
		for property in _tree.get_property_list():
			if property["name"] == parameter:
				found = true
				break
		_has[parameter] = found
	return _has[parameter]
