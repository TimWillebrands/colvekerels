extends "res://core/module.gd"
## The race up the house: a time trial over the level's `Kiempunt` markers.
## The clock of a kolver runs from the moment it leaves the first point (the
## lowest `order`) until it reaches the last, the bell. Points with the same
## `order` lie on different routes; one of them is enough. Standing in the
## first point again puts the clock back.
##
## The host keeps every clock, from the places it knows the kolvers at; the
## others are told. Best times are per player: a player's own best is kept in
## `file` between sessions and told to the host at the start of a match, so
## everybody who is there stands on the board (`Tijdenbord`). Somebody who
## leaves takes their time along.
##
## A run that is a new best leaves a ghost: in the next runs a pale kolver runs
## it again, for that player only.
##
## Uses services "arena" (markers "kiempunt", "korpsklok", "tijdenbord"),
## "kolvers" (peer_ids, position_of, local_kolver) and, optional, "hats"
## (kinds, for the names on the board). In a level without points it does
## nothing.
## Service "race":
##   points() -> int                how many steps the course has, the start not
##                                  counted; 0 without a course
##   running(peer) -> Dictionary    {order, seconds}, or {} when no clock runs
##   best_of(peer) -> float         seconds, 0 for none
##   standings() -> Array[Dictionary]  [{peer, seconds, route}], the best first
##   time_text(seconds) -> String   "1:07,4"
## Bus, on every peer:
##   "race.started" {peer}
##   "race.checkpoint" {peer, order, of, seconds}
##   "race.finished" {peer, seconds, best}     best: that player's best time,
##                                             this run counted
##   "race.bell" {peer}             somebody touched the bell, racing or not
## Reacts to "match.reset": running clocks stop, best times stay.
## Net: "parcours:start" peer, "parcours:punt" [peer, order, of, seconds],
## "parcours:klaar" [peer, seconds, best, route], "parcours:uit" peer (the
## clock stopped without a finish), "parcours:klok" peer; "parcours:mijn"
## [seconds, route] (to the host: my best from before) and "parcours:tijden"
## {peer: [seconds, route]} (to all, when the board changes otherwise).
##
## Arguments:
##   --parcours-bestand=PATH  the file of the local player's best; "geen" for
##                            none. Without it a headless peer has none either.

const Args = preload("res://core/args.gd")
const NO_FILE := "geen"
## In ctx.session: {course: {"seconds", "route", "track"}} of the local player.
const SESSION_KEY := "parcours"

## Where the local player's best runs are kept between sessions.
@export var file := "user://parcours.json"
## On: every step has to be passed in turn. Off: whoever finds a way past
## some of them is a clever kerel, and only the start and the bell count.
@export var strict := false
## A clock that runs longer than this stops by itself.
@export_range(10.0, 3600.0, 10.0, "suffix:s") var give_up_seconds := 600.0
## Nobody is faster than this: a kept time below it is not believed.
@export_range(0.0, 60.0, 0.5, "suffix:s") var fastest_believed := 3.0
@export_group("Display")
## The local player's clock on the screen.
@export var show_display := true
## Seconds the end time stays on the screen.
@export_range(0.5, 20.0, 0.5, "suffix:s") var show_finish_seconds := 6.0
@export_group("Ghost")
@export var show_ghost := true
@export var ghost_model: PackedScene
@export var ghost_material: Material
## How often a second the run is written down.
@export_range(1.0, 30.0, 1.0, "suffix:Hz") var ghost_rate := 8.0

@onready var _display: Label = %Klok

var _course := ""  # the level the points are in
var _points: Array = []
var _bells: Array = []
var _boards: Array = []
var _first := 0
var _last := 0
var _file := ""

var _now := 0.0  # seconds since the match began, on this peer
## Host: peer -> {"since": float, "order": int, "routes": {name: count}}
var _runs: Dictionary = {}
var _armed: Dictionary = {}  # host: peers that stand in the start
var _at_bell: Dictionary = {}  # host: peers that touch the bell
var _best: Dictionary = {}  # every peer: peer -> [seconds, route]
## Every peer: peer -> {"since": float, "order": int}, as told by the host.
var _shown: Dictionary = {}

