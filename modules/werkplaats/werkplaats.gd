extends "res://core/module.gd"
## The session of the workshop (docs/werkplaats.md): it holds the document and passes
## requests and answers between everybody in it. The document itself is SlarpWorkshop.
##
## The host has the document. Every other peer has a copy that follows it: it began
## with the same files and does the same requests in the same order, so it has the
## same things with the same ids, and answers questions by itself. Only what changes
## something goes to the host.
##
## Service "workshop":
##   ask(request, done, who = "")       a request as JSON text; `done(answer)` gets the answer, also JSON
##   is_open() -> bool                  this peer has the document
##   revision() -> int
##   my_name() -> String
##   people() -> Array of {peer, name}, and behind them the agents: {peer: 0, name, agent: true}
##   names() -> {sort: [word, ...]}     what a word in the document can be: the models,
##                                      the spirits, the letters
##   try_file(path, done, who = "")     everybody goes to a match made from this level;
##                                      `done(why)`: why that cannot be, or ""
##   back(who = "")                     and back to the workshop
##   tried_file() -> String             the file of the match that is tried
##   can_invite() -> bool               this peer is the host, and others can come in
##   invite(done, over = "")            opens the session for friends: over "steam" or over
##                                      the "network", and Steam goes first when it runs.
##                                      `done(words, good)` says what to do now. The
##                                      invitation is on the clipboard then
##   agents() -> int                    1: agents may come in, 0: they may not, -1: that is not for
##                                      this peer to say
##   let_agents(on)                     host: opens or shuts the door for them
##   conversation() -> Agentgesprek     with the agent beside this person, or null when agents cannot
##                                      come in here
##   agent_lacks() -> String            why this computer has no agent to ask, or ""
##   ask_agent(words, about)            asks it; `about` says what is open and chosen
##   put_out(peer)                      host: this one leaves, and the old invitation is
##                                      worth nothing any more
##   leave()                            this person goes to the start menu; for a host that
##                                      ends the session. The files are saved
## Bus, on every peer:
##   "workshop.opened" {}                the document is there
##   "workshop.changed" {"rev"}          somebody changed something; ask "since"
##   "workshop.people" {}                somebody came or went
## Bus, only here:
##   "workshop.talk" {}                  there is something new in the conversation

const Agentdeur = preload("res://modules/werkplaats/agentdeur.gd")
const Agentwerk = preload("res://modules/werkplaats/agent_werk.gd")
const Agentgesprek = preload("res://modules/werkplaats/agentgesprek.gd")
const Bericht = preload("res://modules/werkplaats/agent_bericht.gd")
const Wereldboek = preload("res://modules/werkplaats/wereldboek.gd")

## Where the words come from that name something outside the document: folder and ending.
## The document knows its own: levels, tracks, prefabs.
const NAMED: Dictionary[String, Array] = {
	"model": [["res://modellen", ".glb"], ["res://sfeer", ".tscn"]],
	"geest": [["res://modules/geesten/soorten", ".tres"]],
	"letter": [["res://sfeer/papier/letters", ".ttf"], ["res://sfeer/papier/letters", ".tres"]],
	"kaart": [["res://veldtochten", ".jpg"]],
	"gemoed": [["res://modules/muziek/gemoederen", ".tres"]],
	"stem": [["res://modules/muziek/stemmen", ".tres"]],
	"klank": [["res://modules/muziek/klanken", ".tres"]],
}

const KEPT := "werkplaats"
const TRIED := "werkplaats_proef"
const HERE := "werkplaats"
const THERE := "werkplaats_proef"
## More of what `ctx.session` keeps: the door for agents, the conversation with one of them, who came to this match or back
## from it, who was here, and where this person looked.
const DOOR := "werkplaats_deur"
const TALK := "werkplaats_gesprek"
const WENT := "werkplaats_ging"
const AGENTS_IN := "werkplaats_agenten"
const WHO_WAS := "werkplaats_wie"
const VIEW := "werkplaats_blik"
## Esc twice within this time leaves the editor.
const LEAVE_SECONDS := 3.0

## The requests that only look. Everything else goes to the host.
const LOOKS: PackedStringArray = ["look", "text", "made", "kinds", "uses", "since", "undone", "notes"]
## A file that was saved this short ago may be saved again without its time showing it.
const FRESH_SECONDS := 2
## Who did what came from the disk. Nobody can be called that.
const DISK := "file"
## Packets of at most this many bytes, as Steam takes no larger one than 512 KiB.
const PIECE := 200000

