extends SceneTree
## An agent and a person in one document: this is the agent. It talks to the real
## tools/werkplaats_mcp.slarp over stdin and stdout, while the game comes and goes in a process
## of its own (tests/werkplaats_mcp_spel.gd is the person in it). Run by
## tests/werkplaats_mcp.slarp, which gives it a copy of wereld/ in --place.
##
## With --pictures=DIR the game has a window, and the pictures that the agent gets go there.

const Args = preload("res://core/args.gd")
const Agentdeur = preload("res://modules/werkplaats/agentdeur.gd")
const STROE := "veldtochten/wiron/stroe"
const LAND := STROE + ":place/Land"
const HILL := LAND + "/Westdonk"
const PATIENCE_MS := 60000

var _place := ""
var _pictures := ""
var _server: Dictionary
var _heard := ""
var _next := 1
var _game := -1
var _wrong := 0
var _photographed := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := Args.parse(OS.get_cmdline_user_args())
	_place = args["place"]
	_pictures = str(args.get("pictures", ""))
	await _wait_at_the_door()
	var tool := ProjectSettings.globalize_path("res://tools/werkplaats_mcp.slarp")
	_server = OS.execute_with_pipe(tool, [_place.path_join("wereld")], false)
	await _call_raw("initialize", {"protocolVersion": "2025-06-18", "clientInfo": {"name": "claude", "version": "1"}})

	# On the files.
	var seen := await _use("look", {"at": HILL})
	_check("without a game it works on the files", seen.get("where") == "files")
	_check("what needs the game says so", _why(await _use("see", {})).contains("needs the game"))
	var done := await _use("change", {"on": seen["rev"], "why": "on the files", "ops": [_to("height", 2.5)]})
	_check("a change on the files", done.get("ok") and _on_disk("height 2.5"))

	# The game starts between two calls.
	await _start_game()
	var stale := await _use("change", {"on": done["rev"], "ops": [_to("height", 9.0)]})
	_check("a revision of the files is worth nothing in the game: %s" % _why(stale), not stale.get("ok") and _why(stale).contains("look again") and not _on_disk("height 9"))
	seen = await _use("look", {"at": HILL})
	_check("then it is the game, with what was done before", seen.get("where") == "game" and seen["thing"]["keys"]["height"] == 2.5)
	done = await _use("change", {"on": seen["rev"], "why": "live", "ops": [_to("height", 3.25)]})
	_check("a change goes to the game, and to the disk", done.get("ok") and _on_disk("height 3.25"))
	var told: Dictionary = await _person({"do": "tell", "at": HILL, "rev": seen["rev"]})
	_check("the person has it at once: %s" % told.get("last"), told["thing"]["keys"]["height"] == 3.25 and told["last"]["who"] == "claude (Tim)" and told["last"]["why"] == "live")
	_check("and sees that an agent is there: %s" % [told["people"]], (told["people"] as Array).any(func(one: Dictionary) -> bool: return one["name"] == "claude" and one.get("agent", false)))
	var undone: Dictionary = await _person({"do": "undo", "set": done["set"]})
	seen = await _use("look", {"at": HILL})
	_check("the person takes it back", undone.get("ok") and seen["thing"]["keys"]["height"] == 2.5 and _on_disk("height 2.5"))
	var note := await _use("note", {"at": HILL, "text": "Is dit hoog genoeg?"})
	await _use("reply", {"note": note["note"], "state": "closed", "text": "Ja."})
	told = await _person({"do": "notes"})
	_check("a note says which agent left it: %s" % [told["notes"][-1]["by"]], told["notes"][-1]["by"] == "claude (Tim)")

	# The person shuts the door, and opens it again.
	told = await _person({"do": "agents", "on": false})
	_check("with the switch off no agent is there: %s" % [told["people"]], told["agents"] == 0 and not (told["people"] as Array).any(func(one: Dictionary) -> bool: return one.get("agent", false)))
	_check("and the door is gone", not FileAccess.file_exists(_place.path_join(".werkplaats/deur.json")))
	_check("what needs the game says so again", _why(await _use("see", {})).contains("needs the game"))
	told = await _person({"do": "agents", "on": true})
	_check("the switch lets agents in again", told["agents"] == 1)
	_check("and they are in the game", (await _use("look", {"at": HILL})).get("where") == "game")

	await _in_one_game()

	# A person leaves a note while the agent waits.
	var number := _send("tools/call", {"name": "wait_note", "arguments": {"seconds": 40}})
	await create_timer(1.0).timeout
	_check("no note yet, no answer yet", _take(number) == null)
	var began := Time.get_ticks_msec()
	await _person({"do": "note", "at": HILL, "text": "Zet hier een wilg."})
	var came := _read(await _answer(number))
	_check("wait_note hears it at once (%d ms)" % (Time.get_ticks_msec() - began), Time.get_ticks_msec() - began < 250 and came["notes"][0]["text"] == "Zet hier een wilg.")
	await _use("reply", {"note": came["notes"][0]["note"], "state": "taken"})

	await _look_and_play()

	# The game stops halfway: it did the change, and is gone before it says so.
	seen = await _use("look", {"at": LAND, "deep": 0})
	await _person({"do": "die at", "why": "the last one"})
	done = await _use("change", {"on": seen["rev"], "why": "the last one", "ops": [{"op": "add", "in": LAND, "text": "(heuvel \"Laatste\"  at [90 0 90]  radius 6.0)"}]})
	_check("nobody knows whether it was done: %s" % _why(done), not done.get("ok") and _why(done).contains("Nobody knows"))
	_check("the door of a game that crashed is still there", FileAccess.file_exists(_place.path_join(".werkplaats/deur.json")))
	stale = await _use("undo", {})
	_check("no undo of who knows what", not stale.get("ok") and _why(stale).contains("look again"))
	seen = await _use("look", {"at": LAND, "deep": 1})
	_check("the agent goes on with the files", seen.get("where") == "files")
	var many := (seen["thing"]["parts"] as Array).filter(func(part: Dictionary) -> bool: return str(part["name"]).begins_with("Laatste")).size()
	_check("it was done, and once: %d" % many, many == 1)
	done = await _use("change", {"on": seen["rev"], "why": "clean up", "ops": [{"op": "remove", "at": LAND + "/Laatste"}]})
	_check("and there it can be taken away", done.get("ok") and not _on_disk("Laatste"))

	# And back, and a game that is closed as a person does.
	await _start_game()
	seen = await _use("look", {"at": HILL})
	_check("a new game is found again", seen.get("where") == "game")
	number = _send("tools/call", {"name": "wait_note", "arguments": {"seconds": 40}})
	await create_timer(0.5).timeout
	await _person({"do": "quit"})
	await _until(func() -> bool: return not OS.is_process_running(_game), "the game closes")
	_check("its door is gone", not FileAccess.file_exists(_place.path_join(".werkplaats/deur.json")))
	var out := FileAccess.open(_place.path_join("wereld/notities.slarp"), FileAccess.READ_WRITE)
	out.seek_end()
	out.store_string("(note 90  at \"%s\"  by \"Tim\"  state open  text \"Op schijf\")\n" % HILL)
	out.close()
	came = _read(await _answer(number))
	_check("who waited goes on with the files", str(came.get("notes")).contains("Op schijf"))
	seen = await _use("look", {"at": HILL})
	_check("and the last look is at the files", seen.get("where") == "files")

	OS.kill(_server["pid"])
	print("MCP %s" % ("PASS" if _wrong == 0 else "FAIL (%d)" % _wrong))
	quit(mini(_wrong, 1))


