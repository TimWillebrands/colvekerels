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
## The rules are in the core: slarp/slag/ (`_core`). This script tells it the
## numbers of the editor, the bonuses of who strikes and which balls are in play,
## and does what it answers.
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
## lies round the ball on the ground that the next stroke plays. The core
## foretells the path as it moves the ball itself.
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

## Numbers per ball from `_core.leave`: the ball or -1, from where, its velocity,
## and its share of the damage.
const LEAVE_WIDTH := 8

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

var _core := Kern.make(&"SlarpStroke")
var _kinds: Array[Soort] = []  # the core knows a kind by its place in this
var _known: Dictionary = {}  # peer -> true: whose bonuses the core has
var _known_from := 0  # the instance of "mods" they came from
## The wind-up last told on the bus.
var _told_charge := 0.0
## Seconds of play, for what breathes or flashes on the screen.
var _seconds := 0.0
var _denied_at := -100.0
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
	_tell_numbers()
	if not ctx.headless and show_arc:
		_make_arc()


# --- service ---------------------------------------------------------------

func kinds() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for kind in _choices():
		var soort := _kinds[kind]
		found.append({
			"id": soort.id, "label": soort.label, "hint": soort.hint, "icon": soort.icon,
			"cooldown": _core.rest_of(ctx.net.local_id(), kind),
		})
	return found


func kind_ids() -> Array[String]:
	var ids: Array[String] = []
	for kind in _choices():
		ids.append(_kinds[kind].id)
	return ids


func current_kind() -> String:
	var soort := _current()
	return soort.id if soort != null else ""


func select(id: String) -> bool:
	return _choose(_find(id))


func cooldown() -> Dictionary:
	return {"left": _core.rest_left(), "total": _core.rest_all()}


func charge() -> float:
	return _core.charge()


func cancel() -> void:
	_core.cancel()


func current_label() -> String:
	var soort := _current()
	return soort.label if soort != null else ""


func predict(kind: String, power: float) -> Dictionary:
	var launch := _local_launch(_find(kind), power)
	if launch.is_empty():
		return {"points": PackedVector3Array(), "landing": null}
	return _fly(launch["from"], launch["velocity"], INF, predict_seconds)


## Ask the host for a stroke along the local kolver's aim. `power` is 0 to 1.
## False when the last stroke still cools down, or there is no kolver to strike.
func request_strike(kind: String, power: float) -> bool:
	var kolvers := ctx.service(&"kolvers")
	var number := _find(kind)
	if kolvers == null or not _core.has(ctx.net.local_id(), number):
		return false
	var aim: Dictionary = kolvers.local_aim()
	if aim.is_empty():
		return false
	if not _core.swing(number):
		_deny()
		return false
	ctx.bus.emit(&"stroke.swung", {"peer": ctx.net.local_id(), "kind": kind, "power": power})
	ctx.net.send_to_host(&"slag:strike", {
		"kind": kind, "power": power, "yaw": aim["yaw"], "pitch": aim["pitch"],
	})
	return true


func boost(ball: int) -> Dictionary:
	var balls := ctx.service(&"balls")
	var playing := balls != null and balls.has_method(&"ball_in_play") and bool(balls.ball_in_play(ball))
	var row: PackedFloat64Array = _core.boost(ball, playing,
			balls.ball_flown(ball) if playing else 0.0, balls.ball_rolled(ball) if playing else 0.0)
	var worth := Kern.read(_core.boost_names(), row)
	var kind := int(worth["kind"])
	worth["kind"] = _kinds[kind].id if kind >= 0 else ""
	return worth


# --- input for the core ------------------------------------------------------

func _tell_numbers() -> void:
	_core.set_rules(ctx.net.local_id(), Kern.row(self, _core.rule_names()))
	var before := _kinds
	_kinds = soorten.filter(func(soort: Soort) -> bool: return soort != null)
	var rows := PackedFloat64Array()
	for soort in _kinds:
		rows.append_array(Kern.row(soort, _core.kind_names()))
	_core.set_kinds(rows)
	if _kinds != before:
		_on_mods_changed({})
	_know(ctx.net.local_id())


## Tells the core the bonuses of this peer, unless it has them.
func _know(peer_id: int) -> void:
	var mods := ctx.service(&"mods")
	var from := mods.get_instance_id() if mods != null else 0
	if from != _known_from:
		_known.clear()
		_known_from = from
	if _known.has(peer_id):
		return
	_known[peer_id] = true
	var bonuses := PackedFloat64Array()
	for key in Kern.names(_core.bonus_names()):
		bonuses.append(_mod(peer_id, key.replace("_", ".")))
	var needed := PackedFloat64Array()
	for soort in _kinds:
		needed.append(_mod(peer_id, soort.needs) if soort.needs != "" else 0.0)
	_core.set_player(peer_id, bonuses, needed)


func _mod(peer_id: int, key: String) -> float:
	var mods := ctx.service(&"mods")
	return float(mods.total(peer_id, StringName(key))) if mods != null and mods.has_method("total") else 0.0


