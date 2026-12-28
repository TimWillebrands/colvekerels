@tool
class_name Korpsklok
extends Kiempunt
## The bell in the loft: the finish of the race. It hangs `hangs_at` above its
## origin, which is on the floor under it. Whoever runs the race calls ring()
## when somebody touches it; it swings and sounds.

const BELL_GROUP := &"korpsklok"

@export var model: PackedScene = preload("res://modellen/korps_klok.glb"):
	set(value):
		model = value
		_hang()
## Metres from the floor to the beam it hangs from.
@export_range(1.0, 12.0, 0.1) var hangs_at := 3.6:
	set(value):
		hangs_at = value
		_hang()
@export_group("Ringing")
@export var sound: AudioStream = preload("res://levels/korpshuis/klok.wav")
@export_range(-40.0, 12.0, 0.5) var volume_db := 0.0
## Metres at which it is still heard.
@export_range(10.0, 400.0, 5.0) var heard_to := 160.0
## Degrees it swings out at first, how fast it swings, and how long it takes.
@export_range(0.0, 80.0, 1.0) var swing := 32.0
@export_range(0.5, 12.0, 0.1) var swing_speed := 4.2
@export_range(0.5, 20.0, 0.5) var swing_seconds := 7.0

var _bell: Node3D
var _voice: AudioStreamPlayer3D
var _left := 0.0


func _enter_tree() -> void:
	super()
	add_to_group(BELL_GROUP)


func _ready() -> void:
	super()
	_hang()


func ring() -> void:
	_left = swing_seconds
	set_process(true)
	if _voice != null:
		_voice.play()


## The middle of the bell, in the world.
func bell_position() -> Vector3:
	return global_transform * Vector3(0.0, hangs_at - 0.9, 0.0)


func _hang() -> void:
	if not is_inside_tree():
		return
	for old: Node in [_bell, _voice]:
		if old != null:
			old.queue_free()
	_bell = null
	_voice = null
	if model != null:
		_bell = model.instantiate() as Node3D
		_bell.position = Vector3.UP * hangs_at
		add_child(_bell, false, Node.INTERNAL_MODE_BACK)
	if DisplayServer.get_name() != "headless" and not Engine.is_editor_hint():
		_voice = AudioStreamPlayer3D.new()
		_voice.stream = sound
		_voice.volume_db = volume_db
		_voice.max_distance = heard_to
		_voice.unit_size = 25.0
		_voice.position = Vector3.UP * hangs_at
		add_child(_voice, false, Node.INTERNAL_MODE_BACK)
	set_process(false)


func _process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	var gone := swing_seconds - _left
	if _bell != null:
		_bell.rotation.x = deg_to_rad(swing) * (_left / swing_seconds) * sin(gone * swing_speed)
	if _left <= 0.0:
		set_process(false)
