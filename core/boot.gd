extends Node
## Entry point. Builds the kernel, then hosts, joins or shows the menu.
##
## Arguments (after "--"):
##   --solo                 play offline
##   --host [--port=N]      open a session
##   --join=ADDRESS[:PORT]  join a session
##   --join=editor:KEY@ADDRESS[:PORT]   join an editor, with the invitation of its host
##   --sleutel=KEY          the key of an editor that you host or join (for tests)
##   --ruleset=NAME         rulesets/NAME.tscn (host decides; clients follow)
##   --level=NAME           levels/NAME.tscn instead of the ruleset's own level
##                          Both are for the first match; travel goes elsewhere.
##   --with=NAME:PATH       add a module (script or scene) on this peer; repeatable
##   --quit-after=SECONDS   exit with code 2 after a while (for tests)
##   --seed=N               the same random numbers every run (for tests)
##   --beeld=NAME           the picture setting: laag, midden, hoog or lantaarn
##   --steam=uit            leave Steam alone
##   --versie=TEXT          say this is that version of the game (for tests)
##   --lockstep=...         play a session in turns; see core/net/lockstep.gd
##
## A session is one match after another. A module on the host asks for the next
## one with ctx.travel(); the old match is stopped and freed first, then the
## next one is loaded, and the host's welcome takes the clients along.
## ctx.leave() ends the session on this peer and shows the menu again. The
## menu may also ask for a ruleset by name (a room off the menu, such as the
## music room): that one is played offline, whatever --ruleset says.
##
## The editor (docs/werkplaats.md) is such a room, and another sort of session than a match:
## core/net/net.gd keeps the two apart. It begins offline, and opens for others when its
## host invites somebody.

const Args = preload("res://core/args.gd")
const Bus = preload("res://core/bus.gd")
const Context = preload("res://core/context.gd")
const Lockstep = preload("res://core/net/lockstep.gd")
const Match = preload("res://core/match.gd")
const Menu = preload("res://core/shell/menu.gd")
const MenuScene = preload("res://core/shell/menu.tscn")
const Net = preload("res://core/net/net.gd")
const Invitation = preload("res://core/shell/uitnodiging.gd")
const InvitationScene = preload("res://core/shell/uitnodiging.tscn")
const SteamRoom = preload("res://core/net/steam_room.gd")
const SteamTransport = preload("res://core/net/steam_transport.gd")
const Pad = preload("res://core/pad.gd")

const DEFAULT_PORT := 24565
const DEFAULT_RULESET := "korpshuis"
## The rulesets of an editor: the editor itself, and the match in which it tries a level.
const EDITOR_RULESETS := ["werkplaats", "werkplaats_proef"]
const EDITOR_DOCUMENT := "res://wereld"
const EDITOR_LIBRARY := &"SlarpWorkshop"
## How an invitation for an editor begins; then comes KEY@ADDRESS:PORT or the code of a room.
const EDITOR_PREFIX := "editor:"
## So many ports are tried when the first is taken.
const EDITOR_PORTS := 10
## The host of a Steam room is one of them.
const MOST_PLAYERS := 6
## Arguments that say what the first match of a session is.
const FIRST_MATCH_ARGS := ["ruleset", "level", "bestand"]
## What the menu shows for the reasons core/net/net.gd and steam_room.gd give.
const REASONS := {
	"host left": "De waard is vertrokken.",
	"connection failed": "Geen antwoord van de waard.",
	"no answer from the host": "Geen antwoord. Laat de firewall en de router van de waard het spel door?",
	"no answer from steam": "Steam geeft geen antwoord. Probeer het nog eens.",
	"no room": "Steam kan nu geen spel openen. Ben je daar wel online?",
	"room full": "Dat spel zit vol.",
	"no entry": "Je mag niet bij dat spel. Ben je op Steam bevriend met de waard?",
	"not our room": "Dat is geen spel van Colvekerels.",
	"an editor": "Dat is een editor, geen spel. Je komt er alleen in met een uitnodiging voor de editor.",
	"a match": "Dat is een spel, geen editor.",
	"no invitation": "Die uitnodiging voor de editor geldt niet. Vraag de waard om een nieuwe.",
	"put out": "De waard heeft je weggestuurd.",
}
const INVITED_TO_EDITOR := "Dit is een uitnodiging voor de editor van %s, geen spel. Kies Meedoen om te gaan."
const NO_STEAM := "Steam draait niet. Start Steam, en probeer het nog eens."
const NO_WAY_THROUGH_STEAM := "Geen verbinding met de waard via Steam. Probeer het nog eens."

