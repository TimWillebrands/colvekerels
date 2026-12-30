extends "res://core/module.gd"
## The whole workbench, panels and world together, driven with real mouse and key events
## in a window: first what is there, and then a small level from nothing, with a prefab
## and a track of its own, which is played and is there again after. Says HEEL PASS or FAIL. Run by tests/werkbank_heel.slarp, which gives it a
## copy of wereld/; with --foto-map=DIR it also leaves pictures.

const FILE := "veldtochten/wiron/stroe"
const CLOCK := "\ue105"
const LEVEL := "thuis/dorp"
const STAGE := "heel_trap"       # in ctx.session: 1 in the match, 2 back in the workshop
const WRONG := "heel_mis"
const HELD := "heel_tekst"       # what was in the level when it went to the match

var _workshop: Object
var _bench: Node
var _wrong := 0


func _module_start() -> void:
	_workshop = ctx.service(&"workshop")
	_wrong = int(ctx.session.get(WRONG, 0))
	match int(ctx.session.get(STAGE, 0)):
		0: _run()
		1: _in_match()
		2: _after()


func _run() -> void:
	while not _workshop.is_open():
		await get_tree().process_frame
	if ctx.headless:
		get_window().size = Vector2i(1600, 900)   # there is no window that says how large it is
	await _wait(90)
	_bench = get_tree().root.find_child("werkbank", true, false)
	var screen: Node2D = _bench.screen
	var world: Node3D = _bench.world
	await _photo("1_open")

	# From the tree to the world, and back.
	var hill := _id(FILE + ":place/Land/Westdonk")
	await _seek("Westdonk")
	_check("what the search finds is chosen in both", screen.core.chosen() == hill and world.chosen() == [hill])
	world.eye.look(Vector3(-46.0, 17.0, 14.0), Vector3(-46.0, 1.0, -8.0))
	await _wait(20)
	await _photo("2_hill")
	var other := _id(FILE + ":place/Land/Kerkterp")
	world.choose([other])
	await _wait(3)
	_check("what the world chooses stands in the inspector", screen.core.chosen() == other)
	world.choose([hill])
	await _wait(3)

	# A number in the inspector changes the hill in the world.
	await _click(_beside("Height"))
	await _press(KEY_A, 0, true)
	await _type("3,5")
	await _press(KEY_ENTER)
	await _wait(10)
	_check("a typed height is in the document", _keys(hill).get("height") == 3.5)
	_check("and in the world", is_equal_approx(world.follower.builder.node_of(hill).height, 3.5))
	await _press(KEY_Z, 0, true)
	await _wait(10)
	_check("undo brings it back in the world", not is_equal_approx(world.follower.builder.node_of(hill).height, 3.5))

	# A wave is in no place: it stays chosen in the panels.
	await _click(_spot(CLOCK))
	await _click(_spot("3. "))
	_check("a wave is chosen, and nothing in the world", _kind(screen.core.chosen()) == "golf" and world.chosen().is_empty())
	await _photo("3_wave")
	await _on_the_timeline(screen.core.chosen())
	await _press(KEY_J, 0, true)

	# A press in the world chooses there.
	await _seek("Westdonk")
	await _click(world.eye.unproject_position(world._sizes.heart(hill)) + Vector2(0, 40))
	_check("a press in the world chooses something", screen.core.chosen() >= 0 and world.chosen() == [screen.core.chosen()])

	# An area with a comment for an agent.
	await _click(_spot("Notes", 0.7))
	await _click(_spot("Add note", 0.7))
	await _type("Hier is het te kaal: zet er wat wilgen neer.")
	await _click(_spot("Paint area", 0.7))
	var middle := Vector2(get_window().size) * Vector2(0.42, 0.62)
	await _move(middle)
	await _button(middle, true)
	for i in 20:
		await _move(middle + Vector2(i * 9.0, -i * 3.0), true)
	await _button(middle + Vector2(180.0, -60.0), false)
	await _wait(5)
	_check("the area is with the note", _spot("Clear area", 0.7).x > 0.0)
	await _photo("4_area")
	await _click(_spot("Add", 0.7))
	await _wait(10)
	var notes: Array = _ask({"do": "notes", "state": "open"})["notes"]
	var note: Dictionary = notes[-1] if not notes.is_empty() else {}
	_check("the note has its area and its words", (note.get("strokes", []) as Array).size() > 1 and str(note.get("text")).begins_with("Hier is het"))
	_check("the hand is free again", world.tool == world.Tool.HAND)
	await _photo("5_note")

	# Without the panes the world has the window.
	await _press(KEY_B, 0, true)
	await _press(KEY_R, 0, true)
	await _wait(5)
	await _photo("6_only_the_world")
	_check("the mode did not change with the pane", world.mode == world.Mode.MOVE)
	await _press(KEY_B, 0, true)
	await _press(KEY_R, 0, true)
	await _click(_spot("Inspector", 0.7))
	await _make()