var _finish_until := 0.0
var _track: Array = []  # the local run so far: [x, y, z, x, y, z, ...]
var _ghost: Node3D


func _module_setup() -> void:
	var given := Args.list(ctx.args, "parcours-bestand")
	_file = str(given.back()) if not given.is_empty() else (NO_FILE if ctx.headless else file)
	ctx.net.on_event(&"parcours:mijn", _host_on_mine)
	ctx.net.on_host_event(&"parcours:start", _on_start)
	ctx.net.on_host_event(&"parcours:punt", _on_point)
	ctx.net.on_host_event(&"parcours:klaar", _on_finish)
	ctx.net.on_host_event(&"parcours:uit", _on_off)
	ctx.net.on_host_event(&"parcours:klok", _on_bell)
	ctx.net.on_host_event(&"parcours:tijden", _on_times)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.bus.on(&"match.reset", func(_data: Dictionary) -> void: _host_stop_all())
	ctx.bus.on(&"hat.changed", func(_data: Dictionary) -> void: _write_boards())
	ctx.provide(&"race", self)
	_display.visible = false


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)
		ctx.net.peer_left.connect(_host_on_left)


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)
	if ctx.net.peer_left.is_connected(_host_on_left):
		ctx.net.peer_left.disconnect(_host_on_left)


# --- service ---------------------------------------------------------------

func points() -> int:
	return _last - _first if not _points.is_empty() else 0


func running(peer_id: int) -> Dictionary:
	if not _shown.has(peer_id):
		return {}
	return {"order": int(_shown[peer_id]["order"]), "seconds": _now - float(_shown[peer_id]["since"])}


func best_of(peer_id: int) -> float:
	return float(_best[peer_id][0]) if _best.has(peer_id) else 0.0


func standings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for peer_id: int in _best:
		out.append({"peer": peer_id, "seconds": float(_best[peer_id][0]), "route": str(_best[peer_id][1])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["seconds"] < b["seconds"])
	return out


func time_text(seconds: float) -> String:
	var tenths := floori(seconds * 10.0 + 0.0001)
	return "%d:%02d,%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


func debug_text() -> String:
	return "race: %d steps, %d running, %d times" % [points(), _shown.size(), _best.size()]


# --- the level -------------------------------------------------------------

func _on_arena_loaded(data: Dictionary) -> void:
	var arena := ctx.service(&"arena")
	_course = str(data.get("path", ""))
	_points = arena.markers(&"kiempunt")
	_bells = arena.markers(&"korpsklok")
	_boards = arena.markers(&"tijdenbord")
	_shown.clear()
	_runs.clear()
	_armed.clear()
	if _points.size() < 2:
		_points = []
		return
	_first = _points[0].order
	_last = _first
	for point: Node in _points:
		_first = mini(_first, point.order)
		_last = maxi(_last, point.order)
	_write_boards()
	var kept := _kept()
	if not kept.is_empty():
		ctx.net.send_to_host(&"parcours:mijn", [kept["seconds"], kept["route"]])


# --- host ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_now += delta
	if _points.is_empty():
		return
	if ctx.net.is_host():
		_host_watch()
	_follow_local()


func _host_watch() -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return
	for peer_id: int in kolvers.peer_ids():
		var place: Variant = kolvers.position_of(peer_id)
		if place != null:
			_host_watch_one(peer_id, place)


func _host_watch_one(peer_id: int, place: Vector3) -> void:
	var touches := _bells.any(func(bell: Node) -> bool: return bell.covers(place))
	if touches and not _at_bell.has(peer_id):
		ctx.net.broadcast(&"parcours:klok", peer_id)
	if touches:
		_at_bell[peer_id] = true
	else:
		_at_bell.erase(peer_id)
	if _covered(_first, place) != null:
		_armed[peer_id] = true
		_host_stop(peer_id)
		return
	if _armed.has(peer_id):
		_armed.erase(peer_id)
		_runs[peer_id] = {"since": _now, "order": _first, "routes": {}}
		ctx.net.broadcast(&"parcours:start", peer_id)
	if not _runs.has(peer_id):
		return
	var run: Dictionary = _runs[peer_id]
	var seconds: float = _now - float(run["since"])
	if seconds > give_up_seconds:
		_host_stop(peer_id)
		return
	var furthest: int = int(run["order"]) + 1 if strict else _last
	for order in range(furthest, int(run["order"]), -1):
		var point := _covered(order, place)
		if point == null:
			continue
		run["order"] = order
		if point.route != "":
			run["routes"][point.route] = int(run["routes"].get(point.route, 0)) + 1
		if order == _last:
			_host_finish(peer_id, seconds, _main_route(run["routes"]))
		else:
			ctx.net.broadcast(&"parcours:punt", [peer_id, order - _first, _last - _first, seconds])
		return


func _host_finish(peer_id: int, seconds: float, route: String) -> void:
	_runs.erase(peer_id)
	var before := best_of(peer_id)
	var best := seconds if before == 0.0 else minf(before, seconds)
	ctx.net.broadcast(&"parcours:punt", [peer_id, _last - _first, _last - _first, seconds])
	ctx.net.broadcast(&"parcours:klaar", [peer_id, seconds, best, route])


func _host_stop(peer_id: int) -> void:
	if _runs.erase(peer_id):
		ctx.net.broadcast(&"parcours:uit", peer_id)


func _host_stop_all() -> void:
	if not ctx.net.is_host():
		return
	for peer_id: int in _runs.keys():
		_host_stop(peer_id)


func _host_on_mine(sender: int, data: Variant) -> void:
	if not (data is Array) or (data as Array).size() < 2 or not (data[0] is float or data[0] is int):
		return
	var seconds := float(data[0])
	if not is_finite(seconds) or seconds < fastest_believed or (_best.has(sender) and best_of(sender) <= seconds):
		return
	_best[sender] = [seconds, str(data[1]).left(16)]
	ctx.net.broadcast(&"parcours:tijden", _best)


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"parcours:tijden", _best)


