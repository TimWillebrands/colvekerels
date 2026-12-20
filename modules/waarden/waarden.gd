extends "res://core/module.gd"
## Values that change how other modules behave: a class strikes harder, a path
## makes a kolver faster, a team gift makes towers reach further. Whoever
## grants such a thing writes it here and whoever is affected reads it here,
## so neither has to know the other.
##
## A value is a bonus under a key, such as "slag.schade" 0.5 for half as much
## damage again. Each grant is a named source that belongs to one peer, or to
## the team (owner 0). Reading adds up every source of that peer and of the
## team. What a key means is up to the module that reads it.
##
## Service "mods":
##   total(owner, key) -> float          0.0 when nothing was granted
##   set_source(owner, source, values)   (host) replaces what that source
##                                       grants; an empty Dictionary ends it
##   clear_all()                         (host)
##   sources(owner) -> Dictionary        source -> {key: bonus}, for display
## Bus: emits "mods.changed" {owner} on every peer; owner 0 touches everyone.
##
## A source belongs to the module that granted it. That module also ends it,
## for instance when a match starts over.

const TEAM := 0

var _granted: Dictionary = {}  # owner -> {source -> {key -> float}}


func _module_setup() -> void:
	ctx.net.on_event(&"waarden:set", _on_set)
	ctx.net.on_event(&"waarden:all", _on_all)
	ctx.provide(&"mods", self)


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func total(owner_id: int, key: StringName) -> float:
	var sum := _sum(owner_id, key)
	if owner_id != TEAM:
		sum += _sum(TEAM, key)
	return sum


func set_source(owner_id: int, source: StringName, values: Dictionary) -> void:
	if not ctx.net.is_host():
		push_error("[waarden] only the host grants values")
		return
	ctx.net.broadcast(&"waarden:set", [owner_id, String(source), values])


func clear_all() -> void:
	if ctx.net.is_host():
		ctx.net.broadcast(&"waarden:all", {})


func sources(owner_id: int) -> Dictionary:
	var found: Dictionary = _granted.get(owner_id, {})
	return found.duplicate(true)


func debug_text() -> String:
	var count := 0
	for owner_id: int in _granted:
		count += (_granted[owner_id] as Dictionary).size()
	return "mods: %d source(s)" % count


# --- every peer ------------------------------------------------------------

func _on_set(_sender: int, payload: Variant) -> void:
	var owner_id: int = payload[0]
	var source: String = payload[1]
	var values: Dictionary = payload[2]
	if values.is_empty():
		if _granted.has(owner_id):
			(_granted[owner_id] as Dictionary).erase(source)
	else:
		if not _granted.has(owner_id):
			_granted[owner_id] = {}
		_granted[owner_id][source] = values
	ctx.bus.emit(&"mods.changed", {"owner": owner_id})


func _on_all(_sender: int, payload: Variant) -> void:
	var before := _granted.keys()
	_granted = (payload as Dictionary).duplicate(true)
	for owner_id: int in before:
		if not _granted.has(owner_id):
			ctx.bus.emit(&"mods.changed", {"owner": owner_id})
	for owner_id: int in _granted:
		ctx.bus.emit(&"mods.changed", {"owner": owner_id})


# --- host ------------------------------------------------------------------

func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"waarden:all", _granted)


func _sum(owner_id: int, key: StringName) -> float:
	var sum := 0.0
	var by_source: Dictionary = _granted.get(owner_id, {})
	var name_of_key := String(key)
	for source: String in by_source:
		sum += float((by_source[source] as Dictionary).get(name_of_key, 0.0))
	return sum
