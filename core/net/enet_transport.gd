extends "res://core/net/transport.gd"
## Direct UDP through ENet: LAN, port forwarding or a VPN.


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
