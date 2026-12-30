extends SceneTree
## Who gets into which session, at the host itself: core/net/net.gd against peers that say
## something else than they should, or nothing. Two Nets in one process, over loopback.
## tests/ingang_net.slarp does the same with the whole game.

const Net = preload("res://core/net/net.gd")
const KEY := "geheim"
const ASK := &"toets:vraag"

var _failed := 0
var _port := 0
var _asked: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var editor := await _host(Net.EDITOR)
	await _knock("with the key you come in", editor, Net.EDITOR, KEY, true, "")
	await _knock("invited for a match", editor, Net.MATCH, "", false, "an editor")
	await _knock("invited for a match, with the key", editor, Net.MATCH, KEY, false, "an editor")
	await _knock("with another key", editor, Net.EDITOR, "anders", false, "no invitation")
	await _knock("without a key", editor, Net.EDITOR, "", false, "no invitation")
	await _silent(editor)
	await _put_out(editor)
	_close(editor)
	var match_host := await _host(Net.MATCH)
	await _knock("a match is a match", match_host, Net.MATCH, "", true, "")
	await _knock("invited for an editor", match_host, Net.EDITOR, KEY, false, "a match")
	_close(match_host)
	print("[ingang] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(mini(_failed, 1))


func _host(room: String) -> Net:
	var net := _net("waard")
	net.room = room
	net.key = KEY if room == Net.EDITOR else ""
	_port = 26000 + OS.get_process_id() % 6000
	while not net.host_session(_port):
		_port += 1
	net.welcome_info = {"what": "secret"}
	net.begin_match()
	net.on_event(ASK, func(from: int, _data: Variant) -> void: _asked.append(from))
	net.mark_ready()
	await process_frame
	return net


## Goes in, and asks something at once and once more when it is told to go.
func _knock(what: String, host: Net, room: String, key: String, comes_in: bool, reason: String) -> void:
	var said := {"reason": "", "welcome": false}
	var guest := _guest(room, key, said)
	_asked.clear()
	for i in 90:
		if guest.is_networked() and said["reason"] == "":
			guest._rx_event.rpc_id(1, host._match_no, String(Net.EV_READY), null)
			guest._rx_event.rpc_id(1, host._match_no, String(ASK), "please")
		await physics_frame
		if said["reason"] != "" or i > 40 and comes_in:
			break
	var inside := host.ready_peers().size() == 2
	_check("%s: %s, %s" % [what, "in" if inside else "out", said], inside == comes_in and said["reason"] == reason)
	if not comes_in:
		_check("  and what it asks is not heard", _asked.is_empty())
	_check("  and it is told %s" % ("all" if comes_in else "nothing"), said["welcome"] == comes_in)
	_close(guest)
	await _wait(20)


## One that never says what it came for.
func _silent(host: Net) -> void:
	var peer := ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", _port)
	var told := 0
	for i in 420:
		peer.poll()
		while peer.get_available_packet_count() > 0:
			peer.get_packet()
			told += 1
		await physics_frame
		if i > 60 and peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			break
	await _wait(10)
	_check("who says nothing has to go", host.ready_peers().size() == 1 and host.multiplayer.get_peers().is_empty())
	peer.close()


func _put_out(host: Net) -> void:
	var said := {"reason": "", "welcome": false}
	var guest := _guest(Net.EDITOR, KEY, said)
	await _wait(30)
	guest.begin_match()
	guest.mark_ready()
	await _wait(10)
	_check("a guest works along", host.ready_peers().size() == 2)
	host.put_out(guest.local_id())
	_asked.clear()
	guest.send_to_host(ASK)
	await _wait(60)
	_check("the host puts it out: %s" % said["reason"], said["reason"] == "put out" and host.ready_peers().size() == 1 and _asked.is_empty())
	_close(guest)
	await _knock("with the old invitation", host, Net.EDITOR, KEY, false, "no invitation")
	await _knock("with the new one", host, Net.EDITOR, host.key, true, "")


func _guest(room: String, key: String, said: Dictionary) -> Net:
	var guest := _net("gast")
	guest.room = room
	guest.key = key
	guest.welcomed.connect(func(_info: Dictionary) -> void: said["welcome"] = true)
	guest.session_ended.connect(func(why: String) -> void: said["reason"] = why)
	guest.join_session("127.0.0.1", _port)
	return guest


## Each has a multiplayer of its own, as in a process of its own.
func _net(named: String) -> Net:
	var home := Node.new()
	home.name = named
	root.add_child(home)
	set_multiplayer(SceneMultiplayer.new(), home.get_path())
	var net := Net.new()
	net.name = "Net"
	home.add_child(net)
	return net


func _close(net: Net) -> void:
	var home := net.get_parent()
	home.name = "weg"
	net.leave()
	set_multiplayer(null, home.get_path())
	home.free()


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _check(what: String, good: bool) -> void:
	print("[ingang] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed += 1
