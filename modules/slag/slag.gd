extends "res://core/module.gd"
## The stroke. Hold to wind up, release to strike. The client asks; the host
## decides which ball is hit, or tees a new one, and sets its velocity.
##
## The kinds of stroke are resources in `soorten`; the wind-up display is the
## Scherm node of slag.tscn.
##
## One stroke at a time: after a stroke its kind's `cooldown` must pass before
## the next, of any kind, so changing kind does not dodge it. The local player
## cannot begin a wind-up before that; the host keeps its own clock per peer and
## refuses a stroke that comes sooner. `early_seconds` lets a stroke through
## that latency brought a little too soon, without making the average faster.
##
## A kind that is `automatic` goes on striking for as long as the button is held,
## at full speed and without a wind-up; its balls stray by `spread_deg`, which
## the host rolls. A kind that `needs` a bonus is only there for the players who
## have it: gaining it takes that stroke up, losing it puts it away.
##
## A struck ball counts as its stroke until it comes to rest or is struck
## again. What it does to a spirit follows from the kind, from how far it flew
## since and from its growth; the spirits module asks for it with boost().
##
## Growth is the metres a ball rolled at speed. Slower than its kind's
## `cools_below` it gains none and loses `cooling_rate` metres per second. Every
## peer keeps it, once per physics tick, and shows how hot the ball is; the
## host's decides what a hit does.
##
## Uses services "kolvers" (aim, position, set_local_zoom), "balls" (find,
## strike, spawn, how far and how fast a ball came, set_heat), "buildmenu" when
## there is one (choosing a stroke puts away what is in hand; the number keys
## rest while the build wheel is open), and "mods" when there is one (all
## fractions, per striking peer):
##   slag.kracht    ball speed: speed * (1 + v)                    (host)
##   slag.vol       extra ball speed for a stroke at full wind-up  (host)
##   slag.opwinden  wind-up: windup_seconds / (1 + v)              (local)
##   slag.herstel   cooldown: cooldown / (1 + v)            (local and host)
##   slag.drieling  this many balls beside a newly teed one, left and right of
##                  it by turns, `extra_spread` degrees apart, each doing
##                  `extra_share` of the damage            (host)
## and "arts" when there is one: a stroke at a friend who crouches is theirs
## (takes_stroke), not a ball's.
##
## A dazed kolver ("kolver.dazed") cannot begin a stroke and loses the one it
## winds up; the host refuses what still comes.
##   slag.spreiding spread of an automatic kind: spread_deg / (1 + v)  (host)
##   and whatever a kind `needs`, such as slag.ratel        (local and host)
## Service "stroke":
##   kinds() -> Array[Dictionary]   [{id, label, hint, icon, cooldown}] in the
##                          order they cycle; icon is a Texture2D or null,
##                          cooldown the local player's, in seconds
##   kind_ids() -> Array[String], current_kind() -> String, current_label()
##   select(id) -> bool     choose a kind; puts away a building in hand
##   cooldown() -> {left, total}   seconds, of the local player; left is 0
##                          when a stroke may begin
##   charge() -> float      0..1, the local wind-up
##   foot_ball() -> {ball, kind, pos} or {}   the ball on the ground that the
##                          local player's next stroke plays; {} when it tees one
##   cancel()               puts down a stroke that is being wound up
##   request_strike(kind, power) -> bool   ask the host; false while cooling down
##   predict(kind, power) -> {points: PackedVector3Array, landing: Vector3 or
##     null}: where a stroke along the local aim would go now, until it first
##     touches something on layer WORLD (bots and tests use it too)
##   boost(ball) -> {kind, damage, pass, rebound, impact, flown, rolled, heat}
##     (host) what the stroke makes of this ball now: factors on the damage of
##     a direct hit, on a spirit's toughness, on the bounce and on the damage
##     of the impact (0: it makes none; above 0 the ball explodes at its first
##     touch and is gone); metres flown and rolled; heat 0..3.
##     Damage, pass and heat follow its growth; rolled is every metre it rolled.
##     A ball in nobody's stroke has kind "" and makes no impact.
##
## While the local player winds up, the arc preview shows the first metres of
## that path (the kind's `preview_length`) as fading amber dots, with a ring
## where it lands, and the view comes nearer for a kind with `zoom`. A ring
## lies round the ball on the ground that the next stroke plays. The
## preview simulates the ball like the physics engine does: gravity, then
## damping, then a step, one physics tick at a time.
## Bus: emits "stroke.struck" {peer, ball, kind, power, share} on every peer,
## once for every ball a stroke sends off; share is 1, or less for a ball that
## goes beside the first. Reacts to "kolver.dazed" {peer, seconds}. For the
## local player only: "stroke.windup" {peer, charge} whenever the wind-up
## changes, "stroke.swung" {peer, kind, power} the moment a stroke is asked
## for, before the host answers, "stroke.denied" {peer, left} when they try too
## soon or the host did not take the stroke, and "stroke.selected" {peer, kind}.
## Keys: left mouse (slag_strike), R (slag_cycle), the mouse wheel, and 1 to 9
## (slag_kies_1 and on) for as many kinds as there are. Listens to
## "mods.changed" for the kinds that need a bonus.

