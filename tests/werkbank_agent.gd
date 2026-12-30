extends "res://tests/werkbank_heel.gd"
## The agent beside you in the panels, with real mouse and key events: a question, a change that is
## taken back, one that is stopped, a program that breaks off, a note that it gets. Says AGENT PASS
## or FAIL. Run by tests/werkbank_agent.slarp, with tests/nep_agent.slarp for Claude Code; with --echt
## it is the real one, on a model that costs little, and only the short conversation of `_real`.

const HILL := FILE + ":place/Land/Westdonk"


func _module_start() -> void:
	_workshop = ctx.service(&"workshop")
	if ctx.args.has("echt"):
		_workshop.agent_model = "haiku"
	_wrong = int(ctx.session.get(WRONG, 0))
	match int(ctx.session.get(STAGE, 0)):
		0: _run()
		1: _in_match()
		2: _after()


func _run() -> void:
	while not _workshop.is_open():
		await get_tree().process_frame
	if ctx.headless:
		get_window().size = Vector2i(1600, 900)
	await _wait(90)
	_bench = get_tree().root.find_child("werkbank", true, false)
	if ctx.args.has("echt"):
		await _real()
	else:
		await _stand_in()
		await _ask_agent("Please wait for me")
		await _until(func() -> bool: return _sees("Dug a very long ditch"), "it works while everybody goes to a match")
		ctx.session[STAGE] = 1
		ctx.session[WRONG] = _wrong
		_workshop.try_file(FILE)
		return
	_end()


func _end() -> void:
	print("AGENT %s" % ("PASS" if _wrong == 0 else "FAIL (%d)" % _wrong))
	get_tree().quit(1 if _wrong else 0)


## It is stopped when the game ends, and not before: tests/werkbank_agent.slarp looks for it then.
func _in_match() -> void:
	await _wait(60)
	var talk: RefCounted = _workshop.conversation()
	_check("in the match it still works", _workshop.trying and talk.is_working() and not _is_gone(talk._pid))
	ctx.session[STAGE] = 2
	ctx.session[WRONG] = _wrong
	_workshop.back()


func _after() -> void:
	await _until(func() -> bool: return _workshop.is_open(), "back in the editor")
	await _wait(60)
	_bench = get_tree().root.find_child("werkbank", true, false)
	await _press(KEY_L, 0, true)
	await _wait(4)
	_check("the conversation is as it was", _sees("Please wait for me") and _sees("Working") and _sees("Stop"))
	FileAccess.open(str(ctx.args["begonnen"]) + ".pid", FileAccess.WRITE).store_string(str(_workshop.conversation()._pid))
	_end()


func _stand_in() -> void:
	await _press(KEY_L, 0, true)
	await _wait(20)
	await _photo("1_empty")
	await _ask_agent("How many waves are there")
	await _until(func() -> bool: return _sees("Stroe has six waves"), "a question gets its answer")
	_check("with what it looked at", _sees("Looked at Golven"))
	_check("only our tools, and no waiting", _begun(0).contains("--tools  --allowedTools mcp__werkplaats --disallowedTools mcp__werkplaats__wait_note"))
	await _photo("2_answer")

	# The agent changes something; the person takes back that change alone.
	var before: float = _keys(_id(HILL))["height"]
	var set_of := [0]
	_workshop.ask(JSON.stringify({"do": "change", "why": "Raised the hill", "ops": [{"op": "set", "at": HILL, "key": "height", "value": 3.5}]}),
			func(answer: String) -> void: set_of[0] = int(JSON.parse_string(answer)["set"]), "claude-code")
	await _until(func() -> bool: return set_of[0] > 0, "the agent changes the hill")
	await _ask_agent("Make set %d of it" % set_of[0])
	await _until(func() -> bool: return _sees("Raised the hill to 3.5 m") and _sees("Undo"), "its change has an Undo of its own")
	await _photo("3_change")
	await _click(_spot("Undo", 0.7))
	await _until(func() -> bool: return _keys(_id(HILL))["height"] == before and _sees("Undone"), "which takes it back")
	await _photo("4_undone")
	await _press(KEY_Z, 0, true, true)
	await _until(func() -> bool: return _keys(_id(HILL))["height"] == 3.5 and not _sees("Undone"), "Redo puts it back, and the line knows")

	# It hangs, and the person stops it.
	await _ask_agent("Please wait for me")
	await _until(func() -> bool: return _sees("Dug a very long ditch") and _sees("Working"), "it works")
	await _photo("5_working")
	await _ask_agent("And this too")
	_check("one question at a time, and nothing is lost", _sees("The agent is still busy") and _sees("And this too"))
	var pid: int = _workshop.conversation()._pid
	await _click(_spot("Stop", 0.7))
	await _until(func() -> bool: return _sees("Stopped.") and _sees("Dug a very long ditch · no answer") and not _sees("Working"), "Stop stops it, and says what nobody knows")
	_check("the program is gone", _is_gone(pid))
	await _photo("6_stopped")
	await _press(KEY_L, 0, true)
	await _press(KEY_ENTER)
	await _until(func() -> bool: return _sees("Done."), "the next question works")
	_check("in the same conversation", _begun(1).contains("--resume 11111111-2222-4333-8444-555555555555"))

	# It breaks off by itself.
	await _ask_agent("Now break")
	await _until(func() -> bool: return _sees("Claude Code stopped by itself: out of"), "a program that ends says why")
	await _photo("7_broken_off")
	await _click(_spot("Try again", 0.7))
	await _until(func() -> bool: return _begun(2) != "" and not _workshop.conversation().is_working(), "Try again asks the same again")
	_workshop.ask_agent("log " + "all that it said ".repeat(20000), "")
	await _until(func() -> bool: return not _workshop.conversation().is_working(), "a long text goes through")
	_check("whole", _sees("I read 34"))
	await _ask_agent("Show me a picture")
	await _until(func() -> bool: return _sees("That is how it looks."), "a picture of three megabytes goes through")

	# A note goes to the agent.
	await _click(_spot("Notes", 0.7))
	_workshop.ask(JSON.stringify({"do": "note", "at": HILL, "text": "Hier is het te kaal: zet er wat wilgen neer."}))
	await _until(func() -> bool: return _sees("Hier is het te kaal"), "a note")
	await _click(_spot("Hier is het te kaal", 0.7))
	await _wait(10)
	await _photo("8_note")
	var number := int(_ask({"do": "notes"})["notes"][-1]["note"])
	await _click(_spot("Ask agent", 0.7))
	await _until(func() -> bool: return _sees("Do note %d." % number) and _sees("Done."), "goes to the agent with one press")

	await _click(_spot("New chat", 0.7))
	await _until(func() -> bool: return _sees("Nothing asked yet"), "a new chat is empty")
	await _ask_agent("Hello")
	await _until(func() -> bool: return _sees("Done."), "and begins")
	_check("without the old one", not _begun(-1).contains("--resume"))

	# Agents may not join any more, in the middle of its work.
	await _ask_agent("Please wait for me")
	await _until(func() -> bool: return _sees("Dug a very long ditch"), "it works again")
	pid = _workshop.conversation()._pid
	_workshop.let_agents(false)
	await _until(func() -> bool: return _sees("Agents may not join this session."), "with the switch off there is nobody to ask")
	_check("and its program is gone", _is_gone(pid) and _workshop.conversation() == null)
	await _photo("9_not_allowed")
	await _click(_spot("Let agents join", 0.7))
	await _until(func() -> bool: return _sees("Send") and _sees("Stopped, because agents may not join"), "and the button brings it back, with what was said")


