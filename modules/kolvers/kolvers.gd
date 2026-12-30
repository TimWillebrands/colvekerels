extends "res://core/module.gd"
## Player bodies. Each client simulates its own kolver and streams it up; the
## host relays everyone's state down. What a kolver is lives in kolver.tscn.
##
## Service "kolvers":
##   local_kolver() -> Node3D or null
##   position_of(peer_id) -> Vector3 or null   (newest known, on any peer)
##   eye_of(peer_id) -> Vector3 or null
##   local_aim() -> {origin, dir, yaw, pitch} or {}
##   launch_local(velocity_change, cancel_fall := false, reel := 0.0)
##                                             cancel_fall: a downward speed
##                                             is zeroed first; reel: seconds
##                                             on the ground without footing
##   send_mind(mind) -> bool                   the local player looks through
##                                             `mind` from now on and steers
##                                             that, see below; false without a
##                                             kolver, in a ride or with a mind
##                                             that is away already
##   call_mind_back(mind)                      and back in the kolver
##   mind_away() -> bool
##   mind_board() -> Dictionary                what the screen shows of it, or {}:
##                                             board() of the mind
##   set_local_brain(brain)                    (bots and tests)
##   kolver_count() -> int
##   peer_ids() -> Array[int]                  peers that have a kolver
##   set_look(peer_id, scene)                  this peer only: swap the figure
##                                             under Rig/Lijf for `scene` (a
##                                             model facing +Z, feet at the
##                                             origin); kept for a later respawn
##   set_traits(peer_id, traits)               this peer only: what is known of
##                                             that kolver's player, for a
##                                             figure that shows it (pop.gd):
##                                             taken (int) and shows
##                                             ({name: amount}), face (int), hat
##                                             (a PackedScene or null). Adds to
##                                             what was said before; kept for a
##                                             later spawn and another figure
##   mirror_local(on)                          looks only: the local kolver's
##                                             figure turns to face its own
##                                             camera, as in a mirror; false
##                                             turns it back
##   gesture(peer_id, name) -> bool            this peer only: that kolver's
##                                             figure does `name` once
##   on_bog_local() -> bool                    the local kolver stands in the
##                                             bog now
##   carry_local(carrier) -> bool              hand the local kolver to a
##                                             carrier; false when there is no
##                                             kolver or one holds it already
##   release_local(carrier)                    give it back; keeps its velocity
##   carried_local() -> bool
##   motion_local() -> {pos, vel, on_floor, wish} or {}   the local kolver's feet,
##                                             velocity, whether it stands, and
##                                             where its player pushes (level,
##                                             zero with no key held)
##   set_local_zoom(times)                     bring the local view this many
##                                             times nearer; 1 is as it was. The
##                                             mouse turns it as much slower
##   local_zoom() -> float                     how many times nearer it is now
##   crouched_of(peer_id) -> bool              newest known, on any peer
##   aim_of(peer_id) -> {yaw, pitch} or {}     newest known, on any peer
##   velocity_of(peer_id) -> Vector3           newest known, on any peer
##   size_of(peer_id) -> Vector2               how wide and how high they are now,
##                                             on any peer
##   dazed_left(peer_id) -> float              seconds a kolver is still dazed
##   part_of(peer_id, name) -> Node3D or null  this peer only: a node of that
##                                             kolver's figure, to hold on to
##   drawn_position_of(peer_id) -> Vector3 or null   where this peer draws
##                                             that kolver now: a remote one is
##                                             drawn a little in the past
## A carrier is any object with carry(state, delta) -> {pos, vel, done},
## asked once per physics tick instead of the kolver's own movement, with
## state {pos (feet), vel, move (x right, y forward), jump, crouch, yaw,
## pitch}. The kolver moves to `pos`, stopping at solid things (that also
## ends the ride), takes `vel`, and on `done` moves by itself again with
## `vel`. A carried kolver streams as in the air.
## A mind is any object with gaze() -> Transform3D, asked every frame: where the
## camera is and what it looks at (-Z ahead); look(turn), which gets what the mouse
## and the stick turn, in radians; and, when it wants to know that the body called
## it back (a daze, a new match), recalled(). While it is away the kolver kneels
## and nobody steers it, and what a kolver does with its hands (`hands`) is not for
## other modules: the mind asks Input for its keys itself. The right mouse button
## (geest_terug) lets go of it: let_go() of the mind, or without that the body calls
## it back. board() of a mind says what the screen shows: {title, keys (a line as
## sfeer/papier/toetsregel.gd reads it), shots, shots_total, left, total (seconds)}.
## Bus: emits "kolver.spawned" {peer, local}, "kolver.mind" {away} when the local
## player's mind left or came back, and, for the local kolver only,
## "kolver.airjumped" {peer, pos}; reacts to "kolver.dazed" {peer, seconds,
## by} (every peer: the figure sways that long), to "world.blast", to
## "arena.loaded" and to "mods.changed": the local kolver's run speed and jump
## height read the "mods" service keys "loop.snelheid" and "loop.sprong"
## (fractions), and "loop.dras" raises the bog's share of run speed:
## bog_speed * (1 + loop.dras), at most all of it. "loop.luchtsprong" is how many
## times it can jump again in the air. Without a "mods" service
## no bonus applies.
##
## The bog: ground in level group "drassig" (a boggy Veld) that no piece in
## group "vaste_grond" covers (asked through the "arena" service's markers(),
## again on every "arena.loaded"). There the local kolver keeps `bog_speed` of
## its run speed and `bog_jump` of its jump height, and landing there keeps
## `bog_landing_keep` of its horizontal speed. A blast still throws it out.
## On every peer a kolver in the bog sinks `bog_sink` into it (its state
## carries a flag), so you see who is stuck, and every frame each body in group
## "drassig" that has stir(points) is told where kolvers wade, so its mist
## reacts.
##
## Figures that move (figuur.gd, the scenes in figuren/) follow the kolver's
## state, which every peer has: speed, crouch, on the ground or not, look and
## wind-up. The wind-up comes from "stroke.windup" {peer, charge} for the local
## kolver and travels with its state. `gestures` says which bus events make a
## kolver do something once, such as "stroke.struck" -> "slag".

