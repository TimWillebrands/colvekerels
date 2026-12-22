extends RefCounted
## How peers reach each other. Swap this to move from ENet to a relay or Steam;
## nothing above core/net/net.gd knows which transport is in use.


func host(_port: int, _max_peers: int) -> MultiplayerPeer:
	return null


func join(_address: String, _port: int) -> MultiplayerPeer:
	return null


## A peer of `session` has connected; on a client that is the host. A place
## to tune the link to it.
func connected(_session: MultiplayerPeer, _peer_id: int) -> void:
	pass
