extends "res://tests/werkbank_heel.gd"
## The music sheet, driven with real mouse and key events in the whole workbench. Says
## MUZIEK PASS or FAIL. Run by tests/werkbank_muziek.slarp, which gives it a copy of
## wereld/; with --foto-map=DIR it also leaves pictures.

const TRACK := "stukken/windeken"
const LARGE := "stukken/ijzeren_ring"
const Dirigent = preload("res://modules/muziek/dirigent.gd")
const StilOrkest = preload("res://modules/muziek/stil_orkest.gd")

## Draws as the sheet does, and says how long it takes.
class Watched:
	extends "res://core/ui/drawer.gd"
	var took: Array[float] = []

	func draw(rows: PackedFloat64Array, words: PackedByteArray) -> void:
		var began := Time.get_ticks_usec()
		super(rows, words)
		took.append((Time.get_ticks_usec() - began) / 1000.0)


var _sheet: Node2D
var _said: Array[String] = []
var _areas: Array = []


func _run() -> void:
	while not _workshop.is_open():
		await get_tree().process_frame
	if ctx.headless:
		get_window().size = Vector2i(1600, 900)
	await _wait(60)
	_bench = get_tree().root.find_child("werkbank", true, false)
	_sheet = _bench.sheet
	_sheet.refused.connect(func(why: String) -> void:
		_said.append(why)
		print("[muziek] refused: ", why))
	_sheet.area_wanted.connect(func(bars: Array, parts: Array) -> void: _areas.append([bars, parts]))
	var before := FileAccess.get_file_as_bytes(_workshop._file(TRACK))
	await _see()
	await _change()
	await _type_in()
	await _more()
	await _notes()
	await _together()
	await _photo("4_changed")
	_check("the file is another one now", FileAccess.get_file_as_bytes(_workshop._file(TRACK)) != before)
	for i in 60:
		if FileAccess.get_file_as_bytes(_workshop._file(TRACK)) == before:
			break
		var was: int = _workshop.revision()
		await _press(KEY_Z, 0, true)
		if _workshop.revision() == was:
			_workshop.ask(JSON.stringify({"do": "undo"}), Callable(), "Bram")
			await _wait(2)
	_check("undo gives the same bytes back", FileAccess.get_file_as_bytes(_workshop._file(TRACK)) == before)
	await _hear()
	await _large()
	print("MUZIEK %s" % ("PASS" if _wrong == 0 else "FAIL (%d)" % _wrong))
	get_tree().quit(1 if _wrong else 0)


func _see() -> void:
	_check("the track is on the sheet", _sheet.visible and _on("Op de luit").x > 0.0)
	await _photo("1_quiet")
	await _click(_on("I luit: bas"))
	_check("a press on a part chooses it in the panels", _bench.screen.core.chosen() == _id(TRACK + ":I luit: bas"))
	_check("and opens it", _on("Line bas").x > 0.0)
	await _click(_on("B2"))
	_check("a press on a phrase chooses it", _bench.screen.core.chosen() == _id(TRACK + ":Op de luit/B2"))
	await _click(_on("Storm"))
	_check("a press on an act chooses it", _bench.screen.core.chosen() == _id(TRACK + ":Storm"))
	await _seek("I luit: wat")
	_check("what the panels choose is open on the sheet, also when it does not play", _on("Nothing to play here").x > 0.0)
	await _click(_on("Op de luit"))
	await _click(_on("I luit: bas"))
	await _photo("2_open")


func _change() -> void:
	# "1 _ _ _" "5- _ 6- _" "5- _ _ _" "1 _ 1- _"
	await _drag(_note(0), Vector2(0, -18))
	_is_bass(0, "2 _ _ _", "a note dragged two semitones up")
	await _press(KEY_Z, 0, true)
	_is_bass(0, "1 _ _ _", "undo")
	var second := _notes_on_grid()[1]
	await _drag(Vector2(second.end.x - 4.0, second.get_center().y), Vector2(-45.4, 0))
	_is_bass(1, "5- ~ 6- _", "its end dragged a beat back")
	await _drag(_note(1), Vector2(45.4, 0))
	_is_bass(1, "~ 5- 6- _", "a note dragged a beat on")
	await _click(_note(2))
	await _press(KEY_DELETE)
	_is_bass(1, "~ 5- ~ _", "Delete")
	var grid := _notes_on_grid()[1]
	await _drag(Vector2(grid.position.x + 45.4 + 8.0, grid.get_center().y), Vector2(4, 0))
	_is_bass(1, "~ 5- 5- ~", "a press on the grid adds a note")
	_check("the other bars are as they were", [_bass()[0], _bass()[2], _bass()[3]] == ["1 _ _ _", "5- _ _ _", "1 _ 1- _"])