const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Soort = preload("res://modules/slag/slag_soort.gd")
const Layers = preload("res://core/layers.gd")


## A stroke a ball is still in.
class Shot:
	var soort: Soort
	## The metres that count for its heat.
	var growth := 0.0
	## How far it had rolled at the last tick.
	var rolled := 0.0
	## Share of the damage it does: less for a ball beside the first.
	var share := 1.0

	func _init(kind: Soort, of: float) -> void:
		soort = kind
		share = of


## The strokes a kolver can choose from, in the order they cycle (named soorten
## because kinds() is the service call).
@export var soorten: Array[Soort] = []
## A stroke that reaches the host this many seconds too soon still counts: the
## way there takes longer one time than the other.
@export_range(0.0, 1.0, 0.01) var early_seconds := 0.2
## Seconds of holding for a full stroke.
@export var windup_seconds := 0.9
## Show this module's own wind-up bar and stroke name. Off when another HUD
## draws them.
@export var show_display := true
## Show the dot in the middle of the screen.
@export var show_crosshair := true
## A stroke at or above this wind-up counts as full for "slag.vol".
@export_range(0.5, 1.0, 0.01) var full_power := 0.98
@export_group("Reach and tee")
## A ball within this distance is played; otherwise a new one is teed.
@export var reach := 2.2
@export var tee_forward := 0.9
@export var tee_up := 0.3
## The kind of ball that is teed, by its name in the balls module.
@export var tee_ball := "klei"
@export_group("Extra balls")
## What a ball beside a teed one ("slag.drieling") does of the damage.
@export_range(0.0, 1.0, 0.05) var extra_share := 0.6
## Degrees between two balls of one stroke.
@export_range(0.0, 45.0, 0.5) var extra_spread := 6.0
## Metres between them on the tee, so they do not touch.
@export_range(0.0, 2.0, 0.01) var extra_apart := 0.4
@export_group("Arc preview")
## Show the path the ball would take while winding up.
@export var show_arc := true
## Lay a ring round the ball on the ground that the next stroke will play.
@export var show_foot := true
## Colour of the first dot; later dots fade to `arc_fade` of its alpha.
@export var arc_color := Color(1.0, 0.72, 0.29, 0.95)
@export_range(0.0, 1.0, 0.05) var arc_fade := 0.2
## The teed ball's own linear_damp (its scene). The project's default damping
## is added to it, as the engine does.
@export var ball_damp := 0.12
## The teed ball's radius: the path ends where the ball, not its middle, touches.
@export var ball_radius := 0.16
## Longest flight predict() follows, in seconds.
@export var predict_seconds := 8.0
@export_group("Own display")
## The bar's colour while the stroke is wound up, and while it cools down.
@export var charge_color := Color(1.0, 0.72, 0.29)
@export var cooling_color := Color(0.62, 0.64, 0.68)
## Its colour for a moment when the player tries too soon.
@export var denied_color := Color(0.85, 0.25, 0.18)
@export var denied_seconds := 0.35

var _kind_index := 0
var _charging := false
var _charge := 0.0
## The wind-up last told on the bus.
var _told_charge := 0.0
## Seconds of play, summed from the physics steps: core/clock.gd counts steps
## and would make every cooldown longer when the game runs at another speed.
var _now := 0.0
## Local: when the next stroke may begin, by `_now`, and how long
## that wait is in all.
var _ready_at := 0.0
var _wait := 0.0
var _denied_at := -100.0
## Host: peer -> when its next stroke is due.
var _due: Dictionary = {}
## Peer -> until when it is dazed, by `_now`.
var _dazed: Dictionary = {}
## Ball id -> the Shot it was last struck with, while in play.
var _shots: Dictionary = {}
## Ids of the kinds that need a bonus and that the local player has now.
var _granted: Array[String] = []
var _rng := RandomNumberGenerator.new()
var _zoom := 1.0
var _dots: MultiMeshInstance3D
var _ring: MeshInstance3D
var _foot: MeshInstance3D