## While everybody is on the way to a match nobody answers: what is asked then waits.
func _wait_at_the_door() -> void:
	var door := Agentdeur.new()
	door.open(_place.path_join("deur/wereld"), "")
	var there: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_place.path_join("deur/.werkplaats/deur.json")))
	var guest := StreamPeerTCP.new()
	guest.connect_to_host("127.0.0.1", int(there["port"]))
	var asked := []
	var said := false
	for i in 20:
		await process_frame
		guest.poll()
		if not said and guest.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			said = true
			guest.put_data((JSON.stringify({"key": there["key"], "who": "claude", "request": "{}"}) + "\n").to_utf8_buffer())
		door.serve()
	_check("nobody hears it on the way", said and asked.is_empty() and door.names().is_empty())
	door.ask = func(request: String, who: String, _done: Callable) -> void: asked.append([request, who])
	for i in 5:
		await process_frame
		door.serve()
	_check("and it is heard once when somebody is there: %s" % [asked], asked == [["{}", "claude"]])
	door.shut()


## What needs a game: see, picture, play, state, stop, and F8.
## The agent beside a person works in their game or not at all: not on the files, and not in another
## game that opened the same folder, for there the same number is another change.
func _in_one_game() -> void:
	var file := _place.path_join(".werkplaats/deur.json")
	var door := FileAccess.get_file_as_string(file)
	var free := _server
	_server = OS.execute_with_pipe(ProjectSettings.globalize_path("res://tools/werkplaats_mcp.slarp"),
			[_place.path_join("wereld"), JSON.parse_string(door)["document"]], false)
	await _call_raw("initialize", {"protocolVersion": "2025-06-18", "clientInfo": {"name": "beside", "version": "1"}})
	var seen := await _use("look", {"at": HILL})
	_check("the agent beside you is in your game", seen.get("where") == "game")
	for other: String in [door.replace(JSON.parse_string(door)["document"], "another"), ""]:
		if other == "":
			DirAccess.remove_absolute(file)
		else:
			FileAccess.open(file, FileAccess.WRITE).store_string(other)
		var done := await _use("change", {"on": seen["rev"], "ops": [_to("height", 8.5)]})
		_check("and in no other, nor on the files: %s" % _why(done), not done.get("ok") and _why(done).contains("cannot be reached") and not _on_disk("height 8.5"))
		_check("nor does it look there", not (await _use("look", {})).get("ok"))
	FileAccess.open(file, FileAccess.WRITE).store_string(door)
	_check("it is back when its game is", (await _use("change", {"on": (await _use("look", {"at": HILL}))["rev"], "ops": [_to("height", 2.75)]})).get("ok") and _on_disk("height 2.75"))
	await _use("undo", {})
	OS.kill(_server["pid"])
	_server = free