## The folder with the document. `--wereld=PATH` is another one. An installed game cannot write in this
## one, and has a copy in the folder of the person (wereldboek.gd).
@export_dir var folder := "res://wereld"
## Off: nothing is written to disk.
@export var saves := true
## How often to look whether a file was changed from outside.
@export_range(0.1, 10.0, 0.1, "suffix:s") var watch_seconds := 0.5
## On: agents on this computer can come in, over a door that only this user can open.
@export var agents_may_enter := true

## The model that the agent beside you uses, by its name for `claude --model`. Empty: what this
## person has set for themselves.
@export var agent_model := ""
## Another program for that agent, which takes and gives the same as `claude`. Empty: that one,
## where it is. `--agent=PATH` does the same.
@export_global_file var agent_program := ""

## On: this is the match that somebody tries, and F8 goes back.
@export var trying := false

var _core: RefCounted
## Whether the document is that of the folder here. Not `is_host()`: a guest whose host is
## gone is alone, and then counts as a host, but what it has is still somebody else's.
var _ours := false
var _begun := {}         # path -> bytes: the files as they were when the document opened
var _done: Array = []    # [who, request] of everything that changed the document since
var _revision := 0
var _asked := {}         # number -> Callable, for what waits for the host
var _next := 1
var _coming: Array[PackedByteArray] = []
var _seen := {}          # path -> [time, size] of the file as we know it
var _watched := 0.0
var _names := {}         # peer -> name
var _agents: Array = []  # the names of the agents that are in
var _document := ""      # the same for as long as ids and revisions go on
var _door: Agentdeur
var _talk: Agentgesprek
var _work: Agentwerk
var _note: Bericht
var _leaving := 0.0      # seconds in which a second Esc leaves


func _module_setup() -> void:
	agent_program = str(ctx.args.get("agent", agent_program))
	if ctx.args.has("wereld-vast"):
		saves = false
	_ours = ctx.net.is_host()
	if ctx.args.has("wereld"):
		folder = str(ctx.args["wereld"])
	elif _ours and folder == Wereldboek.SHIPPED:
		folder = Wereldboek.folder(saves)
	ctx.provide(&"workshop", self)
	ctx.net.on_event(&"workshop.ask", _rx_ask)
	ctx.net.on_event(&"workshop.name", _rx_name)
	ctx.net.on_event(&"workshop.try", _rx_try)
	ctx.net.on_event(&"workshop.back", _rx_back)
	ctx.net.on_host_event(&"workshop.answer", _rx_answer)
	ctx.net.on_host_event(&"workshop.did", _rx_did)
	ctx.net.on_host_event(&"workshop.whole", _rx_whole)
	ctx.net.on_host_event(&"workshop.names", _rx_names)
	ctx.net.on_host_event(&"workshop.goes", _rx_goes)
	ctx.net.on_joined(_send_whole)
	ctx.net.on_left(_forget)


func _module_start() -> void:
	if not ctx.headless or ctx.args.has("werkbank"):
		_note = Bericht.new()
		add_child(_note)
	if ctx.net.is_host():
		_open()
	ctx.net.send_to_host(&"workshop.name", my_name())
	# A guest has the document of somebody else, not that of the folder on this computer.
	if _core != null and agents() == 1:
		_let_agents_in()
	_say_who_went()
	if not trying:
		_look_there_again.call_deferred()


func _module_teardown() -> void:
	if _work != null:
		_work.stop()
	if _door != null:
		_door.ask = Callable()
		_door.guests_changed.disconnect(_on_agents)
		_door = null   # the session keeps it
	if _talk != null:
		_talk.changed.disconnect(_on_talk)
		_talk = null   # and this
	_keep_view()
	if _ours and _core != null:
		_save()
		ctx.session[KEPT] = {"folder": folder, "begun": _begun, "done": _done, "document": _document, "seen": _seen}


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	if trying and key == KEY_F8:
		get_viewport().set_input_as_handled()
		back()
	elif not trying and key == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _leaving > 0.0:
			leave()
			return
		_leaving = LEAVE_SECONDS
		_say("Press Esc again to go to the menu." if _names.size() < 2 or not ctx.net.is_host()
				else "Press Esc again to go to the menu. The others leave too.", LEAVE_SECONDS)


