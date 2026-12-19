extends Node
## Entry point. Builds the kernel, then hosts, joins or shows the menu.
##
## Arguments (after "--"):
##   --solo                 play offline
##   --host [--port=N]      open a session
##   --join=ADDRESS[:PORT]  join a session
##   --ruleset=NAME         rulesets/NAME.json (host decides; clients follow)
##   --with=NAME:SCRIPT     add a module to the ruleset on this peer; repeatable
##   --quit-after=SECONDS   exit with code 2 after a while (for tests)

const Args = preload("res://core/args.gd")
const Bus = preload("res://core/bus.gd")
const Context = preload("res://core/context.gd")
const Match = preload("res://core/match.gd")
const Menu = preload("res://core/shell/menu.gd")
const Net = preload("res://core/net/net.gd")
const Ruleset = preload("res://core/ruleset.gd")
const Tuning = preload("res://core/tuning.gd")

const DEFAULT_PORT := 24565
const DEFAULT_RULESET := "speelgoed"
## What the menu shows for the reasons core/net/net.gd gives.
const REASONS := {
	"host left": "De waard is vertrokken.",
	"connection failed": "Geen antwoord van de waard.",
	"no answer from the host": "Geen antwoord van de waard.",
}

var args: Dictionary = {}
var headless := false
var net: Net
var tuning: Tuning

var _match: Match
var _menu: Menu


func _ready() -> void:
	args = Args.parse(OS.get_cmdline_user_args())
	headless = DisplayServer.get_name() == "headless"

	net = Net.new()
	net.name = "Net"
	add_child(net)
	tuning = Tuning.new()
	tuning.name = "Tuning"
	add_child(tuning)
	net.welcomed.connect(_on_welcomed)
	net.session_ended.connect(_on_session_ended)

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
	var ruleset_name := str(args.get("ruleset", DEFAULT_RULESET))
	if open_port:
		var port := int(str(args.get("port", DEFAULT_PORT)))
		if not net.host_session(port):
			_fail("Kan poort %d niet openen." % port)
			return
		print("[boot] hosting on port %d" % port)
	net.welcome_info = {"ruleset": ruleset_name}
	_start_match(ruleset_name)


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
	if not net.join_session(address, port):
		_fail("Kan %s:%d niet bereiken." % [address, port])
		return
	print("[boot] joining %s:%d" % [address, port])
	if _menu != null:
		_menu.set_status("Verbinden met %s:%d..." % [address, port])


func _on_welcomed(info: Dictionary) -> void:
	_start_match(str(info.get("ruleset", DEFAULT_RULESET)))
	net.mark_ready()


func _start_match(ruleset_name: String) -> void:
	_hide_menu()
	var ruleset := Ruleset.load_ruleset(ruleset_name)
	ruleset = Ruleset.with_extra(ruleset, Args.list(args, "with"))
	var ctx := Context.new()
	ctx.net = net
	ctx.bus = Bus.new()
	ctx.tuning = tuning
	ctx.args = args
	ctx.headless = headless
	_match = Match.new()
	_match.name = "Match"
	add_child(_match)
	if not _match.start(ctx, ruleset):
		_fail("Regelstel '%s' heeft geen stelsels." % ruleset_name)
		return
	print("[boot] match '%s' started as %s, id %d" % [ruleset_name, "host" if net.is_host() else "client", net.local_id()])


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
		_menu = Menu.new()
		_menu.name = "Menu"
		add_child(_menu)
		_menu.solo_requested.connect(_host.bind(false))
		_menu.host_requested.connect(_host.bind(true))
		_menu.join_requested.connect(_join)
	_menu.visible = true
	_menu.set_status(status)


func _hide_menu() -> void:
	if _menu != null:
		_menu.visible = false
