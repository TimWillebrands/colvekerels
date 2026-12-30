extends "res://core/net/transport.gd"
## Through Steam: players reach each other over Valve's relays, so nobody opens
## a port. The address is the Steam id of the host; core/net/steam_room.gd knows it.

const Room = preload("res://core/net/steam_room.gd")
const HOST_ID := 1

var _room: Room
var _barred: Array[int] = []   # Steam ids


func _init(room: Room) -> void:
	_room = room
	# The first connection may still have to find a relay.
	join_timeout_seconds = 25.0


func host(_port: int, _max_peers: int) -> MultiplayerPeer:
	var peer := _new_peer()
	if peer == null or int(peer.call(&"create_host", 0)) != OK:
		push_warning("[net] cannot host through Steam")
		return null
	return peer


func join(address: String, _port: int) -> MultiplayerPeer:
	var peer := _new_peer()
	if peer == null or int(peer.call(&"create_client", address.to_int(), 0)) != OK:
		push_warning("[net] cannot connect through Steam")
		return null
	return peer


func admits(session: MultiplayerPeer, peer_id: int) -> bool:
	if session.get_unique_id() != HOST_ID:
		return true
	var steam_id := _steam_id_of(session, peer_id)
	return not _barred.has(steam_id) and _room.welcomes(steam_id)


func bar(session: MultiplayerPeer, peer_id: int) -> void:
	_barred.append(_steam_id_of(session, peer_id))


func _new_peer() -> MultiplayerPeer:
	return ClassDB.instantiate(&"SteamMultiplayerPeer") as MultiplayerPeer


func _steam_id_of(session: MultiplayerPeer, peer_id: int) -> int:
	return int(session.call(&"get_steam_id_for_peer_id", peer_id))
