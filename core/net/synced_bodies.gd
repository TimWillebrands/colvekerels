extends Node
## Things that fall and roll, simulated by the host and mirrored on clients as
## interpolated puppets. A module supplies one factory and adds this node as a
## child; spawning, late-join replay, snapshots and interpolation are handled here.
##
## The scene of such a thing is a RigidBody3D, for the editor: its mass, shapes and
## damping count. In the game it is only a picture, on every peer. The host moves
## it as `ctx.physics` says (core/natuur.gd), a client along its track.
##
## Awake bodies are streamed. A body that falls asleep gets one reliable
## "rest" event, so clients settle on the exact resting place.

const Context = preload("res://core/context.gd")
const Net = preload("res://core/net/net.gd")
const Natuur = preload("res://core/natuur.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")
const Track = preload("res://core/net/track.gd")

const BODIES_PER_PACKET := 40
const DELAY_TICKS := 6.0  # clients draw this far in the past

## On every peer: this one is there now, or no more.
signal came(id: int, node: Node3D)
signal went(id: int)

## id -> Node3D.
var bodies: Dictionary = {}

var _net: Net
var _physics: Natuur
var _set: ReplicatedSet
var _parent: Node
var _make: Callable
var _with_rotation := false
var _tracks: Dictionary = {}  # client: id -> Track
var _movers: Dictionary[int, int] = {}  # host: id -> its number in the physics
var _ids: Dictionary[int, int] = {}     # and back
var _rows: Dictionary[int, int] = {}    # host: id -> where its numbers begin in _physics.movers
var _awake: Dictionary = {}   # host: id -> bool
var _rest_event: StringName


## make(id, data) -> Node3D runs on every peer; return a RigidBody3D for
## something that should move. Spawn data may hold "pos", "rot" (Quaternion)
## and "vel", which is only for clients: how it moves until the host's first
## snapshot. On the host the module gives it its velocity.
func configure(ctx: Context, parent: Node, set_name: StringName, make: Callable, hz: float, with_rotation: bool) -> void:
	var net := ctx.net
	_net = net
	_physics = ctx.physics
	_physics.ticked.connect(_on_ticked)
	_parent = parent
	_make = make
	_with_rotation = with_rotation
	_set = net.create_set(set_name, _on_spawn, _on_despawn, _refresh)
	_rest_event = StringName("%s:rest" % set_name)
	net.stream_down(StringName("%s.state" % set_name), hz, _encode, _decode)
	net.on_event(_rest_event, _on_rest)


## Host.
func spawn(data: Dictionary) -> int:
	return _set.spawn(data)


## Host.
func despawn(id: int) -> void:
	_set.despawn(id)


## Host.
func despawn_all() -> void:
	for id: int in bodies.keys():
		_set.despawn(id)


func body(id: int) -> Node3D:
	return bodies.get(id) as Node3D


## Host: the number of this one in the physics, or -1.
func mover(id: int) -> int:
	return _movers.get(id, -1)


func position_of(id: int) -> Variant:
	var node := body(id)
	if node == null:
		return null
	return node.global_position


func _on_spawn(id: int, data: Dictionary) -> void:
	var node: Node3D = _make.call(id, data)
	if node == null:
		return
	var position: Vector3 = data.get("pos", Vector3.ZERO)
	var rotation: Quaternion = data.get("rot", Quaternion.IDENTITY)
	var velocity: Vector3 = data.get("vel", Vector3.ZERO)
	var rigid := node as RigidBody3D
	if not _net.is_host():
		# Placed every frame from the track, so not by the engine's interpolation.
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var track := Track.new()
		track.push(_net.host_tick(), position, rotation, velocity)
		_tracks[id] = track
	node.position = position
	node.quaternion = rotation
	bodies[id] = node
	_parent.add_child(node)
	if _net.is_host() and rigid != null:
		var number := _physics.mover(rigid)
		_movers[id] = number
		_ids[number] = id
	came.emit(id, node)


func _on_despawn(id: int) -> void:
	var node := body(id)
	if node != null:
		node.queue_free()
	bodies.erase(id)
	_tracks.erase(id)
	_awake.erase(id)
	_rows.erase(id)
	if _movers.has(id):
		_physics.remove_mover(_movers[id])
		_ids.erase(_movers[id])
		_movers.erase(id)
	went.emit(id)