## Local: they tried too soon.
func _deny() -> void:
	_denied_at = _seconds
	ctx.bus.emit(&"stroke.denied", {"peer": ctx.net.local_id(), "left": _core.barred()})


func _on_dazed(data: Dictionary) -> void:
	_core.daze(int(data.get("peer", 0)), float(data.get("seconds", 0.0)))


# --- which ball was struck with what, on every peer ---------------------------

func _remember(data: Dictionary) -> void:
	_core.struck(int(data.get("ball", -1)), _find(str(data.get("kind", ""))), float(data.get("share", 1.0)))


## Every ball in a stroke grows with the way it rolled, or cools, and shows it.
func _grow(delta: float) -> void:
	var balls := ctx.service(&"balls")
	var playing := PackedFloat64Array()
	if balls != null and balls.has_method(&"balls_in_play"):
		playing = balls.balls_in_play()
	var heats: PackedFloat64Array = _core.grow(playing, delta)
	if balls != null and balls.has_method(&"set_heat"):
		for at in range(0, heats.size(), 2):
			balls.set_heat(int(heats[at]), heats[at + 1])


# --- host ------------------------------------------------------------------

func _host_on_strike(sender: int, data: Variant) -> void:
	var kolvers := ctx.service(&"kolvers")
	var balls := ctx.service(&"balls")
	if kolvers == null or balls == null or not (data is Dictionary):
		return
	var request: Dictionary = data
	var kind := _find(str(request.get("kind", "")))
	_know(sender)
	if not _core.has(sender, kind):
		return
	var at: Variant = kolvers.position_of(sender)
	if at == null:
		ctx.net.send_to(sender, &"slag:refused", 0.0)
		return
	# Their clock said the club had rested; mine does not yet. They began a rest
	# for a stroke that never was: tell them how long is really left.
	var left: float = _core.turn(sender, kind)
	if left > 0.0:
		ctx.net.send_to(sender, &"slag:refused", left)
		return
	var soort := _kinds[kind]
	var yaw := float(request.get("yaw", 0.0))
	var launch := _launch(kind, float(request.get("power", 0.0)), at, yaw, float(request.get("pitch", 0.0)), sender)
	var power: float = launch["power"]

	var arts := ctx.service(&"arts")
	if arts != null and arts.has_method("takes_stroke") and bool(arts.takes_stroke(sender, soort.id, power, yaw, launch["pitch"])):
		return

	var strays: bool = launch["strays"] > 0.0
	var going: PackedFloat64Array = _core.leave(sender, kind, launch["ball"], launch["from"], launch["velocity"],
			randf() if strays else 0.0, randf() if strays else 0.0)
	for row in range(0, going.size(), LEAVE_WIDTH):
		var ball := int(going[row])
		var velocity := Vector3(going[row + 4], going[row + 5], going[row + 6])
		if ball < 0:
			ball = balls.spawn_ball(Vector3(going[row + 1], going[row + 2], going[row + 3]), velocity,
					soort.ball if soort.ball != "" else tee_ball, soort.spin)
		else:
			balls.strike_ball(ball, velocity, soort.spin)
		ctx.net.broadcast(&"slag:struck", {"peer": sender, "ball": ball, "kind": soort.id, "power": power, "share": going[row + 7]})


# --- how a stroke leaves -----------------------------------------------------

## What the core says of a stroke from here, and {velocity, from, ball}: `ball` is
## the ball in reach that is played, or -1 for a new one teed at `from`. The host
## and the arc preview both use this, so they agree. {} for no such kind.
func _launch(kind: int, power: float, at: Vector3, yaw: float, pitch: float, peer_id: int) -> Dictionary:
	var launch := Kern.read(_core.launch_names(), _core.launch(peer_id, kind, power, at, yaw, pitch))
	if launch.is_empty():
		return launch
	launch["velocity"] = Vector3(launch["vx"], launch["vy"], launch["vz"])
	launch["from"] = Vector3(launch["tee_x"], launch["tee_y"], launch["tee_z"])
	launch["ball"] = -1
	var balls := ctx.service(&"balls")
	if balls != null and launch["plays"] > 0.0:
		var ball: int = balls.nearest_ball(Vector3(launch["feel_x"], launch["feel_y"], launch["feel_z"]), reach)
		var lies: Variant = balls.ball_position(ball) if ball >= 0 else null
		if lies is Vector3:
			launch["ball"] = ball
			launch["from"] = lies
	return launch


## The same for the local player, along their aim. {} without a kolver.
func _local_launch(kind: int, power: float) -> Dictionary:
	var kolvers := ctx.service(&"kolvers")
	var aim: Dictionary = kolvers.local_aim() if kolvers != null else {}
	var at: Variant = kolvers.position_of(ctx.net.local_id()) if kolvers != null else null
	if aim.is_empty() or not (at is Vector3):
		return {}
	return _launch(kind, power, at, aim["yaw"], aim["pitch"], ctx.net.local_id())