const HumanBrain = preload("res://modules/kolvers/human_brain.gd")
const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Kolver = preload("res://modules/kolvers/kolver.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")

## Bytes in one kolver state: eight floats, the flags and the wind-up.
const STATE_BYTES := 34
const FLAG_CROUCHED := 1
const FLAG_ON_FLOOR := 2
const FLAG_IN_BOG := 4
## The level group of pieces that make ground firm (Plein, Straat).
const FIRM_GROUP := &"vaste_grond"
const BOG_GROUP := &"drassig"

## The scene every player gets. Its root must extend kolver.gd.
@export var kolver_scene: PackedScene
## Radians of turn per pixel of mouse travel, at every window size.
@export var mouse_sensitivity := 0.0025
@export_group("Controller")
## Degrees of turn per second with the right stick all the way over.
@export_range(30.0, 720.0, 5.0) var pad_turn_speed := 240.0
## The same, for looking up and down.
@export_range(30.0, 720.0, 5.0) var pad_tilt_speed := 150.0
## How the turn grows with the stick: 1 is evenly, higher is finer near the
## middle, for aiming.
@export_range(1.0, 4.0, 0.1) var pad_curve := 2.0
## The part of the stick's way that does nothing.
@export_range(0.0, 0.5, 0.01) var pad_dead_zone := 0.15
@export var pad_invert_y := false
@export_group("")
## How hard a blast throws a kolver, as a factor on the blast's own speed.
@export var blast_gain := 1.0
## The share of that at the edge of the blast.
@export_range(0.0, 1.0, 0.01) var blast_edge := 0.35

@export_group("Bog")
## Share of run speed left in the bog. The "mods" key "loop.dras" raises it.
@export_range(0.0, 1.0, 0.01) var bog_speed := 0.08:
	set(value):
		bog_speed = value
		_retune_local()
## Share of jump height left in the bog. At 0 the jump key does nothing
## there. Above 0, holding jump hops through the bog at about 0.8 m/s
## whatever `bog_speed` is, because the air gives speed the bog does not.
@export_range(0.0, 1.0, 0.01) var bog_jump := 0.0:
	set(value):
		bog_jump = value
		_retune_local()
## Share of horizontal speed kept when a kolver lands in the bog from the air.
@export_range(0.0, 1.0, 0.01) var bog_landing_keep := 0.15:
	set(value):
		bog_landing_keep = value
		_retune_local()
