extends Object
## Stands in for the Steam singleton: remembers what it was asked and says
## nothing until the test does. Numbers and signals are those of GodotSteam.

signal lobby_created(connect: int, lobby_id: int)
signal lobby_joined(lobby: int, permissions: int, locked: bool, response: int)
signal join_requested(lobby_id: int, steam_id: int)

const ME := 76561190000000001

var runs := true
var calls: Array[String] = []
var data: Dictionary = {}
var members: Array[int] = [ME]
var friends: Array[int] = []


func steamInitEx(app_id: int, _embed: bool) -> Dictionary:
	calls.append("init %d" % app_id)
	return {"status": 0 if runs else 2, "verbal": "" if runs else "no Steam client"}

func run_callbacks() -> void: pass
func initRelayNetworkAccess() -> void: pass
func getSteamID() -> int: return ME
func getPersonaName() -> String: return "Kees"
func createLobby(kind: int, most: int) -> void: calls.append("create %d %d" % [kind, most])
func joinLobby(lobby: int) -> void: calls.append("join %d" % lobby)
func leaveLobby(lobby: int) -> void: calls.append("leave %d" % lobby)
func setLobbyData(_lobby: int, key: String, value: String) -> bool:
	data[key] = value
	return true
func getLobbyData(_lobby: int, key: String) -> String: return data.get(key, "")
func getNumLobbyMembers(_lobby: int) -> int: return members.size()
func getLobbyMemberByIndex(_lobby: int, index: int) -> int: return members[index]
func getFriendRelationship(id: int) -> int: return 3 if friends.has(id) else 0
func activateGameOverlayInviteDialog(lobby: int) -> void: calls.append("invite %d" % lobby)