var args: Dictionary = {}
## Arguments from a scene that started the game around itself; see launch_from.
var forced_args: Dictionary = {}
var headless := false
var net: Net

## Makes the transport to and from a Steam room; tests put another in its place.
var steam_way: Callable = func(room: SteamRoom) -> RefCounted: return SteamTransport.new(room)

var _direct: RefCounted  # the transport of net.gd itself: an address and a port
var _room: SteamRoom
var _invitation: Invitation
var _lockstep: Lockstep
var _match: Match
## The match that starts as soon as the one before it is gone, or null.
var _next: Match
## Handed to every match of the session; see core/context.gd.
var _chance := RandomNumberGenerator.new()
var _session: Dictionary = {}
var _first_match := true
## A module asked to go back to the menu; see leave() in core/context.gd.
var _leaving := false
## What was asked for at a room on Steam: Net.MATCH, Net.EDITOR, or "" for an invitation
## that only Steam told us about.
var _wanted := ""
## The editor waits for Steam to open its room: done(words, good).
var _invited := Callable()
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
		_chance.seed = int(str(args["seed"]))

	if args.has("lockstep"):
		_lockstep = Lockstep.new()
		_lockstep.name = "Lockstep"
		add_child(_lockstep)
	net = Net.new()
	net.name = "Net"
	add_child(net)
	net.welcomed.connect(_on_welcomed)
	net.session_ended.connect(_on_session_ended)
	net.on_invite = _invite
	net.key_changed.connect(func() -> void: _room.tell_key(net.key))
	_direct = net.transport
	_room = SteamRoom.new()
	_room.name = "SteamRoom"
	add_child(_room)
	_room.opened.connect(_on_room_opened)
	_room.entered.connect(_on_room_entered)
	_room.failed.connect(_on_room_failed)
	# Leaving a session closes its connections, which Steam may be busy with here.
	_room.invited.connect(_enter_room, CONNECT_DEFERRED)
	_direct.turns = _lockstep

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
	if _is_editor(ruleset):
		net.room = Net.EDITOR
		net.key = str(args.get("sleutel", Net.new_key()))
	if open_port:
		net.transport = _direct
		var port := _host_port()
		if not net.host_session(port):
			_fail("Kan poort %d niet openen." % port)
			return
		if _lockstep != null and not _lockstep.host(port, str(args["lockstep"])):
			_fail("Niet iedereen van --lockstep heeft zich gemeld.")
			return
		print("[boot] hosting on port %d" % port)
	_begin(ruleset)


func _begin(ruleset: String) -> void:
	_next = _make_match(ruleset)
	if _next != null:
		_start_next()


# --- a room on Steam: ask, and go on when Steam answers ---

func _open_room() -> void:
	_leave_session()
	if not _start_steam():
		_fail(NO_STEAM)
		return
	_room.open(MOST_PLAYERS)
	_menu_says("Steam opent je spel...")


func _on_room_opened() -> void:
	if _invited.is_valid():
		_on_editor_room()
		return
	net.transport = steam_way.call(_room)
	if not net.host_session(0, MOST_PLAYERS - 1):
		_fail(NO_WAY_THROUGH_STEAM)
		return
	print("[boot] hosting through Steam")
	_begin(str(args.get("ruleset", DEFAULT_RULESET)))
	if _match != null:
		_show_invitation(true)


## An invite may also come in the middle of a match: accepting it is leaving.
func _enter_room(lobby_id: int, wanted: String = "") -> void:
	_wanted = wanted
	if _room.is_open() and _room.lobby_id() == lobby_id and _match == null and _next == null:
		_on_room_entered(_room.host_id())   # it was asked whether they wanted to
		return
	_leave_session()
	if not _start_steam():
		_fail(NO_STEAM)
		return
	if not headless:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_menu("")
	_room.enter(lobby_id)
	_menu_says("Steam zoekt het spel...")


