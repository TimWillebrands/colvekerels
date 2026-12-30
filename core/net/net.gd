extends Node
## Session, named events, state streams and replicated sets.
##
## This is the only script that touches the multiplayer API. Modules register
## names here and never declare RPCs, so a module can be replaced without
## touching the network code, and the transport can be replaced without
## touching a module.
##
## Model: one host has authority over the world. Each client talks only to the
## host. Traffic comes in two kinds:
##   events   reliable, named, rare      (a strike, a spawn, a build)
##   streams  unreliable, batched, timed (positions, many times per second)
##
## A session plays one match after another. The host numbers them, and every
## packet carries the number of the match it was sent in: a packet of another
## match is dropped where it arrives, however late it comes. The host tells
## every peer about the next match with a welcome, and from then on hears a
## peer only once that peer has loaded it.
##
## A session is a match or an editor (`room`), and nobody gets from the one into the
## other. A client says first what it came for, and the host sends away who came for the
## other sort. Into an editor comes only who also has the key of its invitation: until
## then the host tells that peer nothing and hears nothing else of it.

const ReplicatedSet = preload("res://core/net/replicated_set.gd")
const EnetTransport = preload("res://core/net/enet_transport.gd")

const HOST_ID := 1
const EV_WELCOME := &"net:welcome"
const EV_READY := &"net:ready"
## Client: [room, key], before anything else.
const EV_KNOCK := &"net:knock"
## Host: this peer has to go, and why.
const EV_OUT := &"net:out"

const MATCH := "match"
const EDITOR := "editor"
## Who has not said by then what it came for has to go.
const KNOCK_SECONDS := 5.0
## So long a peer that has to go is still connected, to hear why.
const OUT_SECONDS := 0.5

## Where this peer is with the match of now. CLOSED: there is none, and what
## is sent goes nowhere. LOADING: modules register; what a client sends waits
## until the host can hear it. PLAYING: traffic flows.
enum Phase { CLOSED, LOADING, PLAYING }

signal session_started
signal session_ended(reason: String)
## Client: the host told us which ruleset to load. It comes again for every
## match of the session.
signal welcomed(info: Dictionary)
## Host: a client finished loading and has received the state of every set.
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
## Host: the old invitations are worth nothing any more.
signal key_changed

var transport: RefCounted = EnetTransport.new()
## Host: what a newcomer is told before it loads anything.
var welcome_info: Dictionary = {}
## Host: what this session is. Client: what it came for.
var room := MATCH
## Of an editor: what an invitation gives.
var key := ""
## Opens the session for others: invite(over, done), see modules/werkplaats/werkplaats.gd.
## core/boot.gd sets it.
var on_invite := Callable()

var _events: Dictionary = {}  # StringName -> Callable(sender_id, data)
var _host_tells: Dictionary = {}  # StringName -> true: an event only the host sends
var _down: Dictionary = {}    # StringName -> stream record, host to clients
var _up: Dictionary = {}      # StringName -> stream record, client to host
var _sets: Dictionary = {}    # StringName -> ReplicatedSet
var _joined: Array[Callable] = []  # host: handlers for who has loaded this match
var _left: Array[Callable] = []    # and for who leaves
var _ready_peers: Array[int] = [HOST_ID]
var _phase := Phase.CLOSED
## The host's count of the matches of this session; 0 before the first.
var _match_no := 0
var _unsent: Array[Array] = []  # client: [event name, data] sent while loading
var _joining := false
var _join_elapsed := 0.0
var _tick := 0
var _offset := 0.0
var _have_offset := false
var _knocking: Dictionary[int, float] = {}   # host of an editor: who has not shown the key -> seconds
var _going: Dictionary[int, float] = {}      # host: who has to go -> seconds that are left


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# --- session ---------------------------------------------------------------

func host_session(port: int, max_peers: int = 6) -> bool:
	var peer: MultiplayerPeer = transport.host(port, max_peers)
	if peer == null:
		return false
	multiplayer.multiplayer_peer = peer
	_ready_peers = [HOST_ID]
	session_started.emit()
	return true


func join_session(address: String, port: int) -> bool:
	var peer: MultiplayerPeer = transport.join(address, port)
	if peer == null:
		return false
	multiplayer.multiplayer_peer = peer
	_have_offset = false
	_joining = true
	_join_elapsed = 0.0
	return true


## A peer that quits tells the others before anything else of it closes.
func _exit_tree() -> void:
	leave()


func leave() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_ready_peers = [HOST_ID]
	_match_no = 0
	_have_offset = false
	_joining = false
	_knocking.clear()
	_going.clear()
	room = MATCH
	key = ""


static func new_key() -> String:
	return Crypto.new().generate_random_bytes(12).hex_encode()