@onready var _label: Label = %Naam
@onready var _bar: ProgressBar = %Kracht


func _ready() -> void:
	_label.get_parent().visible = show_display
	(get_node("Scherm/Stip") as CanvasItem).visible = show_crosshair


func _module_setup() -> void:
	InputUtil.ensure_mouse(&"slag_strike", MOUSE_BUTTON_LEFT)
	InputUtil.ensure_key(&"slag_cycle", KEY_R)
	InputUtil.ensure_pad(&"slag_strike", Pad.TRIGGER_RIGHT)
	InputUtil.ensure_pad(&"slag_cycle", JOY_BUTTON_DPAD_RIGHT)
	InputUtil.ensure_pad(&"slag_vorige", JOY_BUTTON_DPAD_LEFT)
	for index in mini(soorten.size(), 9):
		InputUtil.ensure_key(_number_action(index), (KEY_1 + index) as Key)
	ctx.net.on_event(&"slag:strike", _host_on_strike)
	ctx.net.on_host_event(&"slag:struck", _on_struck)
	ctx.net.on_host_event(&"slag:refused", _on_refused)
	# From the bus, as the spirits module does, so a stroke counts whoever tells it.
	ctx.bus.on(&"stroke.struck", _remember)
	ctx.bus.on(&"kolver.dazed", _on_dazed)
	ctx.bus.on(&"mods.changed", _on_mods_changed)
	ctx.provide(&"stroke", self)
	if not ctx.headless and show_arc:
		_make_arc()


# --- service ---------------------------------------------------------------

func kinds() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for soort in _available():
		found.append({
			"id": soort.id, "label": soort.label, "hint": soort.hint, "icon": soort.icon,
			"cooldown": _cooldown_of(soort, ctx.net.local_id()),
		})
	return found


func kind_ids() -> Array[String]:
	var ids: Array[String] = []
	for soort in _available():
		ids.append(soort.id)
	return ids


func current_kind() -> String:
	var soort := _current()
	return soort.id if soort != null else ""


func select(id: String) -> bool:
	var available := _available()
	for index in available.size():
		if available[index].id == id:
			_choose(index)
			return true
	return false


func cooldown() -> Dictionary:
	return {"left": maxf(_ready_at - _now, 0.0), "total": _wait}


func charge() -> float:
	return _charge


func cancel() -> void:
	_charging = false
	_charge = 0.0


func current_label() -> String:
	var soort := _current()
	return soort.label if soort != null else ""


func predict(kind: String, power: float) -> Dictionary:
	var soort := _find(kind)
	var aim := _local_aim()
	if soort == null or aim.is_empty():
		return {"points": PackedVector3Array(), "landing": null}
	var launch := _launch(soort, clampf(power, 0.05, 1.0), aim["at"], aim["yaw"], aim["pitch"], ctx.net.local_id(), false)
	return _fly(launch["from"], launch["velocity"], INF, predict_seconds)


## Ask the host for a stroke along the local kolver's aim. `power` is 0 to 1.
## False when the last stroke still cools down, or there is no kolver to strike.
func request_strike(kind: String, power: float) -> bool:
	var kolvers := ctx.service(&"kolvers")
	var soort := _find(kind)
	if kolvers == null or soort == null or not _has(ctx.net.local_id(), soort):
		return false
	var aim: Dictionary = kolvers.local_aim()
	if aim.is_empty():
		return false
	if _now < _ready_at or _dazed_left(ctx.net.local_id()) > 0.0:
		_deny()
		return false
	_wait = _cooldown_of(soort, ctx.net.local_id())
	_ready_at = _now + _wait
	ctx.bus.emit(&"stroke.swung", {"peer": ctx.net.local_id(), "kind": kind, "power": power})
	ctx.net.send_to_host(&"slag:strike", {
		"kind": kind, "power": power, "yaw": aim["yaw"], "pitch": aim["pitch"],
	})
	return true


