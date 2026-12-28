extends "res://core/module.gd"
## The keeper of a training ground: what a level needs to try things out with
## no match around it. It stands where the wave director would: there are no
## waves and no cheeses, and nothing is won or lost.
##
## Dummies. For every `Oefenpop` in the level (group "oefenpop") a spirit of
## its kind stands on the road nearest to it (mobs.stand), at the post's own
## place on that road. Beaten, a fresh one stands there after the post's
## `respawn_seconds`. Every peer hangs a board at a post that asks for one:
## the spirit's health, the last hit, the damage per second over the last
## `dps_window` seconds, the hardest hit and the total, all counted from
## "mob.hit".
##
## Sources. For every `Geestenbron` (group "geestenbron") a spirit of its kind
## sets out on the road nearest to it every `interval` seconds while the
## source runs. G switches the sources: all off when one runs, else all on.
## A spirit that reaches the end of its road just goes.
##
## H clears the ground: every spirit goes, fresh dummies stand at their posts
## and the boards and the meter start again. Towers, pieces, the purse and
## what the players have grown stay.
##
## Meter. Two lines in the corner of the screen for the local kolver (the
## middle of the bottom edge is the hand panel's): its speed over the ground
## now and the top since the last clearing, and how high and how far its last
## time off the ground took it.
##
## A post and a source are read again every time they are used, so changing
## one in the editor while the game runs shows at the next spirit.
##
## Uses services "arena" (markers oefenpop, geestenbron, pad), "mobs" (stand,
## spawn, clear, info, hp_of, max_hp_of; without it the keeper warns once and
## the posts stay empty) and "kolvers" (motion_local, for the meter).
##
## Service "range":
##   posts() -> Array[Dictionary]   [{index, kind, pos, mob, hp, max_hp, last, peak, dps,
##                                  total, hits}]; mob: the spirit's id, -1 while none stands
##   sources() -> Array[Dictionary] [{index, kind, lane, on}]
##   sources_running() -> bool      one source or more runs
##   request_sources(on)            any peer: switch every source
##   request_clear()                any peer: what H does
##   meter() -> {speed, top, jump_height, jump_length}   the local kolver; metres and m/s
## Bus: emits "range.sources" {on} and "range.cleared" {} on every peer.
##   Reacts to "arena.loaded", "mob.hit", "mob.died" and "match.reset".
## Net: events "proef:ask" (to the host), "proef:post" [index, mob id],
##   "proef:state" {on: [bool per source], posts: [mob id per post]} and
##   "proef:cleared" (host to all). A late joiner is sent the state when it
##   has loaded.
## Keys: G (proef_bronnen), H (proef_wis).

const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const POST_GROUP := &"oefenpop"
const SOURCE_GROUP := &"geestenbron"
const PAD_GROUP := &"pad"

@export_group("Boards")
## The damage of this many seconds back counts for a board's damage per second.
@export_range(0.5, 30.0, 0.5) var dps_window := 5.0
## How often the boards and the meter are written, per second.
@export_range(1.0, 30.0, 1.0) var refresh_hz := 8.0
## Metres per font pixel of a board.
@export var board_pixel_size := 0.006
@export var board_font_size := 56
## A board farther than this from the camera is not drawn, in metres.
@export var board_distance := 70.0
## Beyond this distance a board grows with the distance, so it stays as
## large on screen, in metres.
@export_range(1.0, 60.0, 0.5) var board_grow_from := 12.0
## How many times its own size a far board grows at most.
@export_range(1.0, 6.0, 0.1) var board_grow_limit := 1.6

@export_group("Meter")
## Show the line with the local kolver's speed and last jump, and the keys.
@export var show_meter := true

var _posts: Array[Dictionary] = []    # {node, mob, due, last, peak, total, hits, window: Array, label}
var _sources: Array[Dictionary] = []  # {node, on, next}
var _by_mob: Dictionary = {}          # mob id -> post index
var _clock := 0.0
var _refresh_left := 0.0
var _warned := false

# The meter: the local kolver.
var _speed := 0.0
var _top := 0.0
var _jump_height := 0.0
var _jump_length := 0.0
var _in_air := false
var _left_at := Vector3.ZERO
var _peak := 0.0

@onready var _screen: CanvasLayer = $Scherm
@onready var _meter: Label = %Meter
@onready var _keys: Label = %Toetsen