func _type_in() -> void:
	await _click(_on("V vi"))
	await _press(KEY_A, 0, true)
	await _type("IV ii")
	await _press(KEY_ENTER)
	await _wait(4)
	_check("a typed chord is in the document", _phrase("A")["keys"]["chords"] == ["I", "IV ii", "V", "I"])
	await _click(_on("1 _ _ _"))
	await _press(KEY_A, 0, true)
	_said.clear()
	await _type("1 [3 5")
	await _press(KEY_ENTER)
	_check("a broken bar is refused in words: %s" % [_said], _said.size() == 1 and _bass()[0] == "1 _ _ _")
	await _press(KEY_A, 0, true)
	await _type("1 3 5 3")
	await _press(KEY_ENTER)
	await _wait(4)
	_is_bass(0, "1 3 5 3", "a typed bar")


func _more() -> void:
	await _click(_on("2"))
	await _click(_on("Add bar"))
	_check("a bar was added: %s %s" % [_bass(), _phrase("A")["keys"]], _bass().size() == 5 and _shown("5 bars"))
	await _click(_on("3"))
	await _click(_on("Remove"))
	_check("and taken away", _bass().size() == 4 and _shown("4 bars"))
	await _click(_on("+ Part"))
	await _wait(6)
	var new: Dictionary = _thing(_bench.screen.core.chosen())
	_check("a new part is chosen and has a line: %s" % [new.get("keys")], new.get("kind") == "part" and _on("Line line_1").x > 0.0)
	await _drag(_grid_middle(), Vector2(40, 0))
	_check("and takes a note", _notes_of("line_1").any(func(bar: String) -> bool: return bar != "~"))
	await _photo("3_new_part")
	await _click(_on("+ Phrase"))
	await _wait(6)
	_check("a new phrase is chosen", _thing(_bench.screen.core.chosen()).get("kind") == "phrase" and _shown("phrase_1"))
	await _click(_on("A"))


func _notes() -> void:
	await _click(_on("I luit: bas"))
	await _drag(_on("2"), Vector2(181, 0))
	await _click(_on("Leave a note"))
	_check("the bars and the part for a note: %s" % [_areas], _areas == [[[2, 3], [_id(TRACK + ":I luit: bas")]]])
	var rows := _petals()
	# The panels have begun a note about them, and have the keys until it is added.
	await _type("een loopje")
	await _press(KEY_ENTER)
	await _wait(8)
	var notes: Array = _ask({"do": "notes"})["notes"]
	_check("the note has the bars, and the part by its name: %s" % [notes], notes.size() == 1 and notes[0]["text"] == "een loopje"
			and notes[0]["at"] == TRACK + ":Op de luit/A" and notes[0]["bars"] == [2.0, 3.0] and notes[0]["parts"] == ["I luit: bas"])
	await _photo("3b_note")
	_check("an open note is an edge on the sheet", rows == 0 and _petals() == 1)


## Somebody else is in the same bar line while this person drags.
func _together() -> void:
	var line := _line_thing("bas")
	var from := _note(4)
	await _move(from)
	await _button(from, true)
	await _move(from + Vector2(0, -9), true)
	var theirs := _bass()
	theirs[3] = "1 _ 5- _"
	_other({"do": "change", "ops": [{"op": "set", "at": int(line["id"]), "key": "notes", "value": theirs}]})
	await _wait(3)
	await _move(from + Vector2(0, -18), true)
	await _button(from + Vector2(0, -18), false)
	await _wait(8)
	_check("a drag and somebody else's bar are both there: %s" % [_bass()], _bass()[3] == "1 _ 5- _" and _bass() != theirs)


