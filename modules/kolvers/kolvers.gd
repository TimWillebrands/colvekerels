extends "res://core/module.gd"
## Player bodies. Each client simulates its own kolver and streams it up; the
## host relays everyone's state down. What a kolver is lives in kolver.tscn.
##
## Service "kolvers":
##   local_kolver() -> Node3D or null
##   position_of(peer_id) -> Vector3 or null   (newest known, on any peer)
##   eye_of(peer_id) -> Vector3 or null
##   local_aim() -> {origin, dir, yaw, pitch} or {}
##   launch_local(velocity_change)
##   set_local_brain(brain)                    (bots and tests)
##   kolver_count() -> int
##   peer_ids() -> Array[int]                  peers that have a kolver
##   set_look(peer_id, scene)                  this peer only: swap the figure
##                                             under Rig/Lijf for `scene` (a
##                                             model facing +Z, feet at the
##                                             origin); kept for a later respawn
##   gesture(peer_id, name) -> bool            this peer only: that kolver's
##                                             figure does `name` once
## Bus: emits "kolver.spawned" {peer, local}; reacts to "world.blast" and to
## "mods.changed": the local kolver's run speed and jump height read the
## "mods" service keys "loop.snelheid" and "loop.sprong" (fractions). Without
## a "mods" service nothing changes.
##
## Figures that move (figuur.gd, the scenes in figuren/) follow the kolver's
## state, which every peer has: speed, crouch, on the ground or not, look and
## wind-up. The wind-up comes from "stroke.windup" {peer, charge} for the local
## kolver and travels with its state. `gestures` says which bus events make a
## kolver do something once, such as "stroke.struck" -> "slag".

const HumanBrain = preload("res://modules/kolvers/human_brain.gd")
const InputUtil = preload("res://core/input_util.gd")
const Kolver = preload("res://modules/kolvers/kolver.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")

## Bytes in one kolver state: eight floats, the flags and the wind-up.
const STATE_BYTES := 34
const FLAG_CROUCHED := 1
const FLAG_ON_FLOOR := 2

## The scene every player gets. Its root must extend kolver.gd.
@export var kolver_scene: PackedScene
## One coat colour per seat at the table.
@export var coat_colors: Array[Color] = [
	Color("b5482f"), Color("2f6fb5"), Color("3f8f4f"),
	Color("c79a2b"), Color("7a4fa3"), Color("3fa3a3"),
]
## Radians of turn per pixel of mouse travel.
@export var mouse_sensitivity := 0.0025
## How hard a blast throws a kolver, as a factor on the blast's own speed.
@export var blast_gain := 1.0
## Position updates per second. Read once, when the match starts.
@export var send_hz := 30.0
## Bus events that make a kolver's figure do something once:
## event -> [the key in the event that holds the peer, the gesture].
## Read once, when the match starts.
@export var gestures: Dictionary[String, PackedStringArray] = {
	"stroke.swung": PackedStringArray(["peer", "slag"]),
	"stroke.struck": PackedStringArray(["peer", "slag"]),
	"tower.built": PackedStringArray(["by", "bouw"]),
}

var _set: ReplicatedSet
var _kolvers: Dictionary = {}  # peer id -> Kolver
var _set_ids: Dictionary = {}  # peer id -> id in the set
var _brain: RefCounted
var _spawned := 0
var _looks: Dictionary = {}  # peer id -> PackedScene


func _module_setup() -> void:
	InputUtil.ensure_key(&"move_forward", KEY_W)
	InputUtil.ensure_key(&"move_back", KEY_S)
	InputUtil.ensure_key(&"move_left", KEY_A)
	InputUtil.ensure_key(&"move_right", KEY_D)
	InputUtil.ensure_key(&"jump", KEY_SPACE)
	InputUtil.ensure_key(&"crouch", KEY_CTRL)
	InputUtil.ensure_key(&"sprint", KEY_SHIFT)
	_set = ctx.net.create_set(&"kolvers", _on_spawn, _on_despawn)
	ctx.net.stream_up(&"kolvers.up", send_hz, _encode_own, _decode_from_client)
	ctx.net.stream_down(&"kolvers.down", send_hz, _encode_all, _decode_all)
	ctx.bus.on(&"world.blast", _on_blast)
	ctx.bus.on(&"mods.changed", _on_mods_changed)
	ctx.bus.on(&"stroke.windup", _on_windup)
	for event: String in gestures:
		var how := gestures[event]
		if how.size() >= 2:
			ctx.bus.on(StringName(event), _on_gesture_event.bind(how[0], StringName(how[1])))
	ctx.provide(&"kolvers", self)


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_add)
	ctx.net.peer_left.connect(_host_remove)
	for peer_id in ctx.net.ready_peers():
		_host_add(peer_id)


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_add):
		ctx.net.peer_joined.disconnect(_host_add)
		ctx.net.peer_left.disconnect(_host_remove)