func _look_and_play() -> void:
	await _person({"do": "open", "path": STROE})
	await _person({"do": "choose", "at": HILL})
	var saw := await _use("see", {})
	_check("see: the file, what is chosen and where they look", saw.get("file") == STROE and saw["chosen"][0]["at"] == HILL and saw.get("eye") is Array and saw.get("look") is Array)
	if _pictures == "":
		var blind := _why(await _use("picture", {}))
		_check("no window, no picture: %s" % blind, blind.contains("no window"))
	else:
		await _photograph()
	await _person({"do": "open", "path": "stukken/windeken"})
	var track := _why(await _use("picture", {}))
	_check("a track has no picture: %s" % track, track.contains("no window" if _pictures == "" else "such as a track"))
	await _person({"do": "open", "path": STROE})
	_check("a wrong level is refused", not (await _use("play", {"at": "kist/niets"})).get("ok"))
	var eye: Array = (await _person({"do": "stand", "from": [-20, 14, 30], "to": [-40, 0, -4]}))["eye"]
	var on := await _use("play", {"at": STROE})
	_check("play", on.get("ok") and on.get("file") == STROE)
	var state := await _use("state", {})
	_check("state waits until the match is there: %s" % [state], state.get("playing") and state["file"] == STROE and state["waves"] > 0 and state["lives"] > 0)
	var told: Dictionary = await _person({"do": "tell", "at": HILL, "rev": 0})
	_check("the person sees who began: %s" % told["says"], str(told["says"]).begins_with("claude (Tim) started this match") and str(told["says"]).contains("F8"))
	await _person({"do": "break", "times": 25})
	state = await _use("state", {})
	var errors: Array = state.get("errors", [])
	_check("state has the errors of the scripts, at most 20: %s" % [errors.slice(0, 1)], errors.size() == 20 and errors.any(func(one: Dictionary) -> bool: return str(one["at"]).contains("werkplaats_mcp_spel.gd") and str(one["what"]).length() <= 300))
	_check("no picture of a match", not (await _use("picture", {})).get("ok"))
	await _person({"do": "key", "key": "F8"})
	await create_timer(0.5).timeout
	told = await _person({"do": "tell", "at": HILL, "rev": 0})
	_check("F8 comes back to the same file", not told["trying"] and told["open"] == STROE)
	_check("and to the same place: %s, %s" % [eye, told["eye"]], _near(eye, told["eye"]))
	state = await _use("state", {})
	_check("what the match came to can still be read", not state["playing"] and (state["last"]["errors"] as Array).size() == 20)
	on = await _use("play", {})
	_check("play without a level is the file that is open", on.get("ok") and on.get("file") == STROE)
	state = await _use("state", {})
	_check("the errors begin anew", state["playing"] and (state["errors"] as Array).size() < 20)
	_check("stop", (await _use("stop", {})).get("ok"))
	_check("what is asked right after it is for the editor", not (await _use("state", {}))["playing"])
	told = await _person({"do": "tell", "at": HILL, "rev": 0})
	_check("and the person hears who: %s" % told["says"], not told["trying"] and str(told["says"]).begins_with("claude (Tim) went back"))
	seen_again(await _use("look", {"at": HILL}))


