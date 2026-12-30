extends "res://core/module.gd"
## Uittreding: at the top of a Boogslag the mind of who struck it leaves the body,
## hangs there for `hover_seconds` and looks down on the map. Every click throws a
## bolt down that bursts where it lands, up to `bolts` of them. Then, or when the
## player lets go (right mouse button), it is back in the body, which knelt all that
## time and could be pushed about.
##
## Who has "boog.uittreding" (the section De Hoge Boog of the growth web) goes along
## with every Boogslag that rises `least_height` metres, when the mind has rested.
## Only the first bolt begins that rest (`rest_seconds`), so a look around is free.
## More of it: "boog.schichten" n: n bolts more; "boog.tempo" v: 1 + v times as fast;
## "boog.zweven" v: 1 + v times as long; "boog.knal" v: 1 + v times as hard;
## "boog.rust" v: 1 + v times as soon rested.
##
## A bolt is a loose ball (`bolt_ball` of the balls module) that is worth what the
## kind of stroke `bolt_kind` says (soorten of the slag module), so it bursts, pulls
## and pushes as every impact does.
##
## Who decides: the host watches the ball and says who goes out, where and for how
## long, and it counts the bolts (slarp/uittreding/). The mind itself, where it looks
## and when it comes back, is its player's.
##
## Uses services "balls" (spawn_ball, ball_position, ball_velocity), "kolvers"
## (send_mind, call_mind_back, local_aim) and "mods".
## Service "ascent":
##   state() -> {taught, away, left, total, kind}   of the local player: whether they can,
##                               whether they are out, seconds until the mind has rested,
##                               of how many, and the stroke that takes them along
##   throw_bolt(dir) -> bool     the local player's mind throws one that way
## Bus: emits "mind.left" {peer, what, pos} and "mind.back" {peer, what, pos} on every
## peer, with what = "uittreding", and "stroke.struck" {peer, ball, kind, power, share,
## by_mind} for a bolt. Reacts to "stroke.struck" and "match.reset".
## Net: "uittreding:gooi" and "uittreding:terug" (to the host), "uittreding:uit",
## "uittreding:schicht" and "uittreding:weer" (to all).

const Beurten = preload("res://core/beurten.gd")

const WHAT := "uittreding"
## Seconds the first bolt may reach the host before the rest is over, as it counts.
const EARLY := 0.4

@export_group("Leaving")
## The stroke that takes a mind along.
@export var stroke := "boog"
## Metres the ball has to rise above where it lay.
@export_range(0.0, 60.0, 0.5) var least_height := 6.0
## Seconds before a mind that threw a bolt can leave again.
@export_range(0.0, 120.0, 0.5) var rest_seconds := 12.0
## Seconds it stays out there.
@export_range(0.5, 30.0, 0.1) var hover_seconds := 3.6
## Seconds it stays to look where its last bolt landed.
@export_range(0.0, 5.0, 0.05) var after_seconds := 0.7

@export_group("Bolts")
@export_range(0, 60) var bolts := 8
## Seconds between two of them, while the button is held.
@export_range(0.02, 3.0, 0.01) var bolt_pause := 0.19
@export_range(5.0, 200.0, 1.0) var bolt_speed := 52.0
## A bolt never goes higher than this, nor does the mind look higher, in degrees.
@export_range(-80.0, 80.0, 1.0) var highest_deg := -12.0
## The ball that it is, by its name in the balls module, and the stroke that says what
## it is worth.
@export var bolt_ball := "schicht"
@export var bolt_kind := "schicht"

@export_group("View")
## Where the mind looks when it gets there, in degrees.
@export_range(-89.0, 0.0, 1.0) var first_look_deg := -72.0
## Metres the view hangs over the place where the bolts begin, so they come from below it.
@export_range(0.0, 3.0, 0.05) var view_above := 0.5
## Metres it bobs up and down.
@export_range(0.0, 1.0, 0.01) var bob := 0.08
## What everybody else sees hanging there.
@export var wisp: PackedScene
@export var title := "Uittreding"
@export var keys := "{LMB} Schicht  ·  {RMB} Terug in je lijf"

@export_group("Network")
## How much too soon a bolt may reach the host, and how long after the end.
@export_range(0.0, 1.0, 0.01) var early_seconds := 0.12
@export_range(0.0, 3.0, 0.05) var late_seconds := 0.5