## Host: everything moved.
func _on_ticked(_events: PackedFloat64Array) -> void:
	var row := _physics.movers
	for k in range(0, row.size(), Natuur.WIDTH):
		var id: int = _ids.get(int(row[k]), -1)
		if id < 0:
			continue
		_rows[id] = k
		if row[k + 14] > 0.0 or _awake.get(id, true):
			var node: Node3D = bodies[id]
			node.position = Vector3(row[k + 1], row[k + 2], row[k + 3])
			node.quaternion = Quaternion(row[k + 4], row[k + 5], row[k + 6], row[k + 7])


## Host: its velocity after the last tick; nothing when it sleeps.
func _velocity(id: int) -> Vector3:
	var k: int = _rows[id]
	var row := _physics.movers
	return Vector3(row[k + 8], row[k + 9], row[k + 10]) if row[k + 14] > 0.0 else Vector3.ZERO


func _refresh(id: int, data: Dictionary) -> Dictionary:
	if not _rows.has(id):
		return data
	var node := body(id)
	var fresh := data.duplicate()
	fresh["pos"] = node.global_position
	fresh["rot"] = node.quaternion
	fresh["vel"] = _velocity(id)
	return fresh


func _encode() -> Array:
	var packets: Array = []
	var buffer := StreamPeerBuffer.new()
	var in_packet := 0
	var rested: Array = []
	for id: int in _rows:
		var node := body(id)
		var awake := _physics.movers[_rows[id] + 14] > 0.0
		var was_awake: bool = _awake.get(id, true)
		_awake[id] = awake
		if not awake:
			if was_awake:
				rested.append([id, node.global_position, node.quaternion])
			continue
		buffer.put_u32(id)
		_put_vector(buffer, node.global_position)
		if _with_rotation:
			var q := node.quaternion
			buffer.put_float(q.x)
			buffer.put_float(q.y)
			buffer.put_float(q.z)
			buffer.put_float(q.w)
		_put_vector(buffer, _velocity(id))
		in_packet += 1
		if in_packet == BODIES_PER_PACKET:
			packets.append(buffer.data_array)
			buffer = StreamPeerBuffer.new()
			in_packet = 0
	if in_packet > 0:
		packets.append(buffer.data_array)
	if not rested.is_empty():
		_net.broadcast(_rest_event, [_net.tick(), rested], false)
	return packets


func _decode(bytes: PackedByteArray, host_tick: int) -> void:
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	while buffer.get_available_bytes() > 0:
		var id := buffer.get_u32()
		var position := _get_vector(buffer)
		var rotation := Quaternion.IDENTITY
		if _with_rotation:
			var x := buffer.get_float()
			var y := buffer.get_float()
			var z := buffer.get_float()
			var w := buffer.get_float()
			rotation = Quaternion(x, y, z, w).normalized()
		var velocity := _get_vector(buffer)
		var track: Track = _tracks.get(id)
		if track != null:
			track.push(float(host_tick), position, rotation, velocity)


func _on_rest(_sender: int, payload: Variant) -> void:
	var rest_tick: int = payload[0]
	var rested: Array = payload[1]
	for entry: Array in rested:
		var track: Track = _tracks.get(entry[0])
		if track != null:
			track.push(float(rest_tick), entry[1], entry[2], Vector3.ZERO)


func _process(_delta: float) -> void:
	if _net == null or _net.is_host():
		return
	var render_tick := _net.host_tick() - DELAY_TICKS
	for id: int in _tracks:
		var track: Track = _tracks[id]
		var found := track.sample(render_tick)
		if found.is_empty():
			continue
		var node: Node3D = bodies[id]
		node.position = found[0]
		if _with_rotation:
			node.quaternion = found[1]


static func _put_vector(buffer: StreamPeerBuffer, value: Vector3) -> void:
	buffer.put_float(value.x)
	buffer.put_float(value.y)
	buffer.put_float(value.z)


static func _get_vector(buffer: StreamPeerBuffer) -> Vector3:
	var x := buffer.get_float()
	var y := buffer.get_float()
	var z := buffer.get_float()
	return Vector3(x, y, z)
