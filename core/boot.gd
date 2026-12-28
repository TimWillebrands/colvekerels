extends Node
## Entry point. Builds the kernel, then hosts, joins or shows the menu.
##
## Arguments (after "--"):
##   --solo                 play offline
##   --host [--port=N]      open a session
##   --join=ADDRESS[:PORT]  join a session
##   --ruleset=NAME         rulesets/NAME.tscn (host decides; clients follow)
##   --level=NAME           levels/NAME.tscn instead of the ruleset's own level
##                          Both are for the first match; travel goes elsewhere.
##   --with=NAME:PATH       add a module (script or scene) on this peer; repeatable
##   --quit-after=SECONDS   exit with code 2 after a while (for tests)
##   --seed=N               the same random numbers every run (for tests)
##   --beeld=NAME           the picture setting: laag, midden or hoog
##   --lockstep=...         play a session in turns; see core/net/lockstep.gd
##
## A session is one match after another. A module on the host asks for the next
## one with ctx.travel(); the old match is stopped and freed first, then the
## next one is loaded, and the host's welcome takes the clients along.
## ctx.leave() ends the session on this peer and shows the menu again. The
## menu may also ask for a ruleset by name (a room off the menu, such as the
## music room): that one is played offline, whatever --ruleset says.

const Args = preload("res://core/args.gd")
const Bus = preload("res://core/bus.gd")
const Context = preload("res://core/context.gd")
const Lockstep = preload("res://core/net/lockstep.gd")
const Match = preload("res://core/match.gd")
const Menu = preload("res://core/shell/menu.gd")
const MenuScene = preload("res://core/shell/menu.tscn")
const Net = preload("res://core/net/net.gd")
const Pad = preload("res://core/pad.gd")

const DEFAULT_PORT := 24565
const DEFAULT_RULESET := "korpshuis"
## Arguments that say what the first match of a session is.
const FIRST_MATCH_ARGS := ["ruleset", "level"]
## What the menu shows for the reasons core/net/net.gd gives.
const REASONS := {
	"host left": "De waard is vertrokken.",
	"connection failed": "Geen antwoord van de waard.",
	"no answer from the host": "Geen antwoord van de waard.",
}

var args: Dictionary = {}
## Arguments from a scene that started the game around itself; see launch_from.
var forced_args: Dictionary = {}
var headless := false
var net: Net

var _lockstep: Lockstep
var _match: Match
## The match that starts as soon as the one before it is gone, or null.
var _next: Match
## Handed to every match of the session; see core/context.gd.
var _session: Dictionary = {}
var _first_match := true
## A module asked to go back to the menu; see leave() in core/context.gd.
var _leaving := false
var _menu: Menu


## A ruleset or level scene that is run on its own (F6 in the editor) calls
## this to get the whole game around it.
static func launch_from(scene_root: Node, forced: Dictionary) -> void:
	var tree := scene_root.get_tree()
	var script: GDScript = load("res://core/boot.gd")
	var boot: Node = script.new()
	boot.name = "Boot"
	boot.set("forced_args", forced)
	scene_root.process_mode = Node.PROCESS_MODE_DISABLED
	scene_root.queue_free()
	tree.root.add_child.call_deferred(boot)


func _ready() -> void:
	args = Args.parse(OS.get_cmdline_user_args())
	args.merge(forced_args, true)
	headless = DisplayServer.get_name() == "headless"
	if args.has("seed"):
		seed(int(str(args["seed"])))

	if args.has("lockstep"):
		_lockstep = Lockstep.new()
		_lockstep.name = "Lockstep"
		add_child(_lockstep)
	net = Net.new()
	net.name = "Net"
	add_child(net)
	net.welcomed.connect(_on_welcomed)
	net.session_ended.connect(_on_session_ended)
	if _lockstep != null:
		net.transport.keep_every_packet = true

	if not headless:
		var pad := Pad.new()
		pad.name = "Pad"
		add_child(pad)

	if args.has("quit-after"):
		var seconds := float(str(args["quit-after"]))
		get_tree().create_timer(seconds).timeout.connect(_on_quit_after)

	if args.has("host"):
		_host(true)
	elif args.has("join"):
		_join(str(args["join"]))
	elif args.has("solo") or headless:
		_host(false)
	else:
		_show_menu("")


## The window is closed, also in the middle of a match: the modules get their
## teardown while all of it still stands. What they keep outside the tree is
## freed by nobody else, and on Linux an exported game crashes at exit over
## what is left.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_leave_session()


## The old match is freed at the end of a tick; the next one starts in the tick
## after it, so nothing of the one stands in the world of the other.
func _physics_process(_delta: float) -> void:
	if _leaving:
		_leaving = false
		_to_menu()
		return
	if _next == null:
		return
	if _match != null:
		_stop_match()
	else:
		_start_next()


## `ruleset` is for a room off the menu; without it the session begins with
## --ruleset or the default.
func _host(open_port: bool, ruleset: String = "") -> void:
	_leave_session()
	if ruleset == "":
		ruleset = str(args.get("ruleset", DEFAULT_RULESET))
	if open_port:
		var port := _host_port()
		if not net.host_session(port):
			_fail("Kan poort %d niet openen." % port)
			return
		if _lockstep != null and not _lockstep.host(port, str(args["lockstep"])):
			_fail("Niet iedereen van --lockstep heeft zich gemeld.")
			return
		print("[boot] hosting on port %d" % port)
	_next = _make_match(ruleset)
	if _next != null:
		_start_next()