var _core := Kern.make(&"SlarpMinds")
var _rest: Beurten
var _climbing: Array[int] = []    # host: balls that may take somebody along
var _outside: Dictionary = {}     # every peer: peer -> {pos, node}
## The mind of the local player while it is out: {pos, left, total, shots, shots_total,
## wait, pause, yaw, pitch, held, age}; empty when it is at home.
var _mine := {}


func _module_setup() -> void:
	_rest = Beurten.new(ctx, &"", &"boog.rust")
	ctx.net.on_event(&"uittreding:gooi", _host_on_throw)
	ctx.net.on_event(&"uittreding:terug", func(sender: int, _data: Variant) -> void: _core.back(sender))
	ctx.net.on_host_event(&"uittreding:uit", _on_out)
	ctx.net.on_host_event(&"uittreding:schicht", _on_bolt)
	ctx.net.on_host_event(&"uittreding:weer", func(_sender: int, peer: Variant) -> void: _on_back(int(peer)))
	ctx.net.on_left(func(peer: int) -> void: _core.back(peer))
	ctx.bus.on(&"stroke.struck", _host_on_struck)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.provide(&"ascent", self)
	_tell_rules()


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_tell_rules()
	_rest.tick(1, rest_seconds, delta)
	if ctx.net.is_host():
		_host_tick(delta)
	if not _mine.is_empty():
		_hover(delta)


func _tell_rules() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))


# --- service ---------------------------------------------------------------------------

func state() -> Dictionary:
	var me := ctx.net.local_id()
	return {"taught": ctx.bonus(me, &"boog.uittreding") >= 1.0, "away": not _mine.is_empty(),
			"left": _rest.core.wait(me), "total": _rest.core.rest(me), "kind": stroke}


func throw_bolt(dir: Vector3) -> bool:
	if _mine.is_empty() or _mine["shots"] <= 0 or _mine["wait"] > 0.0 or _mine["left"] <= 0.0:
		return false
	_mine["shots"] -= 1
	_mine["wait"] += _mine["pause"]
	if _mine["shots"] <= 0:
		_mine["left"] = minf(_mine["left"], after_seconds)
	ctx.net.send_to_host(&"uittreding:gooi", dir)
	return true


func debug_text() -> String:
	return "ascent: %s, rest %.1f s" % ["%d bolts, %.1f s" % [_mine["shots"], _mine["left"]] if not _mine.is_empty() else "in the body", state()["left"]]


# --- the host ----------------------------------------------------------------------------

func _host_on_struck(data: Dictionary) -> void:
	if not ctx.net.is_host() or str(data.get("kind", "")) != stroke:
		return
	var peer := int(data.get("peer", 0))
	var ball := int(data.get("ball", -1))
	var balls := ctx.service(&"balls")
	var at: Variant = balls.ball_position(ball) if balls != null else null
	if at is Vector3 and _rest.core.wait(peer) <= 0.0 and _core.struck(ball, peer, at.y, ctx.bonuses(peer, _core.bonus_names())):
		_climbing.append(ball)


func _host_tick(delta: float) -> void:
	var balls := ctx.service(&"balls")
	var flying := PackedFloat64Array()
	for ball: int in _climbing.duplicate():
		var at: Variant = balls.ball_position(ball)
		var moving: Variant = balls.ball_velocity(ball)
		if at is Vector3 and moving is Vector3:
			flying.append_array([ball, at.x, at.y, at.z, moving.y])
		if not (moving is Vector3) or moving.y <= 0.0:
			_climbing.erase(ball)
	var told: PackedFloat64Array = _core.step(flying, delta)
	var names: String = _core.leave_names()
	for at in range(0, told.size(), Kern.names(names).size()):
		var leave := Kern.read(names, told, at)
		ctx.net.broadcast(&"uittreding:uit", [int(leave["peer"]), Vector3(leave["x"], leave["y"], leave["z"]),
				leave["seconds"], int(leave["bolts"]), leave["pause"]])
	for peer: int in _outside.keys():
		if not _core.is_out(peer):
			ctx.net.broadcast(&"uittreding:weer", peer)


