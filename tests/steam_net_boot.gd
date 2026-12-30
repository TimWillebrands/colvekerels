extends SceneTree
## One peer of tests/steam_net.slarp. Everything of the game is real except Steam
## itself: its answers, and its connections, which are ENet over loopback.

const Boot = preload("res://core/boot.gd")
const Args = preload("res://core/args.gd")
const Lockstep = preload("res://core/net/lockstep.gd")
const Fake = preload("res://tests/steam_nep.gd")
const LOBBY := 109775240000000001
const FRIEND := 76561190000000002
const STRANGER := 76561190000000003

class Loopback extends "res://core/net/steam_transport.gd":
	var port := 0
	var guest := 0
	var turns: Lockstep

	func host(_port: int, most: int) -> MultiplayerPeer:
		var peer := ENetMultiplayerPeer.new()
		return peer if peer.create_server(port, most) == OK else null

	func join(address: String, _port: int) -> MultiplayerPeer:
		var peer := ENetMultiplayerPeer.new()
		return turns.hold(peer) if address.to_int() == Fake.ME and peer.create_client("127.0.0.1", port) == OK else null

	func _steam_id_of(_session: MultiplayerPeer, _peer_id: int) -> int:
		return guest


var _boot: Boot
var _steam := Fake.new()
var _role := ""
var _way: Loopback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := Args.parse(OS.get_cmdline_user_args())
	_role = args["rol"]
	# In turns from the first frame on, so that nobody waits for the wall clock.
	var turns := Lockstep.new()
	root.add_child(turns)
	if not (turns.host(int(args["port"]), "vriend,vreemde") if _role == "waard" else turns.join("127.0.0.1", int(args["port"]), _role)):
		_verdict(false, "the peers found each other")
		quit(1)
		return
	_boot = Boot.new()
	root.add_child(_boot)
	_boot._room.steam = _steam
	_way = Loopback.new(_boot._room)
	_way.port = int(args["port"])
	_way.turns = turns
	_boot.steam_way = func(_room: Node) -> RefCounted: return _way
	match _role:
		"waard": await _host()
		"vriend": await _guest(0.0)
		"vreemde": await _guest(6.0)


func _host() -> void:
	_boot._open_room()
	# The friend comes first, the stranger once the friend plays.
	_way.guest = FRIEND
	_steam.friends = [FRIEND]
	_steam.lobby_created.emit(1, LOBBY)
	var joined: Array[int] = []
	_boot.net.peer_joined.connect(func(id: int) -> void:
		joined.append(id)
		_way.guest = STRANGER)
	_verdict(_boot._match != null, "the host plays through Steam")
	await create_timer(22.0).timeout
	_verdict(joined.size() == 1, "one guest got in: %d" % joined.size())
	_end(joined.size() == 1)


func _guest(wait: float) -> void:
	await create_timer(4.0 + wait).timeout
	_steam.data["colvekerels_waard"] = str(Fake.ME)
	var ended: Array[String] = []
	_boot.net.session_ended.connect(func(reason: String) -> void: ended.append(reason))
	if _role == "vreemde":
		# Boot would quit a headless peer whose session ends.
		_boot.net.session_ended.disconnect(_boot._on_session_ended)
	_boot._join(str(LOBBY))
	_steam.lobby_joined.emit(LOBBY, 0, false, 1)
	await create_timer(5.0).timeout
	var plays: bool = _boot._match != null and not _boot.net.is_host()
	if _role == "vriend":
		_verdict(plays, "the friend plays along")
		_end(plays)
	else:
		_verdict(not plays, "the stranger does not play")
		_verdict(ended == ["host left"], "the stranger is sent away: %s" % [ended])
		_end(not plays and ended == ["host left"])


func _verdict(good: bool, what: String) -> void:
	print("[steam_net] %s %s" % ["ok  " if good else "FAIL", what])


func _end(good: bool) -> void:
	_boot._leave_session()
	quit(0 if good else 1)
