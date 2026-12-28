@tool
class_name Etensbel
extends Model
## The dinner bell of the korps: hit it with a ball and it swings, sounds and
## says what is for dinner. Looks only, and every peer sees it for itself. Its
## origin is the beam it hangs from; it swings toward +Z.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")
const Layers = preload("res://core/layers.gd")
const Metsel = preload("res://bouwdoos/metsel.gd")

## What it says, one after the other.
@export var remarks: PackedStringArray = [
	"Aan tafel. Er is kaas.",
	"Tweede ronde. Er is nog kaas.",
	"De kok is gewekt. De kok is niet blij.",
	"Wie luidt, dekt.",
]
@export_range(0.5, 10.0, 0.1) var remark_seconds := 3.0
@export_range(0.1, 10.0, 0.1) var rest_seconds := 0.5
## Metres around the middle of the bell where a ball counts as a hit.
@export_range(0.2, 5.0, 0.1) var reach := 1.1
@export var sound: AudioStream = preload("res://levels/korpshuis/klok.wav")
## A small bell sounds higher than the large one it was recorded from.
@export_range(0.5, 4.0, 0.05) var pitch := 1.9
## Degrees it swings out at first, and how long it takes to come to rest.
@export_range(0.0, 80.0, 1.0) var swing := 48.0
@export_range(0.5, 20.0, 0.5) var swing_seconds := 5.0

var _line: Label3D
var _voice: AudioStreamPlayer3D
var _bell: Node3D
var _left := 0.0
var _said := 0


func _init() -> void:
	solid = false
	if model == null:
		model = load("res://modellen/korps_klok.glb")


## Struck: also for tests.
func strike() -> void:
	if _left > swing_seconds - rest_seconds or remarks.is_empty():
		return
	_left = swing_seconds
	_line.text = remarks[_said % remarks.size()]
	_said += 1
	_line.visible = true
	set_process(true)
	if Metsel.seen():
		_voice.pitch_scale = pitch
		_voice.play()


func remark() -> String:
	return _line.text if _line != null and _line.visible else ""


func _process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	var gone := swing_seconds - _left
	if _bell != null:
		_bell.rotation.x = deg_to_rad(swing) * (_left / swing_seconds) * sin(gone * 7.0)
	if _line != null and gone > remark_seconds:
		_line.visible = false
	if _left <= 0.0:
		set_process(false)


func _rebuild() -> void:
	super()
	set_process(false)
	if not is_inside_tree() or model == null:
		return
	_bell = get_child(0, true) as Node3D
	var ear := Area3D.new()
	ear.collision_layer = 0
	ear.collision_mask = Layers.BODY
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = reach
	shape.shape = ball
	shape.position = Vector3.DOWN * 0.9
	ear.add_child(shape)
	if not Engine.is_editor_hint():
		ear.body_entered.connect(func(_body: Node3D) -> void: strike())
	_line = Label3D.new()
	_line.font_size = 60
	Opschrift.dress(_line)
	_line.pixel_size = 0.009
	_line.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_line.position = Vector3(0.0, 1.1, 0.4)
	_line.visible = false
	_voice = AudioStreamPlayer3D.new()
	_voice.stream = sound
	_voice.unit_size = 14.0
	_voice.max_distance = 90.0
	for part: Node in [ear, _line, _voice]:
		part.set_meta(Kit.MARK, true)
		add_child(part, false, Node.INTERNAL_MODE_BACK)
