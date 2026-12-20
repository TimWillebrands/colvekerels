extends Node3D
## One spirit's body. The spirits module owns the numbers and moves it: on the
## host from its own simulation, on clients from the stream. This script keeps
## the per-spirit state and does what belongs to the body itself: floating,
## bobbing, swaying, facing, the hit flash and squash, the cold tint, the
## health bar, and the way it goes (shrinks away, or whisks off with a cheese).
##
## The scene: `Lijf` holds what you see (a model facing +Z); `Midden` marks
## the middle of the body, where towers aim; `Raak` is the Area3D balls are
## tested against. Its cylinder should reach from the road to the top of the
## head, so a rolling ball bowls the spirit, and be a little generous sideways.

const Soort = preload("res://modules/geesten/geest_soort.gd")

## Seconds the hit flash lasts.
@export var flash_seconds := 0.16
## How hard a hit squashes the body: 0.3 is 30% flatter for a moment.
@export var squash := 0.3
## The tint while slowed.
@export var cold_color := Color(0.56, 0.82, 0.92)
## How high above the top of the Raak sphere the health bar floats, in metres.
@export var bar_gap := 0.35
## Width of the health bar at full health, in metres.
@export var bar_width := 0.9
@export_group("Glow")
## How strongly the body gives off a faint cyan inner light, so a spirit
## reads from afar in warm light. Its cyan parts always glow at eye_glow.
@export_range(0.0, 4.0, 0.05) var glow := 1.5
## Energy of its cyan (zeevonk) parts: eyes, core. Above about 1.2 they bloom.
@export_range(0.0, 8.0, 0.1) var eye_glow := 4.0

# Set by the module before the body enters the tree.
var id := 0
var soort: Soort
var pad: Node            # the Pad it walks, or null until the level is there
var lane := 0
var phase := 0.0         # a per-spirit seed so they do not move in step
var visuals := true      # false when headless: no tweens, bars or tints

# Where it is: metres along the road and metres to the right of its middle.
var d := 0.0
var o := 0.0
var hp := 1.0
var max_hp := 1.0
var cold := false
## The middle of the body in the world (simulated on the host, drawn on clients).
var centre := Vector3.ZERO
## Set once it is beaten or has left with the cheese; it then frees itself.
var ending := false

# Host simulation.
var t := 0.0
var base_o := 0.0
var slide_d := 0.0       # metres still to slide back down the road
var walked := 0.0        # metres walked on its own since a push last moved it
var slide_o := 0.0       # metres still to slide sideways
var pull_d := 0.0        # where an impact pulls it: distance along the road
var pull_o := 0.0        # and offset
var pull_left := 0.0     # seconds of pull left
var pull_rate := 0.0     # metres a second
var slow_factor := 1.0
var slow_left := 0.0
var prev_d := 0.0
var prev_o := 0.0

var radius := 0.5
var centre_height := 0.9
## The hit cylinder, in metres above the origin.
var hit_bottom := 0.0
var hit_top := 1.8

# Client interpolation: a few timestamped samples of (d, o).
var _ticks: PackedFloat64Array = []
var _ds: PackedFloat32Array = []
var _os: PackedFloat32Array = []

var _yaw := 0.0
var _yaw_set := false
var _flash := 0.0
var _shown_tint := Color(0, 0, 0, 0)
var _overlay: StandardMaterial3D
var _bar: Node3D
var _bar_fill: MeshInstance3D
var _bar_fill_mesh: QuadMesh
var _shown_fraction := -1.0
var _lean := 0.0

@onready var lijf: Node3D = $Lijf
@onready var raak: Area3D = $Raak


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var vorm := raak.get_node_or_null("Vorm") as CollisionShape3D
	if vorm != null:
		var half := 0.0
		if vorm.shape is CylinderShape3D:
			radius = (vorm.shape as CylinderShape3D).radius
			half = (vorm.shape as CylinderShape3D).height * 0.5
		elif vorm.shape is CapsuleShape3D:
			radius = (vorm.shape as CapsuleShape3D).radius
			half = (vorm.shape as CapsuleShape3D).height * 0.5
		elif vorm.shape is SphereShape3D:
			radius = (vorm.shape as SphereShape3D).radius
			half = radius
		hit_bottom = vorm.position.y - half
		hit_top = vorm.position.y + half
		centre_height = vorm.position.y
	var midden := get_node_or_null("Midden") as Node3D
	if midden != null:
		centre_height = midden.position.y
	if visuals:
		_make_overlay()
		_make_bar()
		_light_up()