func _module_setup() -> void:
	InputUtil.ensure_key(&"proef_bronnen", KEY_G)
	InputUtil.ensure_key(&"proef_wis", KEY_H)
	InputUtil.ensure_pad(&"proef_bronnen", JOY_BUTTON_Y)
	InputUtil.ensure_pad(&"proef_wis", JOY_BUTTON_DPAD_DOWN)
	ctx.net.on_event(&"proef:ask", _host_on_ask)
	ctx.net.on_event(&"proef:post", _on_post)
	ctx.net.on_event(&"proef:state", _on_state)
	ctx.net.on_event(&"proef:cleared", _on_cleared)
	ctx.bus.on(&"arena.loaded", func(_data: Dictionary) -> void: _read_level())
	ctx.bus.on(&"mob.hit", _on_hit)
	ctx.bus.on(&"mob.died", _host_on_died)
	ctx.bus.on(&"match.reset", func(_data: Dictionary) -> void: _host_stand_again())
	ctx.provide(&"range", self)
	_screen.visible = show_meter and not ctx.headless


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func posts() -> Array[Dictionary]:
	var mobs := ctx.service(&"mobs")
	var out: Array[Dictionary] = []
	for index in _posts.size():
		var post := _posts[index]
		var node := post["node"] as Node3D
		if not is_instance_valid(node):
			continue
		var mob := int(post["mob"])
		out.append({
			"index": index, "kind": str(node.get(&"kind")), "pos": node.global_position, "mob": mob,
			"hp": float(mobs.hp_of(mob)) if mobs != null and mob >= 0 else 0.0,
			"max_hp": float(mobs.max_hp_of(mob)) if mobs != null and mob >= 0 else 0.0,
			"last": post["last"], "peak": post["peak"], "dps": _dps(post),
			"total": post["total"], "hits": post["hits"],
		})
	return out


func sources() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for index in _sources.size():
		var source := _sources[index]
		var node := source["node"] as Node3D
		if not is_instance_valid(node):
			continue
		out.append({
			"index": index, "kind": str(node.get(&"kind")),
			"lane": int(_road_of(node.global_position).get("lane", 0)), "on": bool(source["on"]),
		})
	return out


func sources_running() -> bool:
	for source in _sources:
		if bool(source["on"]):
			return true
	return false


func request_sources(on: bool) -> void:
	ctx.net.send_to_host(&"proef:ask", {"sources": on})


func request_clear() -> void:
	ctx.net.send_to_host(&"proef:ask", {"clear": true})


func meter() -> Dictionary:
	return {"speed": _speed, "top": _top, "jump_height": _jump_height, "jump_length": _jump_length}


func debug_text() -> String:
	var standing := 0
	for post in _posts:
		if int(post["mob"]) >= 0:
			standing += 1
	return "range: %d of %d dummies standing, %d source(s) %s" % [
		standing, _posts.size(), _sources.size(), "running" if sources_running() else "off"]


# --- host ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_clock += delta
	_measure()
	if not ctx.net.is_host():
		return
	var mobs := ctx.service(&"mobs")
	if mobs == null or not mobs.has_method("stand"):
		if not _warned and not (_posts.is_empty() and _sources.is_empty()):
			_warned = true
			push_warning("[proef] no \"mobs\" service that can stand a spirit: the posts and sources stay empty")
		return
	for index in _posts.size():
		var post := _posts[index]
		if int(post["mob"]) < 0 and float(post["due"]) <= _clock:
			_host_stand(mobs, index)
	for source in _sources:
		var node := source["node"] as Node3D
		if not bool(source["on"]) or not is_instance_valid(node) or float(source["next"]) > _clock:
			continue
		source["next"] = _clock + maxf(float(node.get(&"interval")), 0.2)
		var road := _road_of(node.global_position)
		if not road.is_empty():
			mobs.spawn(str(node.get(&"kind")), int(road["lane"]), float(node.get(&"hp_scale")))


## Host: a spirit at post `index`, where the post is now. A post that cannot
## be filled (no road, an unknown kind, the ground is full) tries again later.
func _host_stand(mobs: Object, index: int) -> void:
	var post := _posts[index]
	var node := post["node"] as Node3D
	if not is_instance_valid(node):
		return
	var road := _road_of(node.global_position)
	var id := -1
	if not road.is_empty():
		id = int(mobs.stand(str(node.get(&"kind")), int(road["lane"]), float(road["d"]), float(road["o"]), float(node.get(&"hp_scale"))))
	if id < 0:
		post["due"] = _clock + 2.0
		return
	ctx.net.broadcast(&"proef:post", [index, id])


