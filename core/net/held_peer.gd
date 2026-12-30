extends MultiplayerPeerExtension
## A client's connection in a session played in turns (core/net/lockstep.gd).
## ENet sends a packet at once, whenever the game asks for it. This one keeps
## the packets until it is this client's turn, so the host gets those of every
## client in the same order each run, however their processes overlap.

class Packet:
	var bytes: PackedByteArray
	var target := 0
	var channel := 0
	var mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE

## The real connection.
var session: MultiplayerPeer
var _in_turn: Callable
var _next := Packet.new()  # where the next packet goes, and how
var _held: Array[Packet] = []


## `in_turn(act)` does `act` when it is this client's turn.
func _init(real_session: MultiplayerPeer, in_turn: Callable) -> void:
	session = real_session
	_in_turn = in_turn
	session.peer_connected.connect(func(id: int) -> void: peer_connected.emit(id))
	session.peer_disconnected.connect(func(id: int) -> void: peer_disconnected.emit(id))


## It is this client's turn: send what was kept, and take in what has come.
func exchange() -> void:
	for packet in _held:
		session.set_target_peer(packet.target)
		session.transfer_channel = packet.channel
		session.transfer_mode = packet.mode
		session.put_packet(packet.bytes)
	_held.clear()
	# ENet stops a poll at the packet that makes the connection, before it
	# answers that. The second poll answers, while it is still our turn.
	for _poll_no in 2:
		if _connected_or_trying():
			session.poll()


func _connected_or_trying() -> bool:
	return session.get_connection_status() != CONNECTION_DISCONNECTED


## Everything that has come was taken in by exchange().
func _poll() -> void:
	pass


## The host hears that this client leaves, so that too waits for its turn.
func _close() -> void:
	if _connected_or_trying():
		_in_turn.call(func() -> void:
			exchange()
			session.close())


func _put_packet_script(bytes: PackedByteArray) -> Error:
	_next.bytes = bytes
	_held.append(_next)
	var following := Packet.new()
	following.target = _next.target
	following.channel = _next.channel
	following.mode = _next.mode
	_next = following
	return OK


func _set_target_peer(id: int) -> void:
	_next.target = id


func _set_transfer_channel(channel: int) -> void:
	_next.channel = channel


func _get_transfer_channel() -> int:
	return _next.channel


func _set_transfer_mode(mode: TransferMode) -> void:
	_next.mode = mode


func _get_transfer_mode() -> TransferMode:
	return _next.mode


func _get_packet_script() -> PackedByteArray:
	return session.get_packet()


func _get_available_packet_count() -> int:
	return session.get_available_packet_count()


func _get_packet_peer() -> int:
	return session.get_packet_peer()


func _get_packet_channel() -> int:
	return session.get_packet_channel()


func _get_packet_mode() -> TransferMode:
	return session.get_packet_mode()


func _get_max_packet_size() -> int:
	return 1 << 24


func _get_connection_status() -> ConnectionStatus:
	return session.get_connection_status()


func _get_unique_id() -> int:
	return session.get_unique_id()


func _is_server() -> bool:
	return false


func _is_server_relay_supported() -> bool:
	return session.is_server_relay_supported()


func _is_refusing_new_connections() -> bool:
	return session.refuse_new_connections


func _set_refuse_new_connections(refuse: bool) -> void:
	session.refuse_new_connections = refuse


func _disconnect_peer(id: int, force: bool) -> void:
	session.disconnect_peer(id, force)
