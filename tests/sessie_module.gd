extends "res://core/module.gd"
## Host, client and a later joiner work in one document: each changes it, an agent
## comes in over the door for agents, a file is changed from outside, and at the end
## all three have the same text with the same ids, and so has the disk. Run by
## tests/sessie_net.slarp, in the ruleset of the workshop with a copy of
## tests/sessie_wereld/.
##
## Host:   --sessie=host     changes a hill, lets an agent in with and without the
##                           key, changes a file on disk, and compares everybody's
##                           digest. Prints SESSIE PASS or FAIL.
## Client: --sessie=client   changes the same hill, is refused a wrong change, undoes.
## Late:   --sessie=late     comes when all that has happened, and adds a thing.

const ERF := "thuis/erf"
const WEST := "thuis/erf:place/Land/West"

var _role := "host"
var _failed := false
var _workshop: Object
var _digests := {}    # name -> digest
var _late_done := false


func _module_setup() -> void:
	_role = str(ctx.args.get("sessie", "host"))
	ctx.net.on_event(&"sessie:digest", func(_from: int, said: Variant) -> void: _digests[said[0]] = said[1])
	ctx.net.on_event(&"sessie:late", func(_from: int, _said: Variant) -> void: _late_done = true)
	ctx.net.on_host_event(&"sessie:end", func(_from: int, _said: Variant) -> void: _give_digest())


func _module_start() -> void:
	_workshop = ctx.service(&"workshop")
	call("_run_" + _role)


func _run_host() -> void:
	await _until(func() -> bool: return _reads(WEST, "radius") == 12.5, "the document opens")
	_expect((await _ask({"do": "change", "why": "wider", "ops": [{"op": "set", "at": WEST, "key": "radius", "value": 14.0}]})).get("ok"), "the host changes a hill")
	await _until(func() -> bool: return ctx.net.ready_peers().size() == 2, "the client comes")
	await _until(func() -> bool: return _reads(WEST, "height") == 3.5, "the client changes it too")
	await _agent()
	# Somebody saves the file in an editor of their own.
	var path := str(ctx.args["wereld"]).path_join(ERF + ".slarp")
	var text := FileAccess.get_file_as_string(path)
	_expect(text.contains("; the low one") and text.contains("radius 14"), "the change is on disk, with the comment")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(text.replace("; the low one", "; the wide one").replace("radius 9.0", "radius 9.5"))
	out.close()
	await _until(func() -> bool: return _reads("thuis/erf:place/Land/Oost", "radius") == 9.5, "what changed on disk comes in")
	await _until(func() -> bool: return _late_done, "the late joiner is done")
	ctx.net.broadcast(&"sessie:end")
	await _until(func() -> bool: return _digests.size() == 3, "three digests")
	var mine: String = _digests.get("host", "")
	_expect(mine != "" and _digests.get("client") == mine and _digests.get("late") == mine, "everybody has the same document: %s" % [_digests])
	var now := FileAccess.get_file_as_string(path)
	_expect(now == (await _ask({"do": "text", "at": ERF})).get("text"), "the disk has it too")
	_expect(now.contains("; the wide one"), "a comment from outside stays")
	await _until(func() -> bool: return ctx.net.ready_peers().size() == 1, "the others have left")
	print("SESSIE %s" % ("FAIL" if _failed else "PASS"))
	get_tree().quit(1 if _failed else 0)


func _run_client() -> void:
	await _until(func() -> bool: return _reads(WEST, "radius") == 14.0, "the client gets what was changed before it came")
	_expect((await _ask({"do": "change", "ops": [{"op": "set", "at": WEST, "key": "height", "value": 9.0}]})).get("ok"), "the client changes a hill")
	_expect((await _ask({"do": "undo"})).get("ok"), "and takes it back")
	_expect(_reads(WEST, "height") == 1.7, "its height is what it was")
	var wrong := await _ask({"do": "change", "ops": [
		{"op": "set", "at": WEST, "key": "height", "value": 5.0},
		{"op": "set", "at": WEST, "key": "radius", "value": 9000.0}]})
	_expect(not wrong.get("ok") and str(wrong.get("why", "")) != "", "too wide is refused: %s" % wrong.get("why"))
	_expect(_reads(WEST, "height") == 1.7, "and nothing of it is done")
	_expect((await _ask({"do": "change", "ops": [{"op": "set", "at": WEST, "key": "height", "value": 3.5}]})).get("ok"), "the client changes it for good")