# --- service ---------------------------------------------------------------

func local_kolver() -> Kolver:
	return _kolvers.get(ctx.net.local_id()) as Kolver


func position_of(peer_id: int) -> Variant:
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver == null:
		return null
	return kolver.known_position()


func eye_of(peer_id: int) -> Variant:
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver == null:
		return null
	return kolver.known_position() + Vector3.UP * kolver.eye_height()


func local_aim() -> Dictionary:
	var kolver := local_kolver()
	if kolver == null:
		return {}
	return kolver.aim()


func launch_local(velocity_change: Vector3) -> void:
	var kolver := local_kolver()
	if kolver != null:
		kolver.launch(velocity_change)


func set_local_brain(brain: RefCounted) -> void:
	_brain = brain
	var kolver := local_kolver()
	if kolver != null:
		kolver.brain = brain


func kolver_count() -> int:
	return _kolvers.size()


func peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for peer_id: int in _kolvers:
		ids.append(peer_id)
	return ids


func set_look(peer_id: int, scene: PackedScene) -> void:
	if scene == null:
		_looks.erase(peer_id)
		return
	_looks[peer_id] = scene
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver != null:
		kolver.set_look(scene)


func gesture(peer_id: int, gesture_name: StringName) -> bool:
	var kolver := _kolvers.get(peer_id) as Kolver
	return kolver != null and kolver.gesture(gesture_name)


func debug_text() -> String:
	var kolver := local_kolver()
	if kolver == null:
		return "kolvers: %d" % _kolvers.size()
	var speed := Vector2(kolver.velocity.x, kolver.velocity.z).length()
	return "kolvers: %d, speed %.1f m/s" % [_kolvers.size(), speed]


# --- spawning --------------------------------------------------------------

func _host_add(peer_id: int) -> void:
	if _set_ids.has(peer_id):
		return
	var at := Vector3(0, 2.5, 0)
	var arena := ctx.service(&"arena")
	if arena != null and arena.has_method("spawn_point"):
		at = arena.spawn_point(_spawned)
	var facing := 0.0
	if arena != null and arena.has_method("spawn_yaw"):
		facing = arena.spawn_yaw(_spawned)
	_set.spawn({"peer": peer_id, "pos": at, "slot": _spawned, "yaw": facing})
	_spawned += 1


func _host_remove(peer_id: int) -> void:
	if _set_ids.has(peer_id):
		_set.despawn(_set_ids[peer_id])


func _on_spawn(set_id: int, data: Dictionary) -> void:
	var made: Node = null
	if kolver_scene != null:
		made = kolver_scene.instantiate()
	var kolver := made as Kolver
	if kolver == null:
		push_error("[kolvers] kolver_scene is not set, or its root does not extend kolver.gd")
		if made != null:
			made.free()
		return
	var peer_id: int = data["peer"]
	var slot: int = data.get("slot", 0)
	var is_local := peer_id == ctx.net.local_id()
	var color := Color.GRAY
	if not coat_colors.is_empty():
		color = coat_colors[slot % coat_colors.size()]
	kolver.name = "Kolver%d" % peer_id
	kolver.setup(peer_id, is_local, ctx.net, ctx.headless, color)
	kolver.position = data["pos"]
	kolver.spawn_position = data["pos"]
	if is_local:
		if _brain == null:
			_brain = HumanBrain.new()
			# Look the way the start spot faces.
			_brain.set("yaw", float(data.get("yaw", 0.0)))
		kolver.brain = _brain
	add_child(kolver)
	_kolvers[peer_id] = kolver
	_set_ids[peer_id] = set_id
	if _looks.has(peer_id):
		kolver.set_look(_looks[peer_id])
	if is_local:
		_apply_loop_bonuses()
	ctx.bus.emit(&"kolver.spawned", {"peer": peer_id, "local": is_local})


func _on_despawn(set_id: int) -> void:
	for peer_id: int in _set_ids.keys():
		if _set_ids[peer_id] == set_id:
			var kolver := _kolvers.get(peer_id) as Kolver
			if kolver != null:
				kolver.queue_free()
			_kolvers.erase(peer_id)
			_set_ids.erase(peer_id)
			_looks.erase(peer_id)


# --- streams ---------------------------------------------------------------

func _encode_own() -> PackedByteArray:
	var kolver := local_kolver()
	if kolver == null:
		return PackedByteArray()
	var buffer := StreamPeerBuffer.new()
	_put_state(buffer, kolver.global_position, kolver.velocity, kolver.yaw, kolver.pitch, kolver)
	return buffer.data_array