func boost(ball: int) -> Dictionary:
	var balls := ctx.service(&"balls")
	var shot := _shot(ball, balls)
	if shot == null:
		return {"kind": "", "damage": 1.0, "pass": 1.0, "rebound": 1.0, "impact": 0.0,
				"flown": 0.0, "rolled": 0.0, "heat": 0.0}
	var flown := _ask(balls, &"ball_flown", ball)
	var soort := shot.soort
	return {
		"kind": soort.id, "damage": soort.damage_after(flown, shot.growth) * shot.share, "pass": soort.resistance_after(shot.growth),
		"rebound": soort.rebound, "impact": soort.impact * shot.share,
		"flown": flown, "rolled": _ask(balls, &"ball_rolled", ball), "heat": soort.heat_after(shot.growth),
	}


# --- the cooldown ------------------------------------------------------------

func _cooldown_of(soort: Soort, peer_id: int) -> float:
	var faster := 0.0
	var mods := ctx.service(&"mods")
	if mods != null and mods.has_method("total"):
		faster = float(mods.total(peer_id, &"slag.herstel"))
	return soort.cooldown / maxf(1.0 + faster, 0.25)


## Host: whether this peer may strike now, and if so when its next one is due.
## The next is counted from when this one was due, so a peer that is always
## early gains nothing by it.
func _take_turn(peer_id: int, soort: Soort) -> bool:
	var now := _now
	var due: float = _due.get(peer_id, 0.0)
	if now < due - early_seconds:
		return false
	_due[peer_id] = maxf(now, due) + _cooldown_of(soort, peer_id)
	return true


## Local: they tried too soon.
func _deny() -> void:
	_denied_at = _now
	var me := ctx.net.local_id()
	ctx.bus.emit(&"stroke.denied", {"peer": me, "left": maxf(_ready_at - _now, _dazed_left(me))})


# --- dazed -------------------------------------------------------------------

func _dazed_left(peer_id: int) -> float:
	return maxf(float(_dazed.get(peer_id, 0.0)) - _now, 0.0)


func _on_dazed(data: Dictionary) -> void:
	var peer_id := int(data.get("peer", 0))
	_dazed[peer_id] = maxf(float(_dazed.get(peer_id, 0.0)), _now + float(data.get("seconds", 0.0)))
	if peer_id == ctx.net.local_id():
		cancel()


# --- which ball was struck with what, on every peer ---------------------------

func _remember(data: Dictionary) -> void:
	var soort := _find(str(data.get("kind", "")))
	var ball := int(data.get("ball", -1))
	if soort != null:
		_shots[ball] = Shot.new(soort, float(data.get("share", 1.0)))
	else:
		_shots.erase(ball)


## The stroke this ball is still in, or null.
func _shot(ball: int, balls: Object) -> Shot:
	if balls == null or not balls.has_method(&"ball_in_play") or not balls.ball_in_play(ball):
		return null
	return _shots.get(ball)


## A number the balls module tells of a ball; 0 when it does not know it.
func _ask(balls: Object, method: StringName, ball: int) -> float:
	return float(balls.call(method, ball)) if balls.has_method(method) else 0.0


## Every ball in play grows with the way it rolled this tick, or cools when it
## is slow, and shows it. Forgets the ones that came to rest.
func _grow(delta: float) -> void:
	if _shots.is_empty():
		return
	var balls := ctx.service(&"balls")
	var shows := balls != null and balls.has_method(&"set_heat")
	for ball: int in _shots.keys():
		var shot := _shot(ball, balls)
		var heat := 0.0
		if shot == null:
			_shots.erase(ball)
		else:
			var rolled := _ask(balls, &"ball_rolled", ball)
			var way := maxf(rolled - shot.rolled, 0.0)
			shot.rolled = rolled
			shot.growth = shot.soort.growth_after(shot.growth, way, _ask(balls, &"ball_speed", ball), delta)
			heat = shot.soort.heat_after(shot.growth)
		if shows:
			balls.set_heat(ball, heat)


# --- host ------------------------------------------------------------------