func _host_on_left(peer_id: int) -> void:
	for kept: Dictionary in [_runs, _armed, _at_bell, _shown]:
		kept.erase(peer_id)
	if _best.erase(peer_id):
		ctx.net.broadcast(&"parcours:tijden", _best)


## The point of this order that covers the place, or null.
func _covered(order: int, place: Vector3) -> Node:
	for point: Node in _points:
		if point.order == order and point.covers(place):
			return point
	return null


## The route most of the passed points lie on.
func _main_route(routes: Dictionary) -> String:
	var most := ""
	for route: String in routes:
		if most == "" or int(routes[route]) > int(routes[most]):
			most = route
	return most


# --- every peer ------------------------------------------------------------

func _on_start(_sender: int, peer_id: int) -> void:
	_shown[peer_id] = {"since": _now, "order": 0}
	if peer_id == ctx.net.local_id():
		_track = []
		_ghost_begin()
	ctx.bus.emit(&"race.started", {"peer": peer_id})


func _on_point(_sender: int, data: Array) -> void:
	var peer_id: int = data[0]
	if _shown.has(peer_id):
		_shown[peer_id]["order"] = int(data[1])
		# The host's clock is the clock.
		_shown[peer_id]["since"] = _now - float(data[3])
	ctx.bus.emit(&"race.checkpoint", {"peer": peer_id, "order": int(data[1]), "of": int(data[2]), "seconds": float(data[3])})


func _on_finish(_sender: int, data: Array) -> void:
	var peer_id: int = data[0]
	var seconds: float = data[1]
	var best: float = data[2]
	var is_best := seconds <= best
	_shown.erase(peer_id)
	if is_best:
		_best[peer_id] = [best, str(data[3])]
	if peer_id == ctx.net.local_id():
		_ghost_end()
		if is_best:
			_keep({"seconds": seconds, "route": str(data[3]), "track": _track})
		_show_finish(seconds, best)
	_write_boards()
	ctx.bus.emit(&"race.finished", {"peer": peer_id, "seconds": seconds, "best": best})


func _on_off(_sender: int, peer_id: int) -> void:
	_shown.erase(peer_id)
	if peer_id == ctx.net.local_id():
		_ghost_end()


func _on_bell(_sender: int, peer_id: int) -> void:
	for bell: Node in _bells:
		if is_instance_valid(bell):
			bell.ring()
	ctx.bus.emit(&"race.bell", {"peer": peer_id})