func can_invite() -> bool:
	return on_invite.is_valid() and room == EDITOR and is_host()


func invite(over: String, done: Callable) -> void:
	if can_invite():
		on_invite.call(over, done)
	else:
		done.call("Only the host of an editor can invite.", false)


## Host: this peer has to go and cannot come back with the invitation it had.
func put_out(peer_id: int) -> void:
	if not is_host() or not multiplayer.get_peers().has(peer_id):
		return
	transport.bar(multiplayer.multiplayer_peer, peer_id)
	_turn_away(peer_id, "put out")
	if room == EDITOR:
		key = new_key()
		key_changed.emit()


## A match is about to be loaded. On the host a new match begins with nobody
## in it but the host.
func begin_match() -> void:
	end_match()
	_phase = Phase.LOADING
	if is_host():
		_match_no += 1
		_ready_peers = [HOST_ID]


## The match is loaded. The host now welcomes everyone who is connected into
## it; a client tells the host, which then replays every set.
func mark_ready() -> void:
	_phase = Phase.PLAYING
	if is_host():
		for peer_id in multiplayer.get_peers():
			if not _knocking.has(peer_id) and not _going.has(peer_id):
				_welcome(peer_id)
		return
	_rx_event.rpc_id(HOST_ID, _match_no, String(EV_READY), null)
	for waiting: Array in _unsent:
		_rx_event.rpc_id(HOST_ID, _match_no, String(waiting[0]), waiting[1])
	_unsent.clear()


## The match ends: forget everything modules registered.
func end_match() -> void:
	_phase = Phase.CLOSED
	_unsent.clear()
	_events.clear()
	_host_tells.clear()
	_down.clear()
	_up.clear()
	_sets.clear()
	_joined.clear()
	_left.clear()


## True for the host and also when playing offline.
func is_host() -> bool:
	return multiplayer.is_server()


func is_networked() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return false
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func local_id() -> int:
	return multiplayer.get_unique_id()


## Host: every peer that has finished loading, the host included.
func ready_peers() -> Array[int]:
	return _ready_peers.duplicate()


## Physics ticks counted locally.
func tick() -> int:
	return _tick


## The host's tick as best this peer knows it. Use it to place remote state in time.
func host_tick() -> float:
	if is_host():
		return float(_tick)
	return float(_tick) + _offset


# --- events ----------------------------------------------------------------

## For what a peer asks of the host, and for what may come from either side.
func on_event(event_name: StringName, handler: Callable) -> void:
	_events[event_name] = handler
	_host_tells.erase(event_name)


## For what only the host tells: a broadcast, an answer to one peer. Every
## peer hears it from the host, the host itself too; the host does not hear it
## from a client, so no client can speak for the host.
func on_host_event(event_name: StringName, handler: Callable) -> void:
	_events[event_name] = handler
	_host_tells[event_name] = true


## Host: `handler(peer_id)` for everyone who has loaded this match from now on, right
## after they got the state of every set: tell them what else there is to know.
func on_joined(handler: Callable) -> void:
	_joined.append(handler)


## Host: `handler(peer_id)` for everyone in this match who leaves it.
func on_left(handler: Callable) -> void:
	_left.append(handler)


func off_event(event_name: StringName) -> void:
	_events.erase(event_name)
	_host_tells.erase(event_name)


## Any peer: ask the host. On the host this is delivered at once. What a
## client asks while it is still loading goes out when it is ready.
func send_to_host(event_name: StringName, data: Variant = null) -> void:
	if _phase == Phase.CLOSED:
		return
	if is_host():
		_dispatch(event_name, local_id(), data)
	elif _phase == Phase.LOADING:
		_unsent.append([event_name, data])
	else:
		_rx_event.rpc_id(HOST_ID, _match_no, String(event_name), data)


## Host: tell one peer.
func send_to(peer_id: int, event_name: StringName, data: Variant = null) -> void:
	if not is_host():
		push_error("[net] send_to is host-only")
		return
	if _phase == Phase.CLOSED:
		return
	if peer_id == local_id():
		_dispatch(event_name, HOST_ID, data)
	else:
		_rx_event.rpc_id(peer_id, _match_no, String(event_name), data)


## Host: tell every loaded peer, and by default the host itself.
func broadcast(event_name: StringName, data: Variant = null, include_local: bool = true) -> void:
	if not is_host():
		push_error("[net] broadcast is host-only")
		return
	if _phase == Phase.CLOSED:
		return
	for peer_id in _ready_peers:
		if peer_id != local_id():
			_rx_event.rpc_id(peer_id, _match_no, String(event_name), data)
	if include_local:
		_dispatch(event_name, HOST_ID, data)


# --- streams ---------------------------------------------------------------

