extends RefCounted
## A host-owned collection that exists on every peer: kolvers, balls, pins,
## later towers. The host spawns and despawns; every peer runs the callbacks.
## A peer that joins late receives the whole set at once.
## Create through net.create_set().

var set_name: StringName
var items: Dictionary = {}  # id -> Dictionary of spawn data

var _net: Node
var _on_spawn: Callable
var _on_despawn: Callable
var _refresh: Callable
var _next_id := 1
var _ev_spawn: StringName
var _ev_despawn: StringName
var _ev_reset: StringName


func _init(net: Node, name_of_set: StringName, on_spawn: Callable, on_despawn: Callable, refresh: Callable) -> void:
	_net = net
	set_name = name_of_set
	_on_spawn = on_spawn
	_on_despawn = on_despawn
	_refresh = refresh
	_ev_spawn = StringName("set:%s:spawn" % set_name)
	_ev_despawn = StringName("set:%s:despawn" % set_name)
	_ev_reset = StringName("set:%s:reset" % set_name)
	_net.on_event(_ev_spawn, _rx_spawn)
	_net.on_event(_ev_despawn, _rx_despawn)
	_net.on_event(_ev_reset, _rx_reset)


## Host. The spawn callback has already run locally when this returns.
func spawn(data: Dictionary) -> int:
	if not _net.is_host():
		push_error("[set %s] only the host spawns" % set_name)
		return -1
	var id := _next_id
	_next_id += 1
	_net.broadcast(_ev_spawn, [id, data])
	return id


## Host.
func despawn(id: int) -> void:
	if _net.is_host() and items.has(id):
		_net.broadcast(_ev_despawn, id)


## Host: send the whole set to one peer.
func replay_to(peer_id: int) -> void:
	var dump := {}
	for id: int in items:
		if _refresh.is_valid():
			dump[id] = _refresh.call(id, items[id])
		else:
			dump[id] = items[id]
	_net.send_to(peer_id, _ev_reset, dump)


func _rx_spawn(_sender: int, payload: Variant) -> void:
	var id: int = payload[0]
	var data: Dictionary = payload[1]
	items[id] = data
	_on_spawn.call(id, data)


func _rx_despawn(_sender: int, payload: Variant) -> void:
	var id: int = payload
	if items.erase(id):
		_on_despawn.call(id)


func _rx_reset(_sender: int, payload: Variant) -> void:
	for id: int in items.keys():
		_on_despawn.call(id)
	items.clear()
	var dump: Dictionary = payload
	for id: int in dump:
		var data: Dictionary = dump[id]
		items[id] = data
		_on_spawn.call(id, data)
