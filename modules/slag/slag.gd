extends "res://core/module.gd"
## The stroke. Hold to wind up, release to strike. The client asks; the host
## decides which ball is hit, or tees a new one, and sets its velocity.
##
## The kinds of stroke are resources in `kinds`; the wind-up display is the
## Scherm node of slag.tscn.
##
## Uses services "kolvers" (aim, position) and "balls" (find, strike, spawn),
## and "mods" when there is one (all fractions, per striking peer):
##   slag.kracht    ball speed: speed * (1 + v)                    (host)
##   slag.vol       extra ball speed for a stroke at full wind-up  (host)
##   slag.opwinden  wind-up: windup_seconds / (1 + v)             (local)
## Service "stroke": request_strike(kind, power), kind_ids(), current_kind(),
##   charge() -> float (0..1, the local wind-up), current_label() -> String,
##   cancel(): puts down a stroke that is being wound up, without striking,
##   predict(kind, power) -> {points: PackedVector3Array, landing: Vector3 or
##     null}: where a stroke along the local aim would go now, until it first
##     touches something on layer WORLD (bots and tests use it too).
##
## While the local player winds up, the arc preview shows the first
## `arc_length` metres of that path as fading amber dots, with a ring where
## it lands. It simulates the ball like the physics engine does: gravity, then
## damping, then a step, one physics tick at a time.
## Bus: emits "stroke.struck" {peer, ball, kind, power} on every peer. For the
## local player only, and before the host has answered: "stroke.windup"
## {peer, charge} whenever the wind-up changes, and "stroke.swung" {peer,
## kind, power} the moment a stroke is asked for.

const InputUtil = preload("res://core/input_util.gd")
const Soort = preload("res://modules/slag/slag_soort.gd")
const Layers = preload("res://core/layers.gd")

## The strokes a kolver can choose from, in the order they cycle.
@export var kinds: Array[Soort] = []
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
@export_group("Aim")
## How much looking up or down adds to the loft: radians per radian.
@export var pitch_loft_gain := 0.5
@export_group("Arc preview")
## Show the path the ball would take while winding up.
@export var show_arc := true
## Metres of path shown. The rest is judgment.
@export var arc_length := 30.0
## Metres between two dots.
@export var arc_dot_spacing := 0.8
## Radius of a dot, in metres.
@export var arc_dot_radius := 0.07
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

var _kind_index := 0
var _charging := false
var _charge := 0.0
## The wind-up last told on the bus.
var _told_charge := 0.0
var _dots: MultiMeshInstance3D
var _ring: MeshInstance3D

@onready var _label: Label = %Naam
@onready var _bar: ProgressBar = %Kracht


func _ready() -> void:
	_label.get_parent().visible = show_display
	(get_node("Scherm/Stip") as CanvasItem).visible = show_crosshair


func _module_setup() -> void:
	InputUtil.ensure_mouse(&"slag_strike", MOUSE_BUTTON_LEFT)
	InputUtil.ensure_key(&"slag_cycle", KEY_R)
	ctx.net.on_event(&"slag:strike", _host_on_strike)
	ctx.net.on_event(&"slag:struck", _on_struck)
	ctx.provide(&"stroke", self)
	if not ctx.headless and show_arc:
		_make_arc()


# --- service ---------------------------------------------------------------

func kind_ids() -> Array[String]:
	var ids: Array[String] = []
	for soort in kinds:
		if soort != null:
			ids.append(soort.id)
	return ids


