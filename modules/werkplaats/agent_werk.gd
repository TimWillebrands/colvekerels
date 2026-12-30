extends Node
## What an agent can ask of a game that runs, next to the requests of the document
## (docs/werkplaats.md, "Agents in the game"): picture, see, play, stop, state, and
## wait_note. Everything else goes to the session as it came.
##
## An answer is one object of JSON with "ok", and "why" when that is false.

const Context = preload("res://core/context.gd")
const Agentdeur = preload("res://modules/werkplaats/agentdeur.gd")
const Agentoog = preload("res://modules/werkplaats/agentoog.gd")
const Fouten = preload("res://modules/werkplaats/agent_fouten.gd")

## In `ctx.session`: who listens for errors (Fouten), and what the last match came to.
const ERRORS := "werkplaats_fouten"
const LAST := "werkplaats_stand"
const NOTES := "{\"do\":\"notes\",\"state\":\"open\"}"
const FRAMES := 120
const OPEN_FIRST := "%s is not open in the game: %s is. A picture is of the open file. Look at the text, or ask the person to open it."

var _ctx: Context
var _workshop: Object
var _door: Agentdeur
var _frames := PackedFloat64Array()
var _at := 0
var _seconds := 0.0
var _through := {}      # wave -> how many came through
var _making: Array[Callable] = []   # who waits for a picture


func _init(ctx: Context, workshop: Object, door: Agentdeur) -> void:
	name = "Agenten"
	_ctx = ctx
	_workshop = workshop
	_door = door
	ctx.bus.on(&"workshop.changed", _on_changed)
	ctx.bus.on(&"waves.lost", _on_lost)


## The end of this match, while its services are still there.
func stop() -> void:
	if _workshop.trying:
		_ctx.session[LAST] = _match_state()
	for done in _making:
		_no(done, "Everybody went to a match or back. Ask again.")
	_making.clear()


func ask(request: String, who: String, done: Callable) -> void:
	var read: Variant = JSON.parse_string(request)
	var what: Dictionary = read if read is Dictionary else {}
	match what.get("do"):
		"picture":
			_picture(what, done)
		"see":
			_see(done)
		"state":
			_state(done)
		"play":
			_play(what, who, done)
		"stop":
			_stop(who, done)
		"wait_note":
			_door.waiting.append([Time.get_ticks_msec() + int(clampf(float(str(what.get("seconds", 50))), 0.0, 3600.0) * 1000.0), done])
			_on_changed({})
		_:
			if _workshop.is_open():
				_workshop.ask(request, done, who)
			else:
				_no(done, "The game has no document open.")


static func _yes(done: Callable, more: Dictionary) -> void:
	done.call(JSON.stringify({"ok": true}.merged(more), "", false))


static func _no(done: Callable, why: String) -> void:
	done.call(JSON.stringify({"ok": false, "why": why}, "", false))


# --- waiting for a note ----------------------------------------------------

func _on_changed(_data: Dictionary) -> void:
	if _door.waiting.is_empty() or not _workshop.is_open():
		return
	_workshop.ask(NOTES, func(answer: String) -> void:
		var read: Variant = JSON.parse_string(answer)
		if read is Dictionary and not (read.get("notes", []) as Array).is_empty():
			_answer_waiting(func(_one: Array) -> bool: return true, answer))


func _answer_waiting(which: Callable, answer: String) -> void:
	var now: Array = _door.waiting.filter(which)
	_door.waiting = _door.waiting.filter(func(one: Array) -> bool: return not now.has(one))
	for one: Array in now:
		(one[1] as Callable).call(answer)


func _process(delta: float) -> void:
	_seconds += delta
	if _frames.size() < FRAMES:
		_frames.append(delta * 1000.0)
	else:
		_frames[_at] = delta * 1000.0
		_at = (_at + 1) % FRAMES
	if not _door.waiting.is_empty():
		var now := Time.get_ticks_msec()
		_answer_waiting(func(one: Array) -> bool: return one[0] <= now, "{\"ok\":true,\"notes\":[]}")


