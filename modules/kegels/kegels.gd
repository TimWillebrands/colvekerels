extends "res://core/module.gd"
## A block of pins on the lane: the stand-in for enemies until there are
## enemies. They exist to answer one question: is bowling a crowd fun?
##
## Service "pins": pin_count(), standing_count(), request_reset().

const InputUtil = preload("res://core/input_util.gd")
const Layers = preload("res://core/layers.gd")
const SyncedBodies = preload("res://core/net/synced_bodies.gd")

const PIN_SIZE := Vector3(0.4, 1.2, 0.4)
const ZEEVONK := Color("4fd6c8")

var _sync: SyncedBodies
var _material: StandardMaterial3D


func _module_setup() -> void:
	InputUtil.ensure_key(&"kegels_reset", KEY_T)
	_sync = SyncedBodies.new()
	_sync.name = "Sync"
	add_child(_sync)
	_sync.configure(ctx.net, self, &"kegels", _make_body, _make_puppet, cfg.num("send_hz", 20.0), true)
	ctx.net.on_event(&"kegels:reset", _host_on_reset)
	ctx.provide(&"pins", self)


func _module_start() -> void:
	if ctx.net.is_host():
		_stand_up()


# --- service ---------------------------------------------------------------

func pin_count() -> int:
	return _sync.bodies.size()


func standing_count() -> int:
	var standing := 0
	for id: int in _sync.bodies:
		var pin: Node3D = _sync.bodies[id]
		if pin.global_transform.basis.y.dot(Vector3.UP) > 0.7:
			standing += 1
	return standing


func request_reset() -> void:
	ctx.net.send_to_host(&"kegels:reset")


func debug_text() -> String:
	return "pins: %d of %d standing" % [standing_count(), pin_count()]


# --- host ------------------------------------------------------------------

func _host_on_reset(_sender: int, _data: Variant) -> void:
	_sync.despawn_all()
	_stand_up()


func _stand_up() -> void:
	var files := int(cfg.num("files", 8.0))
	var per_file := int(cfg.num("per_file", 7.0))
	var file_spacing := cfg.num("file_spacing", 1.1)
	var pin_spacing := cfg.num("pin_spacing", 1.5)
	var start_z := cfg.num("start_z", -22.0)
	var stagger := cfg.flag("stagger", true)
	for file in files:
		var x := (file - (files - 1) * 0.5) * file_spacing
		for rank in per_file:
			# Every other rank shifts half a file, so no ball rolls through untouched.
			var shift := file_spacing * 0.5 if stagger and rank % 2 == 1 else 0.0
			var at := Vector3(x + shift, PIN_SIZE.y * 0.5 + 0.02, start_z - rank * pin_spacing)
			_sync.spawn({"pos": at})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"kegels_reset"):
		request_reset()


# --- factories -------------------------------------------------------------

func _make_body(_id: int, _data: Dictionary) -> RigidBody3D:
	var pin := RigidBody3D.new()
	pin.mass = cfg.num("mass", 0.3)
	pin.collision_layer = Layers.BODY
	pin.collision_mask = Layers.WORLD | Layers.BODY
	pin.angular_damp = 0.6
	var box := BoxShape3D.new()
	box.size = PIN_SIZE
	var shape := CollisionShape3D.new()
	shape.shape = box
	pin.add_child(shape)
	pin.add_child(_make_visual())
	return pin


func _make_puppet(_id: int, _data: Dictionary) -> Node3D:
	var puppet := Node3D.new()
	puppet.add_child(_make_visual())
	return puppet


func _make_visual() -> MeshInstance3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = Color("2c3b44")
		_material.emission_enabled = true
		_material.emission = ZEEVONK
		_material.emission_energy_multiplier = 0.6
	var mesh := BoxMesh.new()
	mesh.size = PIN_SIZE
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _material
	return visual
