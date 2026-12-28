extends "res://core/module.gd"
## The agenda: what a first match teaches, as points on the korps's agenda. No
## lesson stands apart from the match. A point is done by doing the thing where
## it is of use: striking the spirits on the road, feeding the tower that is
## empty, climbing the dune above the nest. One point at a time stands on the
## screen; whoever is ahead of it gets it at once, and the whole team has the
## same agenda.
##
## Give a ruleset this module and fill `points`, each an Agendapunt. Points
## speak of places by the id of an Agendaplek in the level.
##
## Uses services "arena" (markers "agendaplek"), "kolvers" (peer_ids,
## position_of, velocity_of), "progress" (web_nodes) and "treasury" (add).
##
## Service "agenda":
##   now() -> Dictionary   {} when there is none left, else {id, title, story,
##                         how, keys, number, of, have, count, place}; place is
##                         a Vector3 or null
##   request_skip()        passes over the point
##   request_close()       ends the agenda for everybody
## Bus: emits "agenda.point" {id, title, closing, number, of, passed} when one
## is over (passed: skipped or dropped) and "agenda.changed" {}, on every peer.
## Reacts to every event its points name and to "match.reset".
## Net: events "agenda:state", "agenda:over" (host to all), "agenda:ask".
## Input: N (agenda_verder) skips a point; held for a second it ends the agenda.
## Command line: --agenda-uit begins without one.

const InputUtil = preload("res://core/input_util.gd")

@export var points: Array[Agendapunt] = []
## Seconds between two points, so the closing words can be read.
@export_range(0.0, 10.0, 0.1) var pause_seconds := 2.2
## Holding the key this long ends the agenda.
@export_range(0.3, 5.0, 0.1) var close_hold_seconds := 1.0

var _at := 0
var _have := 0

# host
var _seen: Array[int] = []     # how often each point's event happened
var _drops: Array[int] = []    # and the event that drops it
var _pause := 0.0
var _told_have := -1

var _held := 0.0


func _module_setup() -> void:
	InputUtil.ensure_key(&"agenda_verder", KEY_N)
	ctx.net.on_event(&"agenda:state", _on_state)
	ctx.net.on_event(&"agenda:over", _on_over)
	ctx.net.on_event(&"agenda:ask", _host_on_ask)
	ctx.bus.on(&"match.reset", func(_data: Dictionary) -> void: _host_begin())
	ctx.provide(&"agenda", self)
	var named := {}
	for point in points:
		if point.event != "":
			named[point.event] = true
		if point.dropped_by != "":
			named[point.dropped_by] = true
	for event: String in named:
		ctx.bus.on(StringName(event), _host_on_event.bind(event))
	_empty_counts()
	if ctx.args.has("agenda-uit"):
		_at = points.size()


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)
	ctx.bus.emit(&"agenda.changed", {})


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service -------------------------------------------------------------------

func now() -> Dictionary:
	if _at >= points.size():
		return {}
	var point := points[_at]
	var marker := _place(point.place)
	return {
		"id": point.id, "title": point.title, "story": point.story, "how": point.how, "keys": point.keys,
		"number": _at + 1, "of": points.size(), "have": mini(_have, point.count), "count": point.count,
		"place": marker.global_position if marker != null else null,
	}


func request_skip() -> void:
	ctx.net.send_to_host(&"agenda:ask", ["skip", _at])


func request_close() -> void:
	ctx.net.send_to_host(&"agenda:ask", ["close", _at])


func debug_text() -> String:
	return "agenda: %s" % ("closed" if _at >= points.size() else "%d/%d %s" % [_at + 1, points.size(), points[_at].id])


# --- host ------------------------------------------------------------------------

func _empty_counts() -> void:
	_seen.resize(points.size())
	_seen.fill(0)
	_drops.resize(points.size())
	_drops.fill(0)


func _host_begin() -> void:
	if not ctx.net.is_host() or ctx.args.has("agenda-uit"):
		return
	_empty_counts()
	_at = 0
	_pause = 0.0
	_host_tell(0)


func _host_on_event(data: Dictionary, event: String) -> void:
	if not ctx.net.is_host():
		return
	for index in range(_at, points.size()):
		var point := points[index]
		if point.event == event and _fits(data, point.with) and (point.ahead or index == _at):
			_seen[index] += 1
		if point.dropped_by == event and _fits(data, point.dropped_with):
			_drops[index] += 1