func _host_on_strike(sender: int, data: Variant) -> void:
	var kolvers := ctx.service(&"kolvers")
	var balls := ctx.service(&"balls")
	if kolvers == null or balls == null or not (data is Dictionary):
		return
	var request: Dictionary = data
	var soort := _find(str(request.get("kind", "")))
	if soort == null or not _has(sender, soort):
		return
	var found: Variant = kolvers.position_of(sender)
	if found == null:
		ctx.net.send_to(sender, &"slag:refused", 0.0)
		return
	var dazed := _dazed_left(sender)
	if dazed > 0.0:
		ctx.net.send_to(sender, &"slag:refused", dazed)
		return
	if not _take_turn(sender, soort):
		# Their clock said the club had rested; mine does not yet. They began
		# a rest for a stroke that never was: tell them how long is really left.
		ctx.net.send_to(sender, &"slag:refused", float(_due.get(sender, 0.0)) - _now)
		return
	var at: Vector3 = found
	var power := 1.0 if soort.automatic else clampf(float(request.get("power", 0.0)), 0.05, 1.0)
	var yaw := float(request.get("yaw", 0.0))
	var pitch := clampf(float(request.get("pitch", 0.0)), -1.45, 1.45)

	var arts := ctx.service(&"arts")
	if arts != null and arts.has_method("takes_stroke") and bool(arts.takes_stroke(sender, soort.id, power, yaw, pitch)):
		return

	var launch := _launch(soort, power, at, yaw, pitch, sender, true)
	var velocity := _stray(launch["velocity"], soort, sender)
	var ball_id: int = launch["ball"]
	var teed := ball_id < 0
	if teed:
		ball_id = balls.spawn_ball(launch["from"], velocity, _tee_of(soort), soort.spin)
	else:
		balls.strike_ball(ball_id, velocity, soort.spin)
	ctx.net.broadcast(&"slag:struck", {"peer": sender, "ball": ball_id, "kind": soort.id, "power": power, "share": 1.0})
	if teed:
		_strike_beside(sender, soort, power, launch["from"], velocity)


## Host: the balls that go beside a newly teed one, right and left by turns.
func _strike_beside(peer_id: int, soort: Soort, power: float, from: Vector3, velocity: Vector3) -> void:
	var mods := ctx.service(&"mods")
	var balls := ctx.service(&"balls")
	if mods == null or not mods.has_method("total"):
		return
	var side := velocity.cross(Vector3.UP).normalized()
	for index in maxi(roundi(float(mods.total(peer_id, &"slag.drieling"))), 0):
		var step := float(floori(index / 2.0) + 1) * (1.0 if index % 2 == 0 else -1.0)
		var turned := velocity.rotated(Vector3.UP, deg_to_rad(-extra_spread * step))
		var ball_id: int = balls.spawn_ball(from + side * extra_apart * step, turned, _tee_of(soort), soort.spin)
		ctx.net.broadcast(&"slag:struck", {"peer": peer_id, "ball": ball_id, "kind": soort.id, "power": power, "share": extra_share})


## The ball a new one of this kind is.
func _tee_of(soort: Soort) -> String:
	return soort.ball if soort.ball != "" else tee_ball


## How a stroke leaves: {velocity, from, ball}. `ball` is the ball in reach
## that is played, or -1 for a new one teed at `from`. The host and the arc
## preview both use this, so they agree.
func _launch(soort: Soort, power: float, at: Vector3, yaw: float, pitch: float, peer_id: int, on_host: bool) -> Dictionary:
	# Loft comes from the stroke kind; looking up or down trims it.
	var loft := clampf(deg_to_rad(soort.loft_deg) + pitch * soort.pitch_gain, deg_to_rad(soort.lowest_deg), 1.4)
	var speed := lerpf(soort.min_speed, soort.max_speed, power)
	var mods := ctx.service(&"mods")
	if mods != null and mods.has_method("total"):
		var bonus := float(mods.total(peer_id, &"slag.kracht"))
		if power >= full_power and not soort.automatic:
			bonus += float(mods.total(peer_id, &"slag.vol"))
		speed *= 1.0 + clampf(bonus, -0.5, 2.0)
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var velocity := (forward * cos(loft) + Vector3.UP * sin(loft)) * speed

	# Play the nearest ball in reach, or tee a new one.
	var from := at + forward * tee_forward + Vector3.UP * tee_up
	var ball_id := _ball_in_reach(at, yaw) if soort.ball == "" else -1
	if ball_id >= 0:
		var found: Variant = ctx.service(&"balls").ball_position(ball_id)
		if found is Vector3:
			from = found
		elif not on_host:
			ball_id = -1
	return {"velocity": velocity, "from": from, "ball": ball_id}


## The ball a stroke from here plays, or -1.
func _ball_in_reach(at: Vector3, yaw: float) -> int:
	var balls := ctx.service(&"balls")
	if balls == null:
		return -1
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	return balls.nearest_ball(at + forward * 0.6 + Vector3.UP * 0.3, reach)