# --- the match -------------------------------------------------------------

func _play(what: Dictionary, who: String, done: Callable) -> void:
	var path := str(what.get("at", ""))
	var view := _view()
	if path == "" and view != null:
		path = view.open_path()
	if path == "":
		_no(done, "Say which level: at.")
		return
	_workshop.try_file(path, func(why: String) -> void:
		if why == "":
			_yes(done, {"file": path})
		else:
			_no(done, why), who)


func _stop(who: String, done: Callable) -> void:
	if not _workshop.trying:
		_no(done, "No match is running.")
		return
	_workshop.back(who)
	_yes(done, {})


func _on_lost(data: Dictionary) -> void:
	var waves := _ctx.service(&"waves")
	var wave := str(waves.wave()) if waves != null else "0"
	_through[wave] = int(_through.get(wave, 0)) + int(data.get("lost", 1))


func _state(done: Callable) -> void:
	if _workshop.trying:
		_yes(done, {"playing": true}.merged(_match_state()))
		return
	var more := {"playing": false, "frame": _frame()}
	if _ctx.session.has(LAST):
		more["last"] = _ctx.session[LAST]
	_yes(done, more)


func _match_state() -> Dictionary:
	var now := {"file": _workshop.tried_file(), "seconds": roundi(_seconds), "frame": _frame()}
	var waves := _ctx.service(&"waves")
	if waves != null:
		now["phase"] = PHASES.get(waves.phase(), str(waves.phase()))
		now["wave"] = waves.wave()
		now["waves"] = waves.wave_count()
		now["lives"] = waves.lives()
		now["lives_at_start"] = waves.lives_max()
		now["came_through"] = _through
	var mobs := _ctx.service(&"mobs")
	if mobs != null and mobs.has_method(&"ids"):
		now["spirits"] = mobs.ids().size()
	var heard: Fouten = _ctx.session.get(ERRORS)
	if heard != null:
		now["errors"] = heard.found()
		if heard.more() > 0:
			now["more_errors"] = heard.more()
	return now


## The words of the director, for who does not know its Dutch.
const PHASES: Dictionary[StringName, String] = {&"wacht": "waiting", &"eb": "between waves", &"vloed": "wave", &"gewonnen": "won", &"verloren": "lost"}


## Milliseconds from one frame to the next, of the last two seconds.
func _frame() -> Dictionary:
	if _frames.is_empty():
		return {}
	var all := _frames.duplicate()
	all.sort()
	return {"ms": snappedf(all[all.size() / 2], 0.1), "slowest_ms": snappedf(all[-1], 0.1)}


# --- what the person sees --------------------------------------------------

func _view() -> Object:
	return _ctx.service(&"workshop_view")


func _see(done: Callable) -> void:
	var people: Array = _workshop.people().map(func(one: Dictionary) -> Dictionary:
		return {"name": one["name"], "agent": one.get("agent", false)})
	if _workshop.trying:
		_yes(done, {"playing": true, "file": _workshop.tried_file(), "people": people})
		return
	var view := _view()
	if view == null:
		_no(done, "This game has no window, so nobody looks at anything.")
		return
	var more := {"playing": false, "file": view.open_path(), "people": people, "chosen": []}
	var world: Node3D = view.world
	if world.follower.root != null:
		var eye: Camera3D = world.eye
		more["eye"] = Agentoog._row(eye.global_position)
		more["look"] = Agentoog._row(eye.around)
	for id: int in _chosen(view):
		var thing := _look(id)
		if not thing.is_empty():
			more["chosen"].append({"id": id, "at": thing["at"], "kind": thing["kind"], "name": thing["name"]})
	_yes(done, more)


