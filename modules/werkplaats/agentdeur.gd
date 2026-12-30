extends RefCounted
## The door for agents on this computer. It listens on 127.0.0.1 only, on a port that
## is free, and lets in who knows the key. Port and key stand in `.werkplaats/deur.json`
## beside the document, which only this user can read. tools/werkplaats_mcp.slarp reads
## it, and passes on what an agent asks.
##
## One line of JSON each way: {"key": ..., "who": ..., "request": "..."} and the answer.
## `request` is the text of a request as in docs/werkplaats.md: it goes on as it came, so
## that 12 stays 12 and does not become 12.0. The door answers {"do": "hello"} itself.
##
## It lives as long as the session (`ctx.session` holds it), so an agent that asks something
## while everybody is on the way to a match waits, instead of finding nobody at home.

const LONGEST := 4 * 1024 * 1024
const PLACE := ".werkplaats"
## A guest that has not said the key by then is no guest.
const KNOCK_MS := 5000

## Somebody came in or left.
signal guests_changed

## Who does what is asked: ask(request, who, done). The module that lives now sets it. As long as
## there is none, what the guests say waits.
var ask := Callable()
## Who waits for a note: [until in ms, done]. Here, as it goes on during a journey.
var waiting: Array = []

var _server := TCPServer.new()
var _key := ""
var _file := ""
var _guests: Array[Guest] = []


class Guest:
	var peer: StreamPeerTCP
	var read := PackedByteArray()
	var unsent := PackedByteArray()
	var came := Time.get_ticks_msec()
	var who := ""     # "" until the key was right


## `document` is the same as long as ids and revisions go on.
func open(folder: String, document: String) -> void:
	if _server.listen(0, "127.0.0.1") != OK:
		push_warning("[werkplaats] agents cannot come in: no port is free")
		return
	_key = Crypto.new().generate_random_bytes(24).hex_encode()
	var whole := ProjectSettings.globalize_path(folder).simplify_path()
	if whole.is_relative_path():
		whole = DirAccess.open(".").get_current_dir().path_join(whole).simplify_path()
	var beside := whole.get_base_dir().path_join(PLACE)
	DirAccess.make_dir_recursive_absolute(beside)
	_file = beside.path_join("deur.json")
	# Beside it first: nobody reads half of it, and nobody else ever reads the key.
	var new := "%s.%d" % [_file, OS.get_process_id()]
	var out := FileAccess.open(new, FileAccess.WRITE)
	if out == null:
		push_warning("[werkplaats] agents cannot come in: %s cannot be written" % _file)
		_file = ""
		_server.stop()
		return
	FileAccess.set_unix_permissions(new, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	out.store_string(JSON.stringify({"port": _server.get_local_port(), "key": _key, "folder": whole,
			"pid": OS.get_process_id(), "document": document}))
	out.close()
	DirAccess.rename_absolute(new, _file)


## The session is over and lets go of this. A script cannot call its own functions here; the
## connections close by themselves. Another game that opened the same folder since has its
## own key in the file.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _file != "" and FileAccess.get_file_as_string(_file).contains(_key):
		DirAccess.remove_absolute(_file)


## Nobody comes in any more, and who was in has to go.
func shut() -> void:
	_server.stop()
	for guest in _guests:
		guest.peer.disconnect_from_host()
	_guests.clear()
	waiting.clear()
	if _file != "" and FileAccess.get_file_as_string(_file).contains(_key):
		DirAccess.remove_absolute(_file)
	_file = ""


## The names of the agents that are in.
func names() -> Array[String]:
	var found: Array[String] = []
	for guest in _guests:
		if guest.who != "":
			found.append(guest.who)
	return found


## Every frame.
func serve() -> void:
	while _server.is_connection_available():
		var guest := Guest.new()
		guest.peer = _server.take_connection()
		guest.peer.set_no_delay(true)
		_guests.append(guest)
	for i in range(_guests.size() - 1, -1, -1):
		var guest := _guests[i]
		if not _hear(guest):
			guest.peer.disconnect_from_host()
			_guests.remove_at(i)
			if guest.who != "":
				guests_changed.emit()


## False when this guest has to go.
func _hear(guest: Guest) -> bool:
	guest.peer.poll()
	if guest.peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	_send(guest)
	if not ask.is_valid():
		return true   # everybody is on the way: what this guest says waits until somebody hears it
	var waits := guest.peer.get_available_bytes()
	if waits > 0:
		guest.read.append_array(guest.peer.get_data(waits)[1])
	if guest.read.size() > LONGEST:
		return false
	var end := guest.read.find(10)
	while end >= 0:
		var line := guest.read.slice(0, end).get_string_from_utf8()
		guest.read = guest.read.slice(end + 1)
		if not _pass_on(guest, line):
			return false
		end = guest.read.find(10)
	return guest.who != "" or Time.get_ticks_msec() - guest.came <= KNOCK_MS


## What does not go at once goes with the next frames: a picture is large, and the game
## never waits for who reads it.
func _send(guest: Guest) -> void:
	if guest.unsent.is_empty():
		return
	var went: Array = guest.peer.put_partial_data(guest.unsent)
	if went[0] == OK and went[1] > 0:
		guest.unsent = guest.unsent.slice(went[1])


func _answer(answer: String, guest: Guest) -> void:
	guest.unsent.append_array((answer + "\n").to_utf8_buffer())
	guest.peer.poll()
	if guest.peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		_send(guest)


func _pass_on(guest: Guest, line: String) -> bool:
	var said: Variant = JSON.parse_string(line)
	if not (said is Dictionary) or str(said.get("key", "")) != _key or not (said.get("request") is String):
		return false
	if guest.who == "":
		guest.who = str(said.get("who", "")).strip_escapes().strip_edges().left(40)
		if guest.who == "":
			guest.who = "agent"
		guests_changed.emit()
	var done := _answer.bind(guest)
	if said["request"] == "{\"do\":\"hello\"}":
		done.call("{\"ok\":true}")
	else:
		ask.call(said["request"], guest.who, done)
	return true
