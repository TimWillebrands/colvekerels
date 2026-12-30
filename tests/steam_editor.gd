extends SceneTree
## The editor over Steam, with the stand-in of tests/steam_nep.gd: its lobby is private and
## says what it is, and an invitation for a match never leads into it, nor the other way
## round. core/boot.gd is the real one; only the connection to the host is never made.

const Boot = preload("res://core/boot.gd")
const Net = preload("res://core/net/net.gd")
const Room = preload("res://core/net/steam_room.gd")
const Fake = preload("res://tests/steam_nep.gd")
const LOBBY := 109775240000000001
const OTHER := 109775240000000002
const FRIEND := 76561190000000002

class NoWay extends "res://core/net/steam_transport.gd":
	func host(_port: int, most: int) -> MultiplayerPeer:
		var peer := ENetMultiplayerPeer.new()
		var port := 27000 + OS.get_process_id() % 6000
		while peer.create_server(port, most) != OK:
			port += 1
		return peer

	func join(_address: String, _port: int) -> MultiplayerPeer:
		var peer := ENetMultiplayerPeer.new()
		return peer if peer.create_client("127.0.0.1", 9) == OK else null


var _failed := 0
var _steam := Fake.new()
var _boot: Boot


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = Boot.new()
	_boot.name = "Boot"
	_boot.forced_args = {"solo": true, "ruleset": "werkplaats", "wereld": "res://tests/sessie_wereld", "wereld-vast": true, "geen-agenten": true}
	root.add_child(_boot)
	_boot._room.steam = _steam
	_boot.steam_way = func(room: Node) -> RefCounted: return NoWay.new(room)
	_boot.headless = false   # so that what goes wrong is told in the menu, and does not end the game
	await process_frame

	var told: Array = []
	_boot.net.invite("", func(words: String, good: bool) -> void: told.append_array([words, good]))
	_check("the lobby of an editor is private", _steam.calls.back() == "create 0 6")
	_steam.lobby_created.emit(1, LOBBY)
	_check("the host invites: %s" % [told], told.size() == 2 and told[1] and _steam.calls.back() == "invite %d" % LOBBY)
	_check("the lobby says that it is an editor, and whose", _steam.data[Room.SORT_KEY] == "editor" and _steam.data[Room.NAME_KEY] == "Kees")
	_check("and has the key", _boot.net.key != "" and _steam.data[Room.ENTRY_KEY] == _boot.net.key)
	_check("the invitation in words says it too", _boot.invitation() == "editor:%d" % LOBBY)
	_boot.net.key = "nieuw"
	_boot.net.key_changed.emit()
	_check("a new key goes to the lobby", _steam.data[Room.ENTRY_KEY] == "nieuw")
	var refused: Array = []
	_boot.net.invite("network", func(_words: String, good: bool) -> void: refused.append(good))
	_check("an editor on Steam does not open a port as well", refused == [false])
	_boot._leave_session()
	_check("it is closed with the session", _steam.calls.back() == "leave %d" % LOBBY)

	# Now as the friend; the lobby still says it is an editor.
	_steam.data[Room.HOST_KEY] = str(Fake.ME)
	_boot._show_menu("")
	_enter(str(LOBBY))
	_check("with the code of a match: %s" % _status(), _status() == Boot.REASONS["an editor"] and not _boot.net._joining)
	_enter("editor:%d" % LOBBY)
	_check("with the invitation you go, with the key", _boot.net._joining and _boot.net.room == Net.EDITOR and _boot.net.key == "nieuw")
	_boot._leave_session()
	_steam.join_requested.emit(OTHER, FRIEND)
	await process_frame
	_steam.lobby_joined.emit(OTHER, 0, false, 1)
	_check("an invitation that Steam brings asks first: %s" % _status(), _status().contains("editor van Kees") and not _boot.net._joining)
	_boot._join((_boot._menu.get_node("%Adres") as LineEdit).text)
	_check("and Meedoen takes it", _boot.net._joining and _boot.net.room == Net.EDITOR)
	_boot._leave_session()

	_steam.data.erase(Room.SORT_KEY)
	_enter("editor:%d" % LOBBY)
	_check("an invitation for an editor leads into no match: %s" % _status(), _status() == Boot.REASONS["a match"] and not _boot.net._joining)
	_enter(str(LOBBY))
	_check("the code of a match leads into the match", _boot.net._joining and _boot.net.room == Net.MATCH)
	_boot._leave_session()
	_boot.free()
	_steam.free()
	print("[steam_editor] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(mini(_failed, 1))


func _enter(target: String) -> void:
	_boot._join(target)
	_steam.lobby_joined.emit(LOBBY, 0, false, 1)


func _status() -> String:
	return (_boot._menu.get_node("%Status") as Label).text


func _check(what: String, good: bool) -> void:
	print("[steam_editor] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed += 1
