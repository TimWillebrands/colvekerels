extends "res://core/net/transport.gd"
## Direct UDP through ENet: LAN, port forwarding or a VPN.

## For a session played in turns (core/net/lockstep.gd). ENet drops stream
## packets to a peer whose answers get slower, and it times them on the wall
## clock. In turns a peer that loads a level looks slow for seconds of game
## time, so a newcomer would see nothing move. With this on, nothing is dropped.
var keep_every_packet := false


func host(port: int, max_peers: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, max_peers)
	if error != OK:
		push_warning("[net] cannot host on port %d: %s" % [port, error_string(error)])
		return null
	return peer


func join(address: String, port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address, port)
	if error != OK:
		push_warning("[net] cannot connect to %s:%d: %s" % [address, port, error_string(error)])
		return null
	return peer


func connected(session: MultiplayerPeer, peer_id: int) -> void:
	# A client has a link to the host only; it hears of the others through it.
	var linked := session.get_unique_id() == 1 or peer_id == 1
	if keep_every_packet and linked:
		var link := (session as ENetMultiplayerPeer).get_peer(peer_id)
		# ENet's own interval and acceleration, and no deceleration.
		link.throttle_configure(5000, 2, 0)
