extends Node
## A room on Steam: a friends-only lobby through which players find the host.
## The game itself travels over core/net/steam_transport.gd.
##
## Steam answers later, or never. An answer to something that was called off in
## the meantime is not acted on; a lobby it brings along is left again.
##
## The app is `steam/initialization/app_data/app_id` in the project settings.
## 480 is Valve's test app. Everyone who tries Steam shares it, so a lobby
## counts as ours only when it carries HOST_KEY.

## Host: the room is there; players may come.
signal opened
## Guest: we are in the room of the player with this Steam id.
signal entered(host_steam_id: int)
## The room we asked for will not come; the reasons are in core/boot.gd.
signal failed(reason: String)
## The player accepted an invite, or chose "Join game" at a friend.
signal invited(lobby_id: int)

enum Phase { CLOSED, OPENING, ENTERING, OPEN }

const APP_ID_SETTING := "steam/initialization/app_data/app_id"
const HOST_KEY := "colvekerels_waard"
## What an editor says of itself: that it is one, who keeps it, and the key that its host
## wants to see. Who knows the number of the lobby can read them, and that is the invitation.
const SORT_KEY := "colvekerels_soort"
const NAME_KEY := "colvekerels_naam"
const ENTRY_KEY := "colvekerels_sleutel"
const EDITOR := "editor"
const ANSWER_SECONDS := 15.0
const CODE_DIGITS_AT_LEAST := 17
# Steam's own numbers. The class Steam is missing where the addon has no
# library, and a script that names it would not compile there.
const INIT_OK := 0
const RESULT_OK := 1
const LOBBY_PRIVATE := 0
const LOBBY_FRIENDS_ONLY := 1
const ENTER_OK := 1
const ENTER_FULL := 4
const RELATION_FRIEND := 3

## The Steam singleton, or null without the addon.
var steam: Object = Engine.get_singleton(&"Steam") if Engine.has_singleton(&"Steam") else null

var _running := false
var _phase := Phase.CLOSED
var _lobby := 0
var _waited := 0.0
var _as_editor := false


## The code a player can type is the number of the lobby.
static func is_code(text: String) -> bool:
	return text.length() >= CODE_DIGITS_AT_LEAST and text.is_valid_int() and text.to_int() > 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## False when Steam is not running; ask again later.
func start() -> bool:
	if _running:
		return true
	var app_id := int(ProjectSettings.get_setting(APP_ID_SETTING, 0))
	if steam == null or app_id <= 0:
		return false
	var result: Dictionary = steam.steamInitEx(app_id, false)
	if int(result.get("status", -1)) != INIT_OK:
		print("[steam] not available: ", result.get("verbal", ""))
		return false
	steam.lobby_created.connect(_on_lobby_created)
	steam.lobby_joined.connect(_on_lobby_joined)
	steam.join_requested.connect(_on_join_requested)
	# Finding the relays takes seconds; begin before someone wants to play.
	steam.initRelayNetworkAccess()
	_running = true
	set_process(true)
	print("[steam] running as app %d" % app_id)
	return true


## An editor is not shown to friends: only who is invited finds it.
func open(max_players: int, as_editor := false) -> void:
	leave()
	_as_editor = as_editor
	_ask(Phase.OPENING)
	steam.createLobby(LOBBY_PRIVATE if as_editor else LOBBY_FRIENDS_ONLY, max_players)


func enter(lobby_id: int) -> void:
	leave()
	_lobby = lobby_id
	_ask(Phase.ENTERING)
	steam.joinLobby(lobby_id)


func leave() -> void:
	if _phase == Phase.OPEN:
		steam.leaveLobby(_lobby)
	_phase = Phase.CLOSED
	_lobby = 0


func is_open() -> bool:
	return _phase == Phase.OPEN


func lobby_id() -> int:
	return _lobby


## In a room: the Steam id of its host, or 0.
func host_id() -> int:
	return str(steam.getLobbyData(_lobby, HOST_KEY)).to_int() if is_open() else 0


func code() -> String:
	return str(_lobby) if is_open() else ""


## In a room: is it an editor?
func is_editor() -> bool:
	return is_open() and str(steam.getLobbyData(_lobby, SORT_KEY)) == EDITOR


func host_name() -> String:
	return str(steam.getLobbyData(_lobby, NAME_KEY)) if is_open() else ""


func entry_key() -> String:
	return str(steam.getLobbyData(_lobby, ENTRY_KEY)) if is_open() else ""


## Host of an editor: what who enters has to show.
func tell_key(key: String) -> void:
	if is_open():
		steam.setLobbyData(_lobby, ENTRY_KEY, key)


## Opens Steam's own list of friends, where the overlay works.
func invite() -> void:
	if is_open():
		steam.activateGameOverlayInviteDialog(_lobby)


## Anyone who knows the host's Steam id can knock without the lobby. A friend
## may be here before Steam tells us that they entered it.
func welcomes(steam_id: int) -> bool:
	if not is_open() or steam_id == 0:
		return false
	for index in int(steam.getNumLobbyMembers(_lobby)):
		if int(steam.getLobbyMemberByIndex(_lobby, index)) == steam_id:
			return true
	return int(steam.getFriendRelationship(steam_id)) == RELATION_FRIEND


func _process(delta: float) -> void:
	steam.run_callbacks()
	if _phase == Phase.OPENING or _phase == Phase.ENTERING:
		_waited += delta
		if _waited > ANSWER_SECONDS:
			_give_up("no answer from steam")


func _exit_tree() -> void:
	leave()


func _ask(phase: Phase) -> void:
	_phase = phase
	_waited = 0.0


func _give_up(reason: String) -> void:
	leave()
	failed.emit(reason)


func _on_lobby_created(result: int, lobby: int) -> void:
	if _phase != Phase.OPENING:
		if result == RESULT_OK and lobby != _lobby:
			steam.leaveLobby(lobby)
		return
	if result != RESULT_OK:
		_give_up("no room")
		return
	_lobby = lobby
	_phase = Phase.OPEN
	steam.setLobbyData(lobby, HOST_KEY, str(steam.getSteamID()))
	if _as_editor:
		steam.setLobbyData(lobby, SORT_KEY, EDITOR)
		steam.setLobbyData(lobby, NAME_KEY, str(steam.getPersonaName()))
	opened.emit()


## Steam also says this to the host about the lobby it just made.
func _on_lobby_joined(lobby: int, _permissions: int, _locked: bool, response: int) -> void:
	if _phase != Phase.ENTERING or lobby != _lobby:
		if response == ENTER_OK and lobby != _lobby:
			steam.leaveLobby(lobby)
		return
	if response != ENTER_OK:
		_give_up("room full" if response == ENTER_FULL else "no entry")
		return
	_phase = Phase.OPEN
	# Not getLobbyOwner(): when the host leaves, Steam makes a guest the owner.
	var host := host_id()
	if host == 0:
		_give_up("not our room")
		return
	entered.emit(host)


func _on_join_requested(lobby: int, _friend: int) -> void:
	if lobby != _lobby:
		invited.emit(lobby)
