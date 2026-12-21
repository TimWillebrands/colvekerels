extends "res://core/net/transport.gd"
## Direct UDP through ENet: LAN, port forwarding or a VPN.

const ENET_THROTTLE_INTERVAL_MSEC := 5000
const ENET_THROTTLE_ACCELERATION := 2
const NO_THROTTLE_DECELERATION := 0
## A client id has 31 bits; this leaves 16 ranges of ids, one per roster place.
const IDS_PER_ROSTER_PLACE := 1 << 27
const HOST_ID := 1

## For a session played in turns (core/net/lockstep.gd). ENet drops stream
## packets to a peer whose answers get slower, and it times them on the wall
## clock. In turns a peer that loads a level looks slow for seconds of game
## time, so a newcomer would see nothing move. With this on, nothing is dropped.
var keep_every_packet := false
## For a session played in turns: this client's place on the host's roster,
## or -1. Godot draws a client's id at random, so anything that sorts peers
## by id would order them differently every run. With a place, join() draws
## until the id falls in that place's range, and ids sort in roster order.
var roster_place := -1


func host(port: int, max_peers: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, max_peers)
	if error != OK:
		push_warning("[net] cannot host on port %d: %s" % [port, error_string(error)])
		return null
	return peer


func join(address: String, port: int) -> MultiplayerPeer:
	while true:
		var peer := ENetMultiplayerPeer.new()
		var error := peer.create_client(address, port)
		if error != OK:
			push_warning("[net] cannot connect to %s:%d: %s" % [address, port, error_string(error)])
			return null
		if roster_place < 0 or peer.get_unique_id() / IDS_PER_ROSTER_PLACE == roster_place:
			return peer
		# Closing it would still send its request, and the host would hold a
		# place for a client that never comes.
		peer.get_peer(HOST_ID).reset()
	return null


func connected(session: MultiplayerPeer, peer_id: int) -> void:
	# A client has a link to the host only; it hears of the others through it.
	var linked := session.get_unique_id() == HOST_ID or peer_id == HOST_ID
	if keep_every_packet and linked:
		var link := (session as ENetMultiplayerPeer).get_peer(peer_id)
		link.throttle_configure(ENET_THROTTLE_INTERVAL_MSEC, ENET_THROTTLE_ACCELERATION, NO_THROTTLE_DECELERATION)