func _process(delta: float) -> void:
	_leaving -= delta
	if _door != null:
		_door.serve()
	if _talk != null:
		_talk.serve()
	if _core == null or not _ours:
		return
	_watched += delta
	if _watched >= watch_seconds:
		_watched = 0.0
		_look_outside()


# --- service ---------------------------------------------------------------

func ask(request: String, done: Callable = Callable(), who: String = "") -> void:
	var name_of := who if who != "" else my_name()
	if _core != null and LOOKS.has(_deed(request)):
		_tell(done, _answer(name_of, request))
		return
	var number := _next
	_next += 1
	_asked[number] = done
	ctx.net.send_to_host(&"workshop.ask", [number, who, request])


func is_open() -> bool:
	return _core != null


func revision() -> int:
	return _revision


func my_name() -> String:
	return _good_name(str(ctx.args.get("naam", OS.get_environment("USER"))))


func people() -> Array:
	var found: Array = []
	for peer: int in _names:
		found.append({"peer": peer, "name": _names[peer]})
	for agent: String in _agents:
		found.append({"peer": 0, "name": agent, "agent": true})
	return found


func names() -> Dictionary:
	var found := {}
	for sort in NAMED:
		var words: Array[String] = []
		for place: Array in NAMED[sort]:
			for file in ResourceLoader.list_directory(place[0]):
				if file.ends_with(place[1]) and not words.has(file.trim_suffix(place[1])):
					words.append(file.trim_suffix(place[1]))
		words.sort()
		found[sort] = words
	return found


func try_file(path: String, done: Callable = Callable(), who: String = "") -> void:
	var number := _next
	_next += 1
	_asked[number] = done
	ctx.net.send_to_host(&"workshop.try", [number, path, who])


func back(who: String = "") -> void:
	ctx.net.send_to_host(&"workshop.back", who)


func tried_file() -> String:
	return str(ctx.session.get(TRIED, {}).get("file", "")) if trying else ""


func can_invite() -> bool:
	return ctx.net.is_host() and ctx.net.can_invite()


func invite(done: Callable = Callable(), over: String = "") -> void:
	ctx.net.invite(over, func(words: String, good: bool) -> void:
		if done.is_valid():
			done.call(words, good))


func agents() -> int:
	if not _ours or ctx.args.has("geen-agenten"):
		return -1
	return 1 if ctx.session.get(AGENTS_IN, agents_may_enter) else 0


func let_agents(on: bool) -> void:
	if agents() < 0 or on == (agents() == 1):
		return
	ctx.session[AGENTS_IN] = on
	if on:
		_let_agents_in()
	elif _door != null:
		_talk.halt("Stopped, because agents may not join any more.")
		_talk.changed.disconnect(_on_talk)
		_talk = null
		_door.guests_changed.disconnect(_on_agents)
		_door.shut()
		_door = null
		ctx.session.erase(DOOR)
		_work.queue_free()
		_work = null
		_agents = []
		_tell_names()


func conversation() -> Agentgesprek:
	return _talk


func agent_lacks() -> String:
	return Agentgesprek.lacks(agent_program)


func ask_agent(words: String, about: String) -> void:
	if _talk != null:
		_talk.say(words, about, folder, _document, agent_program, agent_model)


func put_out(peer: int) -> void:
	if ctx.net.is_host() and peer != ctx.net.local_id():
		ctx.net.put_out(peer)


func leave() -> void:
	ctx.leave()


## Host.
func _rx_try(sender: int, payload: Variant) -> void:
	if payload is Array and payload.size() == 3 and payload[0] is int and payload[1] is String and payload[2] is String:
		ctx.net.send_to(sender, &"workshop.answer", [payload[0], _try(payload[1], _who(sender, payload[2]))])


func _try(path: String, who: String) -> String:
	if trying or _core == null:
		return "Already playing."
	var level := _answer(my_name(), JSON.stringify({"do": "made", "at": path}))
	var read: Dictionary = JSON.parse_string(level)
	if not read["ok"]:
		return str(read["why"])
	if not (read["thing"]["parts"] as Array).any(func(part: Dictionary) -> bool: return part["kind"] == "rules" and not part["parts"].is_empty()):
		return "%s has no rules, so there is nothing to play. Open a level." % path
	ctx.session[TRIED] = {"file": path, "level": level.to_utf8_buffer(),
			"kinds": _answer(my_name(), JSON.stringify({"do": "kinds"})).to_utf8_buffer()}
	if not ctx.travel(THERE):
		return "The match cannot start."
	ctx.net.broadcast(&"workshop.goes", who)
	return ""


