@tool
class_name Praatvat
extends Model
## A barrel of the korps that takes a stroke personally: hit it with a ball
## and it bucks, sprays beer and passes a remark, with a voice of the orchestra
## (a Prater inside it) and a belly that moves with the words. Looks and sound
## only, and every peer sees it for itself. Its tap faces +Z. modules/ballen
## looks for it by its group.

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
## Whose voice it has: an id from modules/muziek/stemmen.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "vat,voorzitter,buurvrouw,dwaallicht,zoemer,voorzanger,ratelaar,foet,oudste,notulist") var voice: StringName = &"vat"
## An id from modules/muziek/gemoederen. Empty: the words of a remark decide.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "gewoon,blij,boos,bang,droef,plechtig,dronken,geheimzinnig,spottend") var mood: StringName = &""
## How far it swells when its mouth is wide open.
@export_range(0.0, 0.5, 0.01) var swell := 0.1
## Seconds before it lets itself be struck again.
@export_range(0.1, 10.0, 0.1) var rest_seconds := 0.7
## Metres around the middle of the barrel where a ball counts as a hit.
@export_range(0.2, 5.0, 0.1) var reach := 1.3
@export var sound: AudioStream = preload("res://levels/korpshuis/vat.wav")
@export var beer := Color("ffb84a")

var _prater: Prater
var _spray: CPUParticles3D
var _knock: AudioStreamPlayer3D
var _buck: Tween
var _squash := Vector3.ONE   # of the buck; the mouth comes on top
var _said := 0
var _rest_until := 0


func _init() -> void:
	add_to_group(&"balbel")
	if model == null:
		model = load("res://modellen/korps_vat.glb")


## Where a ball strikes it.
func ear() -> Vector3:
	return global_transform * Vector3(0.0, 0.9, 0.0)


## Struck: also for tests.
func strike() -> void:
	if Time.get_ticks_msec() < _rest_until or remarks.is_empty():
		return
	_rest_until = Time.get_ticks_msec() + roundi(rest_seconds * 1000.0)
	_prater.voice = voice
	_prater.mood = mood
	_prater.speak(remarks[_said % remarks.size()])
	_said += 1
	_spray.restart()
	if _knock.stream != null and Metsel.seen():
		_knock.pitch_scale = randf_range(0.85, 1.15)
		_knock.play()
	if _buck != null:
		_buck.kill()
	var body := _visual()
	_buck = create_tween()
	_buck.tween_property(body, "rotation:z", 0.16 if _said % 2 == 0 else -0.16, 0.07)
	_buck.parallel().tween_property(self, "_squash", Vector3(1.12, 0.86, 1.05), 0.07)
	_buck.tween_property(body, "rotation:z", 0.0, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_buck.parallel().tween_property(self, "_squash", Vector3.ONE, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	set_process(true)


func remark() -> String:
	return _prater.remark() if _prater != null else ""


func _process(_delta: float) -> void:
	var body := _visual()
	if body == null:
		return
	var open := _prater.mouth() * swell
	body.scale = _squash * Vector3(1.0 - open * 0.4, 1.0 + open, 1.0 - open * 0.4)
	if not _prater.is_talking() and (_buck == null or not _buck.is_running()):
		set_process(false)


func _visual() -> Node3D:
	return get_child(0, true) as Node3D


func _rebuild() -> void:
	super()
	set_process(false)
	if not is_inside_tree() or model == null:
		return
	_prater = Prater.new()
	_prater.when = Prater.Wanneer.GEROEPEN
	_prater.lines = PackedStringArray()
	_prater.position = Vector3(0.0, 0.9, 0.0)
	_prater.caption_at = Vector3(0.0, 1.5, 0.6)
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
	_knock = AudioStreamPlayer3D.new()
	_knock.stream = sound
	for part: Node in [_prater, _spray, _knock]:
		part.set_meta(Kit.MARK, true)
		add_child(part, false, Node.INTERNAL_MODE_BACK)
