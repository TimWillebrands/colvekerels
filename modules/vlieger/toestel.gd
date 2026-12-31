extends Node3D
## A plane in the air as everybody sees it: the model, its screw, its glow, its smoke and
## its sound. The vlieger module says where it is; its nose is along -Z, as a camera's.
##
## Nodes, all optional, by their unique names: Schroef, which turns about its Z; Rook, the smoke of the turf;
## Vuur, the glow; Ronk, the sound of the screw.

## Turns a second of the screw at full steam.
@export_range(0.0, 30.0, 0.1) var screw_turns := 7.0
## How quickly a plane of somebody else glides to where it was last heard of, per second.
@export_range(1.0, 60.0, 0.5) var glide := 14.0
## The pitch of its sound when it dives and when it hardly flies, for the speeds
## `slow_fast` in m/s.
@export var pitch_range := Vector2(0.75, 1.5)
@export var slow_fast := Vector2(12.0, 42.0)

var speed := 0.0
var burning := true

@onready var _screw := get_node_or_null(^"%Schroef") as Node3D
@onready var _smoke := get_node_or_null(^"%Rook") as GPUParticles3D
@onready var _glow := get_node_or_null(^"%Vuur") as Light3D
@onready var _hum := get_node_or_null(^"%Ronk") as AudioStreamPlayer3D

var _turning := 0.0


## At once in this place, pointing and banking like this.
func put(at: Vector3, yaw: float, pitch: float, roll: float) -> void:
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), at)


## On its way there: what was heard of it `late` seconds ago.
func follow(at: Vector3, yaw: float, pitch: float, roll: float, late: float, delta: float) -> void:
	var how := Basis.from_euler(Vector3(pitch, yaw, roll))
	var there := Transform3D(how, at - how.z * speed * late)
	global_transform = global_transform.interpolate_with(there, 1.0 - exp(-glide * delta))


func _process(delta: float) -> void:
	_turning = move_toward(_turning, 1.0 if burning else 0.15, delta * 1.5)
	if _screw != null:
		_screw.rotate_object_local(Vector3.BACK, TAU * screw_turns * _turning * delta)
	if _smoke != null:
		_smoke.emitting = burning
	if _glow != null:
		_glow.visible = burning
	if _hum != null:
		_hum.pitch_scale = lerpf(pitch_range.x, pitch_range.y, clampf(inverse_lerp(slow_fast.x, slow_fast.y, speed), 0.0, 1.0))
		_hum.volume_linear = 0.35 + 0.65 * _turning
