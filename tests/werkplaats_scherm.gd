extends Node2D
## The screen of the workshop by itself, before a picture of Stroe, with a small
## document that answers it from tests/werkplaats_scherm_stroe.json. That one
## knows just enough: set, name, note, reply and undo, and it refuses a number
## outside its range.
##
##   godot --path . tests/werkplaats_scherm.tscn                    # to try it
##   ... -- --proef                 plays with real mouse and key events; 0 when all is right
##   ... -- --foto=/tmp/map         pictures of each state, in the size of the window
##   ... -- --maat=2560x1440        the size of the window, also when the screen is smaller
##   ... -- --meet                  how long a frame takes with 1,500 things in the tree
##
## The last three need a window: tools/met_scherm.slarp 1600x900 godot --path . ...

const Scherm = preload("res://modules/werkplaats/scherm.gd")
const FILE := "veldtochten/wiron/stroe"

var screen: Node2D
var data: Dictionary
var asked: Array[Dictionary] = []      # every request that came out
var wished: Array[Dictionary] = []
var board := "uit een ander programma"   # the clipboard: never that of the machine
var _before: Array[Dictionary] = []    # what undo goes back to
var _wrong := 0


func _ready() -> void:
	get_window().borderless = true   # else a Mac keeps the window below its menu bar
	get_window().size = Vector2i(_wanted())
	data = JSON.parse_string(FileAccess.get_file_as_string("res://tests/werkplaats_scherm_stroe.json"))
	var picture := Image.load_from_file(ProjectSettings.globalize_path("res://docs/stijl/stroe.jpg"))
	if picture:
		var world := Sprite2D.new()
		world.texture = ImageTexture.create_from_image(picture)
		world.centered = false
		var wide := get_viewport().get_visible_rect().size
		world.scale = Vector2.ONE * maxf(wide.x / picture.get_width(), wide.y / picture.get_height())
		add_child(world)
	screen = Scherm.new()
	screen.ask = func(number: int, request: String) -> void:
		var what: Dictionary = JSON.parse_string(request)
		asked.append(what)
		screen.answer(number, JSON.stringify(_answer(what)))
	screen.wish = func(what: Dictionary) -> void: wished.append(what)
	screen.copy = func(words: String) -> void: board = words
	screen.paste = func() -> String: return board
	add_child(screen)
	screen.offer(data["offers"])
	screen.people(data["people"])
	screen.open(FILE)
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg == "--proef":
			await _play()
			get_tree().quit(1 if _wrong else 0)
		elif arg == "--meet":
			await _measure()
			get_tree().quit()
		elif arg.begins_with("--foto="):
			await _pictures(arg.trim_prefix("--foto="))
			get_tree().quit()


## What --maat=2560x1440 says, else that of the window.
func _wanted() -> Vector2:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--maat="):
			var parts := arg.trim_prefix("--maat=").split("x")
			return Vector2(float(parts[0]), float(parts[1]))
	return get_window().size


# --- the document ----------------------------------------------------------

func _answer(what: Dictionary) -> Dictionary:
	match what["do"]:
		"look":
			if not what.has("at"):
				return _good({"files": data["files"]})
			if data["things"].has(what["at"]):
				return _good({"thing": data["things"][what["at"]]})
			return _bad("there is no %s" % what["at"])
		"kinds", "notes":
			return _good({what["do"]: data[what["do"]]})
		"since":
			return _good({"sets": range(what["rev"] + 1.0, data["rev"] + 1.0).map(func(n: int) -> Dictionary: return {"set": n, "touched": {"ids": [], "files": [FILE, "notities"]}, "gone": []})})
		"change":
			var old: Dictionary = data.duplicate(true)
			for op: Dictionary in what["ops"]:
				var why := _do(op)
				if why != "":
					data = old
					return _bad(why)
			_before.append(old)
			return _next({"set": data["rev"]})
		"undo":
			if _before.is_empty():
				return _bad("you have no change to take back")
			var rev: float = data["rev"]
			data = _before.pop_back()
			data["rev"] = rev
			return _next({"set": rev})
		"note":
			var number := 1.0
			for note: Dictionary in data["notes"]:
				number = maxf(number, note["note"] + 1.0)
			var made := {"note": number, "id": what["at"], "at": FILE, "by": "Tim", "text": what["text"], "state": "open", "replies": []}
			if what.has("key"):
				made["key"] = what["key"]
			data["notes"].append(made)
			return _next({"note": number})
		"reply":
			for note: Dictionary in data["notes"]:
				if note["note"] == what["note"]:
					note["state"] = what.get("state", note["state"])
					if what["text"] != "":
						note["replies"].append({"by": "Tim", "text": what["text"]})
					return _next({})
			return _bad("there is no such note")
	return _bad("there is no request %s" % what["do"])