func foot_ball() -> Dictionary:
	var launch := _local_launch(_core.in_hand(), 1.0)
	if int(launch.get("ball", -1)) < 0:
		return {}
	var balls := ctx.service(&"balls")
	return {"ball": launch["ball"], "kind": str(balls.ball_kind(launch["ball"])) if balls.has_method(&"ball_kind") else "", "pos": launch["from"]}


func _fly(from: Vector3, velocity: Vector3, max_length: float, max_seconds: float) -> Dictionary:
	return ctx.physics.flight(from, velocity, ball_radius, ball_damp, max_length, max_seconds)


func _on_struck(_sender: int, data: Variant) -> void:
	var struck: Dictionary = data
	ctx.bus.emit(&"stroke.struck", struck)


## The host did not take the stroke this player swung: the rest that began
## for it ends when the host says the club is ready.
func _on_refused(_sender: int, left: Variant) -> void:
	_core.refused(float(left))
	_deny()


# --- local input and display -----------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# The mouse was let go of mid-swing (a screen opened): no stroke.
		if event.is_action_released(&"slag_strike"):
			cancel()
		return
	if event.is_action_pressed(&"slag_strike"):
		if not _core.begin():
			_deny()
	elif event.is_action_released(&"slag_strike"):
		var power: float = _core.let_go()
		if power > 0.0:
			request_strike(current_kind(), power)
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
		var choices := _choices()
		for index in mini(choices.size(), 9):
			if event.is_action_pressed(_number_action(index)) and not _wheel_open():
				_choose(choices[index])
				get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_seconds += delta
	if ctx == null:
		return
	_tell_numbers()
	if _core.tick(delta, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		request_strike(current_kind(), 1.0)
	_grow(delta)


func _process(delta: float) -> void:
	if ctx == null:
		return
	var wound: float = _core.wind(delta)
	if not is_equal_approx(wound, _told_charge):
		_told_charge = wound
		ctx.bus.emit(&"stroke.windup", {"peer": ctx.net.local_id(), "charge": wound})
	_aim_view()
	if show_display:
		_draw_display()
	if _dots != null:
		_draw_arc()
		_draw_foot()


## The view comes nearer with the wind-up, for a kind that zooms.
func _aim_view() -> void:
	var soort := _current()
	var wanted := lerpf(1.0, soort.zoom, charge()) if soort != null else 1.0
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
	_bar.value = 1.0 - float(wait["left"]) / maxf(float(wait["total"]), 0.01) if cooling else charge()
	var denied := _seconds - _denied_at < denied_seconds
	_bar.modulate = denied_color if denied else (cooling_color if cooling else charge_color)
	_label.modulate = denied_color.lightened(0.3) if denied else Color.WHITE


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
		var size := 1.0 + 0.08 * sin(_seconds * 5.0)
		_foot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * size), (found["pos"] as Vector3) + Vector3.DOWN * ball_radius * 0.6)


func _draw_arc() -> void:
	var multimesh := _dots.multimesh
	var soort := _current()
	var launch := _local_launch(_core.in_hand(), charge()) if charge() > 0.0 and show_arc else {}
	if launch.is_empty():
		multimesh.visible_instance_count = 0
		_ring.visible = false
		return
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
	if _core.cycle(step):
		_chosen()


func _choose(kind: int) -> bool:
	if not _core.choose(kind):
		return false
	_chosen()
	return true


## Every way of choosing a stroke ends here. Puts away a building in hand.
func _chosen() -> void:
	var menu := ctx.service(&"buildmenu")
	if menu != null and menu.has_method(&"pick") and menu.has_method(&"selected") and str(menu.selected()) != "":
		menu.pick("")
	ctx.bus.emit(&"stroke.selected", {"peer": ctx.net.local_id(), "kind": current_kind()})


func _wheel_open() -> bool:
	var menu := ctx.service(&"buildmenu")
	return menu != null and menu.has_method(&"wheel_open") and bool(menu.wheel_open())


func _number_action(index: int) -> StringName:
	return StringName("slag_kies_%d" % (index + 1))


## The kind in hand, or null.
func _current() -> Soort:
	var kind: int = _core.in_hand()
	return _kinds[kind] if kind >= 0 else null


## The numbers of the kinds the local player has, in their order.
func _choices() -> Array[int]:
	var choices: Array[int] = []
	choices.assign(Array(_core.choices()))
	return choices


## Local: a stroke that needs a bonus came or went with it.
func _on_mods_changed(_data: Dictionary) -> void:
	_known.clear()
	_know(ctx.net.local_id())
	if _core.regrant():
		ctx.bus.emit(&"stroke.selected", {"peer": ctx.net.local_id(), "kind": current_kind()})


## The core's number for a kind, or -1.
func _find(id: String) -> int:
	return _kinds.find_custom(func(soort: Soort) -> bool: return soort.id == id)
