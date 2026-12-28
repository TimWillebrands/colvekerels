extends "res://core/module.gd"
## The blast. A kolver sets off a charge where they aim, at most a few metres
## away. Everything nearby is thrown: kolvers, balls, pins. Aim at your feet
## and it is a blast jump.
##
## This module owns no bodies. It announces "world.blast" on every peer and
## each module moves what it has authority over.
##
## Uses service "kolvers", and "mods" when there is one, per peer:
##   knal.ladingen  extra charges (a whole number, added to max_charges)
##   knal.herladen  recharge speed: recharge_seconds / (1 + v)
## Service "blast": request_blast(), charges(), max_charges_of_local() -> int.
## Bus: emits "world.blast" {pos, radius, speed, by}.

const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Layers = preload("res://core/layers.gd")

@export var max_charges := 3
## Show this module's own charge counter. Off when another HUD draws it.
@export var show_display := true
## Seconds to win one charge back.
@export var recharge_seconds := 8.0
@export_group("Blast")
## How far the blast reaches, in metres.
@export var radius := 5.0
## The speed it gives to something right next to it, in m/s.
@export var speed := 15.0
## How far from the eye a blast can be set off.
@export var ray_length := 3.0

var _host_charges: Dictionary = {}  # host: peer id -> float
var _local_charges := 0.0

@onready var _label: Label = %Lading


func _module_setup() -> void:
	InputUtil.ensure_mouse(&"knal_blast", MOUSE_BUTTON_RIGHT)
	InputUtil.ensure_pad(&"knal_blast", Pad.TRIGGER_LEFT)
	ctx.net.on_event(&"knal:request", _host_on_request)
	ctx.net.on_event(&"knal:boom", _on_boom)
	ctx.provide(&"blast", self)
	_local_charges = max_charges
	_label.visible = show_display


# --- service ---------------------------------------------------------------

func request_blast() -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return
	var aim: Dictionary = kolvers.local_aim()
	if aim.is_empty():
		return
	ctx.net.send_to_host(&"knal:request", {"dir": aim["dir"]})


func charges() -> float:
	return _local_charges


func max_charges_of_local() -> int:
	return _max_of(ctx.net.local_id())


## Most charges a peer can hold, with their bonus.
func _max_of(peer_id: int) -> int:
	var extra := int(roundf(_mod(peer_id, &"knal.ladingen")))
	return maxi(max_charges + extra, 1)


## Charges a peer wins back per second.
func _gain_of(peer_id: int) -> float:
	var seconds := maxf(recharge_seconds, 0.1) / maxf(1.0 + _mod(peer_id, &"knal.herladen"), 0.25)
	return 1.0 / seconds


func _mod(peer_id: int, key: StringName) -> float:
	var mods := ctx.service(&"mods")
	if mods == null or not mods.has_method("total"):
		return 0.0
	return float(mods.total(peer_id, key))


# --- host ------------------------------------------------------------------

func _host_on_request(sender: int, data: Variant) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not (data is Dictionary):
		return
	var found: Variant = kolvers.eye_of(sender)
	if found == null:
		return
	var left: float = _host_charges.get(sender, float(_max_of(sender)))
	if left < 1.0:
		return
	left -= 1.0
	_host_charges[sender] = left

	var request: Dictionary = data
	var direction: Vector3 = request.get("dir", Vector3.DOWN)
	if direction.length_squared() < 0.01:
		direction = Vector3.DOWN
	direction = direction.normalized()
	var eye: Vector3 = found
	var point := eye + direction * ray_length
	var query := PhysicsRayQueryParameters3D.create(eye, point, Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		point = hit["position"]
	ctx.net.broadcast(&"knal:boom", {
		"pos": point, "radius": radius, "speed": speed, "by": sender, "left": left,
	})


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	var me := ctx.net.local_id()
	_local_charges = minf(_local_charges + delta * _gain_of(me), _max_of(me))
	if ctx.net.is_host():
		for peer_id: int in _host_charges:
			_host_charges[peer_id] = minf(float(_host_charges[peer_id]) + delta * _gain_of(peer_id), _max_of(peer_id))
	if show_display:
		_label.text = "Knal: %d" % int(_local_charges)


# --- every peer ------------------------------------------------------------

func _on_boom(_sender: int, data: Variant) -> void:
	var boom: Dictionary = data
	if int(boom.get("by", 0)) == ctx.net.local_id():
		_local_charges = float(boom.get("left", _local_charges))
	ctx.bus.emit(&"world.blast", boom)
	if not ctx.headless:
		_flash(boom["pos"], boom["radius"])


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"knal_blast"):
		request_blast()


func _flash(at: Vector3, reach: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.72, 0.3, 0.8)
	var flash := MeshInstance3D.new()
	flash.mesh = mesh
	flash.material_override = material
	flash.position = at
	flash.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(flash)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(flash, "scale", Vector3.ONE * reach, 0.25)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.25)
	tween.chain().tween_callback(flash.queue_free)