func _good(more: Dictionary) -> Dictionary:
	return {"ok": true, "rev": data["rev"]}.merged(more)


func _next(more: Dictionary) -> Dictionary:
	data["rev"] += 1.0
	return _good(more)


func _bad(why: String) -> Dictionary:
	return {"ok": false, "rev": data["rev"], "why": why}


func _do(op: Dictionary) -> String:
	var thing := {}
	for file: Dictionary in data["things"].values():
		if thing.is_empty():
			thing = _find(file, op["at"])
	if thing.is_empty():
		return "there is no thing with the id %s" % op["at"]
	if op["op"] == "name":
		thing["name"] = op["name"]
		return ""
	if op["op"] != "set":
		return "there is no op %s" % op["op"]
	for kind: Dictionary in data["kinds"]:
		if kind["kind"] == thing["kind"]:
			for key: Dictionary in kind["fields"]:
				if key["name"] == op["key"] and key["sort"] == "number" and op["value"] != null:
					if not op["value"] is float:
						return "%s has to be a number" % op["key"]
					if op["value"] < key.get("from", -INF) or op["value"] > key.get("to", INF):
						return "%s goes from %s to %s" % [op["key"], key.get("from", "?"), key.get("to", "?")]
	if not thing.has("keys"):
		thing["keys"] = {}
	if op["value"] == null:
		thing["keys"].erase(op["key"])
	else:
		thing["keys"][op["key"]] = op["value"]
	return ""


func _find(thing: Dictionary, id: Variant) -> Dictionary:
	if thing["id"] == id:
		return thing
	for part: Dictionary in thing.get("parts", []):
		var found := _find(part, id)
		if not found.is_empty():
			return found
	return {}


# --- a player's hands and eyes ----------------------------------------------

func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


## Every text on the screen, with its box in pixels.
func _read() -> Array[Dictionary]:
	var rows: PackedFloat64Array = screen.core.rows()
	var words: PackedByteArray = screen.core.words()
	var out: Array[Dictionary] = []
	for at in range(0, rows.size(), 12):
		if int(rows[at]) == 3:
			out.append({"text": words.slice(int(rows[at + 10]), int(rows[at + 11])).get_string_from_utf8(), "at": Vector2(rows[at + 1], rows[at + 2]),
				"size": rows[at + 8], "colour": int(rows[at + 5])})
	return out


## Where this text stands: a point on its first letter. With `beside` the first
## text to the right of that one, on the same line.
func _spot(text: String, inside := Rect2(0, 0, 1, 1)) -> Vector2:
	var wide := Vector2(get_window().size)
	for line in _read():
		if str(line["text"]).begins_with(text) and Rect2(inside.position * wide, inside.size * wide).has_point(line["at"]):
			return line["at"] + Vector2(3.0, -0.3 * line["size"])
	_check("'%s' is on the screen" % text, false)
	return Vector2(-100, -100)


func _beside(text: String) -> Vector2:
	var from := _spot(text, RIGHT)
	var best := Vector2(INF, from.y)
	for line in _read():
		var at: Vector2 = line["at"] + Vector2(3.0, -0.3 * line["size"])
		if absf(at.y - from.y) < 4.0 and at.x > from.x + 20.0 and at.x < best.x:
			best = at
	return best


const CLOCK := "\ue105"   # the sign that shows the time line
const LEFT := Rect2(0, 0, 0.3, 1)
const RIGHT := Rect2(0.7, 0, 0.3, 1)
const BELOW := Rect2(0.153, 0.6, 0.62, 0.4)