func foot_ball() -> Dictionary:
	var aim := _local_aim()
	var soort := _current()
	if aim.is_empty() or (soort != null and soort.ball != ""):
		return {}
	var ball_id := _ball_in_reach(aim["at"], aim["yaw"])
	var balls := ctx.service(&"balls")
	var at: Variant = balls.ball_position(ball_id) if ball_id >= 0 else null
	if not (at is Vector3):
		return {}
	return {"ball": ball_id, "kind": str(balls.ball_kind(ball_id)) if balls.has_method(&"ball_kind") else "", "pos": at}


## Host: where a ball of a kind with spread really goes: somewhere in a cone
## around the aim, nearer its middle more often than its edge.
func _stray(velocity: Vector3, soort: Soort, peer_id: int) -> Vector3:
	var spread := deg_to_rad(soort.spread_deg)
	if spread <= 0.0 or velocity.is_zero_approx():
		return velocity
	var mods := ctx.service(&"mods")
	if mods != null and mods.has_method("total"):
		spread /= maxf(1.0 + float(mods.total(peer_id, &"slag.spreiding")), 0.25)
	var side := velocity.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	return velocity.rotated(side, _rng.randf() * spread).rotated(velocity.normalized(), _rng.randf() * TAU)


## Follow a ball from `from` until it touches layer WORLD, it has come
## `max_length` metres or `max_seconds` have passed.
func _fly(from: Vector3, velocity: Vector3, max_length: float, max_seconds: float) -> Dictionary:
	var points := PackedVector3Array([from])
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var damp := ball_damp + float(ProjectSettings.get_setting("physics/3d/default_linear_damp", 0.1))
	var space := get_world_3d().direct_space_state
	var below := Vector3.DOWN * ball_radius
	var at := from
	var moving := velocity
	var length := 0.0
	var time := 0.0
	while length < max_length and time < max_seconds:
		moving += Vector3.DOWN * gravity * dt
		moving *= maxf(0.0, 1.0 - damp * dt)
		var next := at + moving * dt
		var query := PhysicsRayQueryParameters3D.create(at + below, next + below, Layers.WORLD)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var landing: Vector3 = hit["position"]
			points.append(landing - below)
			return {"points": points, "landing": landing, "normal": hit["normal"]}
		length += at.distance_to(next)
		at = next
		time += dt
		points.append(at)
	return {"points": points, "landing": null}


func _local_aim() -> Dictionary:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return {}
	var aim: Dictionary = kolvers.local_aim()
	var found: Variant = kolvers.position_of(ctx.net.local_id())
	if aim.is_empty() or not (found is Vector3):
		return {}
	return {"at": found, "yaw": aim["yaw"], "pitch": aim["pitch"]}


func _on_struck(_sender: int, data: Variant) -> void:
	var struck: Dictionary = data
	ctx.bus.emit(&"stroke.struck", struck)


## The host did not take the stroke this player swung: the rest that began
## for it ends when the host says the club is ready.
func _on_refused(_sender: int, left: Variant) -> void:
	_ready_at = _now + maxf(float(left), 0.0)
	_deny()


# --- local input and display -----------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# The mouse was let go of mid-swing (a screen opened): no stroke.
		if _charging and event.is_action_released(&"slag_strike"):
			cancel()
		return
	if event.is_action_pressed(&"slag_strike"):
		if _now < _ready_at or _dazed_left(ctx.net.local_id()) > 0.0:
			_deny()
		else:
			_charging = true
			_charge = 0.0
	elif event.is_action_released(&"slag_strike") and _charging:
		var automatic := _current() != null and _current().automatic
		if not automatic:
			request_strike(current_kind(), clampf(_charge, 0.05, 1.0))
		cancel()
	elif event.is_action_pressed(&"slag_cycle"):
		_cycle(1)
	elif event.is_action_pressed(&"slag_vorige"):
		_cycle(-1)
	elif event.is_action_pressed(&"ui_cancel") and not event is InputEventJoypadButton:
		cancel()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle(-1)
	elif event is InputEventKey and not event.echo:
		for index in mini(_available().size(), 9):
			if event.is_action_pressed(_number_action(index)) and not _wheel_open():
				_choose(index)
				get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_now += delta
	if ctx != null:
		_repeat()
		_grow(delta)