## Metres a kolver's figure sinks into the bog, on every peer's screen: how
## you see that someone is stuck. Looks only.
@export_range(0.0, 0.6, 0.01) var bog_sink := 0.22:
	set(value):
		bog_sink = value
		for peer_id: int in _kolvers:
			(_kolvers[peer_id] as Kolver).bog_sink = value
@export_group("")
@export_group("Pushed off balance")
## Share of its hold on the ground left to a kolver that was pushed: friction and
## steering both. Lower slides further.
@export_range(0.0, 1.0, 0.01) var reel_grip := 0.15:
	set(value):
		reel_grip = value
		_retune_local()
@export_group("Mind elsewhere")
## Seconds the view takes to a mind that leaves the kolver, and back.
@export_range(0.0, 3.0, 0.05) var mind_seconds := 0.35
## What a kolver does with its hands. While the mind is away these keys do not
## reach the other modules.
@export var hands: Array[StringName] = [
	&"slag_strike", &"slag_cycle", &"knal_blast", &"kunsten_polsstok", &"bouwmenu_wiel",
	&"torens_plaats", &"torens_terug", &"torens_verkoop",
	&"bouwsels_plaats", &"bouwsels_terug", &"bouwsels_draai", &"bouwsels_weg",
]
@export_group("")
## Position updates per second. Read once, when the match starts.
@export var send_hz := 30.0
## Bus events that make a kolver's figure do something once:
## event -> [the key in the event that holds the peer, the gesture].
## Read once, when the match starts.
@export var gestures: Dictionary[String, PackedStringArray] = {
	"stroke.swung": PackedStringArray(["peer", "slag"]),
	"stroke.struck": PackedStringArray(["peer", "slag"]),
	"tower.built": PackedStringArray(["by", "bouw"]),
	"arts.launched": PackedStringArray(["by", "slag"]),
}
@export_group("In the air")
## A press of the jump key this close above the ground, falling, waits for the
## landing instead of spending a jump in the air ("loop.luchtsprong").
@export_range(0.0, 3.0, 0.05) var air_jump_floor := 0.6

var _set: ReplicatedSet
var _kolvers: Dictionary = {}  # peer id -> Kolver
var _set_ids: Dictionary = {}  # peer id -> id in the set
var _brain: RefCounted
var _spawned := 0
var _looks: Dictionary = {}  # peer id -> PackedScene
var _traits: Dictionary = {}  # peer id -> {trait: value}, see set_traits()
var _dazed: Dictionary = {}  # peer id -> seconds left
## Pieces of the level that make ground firm, from the arena.
var _firm_ground: Array = []


func _module_setup() -> void:
	InputUtil.ensure_key(&"move_forward", KEY_W)
	InputUtil.ensure_key(&"move_back", KEY_S)
	InputUtil.ensure_key(&"move_left", KEY_A)
	InputUtil.ensure_key(&"move_right", KEY_D)
	InputUtil.ensure_key(&"jump", KEY_SPACE)
	InputUtil.ensure_key(&"crouch", KEY_CTRL)
	InputUtil.ensure_key(&"sprint", KEY_SHIFT)
	InputUtil.ensure_stick(&"move_forward", JOY_AXIS_LEFT_Y, -1.0)
	InputUtil.ensure_stick(&"move_back", JOY_AXIS_LEFT_Y, 1.0)
	InputUtil.ensure_stick(&"move_left", JOY_AXIS_LEFT_X, -1.0)
	InputUtil.ensure_stick(&"move_right", JOY_AXIS_LEFT_X, 1.0)
	InputUtil.ensure_stick(&"look_left", JOY_AXIS_RIGHT_X, -1.0)
	InputUtil.ensure_stick(&"look_right", JOY_AXIS_RIGHT_X, 1.0)
	InputUtil.ensure_stick(&"look_up", JOY_AXIS_RIGHT_Y, -1.0)
	InputUtil.ensure_stick(&"look_down", JOY_AXIS_RIGHT_Y, 1.0)
	# Also on the shoulder, so the thumb can stay on the stick that looks.
	InputUtil.ensure_mouse(&"geest_terug", MOUSE_BUTTON_RIGHT)
	InputUtil.ensure_pad(&"geest_terug", Pad.TRIGGER_LEFT)
	InputUtil.ensure_pad(&"jump", JOY_BUTTON_A, JOY_BUTTON_LEFT_SHOULDER)
	InputUtil.ensure_pad(&"crouch", JOY_BUTTON_B)
	InputUtil.ensure_pad(&"sprint", JOY_BUTTON_LEFT_STICK)
	_set = ctx.net.create_set(&"kolvers", _on_spawn, _on_despawn)
	ctx.net.stream_up(&"kolvers.up", send_hz, _encode_own, _decode_from_client)
	ctx.net.stream_down(&"kolvers.down", send_hz, _encode_all, _decode_all)
	ctx.bus.on(&"world.blast", _on_blast)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.bus.on(&"mods.changed", _on_mods_changed)
	ctx.bus.on(&"stroke.windup", _on_windup)
	ctx.bus.on(&"kolver.dazed", _on_dazed)
	ctx.bus.on(&"match.reset", func(_data: Dictionary) -> void: _recall())
	for event: String in gestures:
		var how := gestures[event]
		if how.size() >= 2:
			ctx.bus.on(StringName(event), _on_gesture_event.bind(how[0], StringName(how[1])))
	ctx.net.on_joined(_host_add)
	ctx.net.on_left(_host_remove)
	ctx.provide(&"kolvers", self)


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	for peer_id in ctx.net.ready_peers():
		_host_add(peer_id)


