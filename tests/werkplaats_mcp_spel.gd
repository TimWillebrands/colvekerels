extends "res://core/module.gd"
## The person in the game of tests/werkplaats_mcp.gd: does what stands in the file `doe` in
## --place, and says in `zegt` how that went. It is there in the editor and in the match.

const DIE := "mcp_die"

var _workshop: Object
var _place := ""
var _busy := false


func _module_setup() -> void:
	_place = str(ctx.args["place"])
	ctx.bus.on(&"workshop.changed", _on_changed)


func _module_start() -> void:
	_workshop = ctx.service(&"workshop")


func _process(_delta: float) -> void:
	var file := _place.path_join("doe")
	if _busy or _workshop == null or not _workshop.is_open() or not FileAccess.file_exists(file):
		return
	var what: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	# In the editor the file has to stand there first; a track never does.
	var view := ctx.service(&"workshop_view")
	if not _workshop.trying and (view == null or view.world.follower.root == null and what["do"] != "open"):
		return
	DirAccess.remove_absolute(file)
	_busy = true
	var said: Dictionary = await _do(what)
	var out := FileAccess.open(_place.path_join("zegt.nieuw"), FileAccess.WRITE)
	out.store_string(JSON.stringify(said))
	out.close()
	DirAccess.rename_absolute(_place.path_join("zegt.nieuw"), _place.path_join("zegt"))
	_busy = false
	if what["do"] == "quit":
		get_window().close_requested.emit()
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		get_tree().quit()


func _do(what: Dictionary) -> Dictionary:
	var view := ctx.service(&"workshop_view")
	match what["do"]:
		"tell":
			var sets: Array = _ask({"do": "since", "rev": int(what["rev"])}).get("sets", [])
			return {"thing": _ask({"do": "look", "at": what["at"], "deep": 0}).get("thing"), "last": sets[-1] if not sets.is_empty() else null,
					"people": _workshop.people(), "says": _workshop._note.text if _workshop._note != null else ctx.session.get("mcp_said", ""),
					"trying": _workshop.trying, "open": view.open_path() if view != null else "",
					"eye": _row(view.world.eye.global_position) if view != null else null}
		"undo":
			return _ask({"do": "undo", "set": int(what["set"])})
		"notes":
			return _ask({"do": "notes"})
		"note":
			var request := {"do": "note", "at": what["at"], "text": what["text"]}
			if what.has("strokes"):
				request["strokes"] = what["strokes"]
			return _ask(request)
		"die at":
			ctx.session[DIE] = what["why"]
		"open":
			view.open_file(what["path"])
			await get_tree().create_timer(0.5).timeout
		"choose":
			view.world.choose([int(_ask({"do": "look", "at": what["at"], "deep": 0})["thing"]["id"])])
		"find":
			for id: int in view.world.follower.ids():
				if str(view.world.follower.builder.thing_of(id)["keys"].get("model", "")) == what["model"]:
					return {"at": _ask({"do": "look", "at": id, "deep": 0})["thing"]["at"]}
		"stand":
			view.world.eye.look(_at(what["from"]), _at(what["to"]))
			return {"eye": _row(view.world.eye.global_position)}
		"break":
			for i in int(what["times"]):
				push_error("broken on purpose %d %s" % [i, "x".repeat(400)])
		"agents":
			_workshop.let_agents(what["on"])
			await get_tree().process_frame
			return {"people": _workshop.people(), "agents": _workshop.agents()}
		"key":
			var key := InputEventKey.new()
			key.keycode = OS.find_keycode_from_string(what["key"])
			key.physical_keycode = key.keycode
			key.pressed = true
			Input.parse_input_event(key)
	return {}


## Just as abrupt as a crash: the change is done and saved, and nobody was told.
func _on_changed(_data: Dictionary) -> void:
	var sets: Array = _ask({"do": "since", "rev": _workshop.revision() - 1}).get("sets", [])
	if ctx.session.has(DIE) and not sets.is_empty() and sets[-1]["why"] == ctx.session[DIE]:
		OS.kill(OS.get_process_id())
		while true:
			pass


func _ask(request: Dictionary) -> Dictionary:
	var got: Array = [{}]
	_workshop.ask(JSON.stringify(request), func(answer: String) -> void: got[0] = JSON.parse_string(answer))
	return got[0]


static func _at(told: Array) -> Vector3:
	return Vector3(told[0], told[1], told[2])


static func _row(at: Vector3) -> Array:
	return [at.x, at.y, at.z]
