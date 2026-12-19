extends "res://core/module.gd"
## The blast. A kolver sets off a charge where they aim, at most a few metres
## away. Everything nearby is thrown: kolvers, balls, pins. Aim at your feet
## and it is a blast jump.
##
## This module owns no bodies. It announces "world.blast" on every peer and
## each module moves what it has authority over.
##
## Uses service "kolvers". Service "blast": request_blast(), charges().
## Bus: emits "world.blast" {pos, radius, speed, by}.

const InputUtil = preload("res://core/input_util.gd")
const Layers = preload("res://core/layers.gd")

const EYE_HEIGHT := 1.5

var _host_charges: Dictionary = {}  # host: peer id -> float
var _local_charges := 0.0
var _label: Label


func _module_setup() -> void:
	InputUtil.ensure_mouse(&"knal_blast", MOUSE_BUTTON_RIGHT)
	ctx.net.on_event(&"knal:request", _host_on_request)
	ctx.net.on_event(&"knal:boom", _on_boom)
	ctx.provide(&"blast", self)
	_local_charges = cfg.num("max_charges", 3.0)
	if not ctx.headless:
		_build_ui()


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


# --- host ------------------------------------------------------------------

func _host_on_request(sender: int, data: Variant) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not (data is Dictionary):
		return
	var found: Variant = kolvers.position_of(sender)
	if found == null:
		return
	var max_charges := cfg.num("max_charges", 3.0)
	var left: float = _host_charges.get(sender, max_charges)
	if left < 1.0:
		return
	left -= 1.0
	_host_charges[sender] = left

	var request: Dictionary = data
	var direction: Vector3 = request.get("dir", Vector3.DOWN)
	if direction.length_squared() < 0.01:
		direction = Vector3.DOWN
	direction = direction.normalized()
	var at: Vector3 = found
	var eye := at + Vector3.UP * EYE_HEIGHT
	var reach := cfg.num("ray_length", 3.0)
	var point := eye + direction * reach
	var query := PhysicsRayQueryParameters3D.create(eye, point, Layers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		point = hit["position"]
	ctx.net.broadcast(&"knal:boom", {
		"pos": point, "radius": cfg.num("radius", 5.0), "speed": cfg.num("speed", 15.0),
		"by": sender, "left": left,
	})


func _physics_process(delta: float) -> void:
	var max_charges := cfg.num("max_charges", 3.0)
	var gain := delta / maxf(cfg.num("recharge_seconds", 8.0), 0.1)
	_local_charges = minf(_local_charges + gain, max_charges)
	if ctx.net.is_host():
		for peer_id: int in _host_charges:
			_host_charges[peer_id] = minf(float(_host_charges[peer_id]) + gain, max_charges)
	if _label != null:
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
	if ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"knal_blast"):
		request_blast()


func _flash(at: Vector3, radius: float) -> void:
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
	tween.tween_property(flash, "scale", Vector3.ONE * radius, 0.25)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.25)
	tween.chain().tween_callback(flash.queue_free)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.position += Vector2(-16, -10)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color("ffb84d"))
	layer.add_child(_label)