## The sideways wander around its own line at time `at`, in metres.
func sway_at(at: float) -> float:
	var w := TAU * soort.sway_speed
	var smooth := sin(at * w + phase)
	var jumpy := sin(at * w * 2.7 + phase * 1.7) * 0.6 + sin(at * w * 5.3 + phase * 2.3) * 0.4
	return soort.sway * lerpf(smooth, jumpy, soort.erratic)


## Speed factor from surging, around 1.
func surge_at(at: float) -> float:
	var w := TAU * soort.sway_speed * 0.8
	return 1.0 + soort.surge * (sin(at * w * 1.9 + phase * 0.7) * 0.7 + sin(at * w * 4.1 + phase) * 0.3)


## Where the origin of the body is for a place on the road.
func origin_at(at_d: float, at_o: float) -> Vector3:
	return pad.point_at(at_d) + pad.side_at(at_d) * at_o + Vector3.UP * soort.hover_height


# --- client interpolation ----------------------------------------------------

func push_sample(tick: float, sample_d: float, sample_o: float) -> void:
	var count := _ticks.size()
	if count > 0 and tick <= _ticks[count - 1]:
		if tick == _ticks[count - 1]:
			_ds[count - 1] = sample_d
			_os[count - 1] = sample_o
		return
	_ticks.append(tick)
	_ds.append(sample_d)
	_os.append(sample_o)
	if _ticks.size() > 8:
		_ticks.remove_at(0)
		_ds.remove_at(0)
		_os.remove_at(0)


## Returns (d, o) at a host tick, interpolated, or a short guess past the newest.
func sample(tick: float) -> Vector2:
	var count := _ticks.size()
	if count == 0:
		return Vector2(d, o)
	if tick >= _ticks[count - 1]:
		if count >= 2:
			# Carry on at the last known pace for a few ticks, no further.
			var span := _ticks[count - 1] - _ticks[count - 2]
			var ahead := minf(tick - _ticks[count - 1], 6.0)
			if span > 0.0:
				var pace := (_ds[count - 1] - _ds[count - 2]) / span
				return Vector2(_ds[count - 1] + pace * ahead, _os[count - 1])
		return Vector2(_ds[count - 1], _os[count - 1])
	if tick <= _ticks[0]:
		return Vector2(_ds[0], _os[0])
	for index in range(count - 1, 0, -1):
		if _ticks[index - 1] <= tick:
			var a := _ticks[index - 1]
			var b := _ticks[index]
			var weight := (tick - a) / (b - a) if b > a else 1.0
			return Vector2(lerpf(_ds[index - 1], _ds[index], weight), lerpf(_os[index - 1], _os[index], weight))
	return Vector2(_ds[0], _os[0])


# --- drawing ---------------------------------------------------------------

## Put the body where (at_d, at_o) is, turned toward where it goes.
func place(at_d: float, at_o: float, delta: float, set_centre: bool) -> void:
	if pad == null or ending:
		return
	var origin := origin_at(at_d, at_o)
	if set_centre:
		centre = origin + Vector3.UP * centre_height
	var forward: Vector3 = pad.forward_at(at_d)
	# Look a little ahead along the road so turns are taken smoothly.
	var ahead: Vector3 = pad.forward_at(at_d + 1.2)
	var facing := (forward + ahead).normalized()
	var want := atan2(facing.x, facing.z)
	if not _yaw_set:
		_yaw = want
		_yaw_set = true
	var turn := wrapf(want - _yaw, -PI, PI)
	_yaw += turn * (1.0 - exp(-soort.turn_rate * delta))
	_lean = lerpf(_lean, clampf(turn * 2.0, -1.0, 1.0), 1.0 - exp(-4.0 * delta))
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), origin)
	visible = true