func _hear() -> void:
	await _click(_on("B"))
	await _click(_on("A"))
	await _click(_on("I luit: bas"))
	var spel: Node = _sheet.spel
	var many_bars := 24 if ctx.headless else 6   # a window has no other clock than the real one
	for at: float in [0.0, 0.4, 0.8]:
		await _click(_on(["Op de luit", "De wind steekt op", "Storm"][int(at / 0.4)]))
		var mine: Array = []
		var games: Array = []
		var listen := func(state: Dictionary) -> void: mine.append([state["phrase"], state["bar"], spel.dirigent.written()])
		var game := Dirigent.new()
		var silent := StilOrkest.new()
		add_child(silent)
		game.note_down = true
		await _press(KEY_SPACE)
		spel.dirigent.stop()
		spel.dirigent.note_down = true
		spel.dirigent.bar_started.connect(listen)
		await _wait(2)
		await _press(KEY_SPACE)
		game.human = spel.dirigent.human
		game.progress = spel.dirigent.progress
		game.pressure = spel.dirigent.pressure
		game.rest = spel.dirigent.rest
		game.bar_started.connect(func(state: Dictionary) -> void: games.append([state["phrase"], state["bar"], game.written()]))
		game.start(load("res://modules/muziek/stukken/windeken.tres"), silent)
		await _wait(200)
		# The same track once more, as after a change of somebody: nothing else may sound.
		_sheet._refuse(spel.change(_sheet.Track.new(_sheet._thing)))
		for i in 60000:
			if mini(mine.size(), games.size()) >= many_bars:
				break
			await _wait(1)
		var many := mini(mine.size(), games.size())
		var wrong := -1
		for i in many:
			if wrong < 0 and str(mine[i]) != str(games[i]):
				wrong = i
		_check("the notes are those of the game, %d bars from progress %.1f" % [many, at], many >= many_bars and wrong < 0)
		if wrong >= 0:
			print("bar ", wrong, "\nmine  ", str(mine[wrong]).left(400), "\ngame  ", str(games[wrong]).left(400))
		await _press(KEY_SPACE)
		_check("Space stops it", not spel.is_playing())
		spel.dirigent.bar_started.disconnect(listen)
		game.stop()
		silent.queue_free()

	# Round in two bars.
	await _click(_on("Op de luit"))
	await _click(_on("A"))
	await _drag(_on("2"), Vector2(181, 0))
	await _click(_on("Loop"))
	await _press(KEY_SPACE)
	var been := {}
	for i in 60000:
		if spel.dirigent.state()["bar_count"] >= 5:
			break
		await _wait(1)
		var place: Array = spel.place()
		if not place.is_empty():
			been[floori(place[2])] = true
	_check("the loop stays in its bars: %s" % [been.keys()], been.keys() == [1, 2])
	_check("a line runs along", _sheet._line.visible)

	# A change while it plays is heard at the next bar, without a stop.
	var bars: Array = []
	var hear := func(_state: Dictionary) -> void: bars.append(spel.dirigent.written())
	spel.dirigent.bar_started.connect(hear)
	for i in 60000:
		if not bars.is_empty():
			break
		await _wait(1)
	var is_low := func(note: Array) -> bool: return note[2] == "luit" and note[3] < 52
	_check("the bass sounds", not bars[0].filter(is_low).is_empty())
	bars.clear()
	var theirs := _bass()
	theirs[1] = "~"
	theirs[2] = "~"
	_other({"do": "change", "ops": [{"op": "set", "at": int(_line_thing("bas")["id"]), "key": "notes", "value": theirs}]})
	var stopped := false
	for i in 60000:
		await _wait(1)
		stopped = stopped or not spel.is_playing()
		if stopped or bars.size() >= 3:
			break
	_check("a change of somebody else is heard from the next bar, without a stop", not stopped and bars.all(func(bar: Array) -> bool: return bar.filter(is_low).is_empty()))
	await _press(KEY_Z, 0, true)
	spel.dirigent.bar_started.disconnect(hear)
	await _click(_on("Mute"))
	_check("mute is for the conductor", spel.dirigent._muted.size() == 1)
	await _click(_on("Mute"))
	await _click(_on("Solo"))
	_check("solo mutes the others", spel.dirigent._muted.size() == _sheet._made().parts.size() - 1)
	await _click(_on("Solo"))
	await _click(_on("Loop"))


