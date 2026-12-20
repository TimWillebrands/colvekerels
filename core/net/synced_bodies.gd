extends Node
## Rigid bodies simulated by the host and mirrored on clients as interpolated
## puppets. A module supplies one factory and adds this node as a child;
## spawning, late-join replay, snapshots and interpolation are handled here.
##
## The same scene is used on every peer. On the host it simulates; on a
## client it is frozen, stripped of collision and moved along its track.
##
## Awake bodies are streamed. A body that falls asleep gets one reliable
## "rest" event, so clients settle on the exact resting place.

const Net = preload("res://core/net/net.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")
const Track = preload("res://core/net/track.gd")

const BODIES_PER_PACKET := 40
const DELAY_TICKS := 6.0  # clients draw this far in the past

## id -> Node3D. Simulated on the host, a puppet on clients.
var bodies: Dictionary = {}

var _net: Net
var _set: ReplicatedSet
var _parent: Node
var _make: Callable
var _with_rotation := false
var _tracks: Dictionary = {}  # client: id -> Track
var _awake: Dictionary = {}   # host: id -> bool
var _rest_event: StringName


## make(id, data) -> Node3D runs on every peer; return a RigidBody3D for
## something that should move. Spawn data may hold "pos", "rot" (Quaternion)
## and "vel".
func configure(net: Net, parent: Node, set_name: StringName, make: Callable, hz: float, with_rotation: bool) -> void:
	_net = net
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
	if _net.is_host():
		if rigid != null:
			rigid.linear_velocity = velocity
	else:
		if rigid != null:
			rigid.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			rigid.freeze = true
			rigid.collision_layer = 0
			rigid.collision_mask = 0
		# Placed every frame from the track, so not by the engine's interpolation.
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var track := Track.new()
		track.push(_net.host_tick(), position, rotation, velocity)
		_tracks[id] = track
	node.position = position
	node.quaternion = rotation
	bodies[id] = node
	_parent.add_child(node)


func _on_despawn(id: int) -> void:
	var node := body(id)
	if node != null:
		node.queue_free()
	bodies.erase(id)
	_tracks.erase(id)
	_awake.erase(id)


func _refresh(id: int, data: Dictionary) -> Dictionary:
	var rigid := bodies.get(id) as RigidBody3D
	if rigid == null:
		return data
	var fresh := data.duplicate()
	fresh["pos"] = rigid.global_position
	fresh["rot"] = rigid.quaternion
	fresh["vel"] = Vector3.ZERO if rigid.sleeping else rigid.linear_velocity
	return fresh


func _encode() -> Array:
	var packets: Array = []
	var buffer := StreamPeerBuffer.new()
	var in_packet := 0
	var rested: Array = []
	for id: int in bodies:
		var rigid := bodies[id] as RigidBody3D
		if rigid == null:
			continue
		var awake := not rigid.sleeping
		var was_awake: bool = _awake.get(id, true)
		_awake[id] = awake
		if not awake:
			if was_awake:
				rested.append([id, rigid.global_position, rigid.quaternion])
			continue
		buffer.put_u32(id)
		_put_vector(buffer, rigid.global_position)
		if _with_rotation:
			var q := rigid.quaternion
			buffer.put_float(q.x)
			buffer.put_float(q.y)
			buffer.put_float(q.z)
			buffer.put_float(q.w)
		_put_vector(buffer, rigid.linear_velocity)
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
