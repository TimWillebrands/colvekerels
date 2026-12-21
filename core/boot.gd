extends Node
## Entry point. Builds the kernel, then hosts, joins or shows the menu.
##
## Arguments (after "--"):
##   --solo                 play offline
##   --host [--port=N]      open a session
##   --join=ADDRESS[:PORT]  join a session
##   --ruleset=NAME         rulesets/NAME.tscn (host decides; clients follow)
##   --level=NAME           levels/NAME.tscn instead of the ruleset's own level
##   --with=NAME:PATH       add a module (script or scene) on this peer; repeatable
##   --quit-after=SECONDS   exit with code 2 after a while (for tests)
##   --seed=N               the same random numbers every run (for tests)
##   --lockstep=...         play a session in turns; see core/net/lockstep.gd

const Args = preload("res://core/args.gd")
const Bus = preload("res://core/bus.gd")
const Context = preload("res://core/context.gd")
const Lockstep = preload("res://core/net/lockstep.gd")
const Match = preload("res://core/match.gd")
const Menu = preload("res://core/shell/menu.gd")
const MenuScene = preload("res://core/shell/menu.tscn")
const Net = preload("res://core/net/net.gd")

const DEFAULT_PORT := 24565
const DEFAULT_RULESET := "kaasmarkt"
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


func _host(open_port: bool) -> void:
	_stop_match()
	net.leave()
	var ruleset := str(args.get("ruleset", DEFAULT_RULESET))
	if open_port:
		var port := int(str(args.get("port", DEFAULT_PORT)))
		if not net.host_session(port):
			_fail("Kan poort %d niet openen." % port)
			return
		if _lockstep != null and not _lockstep.host(port, str(args["lockstep"])):
			_fail("Niet iedereen van --lockstep heeft zich gemeld.")
			return
		print("[boot] hosting on port %d" % port)
	net.welcome_info = {"ruleset": ruleset}
	_start_match(ruleset)


func _join(target: String) -> void:
	var address := target
	var port := DEFAULT_PORT
	var colon := target.rfind(":")
	if colon > 0:
		address = target.substr(0, colon)
		port = int(target.substr(colon + 1))
	if address == "":
		address = "127.0.0.1"
	_stop_match()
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


func _on_welcomed(info: Dictionary) -> void:
	_start_match(str(info.get("ruleset", DEFAULT_RULESET)))
	net.mark_ready()


## `ruleset` is a name in rulesets/ or the path of a ruleset scene.
func _start_match(ruleset: String) -> void:
	_hide_menu()
	var path := ruleset if ruleset.begins_with("res://") else "res://rulesets/%s.tscn" % ruleset
	var scene: PackedScene = null
	if ResourceLoader.exists(path):
		scene = load(path) as PackedScene
	var root: Node = null
	if scene != null:
		root = scene.instantiate()
	if not (root is Match):
		if root != null:
			root.free()
		_fail("Regelstel '%s' ontbreekt of is geen regelstel." % ruleset)
		return

	var ctx := Context.new()
	ctx.net = net
	ctx.bus = Bus.new()
	ctx.args = args
	ctx.headless = headless
	_match = root
	_match.attach(ctx, Args.list(args, "with"))
	add_child(_match)
	if not _match.start():
		_fail("Regelstel '%s' heeft geen stelsels." % ruleset)
		return
	print("[boot] match '%s' started as %s, id %d" % [ruleset, "host" if net.is_host() else "client", net.local_id()])


func _stop_match() -> void:
	if _match != null:
		_match.stop()
		_match = null


func _on_session_ended(reason: String) -> void:
	print("[boot] session ended: ", reason)
	_stop_match()
	if headless:
		get_tree().quit(1)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_menu(str(REASONS.get(reason, reason)))


func _fail(message: String) -> void:
	push_warning("[boot] " + message)
	_stop_match()
	net.leave()
	if headless:
		get_tree().quit(3)
	else:
		_show_menu(message)


func _on_quit_after() -> void:
	print("[boot] quit-after reached")
	get_tree().quit(2)


func _show_menu(status: String) -> void:
	if _menu == null:
		_menu = MenuScene.instantiate()
		add_child(_menu)
		_menu.solo_requested.connect(_host.bind(false))
		_menu.host_requested.connect(_host.bind(true))
		_menu.join_requested.connect(_join)
	_menu.visible = true
	_menu.set_status(status)


func _hide_menu() -> void:
	if _menu != null:
		_menu.visible = false