func current_kind() -> String:
	var soort := _current()
	return soort.id if soort != null else ""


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
func request_strike(kind: String, power: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return
	var aim: Dictionary = kolvers.local_aim()
	if aim.is_empty():
		return
	ctx.bus.emit(&"stroke.swung", {"peer": ctx.net.local_id(), "kind": kind, "power": power})
	ctx.net.send_to_host(&"slag:strike", {
		"kind": kind, "power": power, "yaw": aim["yaw"], "pitch": aim["pitch"],
	})


# --- host ------------------------------------------------------------------

func _host_on_strike(sender: int, data: Variant) -> void:
	var kolvers := ctx.service(&"kolvers")
	var balls := ctx.service(&"balls")
	if kolvers == null or balls == null or not (data is Dictionary):
		return
	var request: Dictionary = data
	var soort := _find(str(request.get("kind", "")))
	if soort == null:
		return
	var found: Variant = kolvers.position_of(sender)
	if found == null:
		return
	var at: Vector3 = found
	var power := clampf(float(request.get("power", 0.0)), 0.05, 1.0)
	var yaw := float(request.get("yaw", 0.0))
	var pitch := clampf(float(request.get("pitch", 0.0)), -1.45, 1.45)

	var launch := _launch(soort, power, at, yaw, pitch, sender, true)
	var velocity: Vector3 = launch["velocity"]
	var ball_id: int = launch["ball"]
	if ball_id >= 0:
		balls.strike_ball(ball_id, velocity, soort.spin)
	else:
		ball_id = balls.spawn_ball(launch["from"], velocity, tee_ball, soort.spin)
	ctx.net.broadcast(&"slag:struck", {"peer": sender, "ball": ball_id, "kind": soort.id, "power": power})


## How a stroke leaves: {velocity, from, ball}. `ball` is the ball in reach
## that is played, or -1 for a new one teed at `from`. The host and the arc
## preview both use this, so they agree.
func _launch(soort: Soort, power: float, at: Vector3, yaw: float, pitch: float, peer_id: int, on_host: bool) -> Dictionary:
	# Loft comes from the stroke kind; looking up or down trims it.
	var loft := clampf(deg_to_rad(soort.loft_deg) + pitch * pitch_loft_gain, 0.0, 1.4)
	var speed := lerpf(soort.min_speed, soort.max_speed, power)
	var mods := ctx.service(&"mods")
	if mods != null and mods.has_method("total"):
		var bonus := float(mods.total(peer_id, &"slag.kracht"))
		if power >= full_power:
			bonus += float(mods.total(peer_id, &"slag.vol"))
		speed *= 1.0 + clampf(bonus, -0.5, 2.0)
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var velocity := (forward * cos(loft) + Vector3.UP * sin(loft)) * speed

	# Play the nearest ball in reach, or tee a new one.
	var from := at + forward * tee_forward + Vector3.UP * tee_up
	var ball_id := -1
	var balls := ctx.service(&"balls")
	if balls != null:
		var reach_point := at + forward * 0.6 + Vector3.UP * 0.3
		ball_id = balls.nearest_ball(reach_point, reach)
		if ball_id >= 0:
			var found: Variant = balls.ball_position(ball_id)
			if found is Vector3:
				from = found
			elif not on_host:
				ball_id = -1
	return {"velocity": velocity, "from": from, "ball": ball_id}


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


# --- local input and display -----------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"slag_strike"):
		_charging = true
		_charge = 0.0
	elif event.is_action_released(&"slag_strike") and _charging:
		_charging = false
		request_strike(current_kind(), clampf(_charge, 0.05, 1.0))
		_charge = 0.0
	elif event.is_action_pressed(&"slag_cycle"):
		_cycle(1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle(-1)


func _process(delta: float) -> void:
	if _charging:
		_charge = minf(_charge + delta / _windup(), 1.0)
	if not is_equal_approx(_charge, _told_charge):
		_told_charge = _charge
		ctx.bus.emit(&"stroke.windup", {"peer": ctx.net.local_id(), "charge": _charge})
	if show_display:
		_label.text = current_label()
		_bar.value = _charge
	if _dots != null:
		_draw_arc()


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
	dot.radius = arc_dot_radius
	dot.height = arc_dot_radius * 2.0
	dot.radial_segments = 8
	dot.rings = 4
	dot.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = dot
	multimesh.instance_count = int(ceilf(arc_length / maxf(arc_dot_spacing, 0.1))) + 2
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


func _draw_arc() -> void:
	var multimesh := _dots.multimesh
	var soort := _current()
	var aim := _local_aim() if _charging and show_arc and soort != null else {}
	if aim.is_empty():
		multimesh.visible_instance_count = 0
		_ring.visible = false
		return
	var launch := _launch(soort, clampf(_charge, 0.05, 1.0), aim["at"], aim["yaw"], aim["pitch"], ctx.net.local_id(), false)
	var flight := _fly(launch["from"], launch["velocity"], arc_length, predict_seconds)
	var points: PackedVector3Array = flight["points"]

	# Dots at even distances along the path, fading towards its end.
	var spacing := maxf(arc_dot_spacing, 0.1)
	var count := 0
	var next_dot := spacing
	var walked := 0.0
	for index in range(1, points.size()):
		var a := points[index - 1]
		var b := points[index]
		var piece := a.distance_to(b)
		while walked + piece >= next_dot and count < multimesh.instance_count:
			var spot := a.lerp(b, (next_dot - walked) / maxf(piece, 0.0001))
			var along := clampf(next_dot / maxf(arc_length, 0.1), 0.0, 1.0)
			var color := arc_color
			color.a *= lerpf(1.0, arc_fade, along)
			multimesh.set_instance_transform(count, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * lerpf(1.0, 0.7, along)), spot))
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
	if not kinds.is_empty():
		_kind_index = posmod(_kind_index + step, kinds.size())


func _current() -> Soort:
	if kinds.is_empty():
		return null
	return kinds[posmod(_kind_index, kinds.size())]


func _find(id: String) -> Soort:
	for soort in kinds:
		if soort != null and soort.id == id:
			return soort
	return null