func _process(delta: float) -> void:
	if not visuals or ending:
		return
	var now := Time.get_ticks_msec() * 0.001
	var bob := sin(now * TAU * soort.bob_speed + phase) * soort.bob_height
	lijf.position.y = bob
	var roll := deg_to_rad(soort.waddle_deg) * sin(now * TAU * soort.bob_speed * 0.5 + phase)
	lijf.rotation = Vector3(0.0, 0.0, roll - _lean * deg_to_rad(soort.lean_deg))
	if _flash > 0.0:
		_flash = maxf(_flash - delta / maxf(flash_seconds, 0.01), 0.0)
	_update_tint()
	_update_bar()


func _update_tint() -> void:
	var tint := Color(0, 0, 0, 0)
	if cold:
		tint = Color(cold_color.r, cold_color.g, cold_color.b, 0.35)
	if _flash > 0.0:
		var f := _flash * _flash
		tint = Color(lerpf(tint.r, 1.0, f), lerpf(tint.g, 0.97, f), lerpf(tint.b, 0.9, f), maxf(tint.a, 0.85 * f))
	if tint.is_equal_approx(_shown_tint):
		return
	_shown_tint = tint
	_overlay.albedo_color = tint
	for mesh in _meshes():
		mesh.material_overlay = _overlay if tint.a > 0.01 else null


func _update_bar() -> void:
	var fraction := clampf(hp / maxf(max_hp, 0.001), 0.0, 1.0)
	if is_equal_approx(fraction, _shown_fraction):
		return
	_shown_fraction = fraction
	_bar.visible = fraction < 0.999 and fraction > 0.0
	_bar_fill_mesh.size = Vector2(bar_width * fraction, 0.09)
	_bar_fill_mesh.center_offset = Vector3(-bar_width * 0.5 + bar_width * fraction * 0.5, 0.0, 0.0)


# --- juice -----------------------------------------------------------------

## A hit: flash, and squash by how hard it was compared to its health.
func hit_fx(amount: float) -> void:
	if not visuals or ending:
		return
	_flash = 1.0
	var how := clampf(amount / maxf(max_hp, 1.0) * 2.0, 0.35, 1.0) * squash
	var tween := create_tween()
	tween.tween_property(lijf, "scale", Vector3(1.0 + how, 1.0 - how, 1.0 + how), 0.05)
	tween.tween_property(lijf, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Beaten: a pop, then it shrinks into nothing as it rises and spins.
func die_fx() -> void:
	ending = true
	if not visuals:
		queue_free()
		return
	_bar.visible = false
	_flash = 1.0
	_overlay.albedo_color = Color(0.72, 1.0, 0.96, 0.9)
	for mesh in _meshes():
		mesh.material_overlay = _overlay
	var tween := create_tween()
	tween.tween_property(lijf, "scale", Vector3(1.35, 0.6, 1.35), 0.06)
	tween.tween_property(lijf, "scale", Vector3(0.7, 1.3, 0.7), 0.08)
	tween.tween_property(lijf, "scale", Vector3.ZERO, 0.32).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	tween.parallel().tween_property(lijf, "position:y", lijf.position.y + 0.9, 0.32).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lijf, "rotation:y", lijf.rotation.y + TAU * 0.75, 0.32).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


## Reached the market: grabs a cheese and whisks away upward with it.
func leak_fx() -> void:
	ending = true
	if not visuals:
		queue_free()
		return
	_bar.visible = false
	var kaas := _make_cheese()
	kaas.scale = Vector3.ZERO
	var tween := create_tween()
	tween.tween_property(kaas, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lijf, "scale", Vector3(1.2, 0.75, 1.2), 0.12)
	tween.tween_property(lijf, "scale", Vector3(0.5, 1.6, 0.5), 0.7).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "position:y", position.y + 7.0, 0.85).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(lijf, "rotation:y", TAU * 2.0, 0.85).set_ease(Tween.EASE_IN)
	tween.tween_property(lijf, "scale", Vector3.ZERO, 0.15)
	tween.tween_callback(queue_free)


# --- building --------------------------------------------------------------

## The two ends of the hit cylinder's axis in the world, from the middle of the body.
func axis_bottom() -> Vector3:
	return centre + Vector3.UP * (hit_bottom - centre_height)


func axis_top() -> Vector3:
	return centre + Vector3.UP * (hit_top - centre_height)