## The next ball of an automatic stroke, while the button is held.
func _repeat() -> void:
	if not _charging:
		return
	var soort := _current()
	if soort == null or not soort.automatic:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		cancel()  # a screen opened: its release may never come here
	elif _now >= _ready_at:
		request_strike(soort.id, 1.0)


func _process(delta: float) -> void:
	if ctx == null:
		return
	if _charging:
		_charge = 1.0 if _current() != null and _current().automatic else minf(_charge + delta / _windup(), 1.0)
	if not is_equal_approx(_charge, _told_charge):
		_told_charge = _charge
		ctx.bus.emit(&"stroke.windup", {"peer": ctx.net.local_id(), "charge": _charge})
	_aim_view()
	if show_display:
		_draw_display()
	if _dots != null:
		_draw_arc()
		_draw_foot()


## The view comes nearer with the wind-up, for a kind that zooms.
func _aim_view() -> void:
	var soort := _current()
	var wanted := lerpf(1.0, soort.zoom, _charge) if _charging and soort != null else 1.0
	if is_equal_approx(wanted, _zoom):
		return
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null and kolvers.has_method(&"set_local_zoom"):
		_zoom = wanted
		kolvers.set_local_zoom(wanted)


## The bar fills with the wind-up, or fills again while the stroke cools down.
func _draw_display() -> void:
	var wait := cooldown()
	var cooling: bool = wait["left"] > 0.0
	_label.text = current_label()
	if cooling:
		_label.text += "  ·  nog %s s" % ("%.1f" % float(wait["left"])).replace(".", ",")
	_bar.value = 1.0 - float(wait["left"]) / maxf(float(wait["total"]), 0.01) if cooling else _charge
	var denied := _now - _denied_at < denied_seconds
	_bar.modulate = denied_color if denied else (cooling_color if cooling else charge_color)
	_label.modulate = denied_color.lightened(0.3) if denied else Color.WHITE


## Seconds for a full wind-up for the local player.
func _windup() -> float:
	var seconds := maxf(windup_seconds, 0.05)
	var mods := ctx.service(&"mods")
	if mods != null and mods.has_method("total"):
		seconds /= maxf(1.0 + float(mods.total(ctx.net.local_id(), &"slag.opwinden")), 0.25)
	return seconds


# --- arc preview -------------------------------------------------------------

func _make_arc() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.albedo_color = Color.WHITE
	# The path starts right in front of the kolver, which hides it from the
	# camera behind; draw it over everything.
	material.no_depth_test = true
	material.render_priority = 10
	var dot := SphereMesh.new()
	# One metre in radius; each dot is scaled to its kind's preview_dot.
	dot.radius = 1.0
	dot.height = 2.0
	dot.radial_segments = 8
	dot.rings = 4
	dot.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = dot
	var most := 0
	for soort in soorten:
		if soort != null:
			most = maxi(most, int(ceilf(soort.preview_length / maxf(soort.preview_spacing, 0.1))))
	multimesh.instance_count = most + 2
	multimesh.visible_instance_count = 0
	_dots = MultiMeshInstance3D.new()
	_dots.name = "Boog"
	_dots.multimesh = multimesh
	_dots.top_level = true
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dots.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_dots)

	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.albedo_color = arc_color
	ring_material.no_depth_test = true
	ring_material.render_priority = 10
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.32
	ring_mesh.outer_radius = 0.42
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 4
	ring_mesh.material = ring_material
	_ring = MeshInstance3D.new()
	_ring.name = "Landing"
	_ring.mesh = ring_mesh
	_ring.top_level = true
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_ring)

	_foot = _ring.duplicate() as MeshInstance3D
	_foot.name = "Bal"
	add_child(_foot)


## The ring breathes a little, so it is seen in tall grass.
func _draw_foot() -> void:
	var menu := ctx.service(&"buildmenu")
	var building: bool = menu != null and menu.has_method(&"selected") and str(menu.selected()) != ""
	var found := foot_ball() if show_foot and not building else {}
	_foot.visible = not found.is_empty()
	if _foot.visible:
		var size := 1.0 + 0.08 * sin(_now * 5.0)
		_foot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * size), (found["pos"] as Vector3) + Vector3.DOWN * ball_radius * 0.6)


