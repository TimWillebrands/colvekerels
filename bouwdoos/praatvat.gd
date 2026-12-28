@tool
class_name Praatvat
extends Model
## A barrel of the korps that takes a stroke personally: hit it with a ball
## and it bucks, sprays beer and passes a remark. Looks only, and every peer
## sees it for itself. Its tap faces +Z.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")
const Layers = preload("res://core/layers.gd")
const Metsel = preload("res://bouwdoos/metsel.gd")

## What it says, one after the other.
@export var remarks: PackedStringArray = [
	"Het vat is geraakt. Het bier niet.",
	"Dit wordt genotuleerd.",
	"Een kerel klopt eerst.",
	"Dat was de goede jaargang.",
	"Het vat vraagt het woord.",
	"Ledigen geschiedt met de mond.",
]
@export_range(0.5, 10.0, 0.1) var remark_seconds := 2.8
## Seconds before it lets itself be struck again.
@export_range(0.1, 10.0, 0.1) var rest_seconds := 0.7
@export var sound: AudioStream = preload("res://levels/korpshuis/vat.wav")
@export var beer := Color("ffb84a")

var _line: Label3D
var _spray: CPUParticles3D
var _voice: AudioStreamPlayer3D
var _buck: Tween
var _said := 0
var _rest_until := 0


func _init() -> void:
	if model == null:
		model = load("res://modellen/korps_vat.glb")


## Struck: also for tests.
func strike() -> void:
	if Time.get_ticks_msec() < _rest_until or remarks.is_empty():
		return
	_rest_until = Time.get_ticks_msec() + roundi(rest_seconds * 1000.0)
	_line.text = remarks[_said % remarks.size()]
	_said += 1
	_line.visible = true
	_spray.restart()
	if _voice.stream != null and Metsel.seen():
		_voice.pitch_scale = randf_range(0.85, 1.15)
		_voice.play()
	if _buck != null:
		_buck.kill()
	var body := _visual()
	_buck = create_tween()
	_buck.tween_property(body, "rotation:z", 0.16 if _said % 2 == 0 else -0.16, 0.07)
	_buck.parallel().tween_property(body, "scale", Vector3(1.12, 0.86, 1.05), 0.07)
	_buck.tween_property(body, "rotation:z", 0.0, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_buck.parallel().tween_property(body, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_buck.tween_interval(maxf(remark_seconds - 1.0, 0.0))
	_buck.tween_callback(_line.hide)


func remark() -> String:
	return _line.text if _line != null and _line.visible else ""


func _visual() -> Node3D:
	return get_child(0, true) as Node3D


func _rebuild() -> void:
	super()
	if not is_inside_tree() or model == null:
		return
	var ear := Area3D.new()
	ear.collision_layer = 0
	ear.collision_mask = Layers.BODY
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 2.3, 2.3)
	shape.shape = box
	shape.position = Vector3.UP * 1.1
	ear.add_child(shape)
	if not Engine.is_editor_hint():
		ear.body_entered.connect(func(_body: Node3D) -> void: strike())
	_line = Label3D.new()
	_line.font_size = 44
	Opschrift.dress(_line)
	_line.pixel_size = 0.006
	_line.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_line.position = Vector3(0.0, 2.5, 0.6)
	_line.visible = false
	_spray = CPUParticles3D.new()
	_spray.emitting = false
	_spray.one_shot = true
	_spray.amount = 40
	_spray.lifetime = 0.8
	_spray.explosiveness = 0.75
	_spray.direction = Vector3(0.0, 0.7, 1.0)
	_spray.spread = 22.0
	_spray.initial_velocity_min = 2.5
	_spray.initial_velocity_max = 6.0
	_spray.gravity = Vector3.DOWN * 12.0
	_spray.position = Vector3(0.0, 0.8, 1.1)
	var drop := BoxMesh.new()
	drop.size = Vector3.ONE * 0.05
	var wet := StandardMaterial3D.new()
	wet.albedo_color = beer
	wet.emission_enabled = true
	wet.emission = beer
	wet.emission_energy_multiplier = 0.5
	drop.material = wet
	_spray.mesh = drop
	_voice = AudioStreamPlayer3D.new()
	_voice.stream = sound
	for part: Node in [ear, _line, _spray, _voice]:
		part.set_meta(Kit.MARK, true)
		add_child(part, false, Node.INTERNAL_MODE_BACK)