## Host to clients. `encode() -> PackedByteArray` (or an Array of them, one per
## packet) runs on the host; `decode(bytes, host_tick)` runs on each client.
func stream_down(stream_name: StringName, hz: float, encode: Callable, decode: Callable) -> void:
	_down[stream_name] = {
		"encode": encode, "decode": decode,
		"interval": 1.0 / maxf(hz, 1.0), "accum": 0.0, "last_tick": -1,
	}


## Client to host. `encode() -> PackedByteArray` runs on each client;
## `decode(peer_id, bytes, client_tick)` runs on the host.
func stream_up(stream_name: StringName, hz: float, encode: Callable, decode: Callable) -> void:
	_up[stream_name] = {
		"encode": encode, "decode": decode,
		"interval": 1.0 / maxf(hz, 1.0), "accum": 0.0, "last": {},
	}


# --- sets ------------------------------------------------------------------

## A host-owned collection that exists on every peer. `on_spawn(id, data)` and
## `on_despawn(id)` run on every peer. `refresh(id, data) -> Dictionary` lets
## the host send current state, not spawn-time state, to a late joiner.
func create_set(set_name: StringName, on_spawn: Callable, on_despawn: Callable, refresh: Callable = Callable()) -> ReplicatedSet:
	var created := ReplicatedSet.new(self, set_name, on_spawn, on_despawn, refresh)
	_sets[set_name] = created
	return created


func debug_text() -> String:
	if not is_networked():
		return "net: offline, tick %d" % _tick
	if is_host():
		return "net: host, %d peer(s), tick %d" % [_ready_peers.size(), _tick]
	return "net: client %d, host tick %d" % [local_id(), int(host_tick())]


# --- internals -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_tick += 1
	if _joining:
		# ENet keeps trying for half a minute; nobody waits that long.
		_join_elapsed += delta
		if _join_elapsed > transport.join_timeout_seconds:
			_end_session("no answer from the host")
		return
	if is_host():
		_mind_the_door(delta)
	if not is_networked() or _phase != Phase.PLAYING:
		return
	if is_host():
		var targets: Array[int] = []
		for peer_id in _ready_peers:
			if peer_id != HOST_ID:
				targets.append(peer_id)
		if targets.is_empty():
			return
		for stream_name: StringName in _down:
			_pump(_down[stream_name], stream_name, delta, targets)
	else:
		var host_only: Array[int] = [HOST_ID]
		for stream_name: StringName in _up:
			_pump(_up[stream_name], stream_name, delta, host_only)


func _pump(stream: Dictionary, stream_name: StringName, delta: float, targets: Array[int]) -> void:
	stream["accum"] += delta
	if stream["accum"] < stream["interval"]:
		return
	stream["accum"] = fmod(stream["accum"], stream["interval"])
	var encode: Callable = stream["encode"]
	var out: Variant = encode.call()
	var packets: Array = out if out is Array else [out]
	for packet: PackedByteArray in packets:
		if packet.is_empty():
			continue
		for peer_id in targets:
			_rx_stream.rpc_id(peer_id, _match_no, String(stream_name), _tick, packet)


func _dispatch(event_name: StringName, sender: int, data: Variant) -> void:
	if event_name == EV_WELCOME:
		if not is_host():
			_joining = false
			var info: Dictionary = data
			if str(info.get("room", MATCH)) != room:
				_end_session.call_deferred("an editor" if room == MATCH else "a match")
				return
			_offset = float(info.get("tick", 0)) - float(_tick)
			_have_offset = true
			welcomed.emit(info)
		return
	if event_name == EV_READY:
		if is_host() and not _ready_peers.has(sender):
			_ready_peers.append(sender)
			for set_name: StringName in _sets:
				var replicated: ReplicatedSet = _sets[set_name]
				replicated.replay_to(sender)
			for handler in _joined:
				handler.call(sender)
			peer_joined.emit(sender)
		return
	var handler: Callable = _events.get(event_name, Callable())
	if handler.is_valid():
		handler.call(sender, data)
	else:
		push_warning("[net] no handler for event '%s'" % event_name)


func _observe_host_tick(host_tick_seen: int) -> void:
	var sample := float(host_tick_seen - _tick)
	if not _have_offset or absf(sample - _offset) > 30.0:
		_offset = sample
		_have_offset = true
	else:
		_offset = lerpf(_offset, sample, 0.05)