## The panels also know a wave or a rule that is in no place of the world.
func _chosen(view: Object) -> Array:
	var ids: Array = (view.world.chosen() as Array).duplicate()
	if ids.is_empty() and view.screen != null and view.screen.core != null:
		var one: int = view.screen.core.chosen()
		if one > 0:
			ids.append(one)
	return ids


func _look(at: Variant) -> Dictionary:
	var got: Array = [{}]
	_workshop.ask(JSON.stringify({"do": "look", "at": int(at) if at is float else at, "deep": 0}), func(answer: String) -> void: got[0] = JSON.parse_string(answer))
	return got[0].get("thing", {}).merged({"why": str(got[0].get("why", ""))}) if got[0].get("ok", false) else {}


func _note(number: int) -> Dictionary:
	var got: Array = [{}]
	_workshop.ask("{\"do\":\"notes\"}", func(answer: String) -> void: got[0] = JSON.parse_string(answer))
	for note: Dictionary in got[0].get("notes", []):
		if int(note["note"]) == number:
			return note
	return {}


func _picture(what: Dictionary, done: Callable) -> void:
	if _ctx.headless or DisplayServer.get_name() == "headless":
		_no(done, "This game has no window, so it cannot make a picture.")
		return
	if _workshop.trying:
		_no(done, "A match is running, and a picture is of the file in the editor. Say stop first, or ask for the state.")
		return
	var view := _view()
	var open: String = view.open_path() if view != null else ""
	if open == "":
		_no(done, "No file is open in the game.")
		return
	var id := 0
	var box: Variant = null
	if what.get("note") != null:
		var note := _note(int(what["note"]))
		var rows: Variant = note.get("strokes")
		if note.is_empty():
			_no(done, "There is no such note.")
			return
		if not str(note.get("at", "")).get_slice(":", 0) == open:
			_no(done, OPEN_FIRST % [str(note.get("at", "")).get_slice(":", 0), open])
			return
		if not (rows is Array) or rows.is_empty():
			_no(done, "That note has no painted area. Ask for a picture at %s." % note.get("at", ""))
			return
		var points := PackedVector3Array()
		for row: Array in rows:
			points.append(Vector3(row[0] - row[3], row[1], row[2] - row[3]))
			points.append(Vector3(row[0] + row[3], row[1] + 1.0, row[2] + row[3]))
		box = Agentoog.box_of(points)
	elif what.get("at") != null:
		var thing := _look(what["at"])
		if thing.is_empty():
			_no(done, "There is no such thing: at.")
			return
		var file := str(thing["at"]).get_slice(":", 0)
		if file != open:
			_no(done, OPEN_FIRST % [file, open])
			return
		id = int(thing["id"])
	var world: Node3D = view.world
	if world.follower.root == null:
		_no(done, "%s is nothing that stands in the world, such as a track: there is nothing to see. Read its text." % open)
		return
	if id != 0 and not (world.follower.builder.node_of(id) is Node3D):
		if id != int(_look(open).get("id", -1)):
			_no(done, "That stands in no place, such as a wave or a rule: there is nothing to see.")
			return
		id = 0
	_making.append(done)
	var made: Dictionary = await Agentoog.picture(world, what, id, box)
	# stop() answered already when everybody left in the meantime.
	if not _making.has(done):
		return
	if made.has("why"):
		_making.erase(done)
		_no(done, made["why"])
		return
	# To make the PNG takes longer than to draw it, so that happens beside the game.
	var png: Array = [""]
	var task := WorkerThreadPool.add_task(func() -> void: png[0] = Marshalls.raw_to_base64((made["image"] as Image).save_png_to_buffer()))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	if not _making.has(done):
		return
	_making.erase(done)
	# The picture goes last: tools/werkplaats_mcp.slarp cuts it off there.
	done.call("%s,\"png\":\"%s\"}" % [JSON.stringify({"ok": true, "file": open, "eye": made["eye"], "look": made["look"], "mist": made["mist"]}, "", false).trim_suffix("}"), png[0]])
