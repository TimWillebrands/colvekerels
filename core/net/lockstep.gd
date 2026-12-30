extends Node
## Runs the peers of one session in turns, so that a session started with
## --fixed-fps plays the same every time: no peer gets ahead because its
## process happened to run faster. It is for tests; a real session runs on
## the wall clock and has no use for this.
##
##   host:    --lockstep=client@120,late@client   the roster: who joins, and when
##   client:  --lockstep=late                     its name on the roster
##
## A roster entry is NAME (plays from the first tick), NAME@TICK (from that
## tick of the host) or NAME@OTHER (from the tick OTHER leaves). Start every
## process at once: the host waits for the whole roster before its first
## tick, and a client that is not due yet waits before it connects.
##
## Only the network is played in turns; the peers compute their frames at the
## same time. Once a frame, where Godot would poll the network, every client
## that is due sends what it has, in roster order, and then reads what the
## host sent a frame ago. When all of them have read, the host does its own
## poll. So a peer hears the same packets in the same frame, in the same
## order, every run. The turns are passed over TCP on the session's port
## number.

enum State { WAITING, PLAYING, GONE }

class RosterEntry:
	var name := ""
	var start_tick := 0
	var start_after := ""
	var stream: StreamPeerTCP
	var state := State.WAITING

const CONNECT_SECONDS := 20.0
## EnetTransport has a range of ids for this many roster places.
const MOST_CLIENTS := 16

## Client: its place on the host's roster, from 0, once join() has returned.
var roster_place := -1

var _token := PackedByteArray([1])
## Client: the host waits until this peer has sent what it wants to send.
var _has_turn := false
var _tick := 0
var _roster: Array[RosterEntry] = []
var _server: TCPServer
var _host_stream: StreamPeerTCP


## Host: blocks until everyone on the roster has reported.
func host(port: int, roster: String) -> bool:
	for entry in roster.split(",", false):
		var parts := entry.split("@")
		var entry_made := RosterEntry.new()
		entry_made.name = parts[0]
		if parts.size() > 1 and parts[1].is_valid_int():
			entry_made.start_tick = int(parts[1])
		elif parts.size() > 1:
			entry_made.start_after = parts[1]
		_roster.append(entry_made)
	var fault := _roster_fault()
	if fault != "":
		push_error("[lockstep] %s" % fault)
		return false
	_server = TCPServer.new()
	if _server.listen(port, "127.0.0.1") != OK:
		return false
	var missing := _roster.size()
	var deadline := Time.get_ticks_msec() + int(CONNECT_SECONDS * 1000.0)
	while missing > 0:
		if Time.get_ticks_msec() > deadline:
			return false
		if not _server.is_connection_available():
			OS.delay_msec(1)
			continue
		var stream := _server.take_connection()
		stream.set_no_delay(true)
		var peer_name := stream.get_utf8_string()
		for place in _roster.size():
			var peer := _roster[place]
			if peer.name == peer_name and peer.stream == null:
				peer.stream = stream
				stream.put_u8(place)
				missing -= 1
	_play_in_turns()
	return true


func _roster_fault() -> String:
	if _roster.size() > MOST_CLIENTS:
		return "the roster has %d clients, and there are ids for %d" % [_roster.size(), MOST_CLIENTS]
	var names := _roster.map(func(entry: RosterEntry) -> String: return entry.name)
	for entry in _roster:
		if entry.start_after != "" and entry.start_after not in names:
			return "%s waits for %s, who is not on the roster" % [entry.name, entry.start_after]
	return ""


## Client: blocks until the host gives it its first turn.
func join(address: String, port: int, peer_name: String) -> bool:
	var deadline := Time.get_ticks_msec() + int(CONNECT_SECONDS * 1000.0)
	while true:
		_host_stream = StreamPeerTCP.new()
		if _host_stream.connect_to_host(address, port) == OK:
			while _host_stream.get_status() == StreamPeerTCP.STATUS_CONNECTING:
				_host_stream.poll()
				OS.delay_msec(1)
			if _host_stream.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				break
		if Time.get_ticks_msec() > deadline:
			_host_stream = null
			return false
		OS.delay_msec(10)
	_host_stream.set_no_delay(true)
	_host_stream.put_utf8_string(peer_name)
	roster_place = _host_stream.get_u8()
	_play_in_turns()
	_take_turn()
	return _has_turn


## Any peer: does `act`, which sends packets outside a poll, when it is this
## peer's turn to send. Closing a session is such an act. Not for a handler
## of net.gd: those run while this peer reads, and its turn is over then.
func in_turn(act: Callable) -> void:
	_take_turn()
	act.call()
	_pass_turn()
	_tell_host()


func _play_in_turns() -> void:
	# The first to hear of a frame, at the very place where Godot polls.
	get_tree().multiplayer_poll = false
	get_tree().process_frame.connect(_poll)


func _poll() -> void:
	if _server != null:
		_let_clients_poll()
	elif _host_stream != null:
		_take_turn()
		# ENet stops a poll at the packet that makes the connection, before it
		# answers that. The second poll answers, while it is still our turn.
		var session := multiplayer.multiplayer_peer
		for _poll_no in 2:
			if session.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
				session.poll()
		_pass_turn()
		# Reading may load a whole level. The others need not wait for that,
		# but the host may not send before it is done.
		multiplayer.poll()
		_tell_host()
		return
	multiplayer.poll()


func _let_clients_poll() -> void:
	var playing: Array[RosterEntry] = []
	for peer in _roster:
		if peer.state == State.WAITING and _is_due(peer):
			peer.state = State.PLAYING
		if peer.state != State.PLAYING:
			continue
		if peer.stream.put_data(_token) == OK and _heard_from(peer.stream):
			playing.append(peer)
		else:
			peer.state = State.GONE
	for peer in playing:
		if not _heard_from(peer.stream):
			peer.state = State.GONE
	_tick += 1


func _is_due(peer: RosterEntry) -> bool:
	if peer.start_after == "":
		return _tick >= peer.start_tick
	for other in _roster:
		if other.name == peer.start_after:
			return other.state == State.GONE
	return false


func _take_turn() -> void:
	if _host_stream != null and not _has_turn:
		_has_turn = _heard_from(_host_stream)
		if not _has_turn:
			_host_stream = null  # it has gone, and nobody takes turns any more


func _pass_turn() -> void:
	_has_turn = false
	_tell_host()


func _tell_host() -> void:
	if _host_stream != null and _host_stream.put_data(_token) != OK:
		_host_stream = null


func _heard_from(stream: StreamPeerTCP) -> bool:
	return stream.get_data(1)[0] == OK