func _rx_back(sender: int, payload: Variant) -> void:
	if trying and payload is String and ctx.travel(HERE):
		ctx.net.broadcast(&"workshop.goes", _who(sender, payload))


## The match goes on until the next tick, so everybody hears who did it before they go.
func _rx_goes(_sender: int, who: Variant) -> void:
	ctx.session[WENT] = str(who)
	if _door != null:
		_door.ask = Callable()   # what an agent asks from now on is for where everybody goes


func _say_who_went() -> void:
	var who := str(ctx.session.get(WENT, ""))
	ctx.session.erase(WENT)
	if trying:
		_say(("%s started this match. " % who if who != "" and who != my_name() else "") + "F8 goes back to the editor.", 8.0)
	elif who != "" and who != my_name():
		_say("%s went back to the editor." % who)


func _say(words: String, seconds := 5.0) -> void:
	if _note != null:
		_note.say(words, seconds)


# --- where this person looks -----------------------------------------------

func _keep_view() -> void:
	var view := ctx.service(&"workshop_view")
	if view == null or view.world == null or view.world.follower.root == null:
		return
	var eye: Camera3D = view.world.eye
	ctx.session[VIEW] = [view.open_path(), eye.position, eye.around]


## Back in the editor: the first time that the same file opens the eye stands where it was.
func _look_there_again() -> void:
	var kept: Array = ctx.session.get(VIEW, [])
	ctx.session.erase(VIEW)
	var view := ctx.service(&"workshop_view")
	if kept.is_empty() or view == null or view.world == null:
		return
	var world: Node3D = view.world
	world.connect(&"opened", func(path: String) -> void:
		if path == kept[0]:
			world.eye.look(kept[1], kept[2]), CONNECT_ONE_SHOT)


# --- the agents ------------------------------------------------------------

func _let_agents_in() -> void:
	_door = ctx.session.get(DOOR)
	if _door == null:
		_door = Agentdeur.new()
		_door.open(folder, _document)
		ctx.session[DOOR] = _door
	_work = Agentwerk.new(ctx, self, _door)
	add_child(_work)
	_door.ask = _work.ask
	_door.guests_changed.connect(_on_agents)
	_on_agents()
	_talk = ctx.session.get_or_add(TALK, Agentgesprek.new())
	_talk.changed.connect(_on_talk)
	_on_talk()


func _on_talk() -> void:
	ctx.bus.emit(&"workshop.talk", {})


func _on_agents() -> void:
	_agents = _door.names()
	_tell_names()


func _tell_names() -> void:
	ctx.net.broadcast(&"workshop.names", [_names, _agents])


# --- the document ----------------------------------------------------------

func _open() -> void:
	var kept: Dictionary = ctx.session.get(KEPT, {})
	ctx.session.erase(KEPT)
	if not kept.is_empty() and kept["folder"] == folder:
		# Back from trying a level: the document of before, with its ids and its undo.
		_document = kept["document"]
		_begin(kept["begun"], kept["done"])
		_seen = kept["seen"]   # what was saved on the way still has to come in
		return
	_document = Crypto.new().generate_random_bytes(8).hex_encode()
	_note_files()   # before they are read: what is saved meanwhile comes in after
	var files := {}
	for path in _files_in(folder):
		files[path] = FileAccess.get_file_as_bytes(folder.path_join(path + ".slarp"))
	if files.is_empty():
		push_error("[werkplaats] there is no document in %s" % folder)
	_begin(files, [])


func _begin(files: Dictionary, done: Array) -> void:
	_core = Kern.make(&"SlarpWorkshop")
	if _core == null:
		return
	# Only the host judges: a friend may have other models, and follows all the same.
	if ctx.net.is_host():
		var words := names()
		for sort: String in words:
			_core.tell_names(sort.to_utf8_buffer(), "\n".join(words[sort]).to_utf8_buffer())
	_begun = files
	_done = done.duplicate()
	var paths := files.keys()
	paths.sort()
	for path: String in paths:
		var why := str(_core.load(path.to_utf8_buffer(), files[path]))
		if why != "":
			push_error("[werkplaats] %s cannot be read: %s" % [path, why])
	for deed: Array in _done:
		_answer(deed[0], deed[1])
	_revision = _core.revision()
	ctx.bus.emit(&"workshop.opened", {})
	print("[werkplaats] open: %d files, revision %d" % [files.size(), _revision])