func _process(delta: float) -> void:
	_come_round(delta)
	if ctx != null and not ctx.headless:
		_look_with_stick(delta)
		_stir_bogs()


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


func launch_local(velocity_change: Vector3, cancel_fall: bool = false, reel: float = 0.0) -> void:
	var kolver := local_kolver()
	if kolver != null:
		kolver.launch(velocity_change, cancel_fall, reel)


func send_mind(mind: Object) -> bool:
	var kolver := local_kolver()
	if kolver == null or kolver.mind != null or kolver.carrier != null or dazed_left(kolver.peer_id) > 0.0 \
			or mind == null or not mind.has_method(&"gaze") or not mind.has_method(&"look"):
		return false
	kolver.mind_seconds = mind_seconds
	kolver.mind = mind
	ctx.bus.emit(&"kolver.mind", {"away": true})
	return true


func call_mind_back(mind: Object) -> void:
	var kolver := local_kolver()
	if kolver != null and kolver.mind != null and kolver.mind == mind:
		kolver.mind = null
		ctx.bus.emit(&"kolver.mind", {"away": false})


func mind_away() -> bool:
	var kolver := local_kolver()
	return kolver != null and kolver.mind != null


func mind_board() -> Dictionary:
	var kolver := local_kolver()
	if kolver == null or not is_instance_valid(kolver.mind) or not kolver.mind.has_method(&"board"):
		return {}
	return kolver.mind.call(&"board")


## The body calls its mind back, and tells it so.
func _recall() -> void:
	var kolver := local_kolver()
	var mind := kolver.mind if kolver != null else null
	if mind == null:
		return
	call_mind_back(mind)
	if mind.has_method(&"recalled"):
		mind.call(&"recalled")


func carry_local(carrier: Object) -> bool:
	var kolver := local_kolver()
	if kolver == null or kolver.carrier != null or carrier == null or not carrier.has_method(&"carry"):
		return false
	kolver.carrier = carrier
	return true


func release_local(carrier: Object) -> void:
	var kolver := local_kolver()
	if kolver != null and kolver.carrier == carrier:
		kolver.carrier = null


func carried_local() -> bool:
	var kolver := local_kolver()
	return kolver != null and kolver.carrier != null


func motion_local() -> Dictionary:
	var kolver := local_kolver()
	if kolver == null:
		return {}
	return {"pos": kolver.global_position, "vel": kolver.velocity, "on_floor": kolver.on_floor(), "wish": kolver.move_dir}


func set_local_zoom(times: float) -> void:
	var kolver := local_kolver()
	if kolver != null:
		kolver.zoom_to(times)


func local_zoom() -> float:
	var kolver := local_kolver()
	return kolver.zoom() if kolver != null else 1.0


func drawn_position_of(peer_id: int) -> Variant:
	var kolver := _kolvers.get(peer_id) as Kolver
	return kolver.global_position if kolver != null else null


func crouched_of(peer_id: int) -> bool:
	var kolver := _kolvers.get(peer_id) as Kolver
	return kolver != null and kolver.crouched