func _on_room_entered(host_steam_id: int) -> void:
	if _room.is_editor():
		if _wanted == "" and _menu != null:
			_menu.offer_invitation(EDITOR_PREFIX + _room.code(), INVITED_TO_EDITOR % _room.host_name())
			return
		if _wanted != Net.EDITOR:
			_fail(REASONS["an editor"])
			return
		net.room = Net.EDITOR
		net.key = _room.entry_key()
	elif _wanted == Net.EDITOR:
		_fail(REASONS["a match"])
		return
	net.transport = steam_way.call(_room)
	if not net.join_session(str(host_steam_id), 0):
		_fail(NO_WAY_THROUGH_STEAM)
		return
	print("[boot] joining through Steam")
	_menu_says("Verbinden met de waard...")


func _on_room_failed(reason: String) -> void:
	if _invited.is_valid():
		_tell_invited("Steam cannot open the editor for friends now. Are you online there?", false)
		return
	_fail(str(REASONS.get(reason, reason)))


func _start_steam() -> bool:
	return str(args.get("steam", "")) != "uit" and _room.start()


func _show_invitation(with_note: bool) -> void:
	if headless:
		return
	if _invitation == null:
		_invitation = InvitationScene.instantiate()
		add_child(_invitation)
		_invitation.asked.connect(_room.invite)
	_invitation.begin(_room.code(), with_note)


# --- the editor lets others in ---

static func _is_editor(ruleset: String) -> bool:
	return EDITOR_RULESETS.has(ruleset.get_file().get_basename())


## The editor asks this through core/net/net.gd. Its screen is in English, and so are these
## words. An editor that is open stays open: then there is only another invitation.
func _invite(over: String, done: Callable) -> void:
	if _invited.is_valid():
		done.call("Steam is still busy with it.", false)
		return
	_invited = done
	if net.is_networked():
		if over != "" and (over == "steam") != _room.is_open():
			_tell_invited("The editor is already open over %s." % ("Steam" if _room.is_open() else "the network"), false)
		else:
			_hand_out_invitation()
	elif over != "network" and _start_steam():
		_room.open(MOST_PLAYERS, true)
	elif over == "steam":
		_tell_invited("Steam is not running. Start Steam and try again.", false)
	else:
		net.transport = _direct
		for port in range(_host_port(), _host_port() + EDITOR_PORTS):
			if net.host_session(port, MOST_PLAYERS - 1):
				args["port"] = port
				_hand_out_invitation()
				return
		_tell_invited("No port is free to let others in.", false)


func _on_editor_room() -> void:
	net.transport = steam_way.call(_room)
	if not net.host_session(0, MOST_PLAYERS - 1):
		_room.leave()
		_tell_invited("Steam cannot open the editor for friends now.", false)
		return
	_room.tell_key(net.key)
	_hand_out_invitation()


## What a friend puts in the start menu. It says that it is the editor.
func invitation() -> String:
	if _room.is_open():
		return EDITOR_PREFIX + _room.code()
	return "%s%s@%s:%d" % [EDITOR_PREFIX, net.key, _own_address(), _host_port()]


func _hand_out_invitation() -> void:
	DisplayServer.clipboard_set(invitation())
	if _room.is_open():
		_room.invite()
		_tell_invited("Choose your friend in the window of Steam. No window? The invitation is on your clipboard: your friend puts it in the start menu.", true)
	else:
		_tell_invited("The invitation is on your clipboard. Your friend puts it in the start menu, in the field for the address.", true)


func _tell_invited(words: String, good: bool) -> void:
	var done := _invited
	_invited = Callable()
	if done.is_valid():
		done.call(words, good)


## The address of this computer at home, as others there can reach it.
static func _own_address() -> String:
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10."):
			return address
		if address.begins_with("172.") and int(address.get_slice(".", 1)) in range(16, 32):
			return address
	return "127.0.0.1"


func _version() -> String:
	return str(args.get("versie", ProjectSettings.get_setting("application/config/version", "")))

func _host_port() -> int:
	return int(str(args.get("port", DEFAULT_PORT)))