func _move(at: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(event)
	await _frames(1)


func _button(at: Vector2, down: bool, which := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = which
	event.pressed = down
	Input.parse_input_event(event)
	await _frames(1)


func _click(at: Vector2) -> void:
	await _move(at)
	await _button(at, true)
	await _button(at, false)
	await _frames()


func _press(key: Key, unicode := 0, command := false, shift := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.unicode = unicode
		event.shift_pressed = shift
		if command:
			event.command_or_control_autoremap = true
		event.pressed = down
		Input.parse_input_event(event)
	await _frames(1)


func _type(words: String) -> void:
	for i in words.length():
		await _press(OS.find_keycode_from_string(words[i].to_upper()), words.unicode_at(i))
	await _frames()


func _check(what: String, good: bool) -> void:
	print("%s  %s" % ["ok   " if good else "WRONG", what])
	if not good:
		_wrong += 1


## The last request that changes something.
func _last() -> Dictionary:
	for i in range(asked.size() - 1, -1, -1):
		if asked[i]["do"] in ["change", "note", "reply", "undo"]:
			return asked[i]
	return {}


func _is_last(what: String, wanted: Dictionary) -> void:
	var good: bool = _last() == JSON.parse_string(JSON.stringify(wanted))
	_check(what, good)
	if not good:
		print("       got ", _last(), "\n       not ", wanted)


## Chooses a thing by searching for it.
func _seek(name: String) -> void:
	await _press(KEY_F, 0, true)
	await _press(KEY_A, 0, true)
	await _type(name)
	await _press(KEY_ENTER)
	await _frames()


func _play() -> void:
	await _frames(10)
	_check("a move in the world is no panel's", not screen.core.on_panel())
	await _seek("Westdonk")
	# a number, dragged and typed
	var at := _beside("Height")
	await _move(at)
	await _button(at, true)
	for i in 10:
		await _move(at + Vector2(i * 200.0, 0.0), true)
	_check("nothing is asked while dragging", _last().is_empty())
	await _button(at + Vector2(1800.0, 0.0), false)
	await _frames()
	_is_last("a drag to the edge", {"do": "change", "ops": [{"op": "set", "at": 34, "key": "height", "value": 25.0}]})
	await _click(_beside("Height"))
	await _press(KEY_A, 0, true)
	await _type("2,5")
	await _press(KEY_ENTER)
	_is_last("a number typed", {"do": "change", "ops": [{"op": "set", "at": 34, "key": "height", "value": 2.5}]})
	await _click(_beside("Height"))
	await _press(KEY_A, 0, true)
	await _type("99")
	await _press(KEY_ENTER)
	await _frames()
	_check("a refused number says why", _read().any(func(l: Dictionary) -> bool: return "Height goes from" in l["text"]))
	_check("and the old one is back", _find(data["things"][FILE], 34.0)["keys"]["height"] == 2.5)
	# from a list
	await _click(_beside("Meets"))
	await _click(_spot("add", RIGHT))
	_is_last("a choice from the list", {"do": "change", "ops": [{"op": "set", "at": 34, "key": "meets", "value": "add"}]})
	# a wave, and a group in it
	await _click(_spot(CLOCK))
	await _click(_spot("3", BELOW))
	_check("a wave is chosen", _find(data["things"][FILE], float(screen.core.chosen())).get("kind") == "golf")
	print("       wave: ", _find(data["things"][FILE], float(screen.core.chosen())).get("name"))
	# a note on it, with the clipboard
	await _click(_spot("Add note", RIGHT))
	await _type("Té vroeg, ")
	await _press(KEY_V, 0, true)
	await _press(KEY_ENTER, 0, false, true)
	await _type("toch")
	await _press(KEY_ENTER)
	_is_last("a note", {"do": "note", "at": screen.core.chosen(), "text": "Té vroeg, uit een ander programma\ntoch"})
	await _frames()   # the new note opens by itself
	await _click(_spot("Take", RIGHT))
	_check("a note is taken", _last().get("state") == "taken")
	await _press(KEY_Z, 0, true)
	_is_last("undo", {"do": "undo"})
	await _click(_spot("Play"))
	_check("the shell knows what is open", wished.any(func(w: Dictionary) -> bool: return w["wish"] == "open" and w["path"] == FILE))
	_check("the wish to try it", wished.any(func(w: Dictionary) -> bool: return w["wish"] == "try"))
	var count := asked.size()
	await get_tree().create_timer(2.5).timeout
	_check("it asks for news by itself", asked.size() > count and asked[-1]["do"] == "since")
	print("%d wrong" % _wrong)


# --- pictures and time -------------------------------------------------------

func _shot(folder: String, name: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	var size := get_window().size
	get_viewport().get_texture().get_image().save_png("%s/%dx%d_%s.png" % [folder, size.x, size.y, name])


func _pictures(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	await _frames(10)
	await _shot(folder, "1_start")
	await _seek("Westdonk")
	await _move(_spot("Rounding", RIGHT))
	await get_tree().create_timer(1.2).timeout
	await _shot(folder, "2_hill")
	await _click(_beside("Meets"))
	await _shot(folder, "3_choice")
	await _press(KEY_ESCAPE)
	await _click(_beside("Height"))
	await _press(KEY_A, 0, true)
	await _type("99")
	await _press(KEY_ENTER)
	await _shot(folder, "4_refused")
	await _seek("Plankendam")
	await _shot(folder, "5_dike")
	await _click(_spot(CLOCK))
	await _click(_spot("3", BELOW))
	await _click(_spot("Notes", RIGHT))
	await _click(_spot("De weerwolven", RIGHT))
	await _shot(folder, "6_wave_and_note")
	await _click(_spot("Add note", RIGHT))
	await _type("Deze golf begint te vroeg: laat eerst de klok horen.")
	await _shot(folder, "7_writing_a_note")


func _measure() -> void:
	var parts: Array = []
	for i in 50:
		var hills: Array = []
		for j in 29:
			hills.append({"id": 1000 + i * 30 + j, "kind": "heuvel", "name": "Heuvel %d %d" % [i, j], "keys": {"at": [1, 0, 2], "radius": 12.5}})
		parts.append({"id": 5000 + i, "kind": "map", "name": "Land %d" % i, "parts": hills})
	data["things"][FILE]["parts"].append({"id": 6000, "kind": "place", "name": "Veel", "parts": parts})
	await _frames(5)
	screen.open("kist/erf")
	await _frames(5)
	screen.open(FILE)
	await _frames(5)
	for i in 50:
		screen.choose([1000 + i * 30])   # unfolds what it is in
		await _frames(1)
	var core: RefCounted = screen.core
	var wide := Vector2(get_window().size)
	var lay := 0.0
	var draw := 0.0
	var worst := 0.0
	for i in 300:
		core.wheel(100.0, wide.y * 0.4, -3.0 if (i / 50) % 2 else 3.0)
		var from := Time.get_ticks_usec()
		core.tick(1000.0 + i * 0.01)
		var laid := Time.get_ticks_usec()
		screen.queue_redraw()
		screen._draw()
		var drawn := Time.get_ticks_usec()
		lay += laid - from
		draw += drawn - laid
		worst = maxf(worst, drawn - from)
	print("things %d, rows to draw %d: layout %.2f ms, drawing %.2f ms, slowest together %.2f ms" % [
		1500 + 68, core.rows().size() / 12, lay / 300000.0, draw / 300000.0, worst / 1000.0])
	core.key(screen._keys[KEY_ESCAPE], 0)
	core.point(wide.x * 0.5, wide.y * 0.5)
	core.key(screen._keys[KEY_A], 0)
	lay = 0.0
	draw = 0.0
	for i in 100:
		var began := Time.get_ticks_usec()
		core.key(screen._keys[KEY_DOWN], 0)
		core.tick(2000.0 + i * 0.01)
		var laid := Time.get_ticks_usec()
		screen._draw()
		lay += laid - began
		draw += Time.get_ticks_usec() - laid
	print("with the list of Add, %d rows to draw: layout %.2f ms, drawing %.2f ms" % [core.rows().size() / 12, lay / 100000.0, draw / 100000.0])
	core.key(screen._keys[KEY_ESCAPE], 0)
	var from := Time.get_ticks_usec()
	screen.answer(0, "")
	core.news('{"ok":true,"rev":999,"sets":[{"set":999,"touched":[34],"gone":[]}]}'.to_utf8_buffer())
	screen.exchange()
	print("reading the whole tree again: %.2f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