func seen_again(seen: Dictionary) -> void:
	_check("the document went along", seen.get("where") == "game" and seen["thing"]["keys"]["height"] == 2.5)


func _photograph() -> void:
	var before: Dictionary = await _person({"do": "tell", "at": HILL, "rev": 0})
	var schuur: String = (await _person({"do": "find", "model": "boerderij_lang"}))["at"]
	await _picture("all", {})
	await _picture("above", {"from": "above"})
	for from: String in ["three_quarters", "front", "above"]:
		await _picture("thing_" + from, {"at": schuur, "from": from})
	await _picture("hill", {"at": HILL})
	await _picture("eye", {"eye": [-20, 3.0, 24], "look": [-32, 2.0, 0], "width": 1600, "height": 900})
	var note: Dictionary = await _person({"do": "note", "at": HILL, "text": "Hier", "strokes": [[-46, 1.7, -9, 3], [-40, 1.5, -6, 3], [-35, 1.0, -4, 3]]})
	await _picture("note", {"note": note["note"]})
	await _use("reply", {"note": note["note"], "state": "closed"})
	var why := _why(await _use("picture", {"at": "thuis/proefbaan"}))
	_check("another file is said to be another file: %s" % why, why.contains("is not open"))
	why = _why(await _use("picture", {"at": STROE + ":rules/golven"}))
	_check("a wave is in no place: %s" % why, why.contains("in no place"))
	_check("nothing of it moved the person", _near(before["eye"], (await _person({"do": "tell", "at": HILL, "rev": 0}))["eye"]))
	var frame: Dictionary = (await _use("state", {}))["frame"]
	print("[mcp] frames meanwhile: %s" % [frame])


func _picture(name: String, input: Dictionary) -> void:
	var began := Time.get_ticks_msec()
	var answer: Variant = await _answer(_send("tools/call", {"name": "picture", "arguments": input}))
	var content: Array = answer["result"]["content"]
	var image: Dictionary = content[0]
	if image.get("type") != "image":
		_check("picture %s: %s" % [name, image.get("text")], false)
		return
	var bytes := Marshalls.base64_to_raw(image["data"])
	var made := Image.new()
	var good := made.load_png_from_buffer(bytes) == OK
	var out := FileAccess.open(_pictures.path_join(name + ".png"), FileAccess.WRITE)
	out.store_buffer(bytes)
	out.close()
	_check("picture %s: %d x %d, %d KB in %d ms, %s" % [name, made.get_width(), made.get_height(), bytes.size() / 1024, Time.get_ticks_msec() - began, content[1]["text"]],
			good and _shows_something(made) and made.get_width() == int(input.get("width", 1280)) and image["mimeType"] == "image/png")


## Not all one colour, and not what was in the memory of the graphics card before: that is
## the same whatever was asked for.
func _shows_something(made: Image) -> bool:
	var key := made.get_data().hex_encode().md5_text()
	if _photographed.has(key):
		return false
	_photographed[key] = true
	var small := made.duplicate() as Image
	small.resize(32, 18, Image.INTERPOLATE_LANCZOS)
	var least := 1.0
	var most := 0.0
	for y in 18:
		for x in 32:
			var light := small.get_pixel(x, y).get_luminance()
			least = minf(least, light)
			most = maxf(most, light)
	return most - least > 0.03 and made.detect_alpha() == Image.ALPHA_NONE


# --- the game ----------------------------------------------------------------