func _decode_from_client(peer_id: int, bytes: PackedByteArray, _client_tick: int) -> void:
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver == null or kolver.is_local or bytes.size() < STATE_BYTES:
		return
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	_read_state_into(buffer, kolver, float(ctx.net.tick()))


func _encode_all() -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	for peer_id: int in _kolvers:
		var kolver: Kolver = _kolvers[peer_id]
		if kolver.is_local:
			buffer.put_u32(peer_id)
			_put_state(buffer, kolver.global_position, kolver.velocity, kolver.yaw, kolver.pitch, kolver)
		elif not kolver.net_state.is_empty():
			var state := kolver.net_state
			buffer.put_u32(peer_id)
			_put_state(buffer, state["pos"], state["vel"], state["yaw"], state["pitch"], kolver)
	return buffer.data_array


func _decode_all(bytes: PackedByteArray, host_tick: int) -> void:
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	while buffer.get_available_bytes() >= 4 + STATE_BYTES:
		var peer_id := buffer.get_u32()
		var kolver := _kolvers.get(peer_id) as Kolver
		_read_state_into(buffer, kolver, float(host_tick))


func _put_state(buffer: StreamPeerBuffer, at: Vector3, moving: Vector3, facing: float, looking: float, kolver: Kolver) -> void:
	buffer.put_float(at.x)
	buffer.put_float(at.y)
	buffer.put_float(at.z)
	buffer.put_float(moving.x)
	buffer.put_float(moving.y)
	buffer.put_float(moving.z)
	buffer.put_float(facing)
	buffer.put_float(looking)
	var flags := 0
	if kolver.crouched:
		flags |= FLAG_CROUCHED
	if kolver.on_floor():
		flags |= FLAG_ON_FLOOR
	buffer.put_u8(flags)
	buffer.put_u8(roundi(clampf(kolver.windup, 0.0, 1.0) * 255.0))


## Always consumes one state from the buffer; applies it to remote kolvers only.
func _read_state_into(buffer: StreamPeerBuffer, kolver: Kolver, tick: float) -> void:
	var px := buffer.get_float()
	var py := buffer.get_float()
	var pz := buffer.get_float()
	var vx := buffer.get_float()
	var vy := buffer.get_float()
	var vz := buffer.get_float()
	var facing := buffer.get_float()
	var looking := buffer.get_float()
	var flags := buffer.get_u8()
	var wound := buffer.get_u8() / 255.0
	if kolver != null and not kolver.is_local:
		kolver.receive_state(tick, Vector3(px, py, pz), Vector3(vx, vy, vz), facing, looking,
				flags & FLAG_CROUCHED != 0, flags & FLAG_ON_FLOOR != 0, wound)


# --- reactions -------------------------------------------------------------

func _on_blast(data: Dictionary) -> void:
	var kolver := local_kolver()
	if kolver == null:
		return
	var origin: Vector3 = data["pos"]
	var radius: float = data["radius"]
	var speed: float = data["speed"]
	var offset := kolver.global_position + Vector3.UP * kolver.center_height() - origin
	var distance := offset.length()
	if distance > radius:
		return
	var direction := offset / distance if distance > 0.01 else Vector3.UP
	var falloff := 1.0 - distance / radius
	kolver.launch(direction * speed * lerpf(0.35, 1.0, falloff) * blast_gain)


## The local player winds up a stroke; the others get it with the state.
func _on_windup(data: Dictionary) -> void:
	var kolver := local_kolver()
	if kolver != null and int(data.get("peer", 0)) == kolver.peer_id:
		kolver.windup = clampf(float(data.get("charge", 0.0)), 0.0, 1.0)


func _on_gesture_event(data: Dictionary, peer_key: String, gesture_name: StringName) -> void:
	gesture(int(data.get(peer_key, 0)), gesture_name)


func _on_mods_changed(data: Dictionary) -> void:
	var owner_id := int(data.get("owner", -1))
	if owner_id == 0 or owner_id == ctx.net.local_id():
		_apply_loop_bonuses()


func _apply_loop_bonuses() -> void:
	var kolver := local_kolver()
	var mods := ctx.service(&"mods")
	if kolver == null or mods == null or not mods.has_method("total"):
		return
	var me := ctx.net.local_id()
	kolver.apply_bonuses(float(mods.total(me, &"loop.snelheid")), float(mods.total(me, &"loop.sprong")))


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless:
		return
	var kolver := local_kolver()
	if kolver == null:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		kolver.brain.look(event.relative * mouse_sensitivity)