## A group of the third wave goes to a later moment, to another road and to the next wave,
## and each of those is one step back.
func _on_the_timeline(wave: int) -> void:
	var group: int = _parts(wave)[0]
	var before := _keys(group)
	var from := _spot("3. ") + Vector2(4.0, 26.0)
	await _pull(from, from + Vector2(24.0, 0.0), "3a_dragging")
	_check("a dragged group comes later", float(_keys(group).get("delay", 0.0)) > 1.0)
	await _press(KEY_Z, 0, true)
	await _wait(10)
	_check("and undo puts it back", _keys(group) == before)
	await _pull(from, from + Vector2(0.0, 40.0))
	_check("a group goes to another road", int(_keys(group).get("lane", 0)) > 0)
	await _press(KEY_Z, 0, true)
	await _wait(10)
	var many := _parts(wave).size()
	await _pull(from, _spot("4. ") + Vector2(12.0, 26.0))
	_check("a group goes to another wave", _parts(wave).size() == many - 1 and group not in _parts(wave))
	await _photo("3b_moved")
	await _press(KEY_Z, 0, true)
	await _wait(10)
	_check("and comes back whole with one undo", _parts(wave)[0] == group and _keys(group) == before)
	await _click(_spot("3. "))
	await _click(_spot("Add group"))
	await _wait(10)
	_check("a group is added to the chosen wave", _parts(wave).size() == many + 1 and _chosen() == _parts(wave)[-1])
	await _press(KEY_Z, 0, true)
	await _wait(10)
	_check("and gone again", _parts(wave).size() == many)


func _chosen() -> int:
	return _bench.screen.core.chosen()


func _parts(id: int) -> Array:
	return (_thing(id).get("parts", []) as Array).map(func(part: Dictionary) -> int: return int(part["id"]))


func _pull(from: Vector2, to: Vector2, picture := "") -> void:
	await _move(from)
	await _button(from, true)
	for i in 8:
		await _move(from.lerp(to, (i + 1) / 8.0), true)
	if picture != "":
		await _photo(picture)
	await _button(to, false)
	await _wait(10)


# --- a level from nothing ------------------------------------------------------