func _host_on_throw(sender: int, dir: Variant) -> void:
	var balls := ctx.service(&"balls")
	if not (dir is Vector3) or not (dir as Vector3).is_finite() or balls == null:
		return
	var told: PackedFloat64Array = _core.throw_bolt(sender, dir)
	if told.is_empty():
		return
	var bolt := Kern.read(_core.bolt_names(), told)
	var ball: int = balls.spawn_ball(Vector3(bolt["x"], bolt["y"], bolt["z"]), Vector3(bolt["vx"], bolt["vy"], bolt["vz"]), bolt_ball)
	ctx.net.broadcast(&"uittreding:schicht", [sender, ball, bolt["worth"], bolt["first"] > 0.0])


# --- everybody -----------------------------------------------------------------------------

func _on_out(_sender: int, data: Variant) -> void:
	var peer: int = data[0]
	var at: Vector3 = data[1]
	_on_back(peer)
	var seen: Node3D = null
	if peer == ctx.net.local_id():
		if not _leave(at, data[2], data[3], data[4]):
			ctx.net.send_to_host(&"uittreding:terug")
	elif wisp != null and not ctx.headless:
		seen = wisp.instantiate()
		add_child(seen)
		seen.global_position = at
	_outside[peer] = {"pos": at, "node": seen}
	ctx.bus.emit(&"mind.left", {"peer": peer, "what": WHAT, "pos": at})


func _on_bolt(_sender: int, data: Variant) -> void:
	var peer: int = data[0]
	if data[3]:
		_rest.core.spend(peer, EARLY)
	ctx.bus.emit(&"stroke.struck", {"peer": peer, "ball": data[1], "kind": bolt_kind, "power": 1.0, "share": data[2], "by_mind": true})


func _on_back(peer: int) -> void:
	if not _outside.has(peer):
		return
	var gone: Dictionary = _outside[peer]
	_outside.erase(peer)
	if gone["node"] != null:
		(gone["node"] as Node).queue_free()
	if peer == ctx.net.local_id():
		_come_back()
	ctx.bus.emit(&"mind.back", {"peer": peer, "what": WHAT, "pos": gone["pos"]})


func _on_reset(_data: Dictionary) -> void:
	_core.reset()
	_rest.core.refill()
	_climbing.clear()
	for peer: int in _outside.keys():
		_on_back(peer)


# --- the mind of the local player ----------------------------------------------------------

## Out it goes, unless its player has a screen open.
func _leave(at: Vector3, seconds: float, shots: int, pause: float) -> bool:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or (not ctx.headless and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED):
		return false
	var mine := {"pos": at, "left": seconds, "total": seconds, "shots": shots, "shots_total": shots, "wait": 0.0, "pause": pause,
			"yaw": float(kolvers.local_aim().get("yaw", 0.0)), "pitch": deg_to_rad(first_look_deg), "held": true, "age": 0.0}
	_mine = mine
	if not kolvers.send_mind(self):
		_mine = {}
		return false
	return true


func _hover(delta: float) -> void:
	_mine["age"] += delta
	_mine["left"] -= delta
	_mine["wait"] = maxf(_mine["wait"] - delta, 0.0)
	# The button of the stroke that brought it here has to be let go of first.
	var pressed := Input.is_action_pressed(&"slag_strike") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not pressed:
		_mine["held"] = false
	elif not _mine["held"]:
		throw_bolt(-_looking().z)
	if _mine["left"] <= 0.0:
		_come_back()


func _looking() -> Basis:
	return Basis.from_euler(Vector3(_mine["pitch"], _mine["yaw"], 0.0))


func _come_back() -> void:
	if _mine.is_empty():
		return
	_mine = {}
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.call_mind_back(self)
	ctx.net.send_to_host(&"uittreding:terug")


## What a mind is asked, see modules/kolvers/kolvers.gd.
func gaze() -> Transform3D:
	var how := _looking()
	return Transform3D(how, (_mine["pos"] as Vector3) + how.y * view_above + Vector3.UP * bob * sin(float(_mine["age"]) * 2.4))


func look(turn: Vector2) -> void:
	_mine["yaw"] = wrapf(_mine["yaw"] - turn.x, -PI, PI)
	_mine["pitch"] = clampf(_mine["pitch"] - turn.y, deg_to_rad(-89.0), deg_to_rad(highest_deg))


func recalled() -> void:
	_come_back()


func board() -> Dictionary:
	return {"title": title, "keys": keys, "shots": _mine["shots"], "shots_total": _mine["shots_total"],
			"left": maxf(_mine["left"], 0.0), "total": _mine["total"]}
