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
## Each tick of the host, every client that is due runs one whole frame, in
## roster order, and then the host runs its own. The turns are passed over
## TCP on the session's port number.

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

var _turn := PackedByteArray([1])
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
	return _host_gave_turn()


func _physics_process(_delta: float) -> void:
	if _host_stream != null:
		if _host_stream.put_data(_turn) != OK or not _host_gave_turn():
			_play_on_without_host()
		return
	for peer in _roster:
		if peer.state == State.WAITING and _is_due(peer):
			peer.state = State.PLAYING
		if peer.state == State.PLAYING and not _client_took_turn(peer.stream):
			peer.state = State.GONE
	_tick += 1


func _is_due(peer: RosterEntry) -> bool:
	if peer.start_after == "":
		return _tick >= peer.start_tick
	for other in _roster:
		if other.name == peer.start_after:
			return other.state == State.GONE
	return false


func _client_took_turn(stream: StreamPeerTCP) -> bool:
	var still_connected: bool = stream.put_data(_turn) == OK and stream.get_data(1)[0] == OK
	return still_connected


func _host_gave_turn() -> bool:
	var still_connected: bool = _host_stream.get_data(1)[0] == OK
	return still_connected


func _play_on_without_host() -> void:
	_host_stream = null
