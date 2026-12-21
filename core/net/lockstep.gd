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

const TURN := [1]
const CONNECT_SECONDS := 20.0

var _tick := 0
var _roster: Array[Dictionary] = []  # host: name, at, after, stream, state
var _server: TCPServer
var _host: StreamPeerTCP  # client


## Host: blocks until everyone on the roster has reported.
func host(port: int, roster: String) -> bool:
	for entry in roster.split(",", false):
		var parts := entry.split("@")
		var when := parts[1] if parts.size() > 1 else "0"
		_roster.append({
			"name": parts[0], "stream": null, "state": State.WAITING,
			"at": int(when) if when.is_valid_int() else 0,
			"after": "" if when.is_valid_int() else when,
		})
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
		for peer in _roster:
			if peer["name"] == peer_name and peer["stream"] == null:
				peer["stream"] = stream
				missing -= 1
	return true


## Client: blocks until the host gives it its first turn.
func join(address: String, port: int, peer_name: String) -> bool:
	var deadline := Time.get_ticks_msec() + int(CONNECT_SECONDS * 1000.0)
	while true:
		_host = StreamPeerTCP.new()
		if _host.connect_to_host(address, port) == OK:
			while _host.get_status() == StreamPeerTCP.STATUS_CONNECTING:
				_host.poll()
				OS.delay_msec(1)
			if _host.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				break
		if Time.get_ticks_msec() > deadline:
			_host = null
			return false
		OS.delay_msec(10)
	_host.set_no_delay(true)
	_host.put_utf8_string(peer_name)
	return _await_turn()


func _physics_process(_delta: float) -> void:
	if _host != null:
		if _host.put_data(TURN) != OK or not _await_turn():
			_host = null  # the host left; play on alone
		return
	for peer in _roster:
		if peer["state"] == State.WAITING and _is_due(peer):
			peer["state"] = State.PLAYING
		if peer["state"] == State.PLAYING and not _give_turn(peer["stream"]):
			peer["state"] = State.GONE
	_tick += 1


func _is_due(peer: Dictionary) -> bool:
	if peer["after"] == "":
		return _tick >= int(peer["at"])
	for other in _roster:
		if other["name"] == peer["after"]:
			return other["state"] == State.GONE
	return false


## False when the client has left: its process ended, so its end closed.
func _give_turn(stream: StreamPeerTCP) -> bool:
	return stream.put_data(TURN) == OK and stream.get_data(1)[0] == OK


func _await_turn() -> bool:
	return _host.get_data(1)[0] == OK