## `request` is what the disk has now, {"path", "text"}, when `who` is the disk.
func _answer(who: String, request: String) -> String:
	if who == DISK:
		var now: Dictionary = JSON.parse_string(request)
		var why := str(_core.load(str(now["path"]).to_utf8_buffer(), str(now["text"]).to_utf8_buffer()))
		_revision = _core.revision()
		return JSON.stringify({"ok": why == "", "rev": _revision, "why": why})
	var answer := str(_core.answer(who.to_utf8_buffer(), request.to_utf8_buffer()))
	_revision = _core.revision()
	return answer


## Host: does what somebody asked, and tells everybody when that changed something.
func _do(who: String, request: String) -> String:
	if who != DISK and not LOOKS.has(_deed(request)):
		_look_outside()   # what somebody saved a moment ago is not written over
	var before := _revision
	var answer := _answer(who, request)
	var read: Variant = JSON.parse_string(answer)
	if read is Dictionary and bool(read.get("ok", false)) and not LOOKS.has(_deed(request)):
		_done.append([who, request])
		_save()
		ctx.net.broadcast(&"workshop.did", [who, request, _revision, before])
	return answer


static func _deed(request: String) -> String:
	var read: Variant = JSON.parse_string(request)
	return str(read.get("do", "")) if read is Dictionary else ""


static func _tell(done: Callable, answer: String) -> void:
	if done.is_valid():
		done.call(answer)


# --- the files -------------------------------------------------------------

static func _files_in(from: String, under := "") -> PackedStringArray:
	var found := PackedStringArray()
	var here := from.path_join(under)
	var folder_here := DirAccess.open(here)
	if folder_here == null:
		return found
	# A link leads out of the document: what is behind it does not belong to it.
	for name_of in folder_here.get_files():
		if name_of.ends_with(".slarp") and not folder_here.is_link(name_of):
			found.append(under.path_join(name_of.trim_suffix(".slarp")))
	for name_of in folder_here.get_directories():
		if not name_of.begins_with(".") and not folder_here.is_link(name_of):
			found.append_array(_files_in(from, under.path_join(name_of)))
	return found


func _file(path: String) -> String:
	return folder.path_join(path + ".slarp")


func _note_files() -> void:
	_seen.clear()
	for path in _files_in(folder):
		_seen[path] = _stamp(path)


func _stamp(path: String) -> Array:
	return [FileAccess.get_modified_time(_file(path)), FileAccess.get_size(_file(path))]


## Does this path of the document stay in its folder? The document refuses a name that
## leads out of it; this also sees a link on the way.
func _stays_inside(path: String) -> bool:
	if path.is_empty() or path.contains("..") or path.contains("\\") or path.contains(":") or path.is_absolute_path():
		return false
	var at := folder
	for part in (path + ".slarp").split("/"):
		var here := DirAccess.open(at)
		if here == null:
			return true   # a folder that is still to be made
		if part == "" or here.is_link(part):
			return false
		at = at.path_join(part)
	return true


## Writes beside the file first, so that nobody ever reads half of one.
func _save() -> void:
	if not saves or not _ours:
		return
	for path in str(_core.changed_files()).split("\n", false):
		if not _stays_inside(path):
			push_error("[werkplaats] %s leads out of the document, so it is not written" % path)
			continue
		var text: PackedByteArray = _core.text_of(path.to_utf8_buffer())
		if text.is_empty():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_file(path)))
			_seen.erase(path)
			_core.saved(path.to_utf8_buffer())
			continue
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_file(path).get_base_dir()))
		var beside := _file(path) + ".nieuw"
		var out := FileAccess.open(beside, FileAccess.WRITE)
		if out == null:
			push_error("[werkplaats] cannot write %s: %s" % [beside, error_string(FileAccess.get_open_error())])
			continue
		out.store_buffer(text)
		out.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(beside), ProjectSettings.globalize_path(_file(path)))
		_seen[path] = _stamp(path)
		_core.saved(path.to_utf8_buffer())


## What somebody changed with an editor of their own, or git, comes in as a change of `file`.
func _look_outside() -> void:
	if not saves or not _ours:
		return
	var now := _files_in(folder)
	for path in now:
		if _seen.get(path) == _stamp(path) and _seen[path][0] < Time.get_unix_time_from_system() - FRESH_SECONDS:
			continue
		_seen[path] = _stamp(path)
		var text := FileAccess.get_file_as_string(_file(path))
		if text.to_utf8_buffer() == _core.text_of(path.to_utf8_buffer()):
			continue
		_from_disk(path, text)
	for path: String in _seen.keys():
		if not now.has(path):
			_seen.erase(path)
			_from_disk(path, "")