## One thing that it does here, as anybody would ask it, and that is taken back.
func _real() -> void:
	await _seek("Westdonk")
	await _press(KEY_L, 0, true)
	var before: float = _keys(_id(HILL))["height"]
	await _ask_agent("Make this hill twice as high, please.")
	await _wait(60)
	await _photo("echt_1_working")
	await _over()
	_check("the real one changed the hill: %s" % _keys(_id(HILL))["height"], is_equal_approx(_keys(_id(HILL))["height"], before * 2.0))
	await _photo("echt_2_done")
	await _click(_spot("Undo", 0.7))
	await _until(func() -> bool: return _keys(_id(HILL))["height"] == before, "and one press takes that back")
	var note := [0]
	_workshop.ask(JSON.stringify({"do": "note", "at": HILL, "text": "Zet hier drie wilgen bij elkaar."}), func(answer: String) -> void: note[0] = int(JSON.parse_string(answer)["note"]))
	await _click(_spot("Notes", 0.7))
	await _until(func() -> bool: return _sees("Zet hier drie"), "a note")
	await _click(_spot("Zet hier drie", 0.7))
	await _wait(10)
	await _click(_spot("Ask agent", 0.7))
	await _over()
	await _wait(20)
	await _photo("echt_3_note")
	_check("the note is done", _ask({"do": "notes"})["notes"].any(func(one: Dictionary) -> bool: return int(one["note"]) == note[0] and one["state"] == "done"))
	print("[heel] what it has: ", _workshop.conversation().rows().get_string_from_utf8())


func _over() -> void:
	for i in 60 * 120:
		if not _workshop.conversation().is_working():
			return
		await get_tree().process_frame
	_check("it is ready within two minutes", false)


func _ask_agent(words: String) -> void:
	await _press(KEY_L, 0, true)
	await _type(words)
	await _press(KEY_ENTER)
	await _wait(3)


func _begun(which: int) -> String:
	var lines := FileAccess.get_file_as_string(ctx.args["begonnen"]).split("\n", false)
	# The rules for the agent have lines of their own: each start has one with its flags in it.
	var starts: Array = Array(lines).filter(func(line: String) -> bool: return line.begins_with("-p "))
	if starts.is_empty() or which >= starts.size():
		return ""
	var last := FileAccess.get_file_as_string(ctx.args["begonnen"])
	return "-p " + last.split("\n-p ", false)[which].trim_prefix("-p ")


func _is_gone(pid: int) -> bool:
	return pid > 0 and OS.execute("kill", ["-0", str(pid)]) != 0


## Is a text on the panels that has these words in it? A long one stands there in pieces.
func _sees(words: String) -> bool:
	var rows: PackedFloat64Array = _bench.screen.core.rows()
	var block: PackedByteArray = _bench.screen.core.words()
	var all := ""
	for at in range(0, rows.size(), 12):
		if int(rows[at]) == 3:
			all += block.slice(int(rows[at + 10]), int(rows[at + 11])).get_string_from_utf8() + " "
	return all.replace("  ", " ").contains(words)