func _host_port() -> int:
	return int(str(args.get("port", DEFAULT_PORT)))


func _join(target: String) -> void:
	var address := target
	var port := DEFAULT_PORT
	var colon := target.rfind(":")
	if colon > 0:
		address = target.substr(0, colon)
		port = int(target.substr(colon + 1))
	if address == "":
		address = "127.0.0.1"
	_leave_session()
	if _lockstep != null:
		if not _lockstep.join(address, port, str(args["lockstep"])):
			_fail("Geen beurt gekregen van de waard op %s:%d." % [address, port])
			return
		net.transport.roster_place = _lockstep.roster_place
	if not net.join_session(address, port):
		_fail("Kan %s:%d niet bereiken." % [address, port])
		return
	print("[boot] joining %s:%d" % [address, port])
	if _menu != null:
		_menu.set_status("Verbinden met %s:%d..." % [address, port])


## The host plays another match; a client that was still on its way to one
## forgets that one.
func _on_welcomed(info: Dictionary) -> void:
	var clear_first := _match != null or _next != null
	_stop_match()
	_drop_next()
	_next = _make_match(str(info.get("ruleset", DEFAULT_RULESET)))
	if _next != null and not clear_first:
		_start_next()


## See travel() in core/context.gd.
func _travel(ruleset: String) -> bool:
	if not net.is_host() or _match == null or _next != null:
		return false
	_next = _instantiate(ruleset)
	if _next == null:
		push_warning("[boot] no journey: '%s' is missing or no ruleset" % ruleset)
		return false
	print("[boot] travelling to '%s'" % ruleset)
	return true


## See leave() in core/context.gd.
func _leave() -> void:
	_leaving = true


func _to_menu() -> void:
	print("[boot] left the session")
	_leave_session()
	if headless:
		get_tree().quit(0)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_menu("")


static func ruleset_path(ruleset: String) -> String:
	return ruleset if ruleset.begins_with("res://") else "res://rulesets/%s.tscn" % ruleset


## A ruleset that is loaded but does not play yet. When there is none the
## session ends and this returns null.
func _make_match(ruleset: String) -> Match:
	var made := _instantiate(ruleset)
	if made == null:
		_fail("Regelstel '%s' ontbreekt of is geen regelstel." % ruleset)
		return null
	return made


func _instantiate(ruleset: String) -> Match:
	var path := ruleset_path(ruleset)
	var scene: PackedScene = null
	if ResourceLoader.exists(path):
		scene = load(path) as PackedScene
	var root: Node = scene.instantiate() if scene != null else null
	if root != null and not (root is Match):
		root.free()
		return null
	return root


func _start_next() -> void:
	_hide_menu()
	var path := _next.scene_file_path
	var ctx := Context.new()
	ctx.net = net
	ctx.bus = Bus.new()
	ctx.args = args.duplicate()
	if not _first_match:
		for key: String in FIRST_MATCH_ARGS:
			ctx.args.erase(key)
	_first_match = false
	ctx.headless = headless
	ctx.ruleset = path
	ctx.session = _session
	ctx.on_travel = _travel
	ctx.on_leave = _leave
	net.welcome_info = {"ruleset": path}
	net.begin_match()
	_match = _next
	_next = null
	_match.attach(ctx, Args.list(args, "with"))
	add_child(_match)
	if not _match.start():
		_fail("Regelstel '%s' heeft geen stelsels." % path)
		return
	print("[boot] match '%s' started as %s, id %d" % [
		path.get_file().get_basename(), "host" if net.is_host() else "client", net.local_id()])
	net.mark_ready()


func _stop_match() -> void:
	if _match != null:
		_match.stop()
		_match = null


func _drop_next() -> void:
	if _next != null:
		_next.free()
		_next = null


func _leave_session() -> void:
	_stop_match()
	_drop_next()
	net.leave()
	_session = {}
	_first_match = true


func _on_session_ended(reason: String) -> void:
	print("[boot] session ended: ", reason)
	_leave_session()
	if headless:
		get_tree().quit(1)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_menu(str(REASONS.get(reason, reason)))


func _fail(message: String) -> void:
	push_warning("[boot] " + message)
	_leave_session()
	if headless:
		get_tree().quit(3)
	else:
		_show_menu(message)


func _on_quit_after() -> void:
	print("[boot] quit-after reached")
	_leave_session()
	get_tree().quit(2)


func _show_menu(status: String) -> void:
	if _menu == null:
		_menu = MenuScene.instantiate()
		add_child(_menu)
		_menu.solo_requested.connect(_host.bind(false))
		_menu.host_requested.connect(_host.bind(true))
		_menu.join_requested.connect(_join)
		_menu.ruleset_requested.connect(_play_alone)
		_menu.quit_requested.connect(get_tree().quit)
		_menu.set_port(_host_port())
	_menu.visible = true
	_menu.set_status(status, true)


## A room off the menu: that ruleset, offline.
func _play_alone(ruleset: String) -> void:
	_host(false, ruleset)


func _hide_menu() -> void:
	if _menu != null:
		_menu.visible = false