func aim_of(peer_id: int) -> Dictionary:
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver == null:
		return {}
	if kolver.is_local or kolver.net_state.is_empty():
		return {"yaw": kolver.yaw, "pitch": kolver.pitch}
	return {"yaw": kolver.net_state["yaw"], "pitch": kolver.net_state["pitch"]}


func velocity_of(peer_id: int) -> Vector3:
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver == null:
		return Vector3.ZERO
	return kolver.velocity if kolver.is_local else kolver.net_state.get("vel", Vector3.ZERO)


func size_of(peer_id: int) -> Vector2:
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver == null:
		return Vector2.ZERO
	return Vector2(kolver.config.width, kolver.center_height() * 2.0)


func dazed_left(peer_id: int) -> float:
	return float(_dazed.get(peer_id, 0.0))


func part_of(peer_id: int, part_name: String) -> Node3D:
	var kolver := _kolvers.get(peer_id) as Kolver
	var figure := kolver.figure() if kolver != null else null
	return figure.find_child(part_name, true, false) as Node3D if figure != null else null


func on_bog_local() -> bool:
	var kolver := local_kolver()
	return kolver != null and kolver.in_bog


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


func set_traits(peer_id: int, traits: Dictionary) -> void:
	var known: Dictionary = _traits.get_or_add(peer_id, {})
	known.merge(traits, true)
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver != null:
		kolver.show_traits(traits)


func mirror_local(on: bool) -> void:
	var kolver := local_kolver()
	if kolver != null:
		kolver.mirror(on)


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
	_set.spawn({"peer": peer_id, "pos": at, "yaw": facing})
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
	var is_local := peer_id == ctx.net.local_id()
	kolver.name = "Kolver%d" % peer_id
	kolver.setup(peer_id, is_local, ctx)
	kolver.position = data["pos"]
	kolver.spawn_position = data["pos"]
	if is_local:
		if _brain == null:
			_brain = HumanBrain.new()
			# Look the way the start spot faces.
			_brain.set("yaw", float(data.get("yaw", 0.0)))
			# Whoever chose the match with a controller has no mouse to click with.
			if not ctx.headless and Pad.active and get_window().has_focus():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		kolver.brain = _brain
	kolver.bog_sink = bog_sink
	add_child(kolver)
	_kolvers[peer_id] = kolver
	_set_ids[peer_id] = set_id
	if _looks.has(peer_id):
		kolver.set_look(_looks[peer_id])
	if _traits.has(peer_id):
		kolver.show_traits(_traits[peer_id])
	if dazed_left(peer_id) > 0.0:
		kolver.show_dazed(true)
	if is_local:
		kolver.firm_ground = _firm_ground
		kolver.air_jumped.connect(func() -> void:
			ctx.bus.emit(&"kolver.airjumped", {"peer": peer_id, "pos": kolver.global_position}))
		_retune_local()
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
			_traits.erase(peer_id)
			_dazed.erase(peer_id)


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
	if kolver.in_bog_now():
		flags |= FLAG_IN_BOG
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
				flags & FLAG_CROUCHED != 0, flags & FLAG_ON_FLOOR != 0, wound, flags & FLAG_IN_BOG != 0)


# --- reactions -------------------------------------------------------------

func _on_blast(data: Dictionary) -> void:
	var kolver := local_kolver()
	if kolver == null:
		return
	var middle := kolver.global_position + Vector3.UP * kolver.center_height()
	var push: Vector3 = ctx.physics.core.blown(middle, data["pos"], data["radius"], float(data["speed"]) * blast_gain, blast_edge)
	if push != Vector3.ZERO:
		kolver.launch(push)


## The local player winds up a stroke; the others get it with the state.
func _on_windup(data: Dictionary) -> void:
	var kolver := local_kolver()
	if kolver != null and int(data.get("peer", 0)) == kolver.peer_id:
		kolver.windup = clampf(float(data.get("charge", 0.0)), 0.0, 1.0)


func _on_dazed(data: Dictionary) -> void:
	var peer_id := int(data.get("peer", 0))
	_dazed[peer_id] = maxf(dazed_left(peer_id), float(data.get("seconds", 0.0)))
	var kolver := _kolvers.get(peer_id) as Kolver
	if kolver != null:
		kolver.show_dazed(dazed_left(peer_id) > 0.0)
		if kolver.is_local and dazed_left(peer_id) > 0.0:
			_recall()


