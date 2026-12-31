extends Node
## Lays the chosen Beeldstand over an hour (`sfeer/uur.gd` adds one of these to
## itself) and hands out the shadows: of all fires and spirits only the ones
## nearest to the camera throw them, and they come up and go down softly.
##
## With the setting Toverlantaarn it adds the lantern (`toverlantaarn/`), which then
## draws the world and all its shadows itself.
##
## The choice is kept in a file on this machine. `--beeld=laag` (or midden,
## hoog, lantaarn) after "--" goes before it and is not kept.

const Args = preload("res://core/args.gd")

const FILE := "user://beeld.cfg"
const NAMES: Array[String] = ["laag", "midden", "hoog", "lantaarn"]
const DEFAULT := "midden"
const GROUP := &"beeld"
const Veld = preload("res://bouwdoos/veld.gd")
const Toverlantaarn = preload("res://sfeer/toverlantaarn/toverlantaarn.gd")
## Seconds between two looks at which lights are near.
const LOOK_EVERY := 0.25
## Seconds a shadow takes to come up or go down.
const FADE := 0.35
## Metres a light that has a shadow may be further off than one without before
## they change places, so nothing flips back and forth.
const HOLD := 2.0

static var _name := ""

var environment: Environment
var sun: DirectionalLight3D
## The light from everywhere as the hour wants it.
var ambient := 1.0
## The hour's vignette and grain, and whether it wants them. The lantern has its own.
var lens: CanvasItem
var lens_on := true

var _stand: Beeldstand
var _lights: Array[Light3D] = []
var _throwing: Array[Light3D] = []
var _wait := 0.0
var _lantern: Toverlantaarn


## The name of the setting in use.
static func chosen() -> String:
	if _name == "":
		var asked := str(Args.parse(OS.get_cmdline_user_args()).get("beeld", ""))
		var file := ConfigFile.new()
		if asked == "" and file.load(FILE) == OK:
			asked = str(file.get_value("beeld", "stand", DEFAULT))
		_name = asked if NAMES.has(asked) else DEFAULT
	return _name


static func stand(of: String) -> Beeldstand:
	return load("res://sfeer/beeld/%s.tres" % of) as Beeldstand


## Uses the next setting everywhere, keeps it, and returns it.
static func choose_next(tree: SceneTree) -> Beeldstand:
	_name = NAMES[(NAMES.find(chosen()) + 1) % NAMES.size()]
	var file := ConfigFile.new()
	file.set_value("beeld", "stand", _name)
	file.save(FILE)
	tree.call_group(GROUP, &"lay")
	return stand(_name)


func _ready() -> void:
	add_to_group(GROUP)
	for light: Node in get_tree().root.find_children("*", "Light3D", true, false):
		_meet(light)
	get_tree().node_added.connect(_meet)
	lay()
	get_viewport().size_changed.connect(_scale)


## Lays the setting over the hour. The hour calls this after its own values.
func lay() -> void:
	_stand = stand(chosen())
	if environment != null:
		environment.sdfgi_enabled = _stand.bounce_light
		environment.ssil_enabled = _stand.near_bounce_light
		environment.ssao_enabled = _stand.contact_shade
		environment.volumetric_fog_enabled = _stand.mist
		environment.ssr_enabled = _stand.wet_mirrors
		environment.ambient_light_energy = ambient * _stand.ambient_factor
	if sun != null:
		sun.directional_shadow_max_distance = _stand.sun_shadow_distance
	RenderingServer.positional_soft_shadow_filter_set_quality(_stand.shadow_softness as RenderingServer.ShadowQuality)
	RenderingServer.directional_soft_shadow_filter_set_quality(_stand.shadow_softness as RenderingServer.ShadowQuality)
	RenderingServer.environment_set_volumetric_fog_volume_size(_stand.mist_boxes, _stand.mist_boxes)
	var coarse := _stand.bounce_light_coarse
	RenderingServer.gi_set_use_half_resolution(coarse)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_4 if coarse else RenderingServer.ENV_SDFGI_RAY_COUNT_8)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(
			RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_16_FRAMES if coarse else RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_4_FRAMES)
	get_viewport().msaa_3d = _stand.edge_smoothing as Viewport.MSAA
	_light_lantern(_stand.lantern and Toverlantaarn.can())
	if lens != null:
		lens.visible = lens_on and not by_lantern()
	_scale()
	_wait = 0.0


func _light_lantern(on: bool) -> void:
	if on == (_lantern != null):
		return
	if on:
		_lantern = Toverlantaarn.new()
		_lantern.name = "Toverlantaarn"
		add_child(_lantern)
	else:
		_lantern.queue_free()
		_lantern = null


## Whether the lantern draws the world.
func by_lantern() -> bool:
	return _lantern != null


func _scale() -> void:
	if _lantern != null:
		_lantern.sharpness = _stand.sharpness
		_lantern.most_lines = _stand.most_lines
		_lantern.most_time = _stand.most_time
		_lantern.least_lines = _stand.least_lines
		_lantern.worst_time = _stand.worst_time
	var view := get_viewport()
	var lines := maxf(view.get_visible_rect().size.y, 1.0)
	if view is Window:
		lines = maxf((view as Window).size.y, 1.0)
	view.scaling_3d_scale = minf(_stand.sharpness, _stand.most_lines / lines)


func _meet(node: Node) -> void:
	if (node is OmniLight3D or node is SpotLight3D) and (node as Light3D).shadow_enabled and node.get_viewport() == get_viewport():
		var light := node as Light3D
		if not _lights.has(light):
			_lights.append(light)
			light.tree_exiting.connect(_forget.bind(light), CONNECT_ONE_SHOT)
			light.shadow_enabled = false
			light.shadow_opacity = 0.0
			light.shadow_caster_mask &= ~Veld.GROUND_LAYER


## Whether this light throws shadows when its turn comes.
func throws(light: Light3D) -> bool:
	return _lights.has(light)


func _forget(light: Light3D) -> void:
	_lights.erase(light)
	_throwing.erase(light)
	light.shadow_enabled = true
	light.shadow_opacity = 1.0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK_EVERY
		_hand_out()
	for light in _lights:
		var to := 1.0 if _throwing.has(light) else 0.0
		if light.shadow_opacity == to:
			continue
		light.shadow_opacity = move_toward(light.shadow_opacity, to, delta / FADE)
		light.shadow_enabled = light.shadow_opacity > 0.0


func _hand_out() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var far := {}
	for light in _lights:
		if not light.is_visible_in_tree() or light.light_energy <= 0.0:
			continue
		var reach: float = light.get("omni_range") if light is OmniLight3D else light.get("spot_range")
		# From the edge of its light, for that is where its shadows are seen;
		# within it from the flame, so the one we stand at goes first.
		var away := light.global_position.distance_to(eye) - reach * 0.5
		far[light] = away - (HOLD if _throwing.has(light) else 0.0)
	var near := far.keys()
	near.sort_custom(func(a: Light3D, b: Light3D) -> bool: return far[a] < far[b])
	_throwing.assign(near.slice(0, _stand.shadows))
	for i in near.size():
		if &"may_sway" in near[i]:
			near[i].may_sway = i < _stand.moving_shadows or _lantern != null