func _make() -> void:
	var screen: Node2D = _bench.screen
	var world: Node3D = _bench.world
	var tree: Callable = func(words: String) -> Vector2: return _spot(words)
	await _new_file("Home", "New level", "dorp")
	await _until(func() -> bool: return world.follower.root_id == _id(LEVEL + ":place") and _bench.open_path() == LEVEL, "a new level is there and open")
	await _wait(30)
	await _photo("7_new_level")

	# A house, by the list of Add and a click on the ground.
	world.eye.look(Vector3(8.0, 26.0, 34.0), Vector3(8.0, 0.0, 6.0))
	await _wait(10)
	var here: Vector2 = world.eye.unproject_position(Vector3(4.0, 0.0, 14.0))
	await _move(here)
	await _press(KEY_ESCAPE)
	await _press(KEY_A, "a".unicode_at(0))
	await _wait(4)
	await _photo("8_add")
	await _type("huis_klein")
	await _photo("9_add_search")
	await _press(KEY_ENTER)
	await _until(func() -> bool: return world.tool == world.Tool.PLACE, "what stands in the world hangs on the pointer")
	await _move(here + Vector2(4, 0))
	await _click(here)
	await _until(func() -> bool: return _count(LEVEL, "huis_klein") == 1, "a click puts it down")
	await _press(KEY_ESCAPE)
	var house: int = screen.core.chosen()
	_check("and it is chosen in both", _kind(house) == "huis_klein" and world.chosen() == [house])

	# Twice, then both in a folder, and that folder a prefab.
	await _press(KEY_D, 0, true)
	await _until(func() -> bool: return _count(LEVEL, "huis_klein") == 2 and screen.core.chosen() != house, "Duplicate makes a second one and chooses it")
	var second: int = screen.core.chosen()
	await _wait(4)
	await _click(_beside("Position"))
	await _press(KEY_A, 0, true)
	await _type("14")
	await _press(KEY_ENTER)
	await _press(KEY_ESCAPE)
	await _until(func() -> bool: return float(_keys(second)["at"][0]) == 14.0, "a typed place moves it")
	world.choose([house, second])
	await _wait(6)
	_check("the world chooses two, and the inspector shows them together", _spot("2 selected", 0.7).x > 0.0)
	await _photo("10_two_chosen")
	await _press(KEY_G, 0, true)
	await _until(func() -> bool: return _kind(screen.core.chosen()) == "map" and _keys(screen.core.chosen()).is_empty(), "Group puts them in a folder")
	await _wait(6)
	await _press(KEY_A, 0, true)
	await _type("Buurt")
	await _press(KEY_ENTER)
	await _until(func() -> bool: return str(_thing(screen.core.chosen()).get("name")) == "Buurt", "with its name ready to type")
	await _click(tree.call("Buurt"), MOUSE_BUTTON_RIGHT)
	await _photo("11_menu")
	await _click(_line("Make prefab"))
	await _photo("12_name")
	await _press(KEY_A, 0, true)
	await _type("hofje")
	await _press(KEY_ENTER)
	await _until(func() -> bool: return _count(LEVEL, "hofje") == 1 and _count("kist/hofje", "huis_klein") == 2, "the menu makes a prefab of it")

	# Take back, do again.
	await _press(KEY_Z, 0, true)
	await _until(func() -> bool: return _count(LEVEL, "hofje") == 0 and _count(LEVEL, "huis_klein") == 2, "Undo")
	await _press(KEY_Z, 0, true, true)
	await _until(func() -> bool: return _count(LEVEL, "hofje") == 1 and _count(LEVEL, "huis_klein") == 0, "Redo")

	# Text on the clipboard, and what is not for here.
	var board := [""]
	screen.copy = func(words: String) -> void: board[0] = words
	screen.paste = func() -> String: return board[0]
	world.choose([_id(LEVEL + ":place/hofje")])
	await _wait(4)
	await _press(KEY_C, 0, true)
	await _until(func() -> bool: return str(board[0]).begins_with("(hofje"), "Copy gives the notation")
	await _press(KEY_V, 0, true)
	await _until(func() -> bool: return _count(LEVEL, "hofje") == 2, "and Paste makes it again")
	board[0] = "(golf \"Nog een\")"
	await _press(KEY_V, 0, true)
	await _wait(4)
	_check("a wave does not go in the world, and it says so", _count(LEVEL, "golf") == 1 and _spot("A golf cannot stand in").x > 0.0)

	# A drag in the tree: the last one into the folder of the start.
	await _wait(5)
	var from: Vector2 = _spot("hofje", 0.0, 1)
	var to: Vector2 = tree.call("Start")
	await _move(from)
	await _button(from, true)
	for i in 8:
		await _move(from.lerp(to, (i + 1) / 8.0), true)
	await _photo("13_drag")
	await _button(to, false)
	await _until(func() -> bool: return _count(LEVEL + ":place/Start", "hofje") == 1, "a drag in the tree puts it in another folder")
	await _press(KEY_DELETE)
	await _until(func() -> bool: return _count(LEVEL, "hofje") == 1, "Delete")

	# A track of its own, and this level plays it.
	await _new_file("Tracks", "New track", "wijsje")
	await _until(func() -> bool: return _bench.open_path() == "stukken/wijsje", "a new track")
	await _photo("14_new_track")
	await _click(tree.call("Dorp"))
	await _until(func() -> bool: return _bench.open_path() == LEVEL, "back to the level")
	await _seek("muziek")
	await _click(_beside("Track"))
	await _type("wijsje")
	await _press(KEY_ENTER)
	await _until(func() -> bool: return _keys(_id(LEVEL + ":rules/muziek")).get("track") == "wijsje", "the level plays it")

	# It is a file, the same as what the document says, and it plays.
	var file := str(ctx.args["wereld"]).path_join(LEVEL + ".slarp")
	await _until(func() -> bool: return FileAccess.get_file_as_string(file) == str(_ask({"do": "text", "at": LEVEL})["text"]), "the level is saved as it is")
	var files: Dictionary = _ask({"do": "look"})
	_check("and nothing is wrong with it", (files["problems"] as Array).is_empty() and (files["broken"] as Array).is_empty())
	await _click(tree.call("Dorp"))
	await _photo("15_level")
	ctx.session[HELD] = FileAccess.get_file_as_string(file)
	ctx.session[STAGE] = 1
	ctx.session[WRONG] = _wrong
	await _click(_spot("Play", 0.7))


