extends "res://core/module.gd"
## The person who has the editor open, and the friend who gets in: tests/ingang_net.slarp.
## The host began offline, as the start menu does it, and starts the others itself, each
## with an invitation as a person gives it. --ingang=waard or gast, --place=DIR for the logs.

const HILL := "thuis/erf:place/Land/West"
const LOCAL := "127.0.0.1"

var _workshop: Object
var _role := ""
var _place := ""
var _failed := 0


func _module_setup() -> void:
	_role = str(ctx.args.get("ingang", ""))
	_place = str(ctx.args.get("place", ""))


func _module_start() -> void:
	_workshop = ctx.service(&"workshop")
	if _role == "waard":
		_host()
	else:
		_guest()


func _host() -> void:
	await _until(func() -> bool: return _workshop.is_open(), "the editor is open")
	var boot := get_node("/root/Boot")
	_check("the host can invite", _workshop.can_invite())
	_check("alone, nobody can knock", not ctx.net.is_networked())
	var told: Array = []
	_workshop.invite(func(words: String, good: bool) -> void: told.append_array([words, good]), "network")
	_check("the invitation: %s" % [told], told.size() == 2 and told[1])
	var invitation: String = boot.invitation()
	_check("it says that it is the editor", invitation.begins_with("editor:") and invitation.contains("@"))
	var key := invitation.trim_prefix("editor:").get_slice("@", 0)
	var port := invitation.get_slice(":", invitation.get_slice_count(":") - 1)
	_check("the key cannot be guessed", key.length() == 24)

	var friend := _start("vriend", "editor:%s@%s:%s" % [key, LOCAL, port], ["--naam=vriend"])
	await _until(func() -> bool: return _peer_of("vriend") != 0, "a friend with the invitation comes in")
	await _until(func() -> bool: return _reads("height") == 3.5, "and works along")
	await _refused("speler", "%s:%s" % [LOCAL, port], "session ended: an editor")
	await _refused("zonder", "editor:@%s:%s" % [LOCAL, port], "session ended: no invitation")
	await _refused("mis", "editor:0123456789@%s:%s" % [LOCAL, port], "session ended: no invitation")
	_check("the friend is still there, and nobody else", _workshop.people().filter(func(one: Dictionary) -> bool: return one["peer"] != 0).size() == 2)

	_workshop.put_out(_peer_of("vriend"))
	await _until(func() -> bool: return not OS.is_process_running(friend), "the friend is put out")
	_check("and hears why", _log("vriend").contains("session ended: put out"))
	_check("no path out of the document came to the disk", not FileAccess.file_exists(_place.path_join("buiten.slarp")) and _log("vriend").contains("INGANG gast PASS"))
	# It ran with the folder of the game itself as its own.
	_check("and nothing of this document is in its own folder", not FileAccess.file_exists("res://wereld/thuis/erf.slarp"))
	await _refused("oud", "editor:%s@%s:%s" % [key, LOCAL, port], "session ended: no invitation")
	_check("another invitation is another", boot.invitation() != invitation)

	# The other way round: a match, and somebody who was invited for an editor.
	var there := str(int(port) + 20)
	var match_host := _run("wedstrijd", ["--host", "--port=" + there, "--ruleset=res://tests/toetsbank.tscn"])
	await _until(func() -> bool: return _log("wedstrijd").contains("hosting on port"), "somebody else hosts a match")
	await _refused("bouwer", "editor:%s@%s:%s" % [key, LOCAL, there], "session ended: a match")
	OS.kill(match_host)

	# And out by Esc, twice, with what was changed a moment ago.
	var second: String = (boot.invitation() as String).trim_prefix("editor:").get_slice("@", 0)
	friend = _start("tweede", "editor:%s@%s:%s" % [second, LOCAL, port], ["--naam=tweede"])
	await _until(func() -> bool: return _peer_of("tweede") != 0, "somebody comes in with the new one")
	_ask({"do": "change", "ops": [{"op": "set", "at": HILL, "key": "radius", "value": 15.5}]})
	# The panels may still say that this small document has no file to begin with: Esc is
	# for that first.
	var asks := func() -> bool: return _workshop._note.text.contains("Esc again")
	for i in 2:
		if not asks.call():
			_escape()
			for frame in 5:
				await get_tree().process_frame
	_check("one Esc only says so", asks.call())
	print("INGANG %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	if _failed > 0:
		get_tree().quit(1)
		return
	# With no window there is no menu: the game ends with 0 when it gets there.
	_escape()


func _guest() -> void:
	await _until(func() -> bool: return _workshop.is_open(), "the document came")
	_check("a guest cannot invite", not _workshop.can_invite())
	for path: String in ["../buiten", "/tmp/buiten", "a/../../buiten", "C:/buiten", "..\\buiten"]:
		var answer := await _ask({"do": "change", "ops": [{"op": "file", "path": path, "text": "(prefab buiten)"}]})
		_check("no file at %s: %s" % [path, answer.get("why")], not answer.get("ok"))
	_check("the guest changes a hill", (await _ask({"do": "change", "ops": [{"op": "set", "at": HILL, "key": "height", "value": 3.5}]})).get("ok"))
	print("INGANG gast %s" % ("PASS" if _failed == 0 else "FAIL"))


## Who comes with this has to go, with that in its log, and never sees the document.
func _refused(who: String, target: String, words: String) -> void:
	var came: Array = _workshop.people()
	var pid := _start(who, target, ["--naam=" + who])
	await _until(func() -> bool: return not OS.is_process_running(pid), "%s knocks and has to go" % who)
	_check("  because: %s" % words, _log(who).contains(words))
	_check("  and never was in it", not _log(who).contains("started as client") and _workshop.people() == came)


func _start(who: String, target: String, more: Array) -> int:
	return _run(who, ["--join=" + target, "--with=persoon:res://tests/ingang_module.gd", "--ingang=gast"] + more)


func _run(who: String, game: Array) -> int:
	return OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", _place.path_join(who + ".log"), "--", "--quit-after=60"] + game)


func _log(who: String) -> String:
	return FileAccess.get_file_as_string(_place.path_join(who + ".log"))


func _peer_of(who: String) -> int:
	for one: Dictionary in _workshop.people():
		if one["name"] == who:
			return one["peer"]
	return 0


func _escape() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = pressed
		Input.parse_input_event(key)


func _reads(key: String) -> Variant:
	var got: Array = [{}]
	_workshop.ask(JSON.stringify({"do": "look", "at": HILL}), func(answer: String) -> void: got[0] = JSON.parse_string(answer))
	return got[0].get("thing", {}).get("keys", {}).get(key)


func _ask(request: Dictionary) -> Dictionary:
	var got: Array = []
	_workshop.ask(JSON.stringify(request), func(answer: String) -> void: got.append(JSON.parse_string(answer)))
	while got.is_empty():
		await get_tree().process_frame
	return got[0]


func _until(what: Callable, label: String) -> void:
	var until := Time.get_ticks_msec() + 40000
	while not what.call() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_check(label, what.call())


func _check(what: String, good: Variant) -> void:
	print("[ingang] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed += 1