## An empty text: the file is gone. A text that cannot be read changes nothing, until it is
## saved again without the mistake.
func _from_disk(path: String, text: String) -> void:
	var answer: Dictionary = JSON.parse_string(_do(DISK, JSON.stringify({"path": path, "text": text})))
	if not answer["ok"]:
		push_warning("[werkplaats] %s was changed on disk, and cannot be read: %s" % [path, answer["why"]])


# --- over the network ------------------------------------------------------

func _rx_ask(sender: int, payload: Variant) -> void:
	if not (payload is Array and payload.size() == 3 and payload[0] is int and payload[1] is String and payload[2] is String):
		return
	if _core == null:
		return
	ctx.net.send_to(sender, &"workshop.answer", [payload[0], _do(_who(sender, payload[1]), payload[2])])


## An agent has a name of its own, but it is always somebody's.
func _who(sender: int, said: String) -> String:
	var who := str(_names.get(sender, "guest"))
	return who if said == "" else "%s (%s)" % [_good_name(said), who]


func _rx_answer(_sender: int, payload: Variant) -> void:
	var done: Callable = _asked.get(payload[0], Callable())
	_asked.erase(payload[0])
	_tell(done, payload[1])


func _rx_did(_sender: int, payload: Variant) -> void:
	if not ctx.net.is_host():
		if _core == null:
			return
		if _revision != int(payload[3]):
			push_error("[werkplaats] this copy is at %d and the host was at %d" % [_revision, payload[3]])
		_done.append([payload[0], payload[1]])
		_answer(payload[0], payload[1])
		if _revision != int(payload[2]):
			push_error("[werkplaats] this copy came to %d and the host to %d" % [_revision, payload[2]])
	ctx.bus.emit(&"workshop.changed", {"rev": _revision})


## Host: a newcomer gets the files as they were at the start, and all that was done since.
func _send_whole(peer: int) -> void:
	var whole := var_to_bytes([_begun, _done])
	var packed := whole.compress(FileAccess.COMPRESSION_ZSTD)
	var pieces := ceili(float(packed.size()) / PIECE)
	for i in pieces:
		ctx.net.send_to(peer, &"workshop.whole", [i, pieces, whole.size(), packed.slice(i * PIECE, (i + 1) * PIECE)])
	ctx.net.send_to(peer, &"workshop.names", [_names, _agents])


func _rx_whole(_sender: int, payload: Variant) -> void:
	if ctx.net.is_host():
		return
	if int(payload[0]) == 0:
		_coming.clear()
	_coming.append(payload[3])
	if _coming.size() < int(payload[1]):
		return
	var packed := PackedByteArray()
	for piece in _coming:
		packed.append_array(piece)
	_coming.clear()
	var whole: Array = bytes_to_var(packed.decompress(int(payload[2]), FileAccess.COMPRESSION_ZSTD))
	_begin(whole[0], whole[1])


func _rx_name(sender: int, payload: Variant) -> void:
	_names[sender] = _good_name(str(payload))
	_tell_names()


static func _good_name(told: String) -> String:
	var name_of := told.strip_escapes().strip_edges().left(40)
	return "guest" if name_of == "" or name_of == DISK else name_of


func _rx_names(_sender: int, payload: Variant) -> void:
	_names = payload[0].duplicate()
	_agents = payload[1].duplicate()
	_say_who_came()
	ctx.bus.emit(&"workshop.people", {})


## Only who was not here before, also when a match lay between.
func _say_who_came() -> void:
	var known: Dictionary = ctx.session.get_or_add(WHO_WAS, {})
	for peer: int in _names:
		if not known.has(peer) and peer != ctx.net.local_id() and known.has(ctx.net.local_id()):
			_say("%s came in." % _names[peer])
	for agent: String in _agents:
		if not known.has(agent):
			_say("%s works here now." % agent)
		known[agent] = true
	known.merge(_names)


func _forget(peer: int) -> void:
	_names.erase(peer)
	_tell_names()


func debug_text() -> String:
	return "werkplaats: revision %d, %d changes" % [_revision, _done.size()]