func _join(target: String) -> void:
	var to_editor := target.begins_with(EDITOR_PREFIX)
	var key := str(args.get("sleutel", ""))
	if to_editor:
		target = target.trim_prefix(EDITOR_PREFIX)
	if SteamRoom.is_code(target):
		_enter_room(target.to_int(), Net.EDITOR if to_editor else Net.MATCH)
		return
	if target.contains("@"):
		key = target.get_slice("@", 0)
		target = target.get_slice("@", 1)
	elif args.has("join") and _is_editor(str(args.get("ruleset", ""))):
		to_editor = true
	var address := target
	var port := DEFAULT_PORT
	var colon := target.rfind(":")
	if colon > 0:
		address = target.substr(0, colon)
		port = int(target.substr(colon + 1))
	if address == "":
		address = "127.0.0.1"
	_leave_session()
	if to_editor:
		net.room = Net.EDITOR
		net.key = key
	net.transport = _direct
	if _lockstep != null:
		if not _lockstep.join(address, port, str(args["lockstep"])):
			_fail("Geen beurt gekregen van de waard op %s:%d." % [address, port])
			return
	if not net.join_session(address, port):
		_fail("Kan %s:%d niet bereiken." % [address, port])
		return
	print("[boot] joining %s:%d" % [address, port])
	_menu_says("Verbinden met %s:%d..." % [address, port])


## The host plays another match; a client that was still on its way to one
## forgets that one.
func _on_welcomed(info: Dictionary) -> void:
	var host_version := str(info.get("versie", "ouder"))
	if host_version != _version():
		# This runs while the host's packet is being read.
		_fail.call_deferred("De waard speelt versie %s, jij %s. Speel allebei dezelfde." % [host_version, _version()])
		return
	var clear_first := _match != null or _next != null
	_stop_match()
	_drop_next()
	_next = _make_match(str(info.get("ruleset", DEFAULT_RULESET)))
	if _next != null:
		_next.welcomed(info)
	if _next != null and not clear_first:
		_start_next()


## See travel() in core/context.gd.
func _travel(ruleset: String) -> bool:
	if not net.is_host() or _match == null or _next != null:
		return false
	if _is_editor(ruleset) != (net.room == Net.EDITOR):
		push_warning("[boot] no journey between a match and an editor: '%s'" % ruleset)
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
	ctx.chance = _chance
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
	net.welcome_info = {"ruleset": path, "versie": _version()}
	if net.is_host():
		net.welcome_info.merge(_next.newcomer(ctx))
	net.begin_match()
	_match = _next
	_next = null
	if not _match.attach(ctx, Args.list(args, "with")):
		# Only a test or a tool adds modules. Without them it would run on for
		# minutes and prove nothing.
		get_tree().quit(3)
		return
	add_child(_match)
	if not _match.start():
		_fail("Regelstel '%s' heeft geen stelsels." % path)
		return
	print("[boot] match '%s' started as %s, id %d" % [
		path.get_file().get_basename(), "host" if net.is_host() else "client", net.local_id()])
	if _room.is_open() and not net.is_host() and _invitation == null and net.room == Net.MATCH:
		_show_invitation(false)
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
	_room.leave()
	if _invitation != null:
		_invitation.queue_free()
		_invitation = null
	_session = {}
	_invited = Callable()
	_first_match = true


func _on_session_ended(reason: String) -> void:
	print("[boot] session ended: ", reason)
	var reason_shown := str(REASONS.get(reason, reason))
	if _room.is_open() and reason in ["no answer from the host", "connection failed"]:
		reason_shown = NO_WAY_THROUGH_STEAM
	_leave_session()
	if headless:
		get_tree().quit(1)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_menu(reason_shown)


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
		_menu.friends_requested.connect(_open_room)
		_menu.join_requested.connect(_join)
		_menu.ruleset_requested.connect(_play_alone)
		_menu.quit_requested.connect(get_tree().quit)
		_menu.set_port(_host_port())
		_menu.offer_friends(_room.steam != null)
		# An installed game has its document in the pack and cannot write there. It can join an editor.
		_menu.offer_editor(ClassDB.class_exists(EDITOR_LIBRARY) and DirAccess.dir_exists_absolute(str(args.get("wereld", EDITOR_DOCUMENT)))
				and (args.has("wereld") or not OS.has_feature("template")))
		# From here on an invite can come in.
		_start_steam()
	_menu.visible = true
	_menu.set_status(status, true)


func _menu_says(text: String) -> void:
	if _menu != null:
		_menu.set_status(text)


## A room off the menu: that ruleset, offline.
func _play_alone(ruleset: String) -> void:
	_host(false, ruleset)


func _hide_menu() -> void:
	if _menu != null:
		_menu.visible = false