## Every dazed kolver is a little less so.
func _come_round(delta: float) -> void:
	for peer_id: int in _dazed.keys():
		_dazed[peer_id] -= delta
		if _dazed[peer_id] > 0.0:
			continue
		_dazed.erase(peer_id)
		var kolver := _kolvers.get(peer_id) as Kolver
		if kolver != null:
			kolver.show_dazed(false)


func _on_gesture_event(data: Dictionary, peer_key: String, gesture_name: StringName) -> void:
	if data.get("by_mind", false):
		return  # the body has no part in it
	gesture(int(data.get(peer_key, 0)), gesture_name)


func _on_mods_changed(data: Dictionary) -> void:
	var owner_id := int(data.get("owner", -1))
	if owner_id == 0 or owner_id == ctx.net.local_id():
		_retune_local()


## The local kolver's bonuses and bog shares, from the "mods" service (when
## there is one) and the bog exports.
func _retune_local() -> void:
	if ctx == null:
		return
	var kolver := local_kolver()
	if kolver == null:
		return
	var tuning := Kolver.Tuning.new()
	tuning.bog_speed = bog_speed
	tuning.bog_jump = bog_jump
	tuning.bog_landing_keep = bog_landing_keep
	tuning.air_jump_floor = air_jump_floor
	tuning.reel_grip = reel_grip
	var me := ctx.net.local_id()
	tuning.air_jumps = maxi(roundi(ctx.bonus(me, &"loop.luchtsprong")), 0)
	tuning.speed_bonus = ctx.bonus(me, &"loop.snelheid")
	tuning.jump_bonus = ctx.bonus(me, &"loop.sprong")
	tuning.bog_bonus = ctx.bonus(me, &"loop.dras")
	kolver.tuning = tuning


## The level changed: find the pieces that make ground firm again.
func _on_arena_loaded(_data: Dictionary) -> void:
	_firm_ground = ctx.markers(FIRM_GROUP)
	var kolver := local_kolver()
	if kolver != null:
		kolver.firm_ground = _firm_ground


## Tell the bogs where kolvers wade, so the mist parts there.
func _stir_bogs() -> void:
	var wading := PackedVector3Array()
	for peer_id: int in _kolvers:
		var kolver: Kolver = _kolvers[peer_id]
		if kolver.in_bog_now():
			wading.append(kolver.global_position)
	for bog in get_tree().get_nodes_in_group(BOG_GROUP):
		if bog.has_method(&"stir"):
			bog.call(&"stir", wading)


## While the mind is away no other module hears what the hands would do. A key that
## is let go is heard, so nothing stays held.
func _input(event: InputEvent) -> void:
	if ctx == null or not mind_away() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"geest_terug"):
		var mind := local_kolver().mind
		if mind.has_method(&"let_go"):
			mind.call(&"let_go")
		else:
			_recall()
		get_viewport().set_input_as_handled()
		return
	for action in hands:
		if InputMap.has_action(action) and event.is_action_pressed(action, true):
			get_viewport().set_input_as_handled()
			return


## Who gets what the mouse and the stick turn.
func _looker(kolver: Kolver) -> Object:
	return kolver.mind if kolver.mind != null else kolver.brain


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless:
		return
	var kolver := local_kolver()
	if kolver == null:
		return
	if (event is InputEventMouseButton or event is InputEventJoypadButton) and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel") and not event is InputEventJoypadButton:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Screen pixels, not the stretched canvas's: the same turn at every window size.
		_looker(kolver).call(&"look", event.screen_relative * mouse_sensitivity / kolver.zoom())


## The right stick turns the view, unless it steers the build wheel.
func _look_with_stick(delta: float) -> void:
	var kolver := local_kolver()
	if kolver == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not _looker(kolver).has_method(&"look"):
		return
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down", pad_dead_zone)
	if stick == Vector2.ZERO:
		return
	var menu := ctx.service(&"buildmenu")
	if menu != null and menu.has_method(&"wheel_open") and menu.wheel_open():
		return
	stick *= pow(stick.length(), pad_curve - 1.0)
	if pad_invert_y:
		stick.y = -stick.y
	_looker(kolver).call(&"look", stick * Vector2(deg_to_rad(pad_turn_speed), deg_to_rad(pad_tilt_speed)) * delta / kolver.zoom())