func _run_late() -> void:
	await _until(func() -> bool: return _reads(WEST, "height") == 3.5, "the late joiner gets it all")
	await _until(func() -> bool: return _reads("thuis/erf:place/Land/Oost", "radius") == 9.5, "and what comes after")
	var made := await _ask({"do": "change", "ops": [{"op": "add", "in": "thuis/erf:place/Land", "text": "(heuvel \"Laat\"  at [0 0 -30]  radius 6.0)"}]})
	_expect(made.get("ok") and made.get("ids", []).size() == 1, "the late joiner adds a hill")
	_expect(_reads("thuis/erf:place/Land/Laat", "radius") == 6.0, "and has it")
	ctx.net.send_to_host(&"sessie:late")


## An agent, over the door for agents.
func _agent() -> void:
	var door: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(ctx.args["wereld"]).get_base_dir().path_join(".werkplaats/deur.json")))
	if not _expect(door is Dictionary, "the door says where it is"):
		return
	_expect(await _knock(door, "no key", {"do": "look"}) == null, "without the key nobody comes in")
	var seen: Variant = await _knock(door, door["key"], {"do": "look", "at": WEST})
	_expect(seen is Dictionary and seen.get("ok") and seen["thing"]["name"] == "West", "an agent looks")
	var done: Variant = await _knock(door, door["key"], {"do": "change", "on": int(seen["rev"]), "ops": [{"op": "set", "at": "thuis/erf:place/Poort", "key": "strength", "value": 3.0}]})
	_expect(done is Dictionary and done.get("ok"), "an agent changes a lamp: %s" % [done])
	var sets: Array = (await _ask({"do": "since", "rev": int(seen["rev"])})).get("sets", [])
	_expect(sets.size() == 1 and str(sets[0]["who"]).begins_with("claude"), "and it says who did: %s" % [sets])


func _knock(door: Dictionary, key: String, request: Dictionary) -> Variant:
	var peer := StreamPeerTCP.new()
	peer.connect_to_host("127.0.0.1", int(door["port"]))
	var heard := PackedByteArray()
	var told := false
	for i in 600:
		peer.poll()
		if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			if not told:
				told = true
				peer.put_data((JSON.stringify({"key": key, "who": "claude", "request": JSON.stringify(request)}) + "\n").to_utf8_buffer())
			if peer.get_available_bytes() > 0:
				heard.append_array(peer.get_data(peer.get_available_bytes())[1])
			if heard.has(10):
				return JSON.parse_string(heard.get_string_from_utf8())
		elif told:
			return null
		await get_tree().process_frame
	return null


## Everything this peer has: the text of every file, and the ids of the things in one.
func _give_digest() -> void:
	var all := ""
	for file: Dictionary in (await _ask({"do": "look"})).get("files", []):
		all += str(file["path"]) + str((await _ask({"do": "text", "at": file["path"]})).get("text"))
	all += JSON.stringify((await _ask({"do": "look", "at": ERF})).get("thing"))
	ctx.net.send_to_host(&"sessie:digest", [_role, all.sha256_text()])
	if _role == "host":
		return
	for i in 30:
		await get_tree().physics_frame
	get_tree().quit(1 if _failed else 0)


func _ask(request: Dictionary) -> Dictionary:
	var got: Array = []
	_workshop.ask(JSON.stringify(request), func(answer: String) -> void: got.append(JSON.parse_string(answer)))
	while got.is_empty():
		await get_tree().process_frame
	return got[0]


## A number as this peer sees it now, or null.
func _reads(at: String, key: String) -> Variant:
	var got: Array = []
	if _workshop.revision() < 0:
		return null
	if not _workshop.is_open():
		return null
	_workshop.ask(JSON.stringify({"do": "look", "at": at}), func(answer: String) -> void: got.append(JSON.parse_string(answer)))
	return got[0]["thing"]["keys"].get(key) if not got.is_empty() and got[0].get("ok") else null


func _until(what: Callable, label: String) -> void:
	for i in 1200:
		if what.call():
			_expect(true, label)
			return
		await get_tree().physics_frame
	_expect(false, label)


func _expect(good: Variant, label: String) -> bool:
	print("[sessie] %s %s" % ["ok  " if good else "FAIL", label])
	if not good:
		_failed = true
	return bool(good)