func _in_match() -> void:
	_check("Play begins a match", _workshop.trying)
	await _until(func() -> bool: return ctx.markers(&"veld").size() > 0, "with the ground of the level")
	var music: Object = ctx.service(&"music")
	_check("and the name of its own track", music.track == &"wijsje")
	await _wait(60)
	await _press(KEY_ENTER)
	await _wait(60)
	await _photo("16_match")
	ctx.service(&"waves").request_next()
	Engine.time_scale = 5.0
	await _until(func() -> bool: return ctx.service(&"mobs").alive_count() > 0, "the first wave comes")
	Engine.time_scale = 1.0
	ctx.session[STAGE] = 2
	ctx.session[WRONG] = _wrong
	_workshop.back()


func _after() -> void:
	await _until(func() -> bool: return _workshop.is_open(), "back in the workshop")
	await _wait(60)
	_bench = get_tree().root.find_child("werkbank", true, false)
	_check("the level is as it was", _bench.open_path() == LEVEL and str(_ask({"do": "text", "at": LEVEL})["text"]) == ctx.session[HELD])
	# A file away, and here again.
	await _click(_spot("Dorp"), MOUSE_BUTTON_RIGHT)
	await _click(_line("Delete"))
	await _until(func() -> bool: return _id(LEVEL) < 0 and _bench.open_path() != LEVEL, "a level can go, and another one opens")
	await _press(KEY_Z, 0, true)
	await _until(func() -> bool: return _id(LEVEL) >= 0, "and Undo brings it back")
	print("HEEL %s" % ("PASS" if _wrong == 0 else "FAIL (%d)" % _wrong))
	get_tree().quit(1 if _wrong else 0)


## By the menu of a folder in the tree.
func _new_file(folder: String, what: String, called: String) -> void:
	for i in 40:
		await _button(Vector2(100, 400), true, MOUSE_BUTTON_WHEEL_UP)
	await _wait(4)
	await _click(_spot(folder), MOUSE_BUTTON_RIGHT)
	await _click(_line(what))
	await _type(called)
	await _press(KEY_ENTER)


