@tool
extends Node3D
## One hour of the day: the whole look of a level in one node. A level
## instances an hour (`ochtend.tscn`, `schemer.tscn`, `nacht.tscn`); an hour is
## this script with its own values, so everything that sets one hour apart from
## another is in the inspector of its root. A level may change a value on its
## own instance.
##
## The nodes that make the look are in `uur_basis.tscn`: `Lucht` (sky, fog,
## bounce light, contact shade, mirrored light on what is wet, glow), `Zon`,
## `Grondnevel`, `Zweefsel` and `Lens`. What is the
## same in every hour is set there. The hour adds them when it starts and lays
## its values over them. They have no owner, so the editor saves only the values
## and never a copy of the nodes.

const BASIS := preload("res://sfeer/uur_basis.tscn")
const Beeld = preload("res://sfeer/beeld/beeld.gd")

var _basis: Node3D = null
## What the player lets the picture cost, laid over the hour; not in the editor.
var _beeld: Beeld = null
var _apply_queued := false


@export_group("Sky")
## The sky: gradient, sun or moon, clouds, stars. Open it to change them.
## Its disc stands where `sun_direction` and `sun_height` put the light.
@export var sky: ShaderMaterial:
	set(value):
		sky = value
		_apply()
## How strongly the sky lights what the sun does not reach.
@export_range(0.0, 4.0, 0.01) var ambient := 1.0:
	set(value):
		ambient = value
		_apply()
## A flat light that comes from everywhere, on top of the sky's, and how much
## of the ambient light it is. It keeps the shade of a dark hour readable.
@export_color_no_alpha var ambient_colour := Color("8090b0"):
	set(value):
		ambient_colour = value
		_apply()
@export_range(0.0, 1.0, 0.01) var ambient_flat := 0.0:
	set(value):
		ambient_flat = value
		_apply()

@export_group("Sun")
## The sun, or at night the moon.
@export_color_no_alpha var sun_colour := Color("ffdca8"):
	set(value):
		sun_colour = value
		_apply()
@export_range(0.0, 16.0, 0.05) var sun_energy := 3.0:
	set(value):
		sun_energy = value
		_apply()
## Degrees above the horizon. Lower is longer shadows.
@export_range(1.0, 90.0, 0.5) var sun_height := 14.0:
	set(value):
		sun_height = value
		_apply()
## Where it stands around the level, in degrees: 0 is +Z, 90 is +X.
@export_range(-180.0, 180.0, 1.0) var sun_direction := 44.0:
	set(value):
		sun_direction = value
		_apply()
## How soft the edge of a shadow gets away from what throws it.
@export_range(0.0, 6.0, 0.1) var sun_softness := 1.0:
	set(value):
		sun_softness = value
		_apply()

@export_group("Weather")
## The one wind of the hour. It bends the plants, carries the sand and drives
## the shade of the clouds. Where it blows to, in degrees: 0 is +Z, 90 is +X.
## (The weather shows only when the lantern draws, see docs/maken.md.)
@export_range(-180.0, 180.0, 1.0) var wind_direction := 90.0:
	set(value):
		wind_direction = value
		_apply()
## How fast it blows, in metres per second. 0 is a dead calm.
@export_range(0.0, 20.0, 0.1) var wind := 2.5:
	set(value):
		wind = value
		_apply()
## How much of the wind comes in gusts, that you see roll over the grass.
@export_range(0.0, 1.0, 0.01) var gusts := 0.6:
	set(value):
		gusts = value
		_apply()
## How much of the sun a cloud takes away from the land under it. How much of
## the land lies in shade follows from the sky's `cloud_cover`.
@export_range(0.0, 1.0, 0.01) var cloud_shade := 0.0:
	set(value):
		cloud_shade = value
		_apply()
## About how many metres such a patch of shade is across.
@export_range(5.0, 500.0, 1.0) var cloud_size := 70.0:
	set(value):
		cloud_size = value
		_apply()
## Sand that blows: over the ground in ribbons, and off the crests as a plume.
@export_range(0.0, 1.0, 0.01) var sand := 0.0:
	set(value):
		sand = value
		_apply()
@export_color_no_alpha var sand_colour := Color("e6cb96"):
	set(value):
		sand_colour = value
		_apply()

@export_group("Mist")
## The haze in the distance: its colour, how much it hides, and the metres
## between which it comes up. The sky takes this colour for the bank of haze
## on its horizon (`horizon_haze` on the sky), so what is far off fades into it.
@export_color_no_alpha var haze_colour := Color("d8c8a8"):
	set(value):
		haze_colour = value
		_apply()
@export_range(0.0, 1.0, 0.01) var haze := 0.6:
	set(value):
		haze = value
		_apply()