# Lit versions of model materials, shared by every spirit of a kind:
# "material id/glow/eye_glow" -> StandardMaterial3D.
static var _lit: Dictionary = {}
const INNER_LIGHT := Color(0.165, 0.604, 0.580)  # zeevonk shade #2a9a94

## Makes the model light itself from its own texture: its cyan parts bright,
## the grey of its body as a faint cyan inner light. Done on shared copies; the model is untouched.
func _light_up() -> void:
	if glow <= 0.0 and eye_glow <= 0.0:
		return
	for node in _meshes():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as StandardMaterial3D
			if source == null or source.albedo_texture == null:
				continue
			mesh.set_surface_override_material(surface, _lit_material(source))


func _lit_material(source: StandardMaterial3D) -> StandardMaterial3D:
	var key := "%d/%.2f/%.2f" % [source.get_instance_id(), glow, eye_glow]
	if _lit.has(key):
		return _lit[key]
	var lit := source.duplicate() as StandardMaterial3D
	var image := source.albedo_texture.get_image()
	if image != null:
		image = image.duplicate() as Image
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var top := maxf(eye_glow, glow)
		var rest := glow / top if top > 0.0 else 0.0
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				# Zeevonk: bright, and much more green-blue than red.
				var cyan := clampf((minf(c.g, c.b) - c.r - 0.12) / 0.2, 0.0, 1.0)
				cyan *= clampf((maxf(c.g, c.b) - 0.4) / 0.25, 0.0, 1.0)
				# The rest gives off a faint zeevonk inner light, so the
				# body reads as a spirit from afar; saturated parts
				# (a stolen cheese, red wax) keep their own colour.
				var grey := 1.0 - clampf((maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))) * 2.5, 0.0, 1.0)
				var inner := INNER_LIGHT * ((0.35 + c.get_luminance()) * grey * rest)
				var own := c * (rest * (1.0 - grey) * 0.5)
				var body := Color(inner.r + own.r, inner.g + own.g, inner.b + own.b)
				image.set_pixel(x, y, body.lerp(c, cyan))
		lit.emission_enabled = true
		lit.emission = Color.BLACK  # added to the texture, not multiplied
		lit.emission_texture = ImageTexture.create_from_image(image)
		lit.emission_energy_multiplier = top
	_lit[key] = lit
	return lit

func _meshes() -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	var stack: Array[Node] = [lijf]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GeometryInstance3D:
			found.append(node)
		stack.append_array(node.get_children())
	return found


func _make_overlay() -> void:
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_overlay.albedo_color = Color(0, 0, 0, 0)


func _make_bar() -> void:
	_bar = Node3D.new()
	_bar.name = "Balk"
	_bar.position = Vector3(0.0, hit_top + bar_gap, 0.0)
	add_child(_bar)
	var back := MeshInstance3D.new()
	var back_mesh := QuadMesh.new()
	back_mesh.size = Vector2(bar_width + 0.06, 0.15)
	back.mesh = back_mesh
	back.material_override = _bar_material(Color("#2b2a33"), 0)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.add_child(back)
	_bar_fill = MeshInstance3D.new()
	_bar_fill_mesh = QuadMesh.new()
	_bar_fill.mesh = _bar_fill_mesh
	_bar_fill.material_override = _bar_material(Color("#4fd6c8"), 1)
	_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.add_child(_bar_fill)
	_bar.visible = false


static var _bar_materials: Dictionary = {}

static func _bar_material(color: Color, priority: int) -> StandardMaterial3D:
	var key := color.to_html()
	if _bar_materials.has(key):
		return _bar_materials[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_color = Color(color.r, color.g, color.b, 0.95)
	material.render_priority = priority
	material.fixed_size = false
	_bar_materials[key] = material
	return material


func _make_cheese() -> Node3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.22
	mesh.bottom_radius = 0.22
	mesh.height = 0.14
	mesh.radial_segments = 10
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#f2c230")
	mesh.material = material
	var kaas := MeshInstance3D.new()
	kaas.mesh = mesh
	kaas.position = Vector3(0.0, centre_height, radius * 0.9)
	kaas.rotation = Vector3(0.4, 0.0, 0.0)
	lijf.add_child(kaas)
	return kaas
