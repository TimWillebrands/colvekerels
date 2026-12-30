extends RefCounted
## How peers reach each other. Swap this to move from ENet to a relay or Steam;
## nothing above core/net/net.gd knows which transport is in use.

## How long a client waits for the host's welcome.
var join_timeout_seconds := 8.0


func host(_port: int, _max_peers: int) -> MultiplayerPeer:
	return null


func join(_address: String, _port: int) -> MultiplayerPeer:
	return null


## Host: may this peer stay? One that may not is disconnected unheard.
func admits(_session: MultiplayerPeer, _peer_id: int) -> bool:
	return true


## Host: whoever this peer is, `admits` refuses them from now on. Only where a peer is
## somebody; elsewhere the key of the invitation changes.
func bar(_session: MultiplayerPeer, _peer_id: int) -> void:
	pass


## A peer of `session` has connected; on a client that is the host. A place
## to tune the link to it.
func connected(_session: MultiplayerPeer, _peer_id: int) -> void:
	pass