func _on_times(_sender: int, times: Dictionary) -> void:
	_best = times.duplicate(true)
	_write_boards()


func _write_boards() -> void:
	var lines: Array = []
	for line in standings():
		var route := str(line["route"])
		lines.append([_name_of(line["peer"]) + (", " + route if route != "" else ""), time_text(line["seconds"])])
	for board: Node in _boards:
		if is_instance_valid(board):
			board.show_times(lines)


## Players have no names; they are known by their hats.
func _name_of(peer_id: int) -> String:
	var hats := ctx.service(&"hats")
	if hats != null:
		for kind: Dictionary in hats.kinds():
			if int(kind["worn_by"]) == peer_id:
				return str(kind["label"])
	return "Kolver %d" % peer_id


# --- the local player ------------------------------------------------------

func _follow_local() -> void:
	var run: Dictionary = running(ctx.net.local_id())
	if show_display and not ctx.headless:
		if not run.is_empty():
			_display.visible = true
			_display.text = "%s   %d / %d" % [time_text(run["seconds"]), run["order"], points()]
		elif _now >= _finish_until:
			_display.visible = false
	if run.is_empty():
		return
	var kolvers := ctx.service(&"kolvers")
	var body: Node3D = kolvers.local_kolver() if kolvers != null else null
	if body != null and _track.size() / 3 <= floori(float(run["seconds"]) * ghost_rate):
		for axis in 3:
			_track.append(snappedf(body.global_position[axis], 0.01))
	_ghost_follow(run["seconds"])


func _show_finish(seconds: float, best: float) -> void:
	_finish_until = _now + show_finish_seconds
	_display.text = "%s   %s" % [time_text(seconds), "uw beste" if seconds <= best else "uw beste is %s" % time_text(best)]


func _ghost_begin() -> void:
	_ghost_end()
	if not show_ghost or ctx.headless or ghost_model == null or (_kept().get("track", []) as Array).size() < 6:
		return
	_ghost = ghost_model.instantiate() as Node3D
	for part in _ghost.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).material_override = ghost_material
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)


func _ghost_end() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null


func _ghost_follow(seconds: float) -> void:
	if _ghost == null:
		return
	var track: Array = _kept().get("track", [])
	var at := seconds * ghost_rate
	var step := floori(at)
	if (step + 2) * 3 > track.size():
		_ghost_end()
		return
	var from := Vector3(track[step * 3], track[step * 3 + 1], track[step * 3 + 2])
	var to := Vector3(track[step * 3 + 3], track[step * 3 + 4], track[step * 3 + 5])
	_ghost.global_position = from.lerp(to, at - step)
	var ahead := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if ahead.length() > 0.05:
		_ghost.rotation.y = atan2(ahead.x, ahead.z)


# --- what is kept ----------------------------------------------------------

## The local player's best run on this course, or {}.
func _kept() -> Dictionary:
	if not (ctx.session.get(SESSION_KEY) is Dictionary):
		ctx.session[SESSION_KEY] = _load()
	return ctx.session[SESSION_KEY].get(_course, {})


func _keep(run: Dictionary) -> void:
	_kept()
	var all: Dictionary = ctx.session[SESSION_KEY]
	all[_course] = run
	if _file == NO_FILE:
		return
	var written := FileAccess.open(_file, FileAccess.WRITE)
	if written == null:
		push_warning("[parcours] cannot write %s: %s" % [_file, error_string(FileAccess.get_open_error())])
		return
	written.store_string(JSON.stringify(all))
	written.close()


func _load() -> Dictionary:
	if _file == NO_FILE or not FileAccess.file_exists(_file):
		return {}
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file))
	var good := {}
	if read is Dictionary:
		for course: String in read:
			var run: Variant = read[course]
			if run is Dictionary and run.get("seconds") is float and run.get("track") is Array \
					and (run["track"] as Array).all(func(number: Variant) -> bool: return number is float):
				good[course] = {"seconds": run["seconds"], "route": str(run.get("route", "")), "track": run["track"]}
	else:
		push_warning("[parcours] cannot read %s: starting afresh" % _file)
	return good