func _fits(data: Dictionary, wanted: Dictionary) -> bool:
	for key: Variant in wanted:
		var value := str(data.get(key, ""))
		var asked: Variant = wanted[key]
		if asked is Array or asked is PackedStringArray:
			if not Array(asked).any(func(one: Variant) -> bool: return str(one) == value):
				return false
		elif str(asked) != value:
			return false
	return true


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_hold(delta)
	if not ctx.net.is_host() or _at >= points.size():
		return
	if _pause > 0.0:
		_pause -= delta
		return
	var point := points[_at]
	if _host_is_done(point):
		_host_over(false)
	elif point.dropped_by != "" and _drops[_at] >= point.dropped_count:
		_host_over(true)
	elif point.event != "" and _seen[_at] != _told_have:
		_host_tell(_seen[_at])


func _host_is_done(point: Agendapunt) -> bool:
	if point.event != "":
		return _seen[_at] >= point.count
	if point.web_node:
		return _someone_grew()
	var marker := _place(point.place)
	return marker != null and _someone_at(marker, point.speed)


func _someone_grew() -> bool:
	var progress := ctx.service(&"progress")
	var kolvers := ctx.service(&"kolvers")
	if progress == null or kolvers == null or not progress.has_method("web_nodes"):
		return true  # nothing to learn here
	for peer: int in kolvers.peer_ids():
		for node: Dictionary in progress.web_nodes(peer):
			if node["taken"] and node["size"] != "start":
				return true
	return false


func _someone_at(marker: Node3D, speed: float) -> bool:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return false
	for peer: int in kolvers.peer_ids():
		var at: Variant = kolvers.position_of(peer)
		if at is Vector3 and marker.covers(at) and (speed <= 0.0 or kolvers.velocity_of(peer).length() >= speed):
			return true
	return false


func _host_over(passed: bool) -> void:
	var point := points[_at]
	if not passed and point.coins > 0:
		var treasury := ctx.service(&"treasury")
		if treasury != null and treasury.has_method("add"):
			treasury.add(point.coins, &"agenda")
	_at += 1
	_pause = 0.0 if passed else pause_seconds
	ctx.net.broadcast(&"agenda:over", [_at - 1, passed])
	_host_tell(_seen[_at] if _at < points.size() else 0)


func _host_tell(have: int) -> void:
	_told_have = have
	ctx.net.broadcast(&"agenda:state", [_at, have])


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"agenda:state", [_at, maxi(_told_have, 0)])


func _host_on_ask(_sender: int, payload: Variant) -> void:
	var asked: Array = payload
	# Two players that press at once skip one point, not two.
	if _at >= points.size() or int(asked[1]) != _at:
		return
	if asked[0] == "skip":
		_host_over(true)
	elif asked[0] == "close":
		_at = points.size()
		_host_tell(0)


# --- every peer ------------------------------------------------------------------

func _on_state(_sender: int, payload: Variant) -> void:
	_at = int(payload[0])
	_have = int(payload[1])
	ctx.bus.emit(&"agenda.changed", {})


func _on_over(_sender: int, payload: Variant) -> void:
	var index := int(payload[0])
	if index < 0 or index >= points.size():
		return
	var point := points[index]
	ctx.bus.emit(&"agenda.point", {
		"id": point.id, "title": point.title, "closing": point.closing, "number": index + 1, "of": points.size(),
		"passed": bool(payload[1]),
	})


func _place(id: String) -> Node3D:
	var arena := ctx.service(&"arena")
	if id == "" or arena == null or not arena.has_method("markers"):
		return null
	for marker: Node in arena.markers(&"agendaplek"):
		if str(marker.get("id")) == id:
			return marker as Node3D
	return null


func _hold(delta: float) -> void:
	if ctx.headless or _at >= points.size() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_held = 0.0
		return
	if Input.is_action_pressed(&"agenda_verder"):
		if _held >= 0.0:
			_held += delta
			if _held >= close_hold_seconds:
				_held = -1.0
				request_close()
	else:
		if _held > 0.0:
			request_skip()
		_held = 0.0
