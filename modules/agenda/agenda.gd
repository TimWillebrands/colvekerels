extends "res://core/module.gd"
## The agenda: what a first match teaches, as points on the korps's agenda. No
## lesson stands apart from the match. A point is done by doing the thing where
## it is of use: striking the spirits on the road, feeding the tower that is
## empty, climbing the dune above the nest. One point at a time stands on the
## screen; whoever is ahead of it gets it at once, and the whole team has the
## same agenda.
##
## The rules are in the core: slarp/agenda/ (`_core`), where a point is a number:
## its place in `points`. This script tells it the points, which events of the bus
## fit them and who is at a place, and does what its events say.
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

## What the core tells: one of these and two whole numbers.
enum Event { PAY, OVER, STATE }
## What the core has to know for the point that is on.
enum Look { NOTHING, GROWTH, PLACE }

@export var points: Array[Agendapunt] = []
## Seconds between two points, so the closing words can be read.
@export_range(0.0, 10.0, 0.1) var pause_seconds := 2.2
## Holding the key this long ends the agenda.
@export_range(0.3, 5.0, 0.1) var close_hold_seconds := 1.0

var _core := Kern.make(&"SlarpLesson")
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
	_tell_points()
	if ctx.args.has("agenda-uit"):
		_core.receive(points.size(), 0)


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)
	ctx.bus.emit(&"agenda.changed", {})


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service -------------------------------------------------------------------

func now() -> Dictionary:
	if not _core.is_open():
		return {}
	var at: int = _core.at()
	var point := points[at]
	var marker := _place(point.place)
	return {
		"id": point.id, "title": point.title, "story": point.story, "how": point.how, "keys": point.keys,
		"number": at + 1, "of": points.size(), "have": mini(_core.have(), point.count), "count": point.count,
		"place": marker.global_position if marker != null else null,
	}


func request_skip() -> void:
	ctx.net.send_to_host(&"agenda:ask", ["skip", _core.at()])


func request_close() -> void:
	ctx.net.send_to_host(&"agenda:ask", ["close", _core.at()])


func debug_text() -> String:
	if not _core.is_open():
		return "agenda: closed"
	return "agenda: %d/%d %s" % [_core.at() + 1, points.size(), points[_core.at()].id]


# --- host ------------------------------------------------------------------------

func _tell_points() -> void:
	var rows := PackedFloat64Array()
	for point in points:
		rows.append_array(Kern.row(point, _core.point_names()))
	_core.set_points(rows, pause_seconds)


## Does what the core says. It gives one event at a time: what a payment or the end
## of a point sets off counts before the next one.
func _host_act() -> void:
	var event: PackedFloat64Array = _core.next()
	while not event.is_empty():
		var a := int(event[1])
		var b := int(event[2])
		match int(event[0]) as Event:
			Event.PAY:
				var treasury := ctx.service(&"treasury")
				if treasury != null and treasury.has_method("add"):
					treasury.add(a, &"agenda")
			Event.OVER:
				ctx.net.broadcast(&"agenda:over", [a, b == 1])
			Event.STATE:
				ctx.net.broadcast(&"agenda:state", [a, b])
		event = _core.next()


func _host_begin() -> void:
	if not ctx.net.is_host() or ctx.args.has("agenda-uit"):
		return
	_core.begin()
	_host_act()


func _host_on_event(data: Dictionary, event: String) -> void:
	if not ctx.net.is_host():
		return
	for index in points.size():
		var point := points[index]
		if point.event == event and _fits(data, point.with):
			_core.happened(index)
		if point.dropped_by == event and _fits(data, point.dropped_with):
			_core.dropping(index)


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
	if not ctx.net.is_host() or not _core.is_open():
		return
	_tell_points()
	var found := -1.0
	match _core.looks_for() as Look:
		Look.GROWTH:
			found = 0.0 if _someone_grew() else -1.0
		Look.PLACE:
			found = _fastest_at(_place(points[_core.at()].place))
	_core.step(delta, found)
	_host_act()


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


## The speed of the fastest who is there, or -1 when nobody is.
func _fastest_at(marker: Node3D) -> float:
	var fastest := -1.0
	var kolvers := ctx.service(&"kolvers")
	if marker == null or kolvers == null:
		return fastest
	for peer: int in kolvers.peer_ids():
		var at: Variant = kolvers.position_of(peer)
		if at is Vector3 and marker.covers(at):
			fastest = maxf(fastest, kolvers.velocity_of(peer).length())
	return fastest


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"agenda:state", [_core.at(), _core.have()])


func _host_on_ask(_sender: int, payload: Variant) -> void:
	var asked: Array = payload
	if asked[0] == "skip":
		_core.skip(int(asked[1]))
	elif asked[0] == "close":
		_core.close(int(asked[1]))
	_host_act()


# --- every peer ------------------------------------------------------------------

func _on_state(_sender: int, payload: Variant) -> void:
	_core.receive(int(payload[0]), int(payload[1]))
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
	if ctx.headless or not _core.is_open() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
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