func _draw_arc() -> void:
	var multimesh := _dots.multimesh
	var soort := _current()
	var aim := _local_aim() if _charging and show_arc and soort != null else {}
	if aim.is_empty():
		multimesh.visible_instance_count = 0
		_ring.visible = false
		return
	var launch := _launch(soort, clampf(_charge, 0.05, 1.0), aim["at"], aim["yaw"], aim["pitch"], ctx.net.local_id(), false)
	var flight := _fly(launch["from"], launch["velocity"], soort.preview_length, predict_seconds)
	var points: PackedVector3Array = flight["points"]

	# Dots at even distances along the path, fading towards its end.
	var spacing := maxf(soort.preview_spacing, 0.1)
	var count := 0
	var next_dot := spacing
	var walked := 0.0
	for index in range(1, points.size()):
		var a := points[index - 1]
		var b := points[index]
		var piece := a.distance_to(b)
		while walked + piece >= next_dot and count < multimesh.instance_count:
			var spot := a.lerp(b, (next_dot - walked) / maxf(piece, 0.0001))
			var along := clampf(next_dot / maxf(soort.preview_length, 0.1), 0.0, 1.0)
			var color := arc_color
			color.a *= lerpf(1.0, arc_fade, along)
			multimesh.set_instance_transform(count, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * soort.preview_dot * lerpf(1.0, 0.7, along)), spot))
			multimesh.set_instance_color(count, color)
			count += 1
			next_dot += spacing
		walked += piece
	multimesh.visible_instance_count = count

	var landing: Variant = flight["landing"]
	_ring.visible = landing is Vector3
	if landing is Vector3:
		var normal: Vector3 = flight.get("normal", Vector3.UP)
		var side := normal.cross(Vector3.FORWARD)
		if side.length_squared() < 0.01:
			side = normal.cross(Vector3.RIGHT)
		side = side.normalized()
		_ring.global_transform = Transform3D(Basis(side, normal, side.cross(normal)), (landing as Vector3) + normal * 0.03)


func _cycle(step: int) -> void:
	var count := _available().size()
	if count > 0:
		_choose(posmod(_kind_index + step, count))


## Every way of choosing a stroke ends here. Puts away a building in hand.
func _choose(index: int) -> void:
	var was := _current()
	_kind_index = index
	# No full wind-up for free out of an automatic stroke, nor the other way.
	if _charging and was != null and was.automatic != _current().automatic:
		cancel()
	var menu := ctx.service(&"buildmenu")
	if menu != null and menu.has_method(&"pick") and menu.has_method(&"selected") and str(menu.selected()) != "":
		menu.pick("")
	ctx.bus.emit(&"stroke.selected", {"peer": ctx.net.local_id(), "kind": current_kind()})


func _wheel_open() -> bool:
	var menu := ctx.service(&"buildmenu")
	return menu != null and menu.has_method(&"wheel_open") and bool(menu.wheel_open())


func _number_action(index: int) -> StringName:
	return StringName("slag_kies_%d" % (index + 1))


## The kind in hand; `_kind_index` counts the kinds the local player has.
func _current() -> Soort:
	var available := _available()
	return available[posmod(_kind_index, available.size())] if not available.is_empty() else null


## The kinds the local player has, in their order.
func _available() -> Array[Soort]:
	return soorten.filter(func(soort: Soort) -> bool:
		return soort != null and (soort.needs == "" or _granted.has(soort.id)))


func _has(peer_id: int, soort: Soort) -> bool:
	if soort.needs == "":
		return true
	var mods := ctx.service(&"mods")
	return mods != null and mods.has_method("total") and float(mods.total(peer_id, StringName(soort.needs))) > 0.0


## Local: a stroke that needs a bonus came or went with it. One that comes is
## taken up; when the one in hand goes, the first is. Any other stays in hand.
func _on_mods_changed(_data: Dictionary) -> void:
	var before := _granted
	var held := current_kind()
	_granted = []
	var gained := ""
	for soort in soorten:
		if soort != null and soort.needs != "" and _has(ctx.net.local_id(), soort):
			_granted.append(soort.id)
			if not before.has(soort.id):
				gained = soort.id
	if _granted == before:
		return
	cancel()
	var kept := kind_ids().find(gained if gained != "" else held)
	_kind_index = maxi(kept, 0)
	if current_kind() != held:
		ctx.bus.emit(&"stroke.selected", {"peer": ctx.net.local_id(), "kind": current_kind()})


func _find(id: String) -> Soort:
	for soort in soorten:
		if soort != null and soort.id == id:
			return soort
	return null