@rpc("any_peer", "call_remote", "reliable", 0)
func _rx_event(match_no: int, event_name: String, data: Variant) -> void:
	var sender := multiplayer.get_remote_sender_id()
	var named := StringName(event_name)
	if is_host():
		if _going.has(sender):
			return
		if named == EV_KNOCK:
			_on_knock(sender, data)
			return
		if _knocking.has(sender):
			return  # not a word before it has shown the key
		if match_no != _match_no or not (named == EV_READY or _ready_peers.has(sender)):
			return
		if _host_tells.has(named):
			return  # a client that speaks for the host is not heard
	elif sender != HOST_ID:
		return
	elif named == EV_OUT:
		_end_session.call_deferred(str(data))
		return
	elif named == EV_WELCOME:
		if match_no <= _match_no:
			return
		_match_no = match_no
	elif match_no != _match_no:
		return
	if _phase == Phase.CLOSED and named != EV_WELCOME:
		return  # sent before its sender heard that this match is over
	_dispatch(named, sender, data)


@rpc("any_peer", "call_remote", "unreliable", 1)
func _rx_stream(match_no: int, stream_name: String, sent_tick: int, bytes: PackedByteArray) -> void:
	var sender := multiplayer.get_remote_sender_id()
	var named := StringName(stream_name)
	if match_no != _match_no:
		return
	if is_host():
		if not _ready_peers.has(sender) or not _up.has(named):
			return
		var up: Dictionary = _up[named]
		var last: Dictionary = up["last"]
		if sent_tick < int(last.get(sender, -1)):
			return
		last[sender] = sent_tick
		var decode_up: Callable = up["decode"]
		decode_up.call(sender, bytes, sent_tick)
	elif sender == HOST_ID:
		_observe_host_tick(sent_tick)
		if not _down.has(named):
			return
		var down: Dictionary = _down[named]
		if sent_tick < int(down["last_tick"]):
			return
		down["last_tick"] = sent_tick
		var decode_down: Callable = down["decode"]
		decode_down.call(bytes, sent_tick)


func _on_peer_connected(peer_id: int) -> void:
	if not transport.admits(multiplayer.multiplayer_peer, peer_id):
		print("[net] turned away peer %d" % peer_id)
		multiplayer.multiplayer_peer.disconnect_peer(peer_id)
		return
	transport.connected(multiplayer.multiplayer_peer, peer_id)
	if not is_host():
		if peer_id == HOST_ID:
			_rx_event.rpc_id(HOST_ID, 0, String(EV_KNOCK), [room, key])
		return
	if room == EDITOR:
		_knocking[peer_id] = 0.0
		return
	# Between two matches there is nothing to be welcomed into yet;
	# mark_ready() then does it.
	if _phase == Phase.PLAYING:
		_welcome(peer_id)


## Host: what a peer came for, and with which key.
func _on_knock(sender: int, said: Variant) -> void:
	var good: bool = said is Array and said.size() == 2 and said[0] is String and said[1] is String
	if not good or said[0] != room:
		_turn_away(sender, "an editor" if room == EDITOR else "a match")
	elif _knocking.has(sender):
		if key == "" or said[1] != key:
			_turn_away(sender, "no invitation")
			return
		_knocking.erase(sender)
		if _phase == Phase.PLAYING:
			_welcome(sender)


## Host: nothing goes to this peer any more but why, and nothing of it is heard.
func _turn_away(peer_id: int, reason: String) -> void:
	print("[net] turned away peer %d: %s" % [peer_id, reason])
	_knocking.erase(peer_id)
	_going[peer_id] = OUT_SECONDS
	_forget_peer(peer_id)
	_rx_event.rpc_id(peer_id, _match_no, String(EV_OUT), reason)


func _mind_the_door(delta: float) -> void:
	for peer_id: int in _knocking.keys():
		_knocking[peer_id] += delta
		if _knocking[peer_id] > KNOCK_SECONDS:
			_turn_away(peer_id, "no invitation")
	for peer_id: int in _going.keys():
		if _going[peer_id] <= 0.0:
			continue     # it was told to go: until it has, nobody hears it
		_going[peer_id] -= delta
		if _going[peer_id] <= 0.0:
			multiplayer.multiplayer_peer.disconnect_peer(peer_id)


func _welcome(peer_id: int) -> void:
	var info := welcome_info.duplicate()
	info["room"] = room
	info["tick"] = _tick
	_rx_event.rpc_id(peer_id, _match_no, String(EV_WELCOME), info)


func _on_peer_disconnected(peer_id: int) -> void:
	_knocking.erase(peer_id)
	_going.erase(peer_id)
	_forget_peer(peer_id)


func _forget_peer(peer_id: int) -> void:
	if is_host() and _ready_peers.has(peer_id):
		_ready_peers.erase(peer_id)
		for handler in _left:
			handler.call(peer_id)
		peer_left.emit(peer_id)


func _on_connection_failed() -> void:
	if _joining:
		_end_session.call_deferred("connection failed")


func _on_server_disconnected() -> void:
	_end_session.call_deferred("host left")


func _end_session(reason: String) -> void:
	leave()
	session_ended.emit(reason)