@export_range(0.0, 500.0, 1.0) var haze_begin := 50.0:
	set(value):
		haze_begin = value
		_apply()
@export_range(1.0, 1000.0, 1.0) var haze_end := 320.0:
	set(value):
		haze_end = value
		_apply()
## How much the haze lights up towards the sun.
@export_range(0.0, 2.0, 0.01) var haze_glow := 0.3:
	set(value):
		haze_glow = value
		_apply()
## How much the haze lies over the sky itself.
@export_range(0.0, 1.0, 0.01) var haze_over_sky := 0.1:
	set(value):
		haze_over_sky = value
		_apply()
## The mist in the air nearby, in which light makes shafts.
@export_color_no_alpha var mist_colour := Color("ffeccc"):
	set(value):
		mist_colour = value
		_apply()
@export_range(0.0, 0.1, 0.0005) var mist := 0.01:
	set(value):
		mist = value
		_apply()
## How much the mist lights up around the sun, and how closely around it.
@export_range(0.0, 8.0, 0.05) var mist_glow := 1.2:
	set(value):
		mist_glow = value
		_apply()
@export_range(-0.9, 0.9, 0.01) var mist_forward := 0.6:
	set(value):
		mist_forward = value
		_apply()
## The mist that lies on the ground, and how many metres it reaches up.
@export_color_no_alpha var ground_mist_colour := Color("f0e4d0"):
	set(value):
		ground_mist_colour = value
		_apply()
@export_range(0.0, 0.2, 0.001) var ground_mist := 0.012:
	set(value):
		ground_mist = value
		_apply()
@export_range(-10.0, 20.0, 0.1) var ground_mist_height := 2.0:
	set(value):
		ground_mist_height = value
		_apply()

@export_group("Grade")
## What black, the middle grey and white become.
@export_color_no_alpha var grade_shadow := Color("000308"):
	set(value):
		grade_shadow = value
		_apply()
@export_color_no_alpha var grade_middle := Color("57595e"):
	set(value):
		grade_middle = value
		_apply()
@export_color_no_alpha var grade_light := Color("ffffff"):
	set(value):
		grade_light = value
		_apply()
## Where the middle grey lies between black and white; lower is lighter.
@export_range(0.05, 0.95, 0.01) var grade_middle_at := 0.35:
	set(value):
		grade_middle_at = value
		_apply()
@export_range(0.1, 4.0, 0.01) var exposure := 1.0:
	set(value):
		exposure = value
		_apply()
@export_range(0.5, 1.5, 0.01) var contrast := 1.0:
	set(value):
		contrast = value
		_apply()
@export_range(0.0, 2.0, 0.01) var saturation := 0.9:
	set(value):
		saturation = value
		_apply()

@export_group("Light")
## How much light the world throws back: lamp light off a wall, moonlight off
## the square (the hour's bounce light).
@export_range(0.0, 4.0, 0.05) var bounce := 1.0:
	set(value):
		bounce = value
		_apply()
## How dark it is where two things meet: under eaves, between cobbles.
@export_range(0.0, 6.0, 0.05) var contact_shade := 2.4:
	set(value):
		contact_shade = value
		_apply()

@export_group("Lens")
## Off: the bare picture, without vignette and grain.
@export var lens := true:
	set(value):
		lens = value
		_apply()
## How dark the corners of the picture are.
@export_range(0.0, 1.0, 0.01) var vignette := 0.5:
	set(value):
		vignette = value
		_apply()
@export_range(0.0, 0.2, 0.001) var grain := 0.03:
	set(value):
		grain = value
		_apply()
## The glow around everything bright, and its colour: fire burns into the
## picture.
@export_range(0.0, 4.0, 0.01) var halation := 0.55:
	set(value):
		halation = value
		_apply()
@export_color_no_alpha var halation_colour := Color("ffc890"):
	set(value):
		halation_colour = value
		_apply()

@export_group("Zweefsel")
## What drifts in the air around the camera.
@export_enum("Dust", "Fireflies", "Wisps") var motes := 0:
	set(value):
		motes = value
		_apply()
## How many there are in the box around the camera; 0 is none.
@export_range(0, 2000, 10) var motes_amount := 400:
	set(value):
		motes_amount = value
		_apply()
@export_color_no_alpha var motes_colour := Color("ffd9a0"):
	set(value):
		motes_colour = value
		_apply()
@export_range(0.0, 8.0, 0.05) var motes_brightness := 1.0:
	set(value):
		motes_brightness = value
		_apply()
## Radius in metres.
@export_range(0.002, 1.0, 0.001) var motes_size := 0.02:
	set(value):
		motes_size = value
		_apply()