func _large() -> void:
	_check("it still plays", _sheet.spel.is_playing())
	var began := Time.get_ticks_usec()
	_sheet.open(LARGE)
	_sheet.core.tick(0.0)
	var opened := (Time.get_ticks_usec() - began) / 1000.0
	_check("it stops for another file", not _sheet.spel.is_playing())
	_bench.open_file(LARGE)
	await _wait(10)
	await _photo("5_large")
	await _click(_on("I strijkers, zang"))
	began = Time.get_ticks_usec()
	_sheet.core.key(_sheet._keys[KEY_SPACE], 0)
	_sheet.exchange()
	var started := (Time.get_ticks_usec() - began) / 1000.0
	var worst := 0.0
	var all := 0.0
	for i in 300:
		await _wait(1)
		began = Time.get_ticks_usec()
		_sheet._process(0.016)
		var took := (Time.get_ticks_usec() - began) / 1000.0
		worst = maxf(worst, took)
		all += took
	_check("the large track plays", _sheet.spel.is_playing())
	_sheet._drawing.free_layers()
	_sheet._drawing = Watched.new(_sheet, _sheet.core)
	var laid := 0.0
	for i in 60:
		_sheet.core.wheel(700.0, 600.0, 1.0 if i % 2 == 0 else -1.0, 0)
		_sheet.core.wheel(700.0, 600.0, 0.5 if i % 2 == 0 else -0.5, 1)
		_sheet.core.sounding(-1, -1, 0, 0)
		began = Time.get_ticks_usec()
		_sheet.core.tick(1000.0)
		laid += (Time.get_ticks_usec() - began) / 60000.0
		_sheet.queue_redraw()
		await _wait(1)
	# Only said, not checked: the clock of a busy machine is no test.
	_sheet._drawing.took.sort()
	print("[muziek] opens in %.1f ms; a frame while it plays %.3f ms, at most %.3f; when all is drawn anew %.3f ms to lay out and %.3f to draw %d rows" % [
		opened, all / 300.0, worst, laid, _sheet._drawing.took[_sheet._drawing.took.size() / 2], _sheet.core.rows().size() / 12])
	_check("it opens in half a second", opened < 500.0)
	await _photo("6_large_plays")
	began = Time.get_ticks_usec()
	_sheet.follow()
	print("[muziek] begins to play in %.1f ms, takes a change in while it plays in %.1f ms" % [started, (Time.get_ticks_usec() - began) / 1000.0])
	var spel: Node = _sheet.spel
	_sheet.get_parent().remove_child(_sheet)   # as when the match begins
	_check("nothing sounds when the bench is gone", not spel.is_playing() and AudioServer.get_bus_index(&"Muziekblad") < 0)
	_bench.sheet = null
	_sheet.queue_free()


# --- what is on the sheet ----------------------------------------------------

func _on(words: String) -> Vector2:
	var rows: PackedFloat64Array = _sheet.core.rows()
	var block: PackedByteArray = _sheet.core.words()
	for exact: bool in [true, false]:
		for at in range(0, rows.size(), 12):
			var text := block.slice(int(rows[at + 10]), int(rows[at + 11])).get_string_from_utf8() if int(rows[at]) == 3 else ""
			if text != "" and (text == words if exact else text.begins_with(words)):
				return Vector2(rows[at + 1] + 3.0, rows[at + 2] - 0.3 * rows[at + 8])
	_check("'%s' is on the sheet" % words, false)
	return Vector2(-100, -100)


func _shown(words: String) -> bool:
	return _sheet.core.words().get_string_from_utf8().contains(words)


## The notes of the open part, bar after bar.
func _notes_on_grid() -> Array[Rect2]:
	var rows: PackedFloat64Array = _sheet.core.rows()
	var out: Array[Rect2] = []
	for at in range(0, rows.size(), 12):
		if int(rows[at]) == 0 and rows[at + 4] == 8.0 and int(rows[at + 10]) == 2:
			out.append(Rect2(rows[at + 1], rows[at + 2], rows[at + 3], rows[at + 4]))
	return out


func _note(index: int) -> Vector2:
	var all := _notes_on_grid()
	return all[index].position + Vector2(5.0, 4.0) if index < all.size() else Vector2(-100, -100)


## In the notes of the open part, where nothing is yet.
func _grid_middle() -> Vector2:
	return Vector2(_on("Chords").x + 190.0, _on("Line line_1").y)


## The edges of notes: frames in petal.
func _petals() -> int:
	var rows: PackedFloat64Array = _sheet.core.rows()
	var petal := Array(Kern.names(_sheet.core.colour_names())).find("PETAL")
	var many := 0
	for at in range(0, rows.size(), 12):
		many += 1 if int(rows[at]) == 1 and int(rows[at + 6]) == petal else 0
	return many


func _phrase(words: String) -> Dictionary:
	return _thing(TRACK + ":Op de luit/" + words)


func _line_thing(words: String) -> Dictionary:
	return _thing(TRACK + ":Op de luit/A/" + words)


func _notes_of(words: String) -> Array:
	return _line_thing(words).get("keys", {}).get("notes", [])


func _bass() -> Array:
	return _notes_of("bas")


func _is_bass(bar: int, words: String, what: String) -> void:
	_check("%s: %s" % [what, _bass()[bar]], _bass()[bar] == words)


func _other(request: Dictionary) -> void:
	_workshop.ask(JSON.stringify(request), func(answer: String) -> void:
		_check("the other one's change goes in", JSON.parse_string(answer)["ok"]), "Bram")


func _drag(from: Vector2, by: Vector2) -> void:
	await _move(from)
	await _button(from, true)
	for i in 4:
		await _move(from + by * (i + 1) / 4.0, true)
	await _button(from + by, false)
	await _wait(5)
