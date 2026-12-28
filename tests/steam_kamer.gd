extends SceneTree
## Checks core/net/steam_room.gd against a Steam that answers late, twice,
## with a refusal or not at all.

const Room = preload("res://core/net/steam_room.gd")
const Fake = preload("res://tests/steam_nep.gd")
const LOBBY := 109775240000000001
const OTHER := 109775240000000002
const FRIEND := 76561190000000002
const STRANGER := 76561190000000003

var _failed := 0
var _heard: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var steam := Fake.new()
	var room := _room(steam)
	steam.runs = false
	_check("no Steam: not started", not room.start())
	steam.runs = true
	_check("Steam came later: started", room.start())
	_check("the test app", steam.calls.has("init 480"))

	room.open(6)
	_check("asks a friends-only lobby for six", steam.calls.back() == "create 1 6")
	steam.lobby_created.emit(1, LOBBY)
	steam.lobby_joined.emit(LOBBY, 0, false, 1)
	_check("host: opened once, still in", _heard == ["opened"] and room.is_open())
	_check("the code leads back to it", Room.is_code(room.code()) and room.code().to_int() == LOBBY)
	_check("an address is no code", not Room.is_code("192.168.1.20") and not Room.is_code("kasteel"))
	steam.friends = [FRIEND]
	_check("a friend is welcome before Steam lists them", room.welcomes(FRIEND))
	_check("a stranger is not", not room.welcomes(STRANGER) and not room.welcomes(0))
	steam.members.append(STRANGER)
	_check("someone in the room is", room.welcomes(STRANGER))
	room.leave()
	_check("leaves the lobby", steam.calls.back() == "leave %d" % LOBBY)
	_check("a closed room lets nobody in", not room.welcomes(FRIEND))

	_heard.clear()
	room.open(6)
	room.leave()
	steam.lobby_created.emit(1, LOBBY)
	_check("called off: a late lobby is left", _heard.is_empty() and not room.is_open() and steam.calls.back() == "leave %d" % LOBBY)

	room.enter(OTHER)
	steam.lobby_joined.emit(OTHER, 0, false, 1)
	_check("guest: gets the host of the room", _heard == ["entered %d" % Fake.ME])
	_heard.clear()
	steam.join_requested.emit(OTHER, FRIEND)
	_check("an invite to where we are is nothing", _heard.is_empty())
	steam.join_requested.emit(LOBBY, FRIEND)
	_check("another invite is", _heard == ["invited %d" % LOBBY])

	_heard.clear()
	for refusal: Array in [[4, "room full"], [3, "no entry"], [2, "no entry"]]:
		room.enter(OTHER)
		steam.lobby_joined.emit(OTHER, 0, false, refusal[0])
	_check("refusals are told", _heard == ["room full", "no entry", "no entry"])

	_heard.clear()
	steam.data.clear()
	room.enter(OTHER)
	steam.lobby_joined.emit(OTHER, 0, false, 1)
	_check("somebody else's lobby is left", _heard == ["not our room"] and steam.calls.back() == "leave %d" % OTHER)

	_heard.clear()
	room.open(6)
	room._process(Room.ANSWER_SECONDS + 1.0)
	_check("silence ends in a word", _heard == ["no answer from steam"] and not room.is_open())

	room.free()
	steam.free()
	print("[steam_kamer] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(mini(_failed, 1))


func _room(steam: Object) -> Room:
	var room := Room.new()
	room.steam = steam
	room.opened.connect(func() -> void: _heard.append("opened"))
	room.entered.connect(func(id: int) -> void: _heard.append("entered %d" % id))
	room.failed.connect(func(reason: String) -> void: _heard.append(reason))
	room.invited.connect(func(id: int) -> void: _heard.append("invited %d" % id))
	root.add_child(room)
	return room


func _check(what: String, good: bool) -> void:
	print("[steam_kamer] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed += 1