func _host_on_died(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var id := int(data.get("id", -1))
	if not _by_mob.has(id):
		return
	var index: int = _by_mob[id]
	var node := _posts[index]["node"] as Node3D
	var wait := float(node.get(&"respawn_seconds")) if is_instance_valid(node) else 3.0
	_posts[index]["due"] = _clock + maxf(wait, 0.0)
	ctx.net.broadcast(&"proef:post", [index, -1])


func _host_on_ask(_sender: int, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var ask: Dictionary = data
	if ask.has("sources"):
		var on := bool(ask["sources"])
		for source in _sources:
			source["on"] = on
			source["next"] = _clock
		ctx.net.broadcast(&"proef:state", _state())
	if ask.get("clear") == true:
		var mobs := ctx.service(&"mobs")
		if mobs != null and mobs.has_method("clear"):
			mobs.clear()
		_host_stand_again()
		ctx.net.broadcast(&"proef:cleared")


## Host: the spirits were cleared away; every post gets a fresh one.
func _host_stand_again() -> void:
	if not ctx.net.is_host():
		return
	for index in _posts.size():
		_posts[index]["due"] = _clock
		ctx.net.broadcast(&"proef:post", [index, -1])


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"proef:state", _state())


func _state() -> Dictionary:
	var on: Array = []
	for source in _sources:
		on.append(bool(source["on"]))
	var standing: Array = []
	for post in _posts:
		standing.append(int(post["mob"]))
	return {"on": on, "posts": standing}


# --- every peer --------------------------------------------------------------

## Reads the posts and sources of the level that is there now.
func _read_level() -> void:
	for post in _posts:
		var label := post["label"] as Label3D
		if label != null:
			label.queue_free()
	_posts.clear()
	_sources.clear()
	_by_mob.clear()
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return
	for node: Variant in arena.markers(POST_GROUP):
		if node is Node3D:
			_posts.append({
				"node": node, "mob": -1, "due": 0.0, "last": 0.0, "peak": 0.0, "total": 0.0,
				"hits": 0, "window": [], "label": null,
			})
	for node: Variant in arena.markers(SOURCE_GROUP):
		if node is Node3D:
			_sources.append({"node": node, "on": node.get(&"runs_at_start") == true, "next": 0.0})
	_announce_sources()


## The road nearest to a point, and where on it the point lies: {lane, d, o}
## (metres along it, metres right of its middle), or {} without a road.
func _road_of(point: Vector3) -> Dictionary:
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return {}
	var best: Node = null
	var best_gap := INF
	for pad: Variant in arena.markers(PAD_GROUP):
		if pad is Node and pad.has_method("distance_to") and pad.has_method("nearest_offset"):
			var gap := float(pad.distance_to(point))
			if gap < best_gap:
				best_gap = gap
				best = pad
	if best == null:
		return {}
	var d := float(best.nearest_offset(point))
	var aside: Vector3 = point - (best.point_at(d) as Vector3)
	return {"lane": int(best.get(&"lane")), "d": d, "o": aside.dot(best.side_at(d) as Vector3)}


func _on_post(_sender: int, payload: Variant) -> void:
	var index := int(payload[0])
	if index >= 0 and index < _posts.size():
		_set_post(index, int(payload[1]))


func _set_post(index: int, mob: int) -> void:
	var post := _posts[index]
	_by_mob.erase(int(post["mob"]))
	post["mob"] = mob
	if mob >= 0:
		_by_mob[mob] = index


func _on_state(_sender: int, payload: Variant) -> void:
	var state: Dictionary = payload
	var on: Array = state.get("on", [])
	for index in mini(on.size(), _sources.size()):
		_sources[index]["on"] = bool(on[index])
	var standing: Array = state.get("posts", [])
	for index in mini(standing.size(), _posts.size()):
		_set_post(index, int(standing[index]))
	_announce_sources()


func _announce_sources() -> void:
	ctx.bus.emit(&"range.sources", {"on": sources_running()})


func _on_cleared(_sender: int, _payload: Variant) -> void:
	for post in _posts:
		post["last"] = 0.0
		post["peak"] = 0.0
		post["total"] = 0.0
		post["hits"] = 0
		(post["window"] as Array).clear()
	_top = 0.0
	_jump_height = 0.0
	_jump_length = 0.0
	ctx.bus.emit(&"range.cleared", {})


func _on_hit(data: Dictionary) -> void:
	var id := int(data.get("id", -1))
	if not _by_mob.has(id):
		return
	var post := _posts[int(_by_mob[id])]
	var amount := float(data.get("amount", 0.0))
	post["last"] = amount
	post["peak"] = maxf(float(post["peak"]), amount)
	post["total"] = float(post["total"]) + amount
	post["hits"] = int(post["hits"]) + 1
	(post["window"] as Array).append(Vector2(_clock, amount))


## The damage of the last dps_window seconds, per second. Forgets older hits.
func _dps(post: Dictionary) -> float:
	var window: Array = post["window"]
	while not window.is_empty() and (window[0] as Vector2).x < _clock - dps_window:
		window.pop_front()
	var sum := 0.0
	for hit: Vector2 in window:
		sum += hit.y
	return sum / maxf(dps_window, 0.01)


## The meter: the local kolver's speed over the ground, and how high and far
## its last time off the ground took it.
func _measure() -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method("motion_local"):
		return
	var motion: Dictionary = kolvers.motion_local()
	if motion.is_empty():
		return
	var pos: Vector3 = motion["pos"]
	var vel: Vector3 = motion["vel"]
	_speed = Vector2(vel.x, vel.z).length()
	_top = maxf(_top, _speed)
	var on_floor := bool(motion["on_floor"])
	if not on_floor and not _in_air:
		_left_at = pos
		_peak = 0.0
	elif not on_floor:
		_peak = maxf(_peak, pos.y - _left_at.y)
	elif _in_air:
		_jump_height = _peak
		_jump_length = Vector2(pos.x - _left_at.x, pos.z - _left_at.z).length()
	_in_air = not on_floor


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or event.is_echo():
		return
	if event.is_action_pressed(&"proef_bronnen"):
		request_sources(not sources_running())
	elif event.is_action_pressed(&"proef_wis"):
		request_clear()


func _process(delta: float) -> void:
	if ctx == null or ctx.headless:
		return
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = 1.0 / maxf(refresh_hz, 1.0)
	_screen.visible = show_meter
	if show_meter:
		_meter.text = "Snelheid %.1f m/s  ·  top %.1f\nSprong %.1f m hoog  ·  %.1f m ver" % [
			_speed, _top, _jump_height, _jump_length]
		_keys.text = "%s  geesten %s      %s  veld vrijmaken" % [
			_key_of(&"proef_bronnen"), "stoppen" if sources_running() else "laten komen", _key_of(&"proef_wis")]
	_write_boards()


func _write_boards() -> void:
	var mobs := ctx.service(&"mobs")
	var camera := get_viewport().get_camera_3d()
	for post in _posts:
		var node := post["node"] as Node3D
		var label := post["label"] as Label3D
		if not is_instance_valid(node) or node.get(&"board") != true:
			if label != null:
				label.visible = false
			continue
		if label == null:
			label = _make_board()
			post["label"] = label
		var at := node.global_position + Vector3.UP * 3.0
		if node.has_method("board_position"):
			at = node.call(&"board_position")
		label.global_position = at
		var away := 0.0 if camera == null else camera.global_position.distance_to(at)
		label.visible = away <= board_distance
		if not label.visible:
			continue
		label.pixel_size = board_pixel_size * clampf(away / maxf(board_grow_from, 1.0), 1.0, board_grow_limit)
		var kind := str(node.get(&"kind"))
		var title := kind.capitalize()
		if mobs != null and mobs.has_method("info"):
			title = str((mobs.info(kind) as Dictionary).get("label", title))
		var mob := int(post["mob"])
		var health := "komt terug"
		if mob >= 0 and mobs != null:
			health = "%s / %s" % [_number(float(mobs.hp_of(mob))), _number(float(mobs.max_hp_of(mob)))]
		label.text = "%s  %s\nlaatste %s  ·  %s per s\nhardste %s  ·  totaal %s in %d" % [
			title, health, _number(float(post["last"])), _number(_dps(post)),
			_number(float(post["peak"])), _number(float(post["total"])), int(post["hits"])]


func _make_board() -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = board_pixel_size
	label.font_size = board_font_size
	Opschrift.dress(label)
	label.top_level = true
	add_child(label)
	return label


## Whole above ten, one decimal below: 57, 7.4.
func _number(value: float) -> String:
	return String.num(value, 0 if absf(value) >= 10.0 else 1)


func _key_of(action: StringName) -> String:
	if Pad.active:
		return Pad.word(action, "?")
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != 0 else key.keycode)
	return "?"
