extends Node3D
## How hot a ball looks: the node `Gloed` of a ball scene. A ball that rolls
## heats up in three stages that follow each other:
##   0 to 1   its colour deepens toward `deep_colour`
##   1 to 2   it starts to glow, up to `glow_energy`, and lights the ground
##   2 to 3   it throws sparks, more and more
## Which distance belongs to which stage is said by the kind of stroke
## (SlagSoort). Looks only: nothing here changes what the ball does.
##
## Nodes it uses, both optional: `Licht`, a light whose own energy is the
## brightest it gets, and `Vonken`, the sparks. To look at a stage, set `heat` in
## the ball's scene and run that scene (F6), or in the Remote tab of a match.

## 0 cold, 1 coloured, 2 glowing, 3 blazing.
@export_range(0.0, 3.0, 0.01) var heat := 0.0:
	set(value):
		heat = clampf(value, 0.0, 3.0)
		if is_node_ready():
			_show()
## The mesh that changes colour.
@export var ball_mesh: MeshInstance3D
@export_group("Colour")
## The colour at the end of the first stage.
@export var deep_colour := Color(0.72, 0.16, 0.05)
@export_group("Glow")
## The colour it glows in, at the start and at the end of the second stage.
@export var glow_from := Color(0.9, 0.12, 0.02)
@export var glow_to := Color(1.0, 0.5, 0.12)
## How bright it glows after the second stage. Above 1 the scene's glow blooms.
@export_range(0.0, 20.0, 0.1) var glow_energy := 5.0
@export_group("Cooling")
## Stages a ball cools down per second once its run is over.
@export_range(0.1, 20.0, 0.1) var cool_rate := 3.0

var _wanted := 0.0
var _material: StandardMaterial3D
var _cold_colour := Color.WHITE
var _light_energy := 0.0

@onready var _light := get_node_or_null(^"Licht") as Light3D
@onready var _sparks := get_node_or_null(^"Vonken") as GPUParticles3D


func _ready() -> void:
	if _light != null:
		_light_energy = _light.light_energy
	var shown := ball_mesh.get_active_material(0) as StandardMaterial3D if ball_mesh != null else null
	if shown != null:
		# Its own copy: the balls in a scene share one material.
		_material = shown.duplicate()
		_cold_colour = _material.albedo_color
		ball_mesh.material_override = _material
	_wanted = heat
	_show()


## Heats up at once and cools down slowly.
func set_heat(value: float) -> void:
	_wanted = clampf(value, 0.0, 3.0)
	if _wanted > heat:
		heat = _wanted


func _process(delta: float) -> void:
	if heat > _wanted:
		heat = maxf(heat - cool_rate * delta, _wanted)


func _show() -> void:
	var deep := clampf(heat, 0.0, 1.0)
	var glow := clampf(heat - 1.0, 0.0, 1.0)
	var sparks := clampf(heat - 2.0, 0.0, 1.0)
	if _material != null:
		_material.albedo_color = _cold_colour.lerp(deep_colour, deep)
		_material.emission_enabled = glow > 0.0
		_material.emission = glow_from.lerp(glow_to, glow)
		_material.emission_energy_multiplier = glow_energy * glow
	if _light != null:
		_light.visible = glow > 0.0
		_light.light_color = glow_from.lerp(glow_to, glow)
		_light.light_energy = _light_energy * glow
	if _sparks != null:
		_sparks.emitting = sparks > 0.0
		# The first sparks should show, so not from nothing.
		_sparks.amount_ratio = lerpf(0.25, 1.0, sparks)