func _start_game() -> void:
	var command: Array = ["--path", ProjectSettings.globalize_path("res://"), "--audio-driver", "Dummy"]
	command += ["--headless"] if _pictures == "" else ["--resolution", "1600x900"]
	command += ["--", "--solo", "--ruleset=werkplaats", "--werkbank", "--naam=Tim", "--wereld=" + _place.path_join("wereld"),
			"--with=persoon:res://tests/werkplaats_mcp_spel.gd", "--place=" + _place, "--quit-after=200"]
	var program := OS.get_executable_path()
	if _pictures != "":
		command = ["1600x900", program] + command
		program = ProjectSettings.globalize_path("res://tools/met_scherm.slarp")
	_game = OS.create_process(program, command)
	await _until(func() -> bool: return FileAccess.file_exists(_place.path_join(".werkplaats/deur.json")) and _pid_in_door(), "the game has its door open")
	await _person({"do": "hello"})


func _pid_in_door() -> bool:
	var door: Variant = JSON.parse_string(FileAccess.get_file_as_string(_place.path_join(".werkplaats/deur.json")))
	return door is Dictionary and OS.is_process_running(int(door["pid"])) or door is Dictionary and _pictures != ""


## Lets the person in the game do something, and gives what they say.
func _person(what: Dictionary) -> Dictionary:
	var said := _place.path_join("zegt")
	DirAccess.remove_absolute(said)
	var out := FileAccess.open(_place.path_join("doe.nieuw"), FileAccess.WRITE)
	out.store_string(JSON.stringify(what))
	out.close()
	DirAccess.rename_absolute(_place.path_join("doe.nieuw"), _place.path_join("doe"))
	var until := Time.get_ticks_msec() + PATIENCE_MS
	while not FileAccess.file_exists(said):
		if Time.get_ticks_msec() > until:
			_check("the person answers to %s" % [what], false)
			return {}
		await process_frame
	return JSON.parse_string(FileAccess.get_file_as_string(said))


func _on_disk(text: String) -> bool:
	return FileAccess.get_file_as_string(_place.path_join("wereld/%s.slarp" % STROE)).contains(text)


static func _to(key: String, value: float) -> Dictionary:
	return {"op": "set", "at": HILL, "key": key, "value": value}


static func _near(a: Array, b: Array) -> bool:
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2])) < 0.05


# --- the server --------------------------------------------------------------

func _send(method: String, params: Dictionary) -> int:
	var number := _next
	_next += 1
	var pipe: FileAccess = _server["stdio"]
	# As a client does: 12 is 12 and not 12.0.
	pipe.store_string(JSON.stringify(_whole({"jsonrpc": "2.0", "id": number, "method": method, "params": params})) + "\n")
	pipe.flush()
	return number


static func _whole(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_whole)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _whole(value[key])
		return out
	return value


## The answer with this number when it is there, or null.
func _take(number: int) -> Variant:
	var pipe: FileAccess = _server["stdio"]
	while true:
		var more := pipe.get_buffer(65536)
		if more.is_empty():
			break
		_heard += more.get_string_from_ascii()
	for line in _heard.split("\n", false):
		if _heard.contains(line + "\n") and line.begins_with("{\"jsonrpc\":\"2.0\",\"id\":%d," % number):
			_heard = _heard.replace(line + "\n", "")
			return JSON.parse_string(line)
	return null


func _answer(number: int) -> Variant:
	var until := Time.get_ticks_msec() + PATIENCE_MS
	while Time.get_ticks_msec() < until:
		var got: Variant = _take(number)
		if got != null:
			return got
		await process_frame
	_check("an answer to %d" % number, false)
	return {"result": {"content": [{"text": "{}"}]}}


func _call_raw(method: String, params: Dictionary) -> Variant:
	return await _answer(_send(method, params))


static func _read(answer: Variant) -> Dictionary:
	return JSON.parse_string(answer["result"]["content"][0]["text"])


func _use(tool: String, input: Dictionary) -> Dictionary:
	return _read(await _call_raw("tools/call", {"name": tool, "arguments": input}))


static func _why(answer: Dictionary) -> String:
	return str(answer.get("why", ""))


func _until(what: Callable, label: String) -> void:
	var until := Time.get_ticks_msec() + PATIENCE_MS
	while not what.call():
		if Time.get_ticks_msec() > until:
			_check(label, false)
			return
		await process_frame
	_check(label, true)


func _check(what: String, good: Variant) -> void:
	print("[mcp] %s %s" % ["ok   " if good else "WRONG", what])
	if not good:
		_wrong += 1