## Metres per second they drift.
@export var motes_drift := Vector3(0.12, 0.015, 0.06):
	set(value):
		motes_drift = value
		_apply()
## Metres above y = 0 up to which they fly; 0 is everywhere.
@export_range(0.0, 40.0, 0.5) var motes_ceiling := 0.0:
	set(value):
		motes_ceiling = value
		_apply()


func _ready() -> void:
	_basis = BASIS.instantiate()
	add_child(_basis)
	if not Engine.is_editor_hint():
		_beeld = Beeld.new()
		_beeld.name = "Beeld"
		_beeld.environment = _environment()
		_beeld.sun = _basis.get_node("Zon") as DirectionalLight3D
		_beeld.ambient = ambient
		_beeld.lens = _basis.get_node("Lens") as CanvasItem
		_beeld.lens_on = lens
		add_child(_beeld)
	_lay_values()


## Lays the values over the nodes once, however many changed this frame.
func _apply() -> void:
	if _basis == null or _apply_queued:
		return
	_apply_queued = true
	_lay_values.call_deferred()


func _lay_values() -> void:
	_apply_queued = false
	_lay_sky()
	_lay_sun()
	_lay_mist()
	_lay_grade()
	_lay_lens()
	_lay_motes()
	if _beeld != null:
		_beeld.ambient = ambient
		_beeld.lens_on = lens
		_beeld.lay()


func _environment() -> Environment:
	return (_basis.get_node("Lucht") as WorldEnvironment).environment


func _lay_sky() -> void:
	var env := _environment()
	env.sky.sky_material = sky
	if sky != null and sky.get_shader_parameter(&"horizon_haze_colour") != haze_colour:
		sky.set_shader_parameter(&"horizon_haze_colour", haze_colour)
	env.ambient_light_energy = ambient
	env.ambient_light_color = ambient_colour
	env.ambient_light_sky_contribution = 1.0 - ambient_flat


func _lay_sun() -> void:
	var sun := _basis.get_node("Zon") as DirectionalLight3D
	sun.rotation_degrees = Vector3(-sun_height, sun_direction, 0.0)
	sun.light_color = sun_colour
	sun.light_energy = sun_energy
	sun.light_angular_distance = sun_softness
	sun.light_volumetric_fog_energy = mist_glow


func _lay_mist() -> void:
	var env := _environment()
	env.fog_light_color = haze_colour
	env.fog_density = haze
	env.fog_depth_begin = haze_begin
	env.fog_depth_end = haze_end
	env.fog_sun_scatter = haze_glow
	env.fog_sky_affect = haze_over_sky
	env.volumetric_fog_albedo = mist_colour
	env.volumetric_fog_density = mist
	env.volumetric_fog_anisotropy = mist_forward
	var ground := _basis.get_node("Grondnevel") as FogVolume
	var material := ground.material as FogMaterial
	material.albedo = ground_mist_colour
	material.density = ground_mist
	ground.size.y = ground_mist_height * 2.0


func _lay_grade() -> void:
	var env := _environment()
	env.tonemap_exposure = exposure
	env.adjustment_contrast = contrast
	env.adjustment_saturation = saturation
	var tone := (env.adjustment_color_correction as GradientTexture1D).gradient
	tone.offsets = PackedFloat32Array([0.0, grade_middle_at, 1.0])
	tone.colors = PackedColorArray([grade_shadow, grade_middle, grade_light])


func _lay_lens() -> void:
	var env := _environment()
	env.glow_intensity = halation
	(env.glow_map as GradientTexture2D).gradient.colors = PackedColorArray([halation_colour])
	env.sdfgi_energy = bounce
	env.ssao_intensity = contact_shade
	var glass := _basis.get_node("Lens") as ColorRect
	# In the editor it would lie over the 2D view.
	glass.visible = lens and not Engine.is_editor_hint()
	var material := glass.material as ShaderMaterial
	material.set_shader_parameter(&"vignette", vignette)
	material.set_shader_parameter(&"grain", grain)


func _lay_motes() -> void:
	var swarm := _basis.get_node("Zweefsel") as MultiMeshInstance3D
	swarm.visible = motes_amount > 0
	var material := swarm.material_override as ShaderMaterial
	material.set_shader_parameter(&"amount", motes_amount)
	material.set_shader_parameter(&"kind", motes)
	material.set_shader_parameter(&"colour", motes_colour)
	material.set_shader_parameter(&"brightness", motes_brightness)
	material.set_shader_parameter(&"size", motes_size)
	material.set_shader_parameter(&"drift", motes_drift)
	material.set_shader_parameter(&"ceiling", motes_ceiling)