## The line of an open menu, which lies over all the rest: the last text that begins so.
func _line(words: String) -> Vector2:
	return _spot(words, 0.0, -1)


func _until(what: Callable, label: String) -> void:
	for i in 600:
		if what.call():
			_check(label, true)
			return
		await get_tree().process_frame
	_check(label, false)


## How many things of this kind are in here.
func _count(at: String, kind: String) -> int:
	var in_this := func(again: Callable, thing: Dictionary) -> int:
		return (thing.get("parts", []) as Array).reduce(func(sum: int, part: Dictionary) -> int: return sum + again.call(again, part), 1 if thing.get("kind") == kind else 0)
	return in_this.call(in_this, _thing(at))


# --- hands and eyes ----------------------------------------------------------

func _check(what: String, good: bool) -> void:
	print("[heel] %s  %s" % ["ok" if good else "WRONG", what])
	if not good:
		_wrong += 1


func _ask(what: Dictionary) -> Dictionary:
	var got := [{}]
	_workshop.ask(JSON.stringify(what), func(answer: String) -> void: got[0] = JSON.parse_string(answer))
	return got[0]


func _thing(at: Variant) -> Dictionary:
	return _ask({"do": "look", "at": at}).get("thing", {})


func _id(address: String) -> int:
	return int(_thing(address).get("id", -1))


func _keys(id: int) -> Dictionary:
	return _thing(id).get("keys", {})


func _kind(id: int) -> String:
	return str(_thing(id).get("kind", ""))


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


## The first text on the panels that begins so, from this part of the window on; or the
## one after so many others, or the last (-1).
func _spot(words: String, from := 0.0, which := 0) -> Vector2:
	var found: Array[Vector2] = []
	var rows: PackedFloat64Array = _bench.screen.core.rows()
	var block: PackedByteArray = _bench.screen.core.words()
	for at in range(0, rows.size(), 12):
		if int(rows[at]) == 3 and rows[at + 1] >= from * get_window().size.x \
				and block.slice(int(rows[at + 10]), int(rows[at + 11])).get_string_from_utf8().begins_with(words):
			found.append(Vector2(rows[at + 1] + 3.0, rows[at + 2] - 0.3 * rows[at + 8]))
	if found.size() > maxi(which, 0):
		return found[which]
	_check("'%s' is on the screen" % words, false)
	return Vector2(-100, -100)


## The first text to the right of this one, on the same line.
func _beside(words: String) -> Vector2:
	var from := _spot(words, 0.7)
	var rows: PackedFloat64Array = _bench.screen.core.rows()
	var best := Vector2(INF, from.y)
	for at in range(0, rows.size(), 12):
		if int(rows[at]) == 3 and absf(rows[at + 2] - 0.3 * rows[at + 8] - from.y) < 4.0 and rows[at + 1] > from.x + 20.0 and rows[at + 1] < best.x:
			best.x = rows[at + 1] + 3.0
	return best


func _move(at: Vector2, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(event)
	await _wait(1)


func _button(at: Vector2, down: bool, which := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = which
	event.pressed = down
	Input.parse_input_event(event)
	await _wait(1)


func _click(at: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	await _move(at)
	await _button(at, true, which)
	await _button(at, false, which)
	await _wait(4)


func _press(key: Key, unicode := 0, command := false, shift := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.unicode = unicode
		event.command_or_control_autoremap = command
		event.shift_pressed = shift
		event.pressed = down
		Input.parse_input_event(event)
	await _wait(2)


func _type(words: String) -> void:
	for i in words.length():
		await _press(OS.find_keycode_from_string(words[i].to_upper()), words.unicode_at(i))


func _seek(words: String) -> void:
	await _press(KEY_F, 0, true)
	await _press(KEY_A, 0, true)
	await _type(words)
	await _press(KEY_ENTER)
	await _wait(4)


func _photo(what: String) -> void:
	if not ctx.args.has("foto-map"):
		return
	await _wait(8)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [ctx.args["foto-map"], what])
