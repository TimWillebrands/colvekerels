extends OmniLight3D
## The light of a fire: a lantern, a torch, a hearth behind a window. It
## wavers as a flame does, and near the camera it also wanders a little, so
## the shadows it throws move (docs/design.md, "Light"). Put this script on an
## amber OmniLight3D; its energy and place in the scene are the calm it
## wavers around.

const Clock = preload("res://core/clock.gd")

## The share of its energy the light loses when the flame ducks.
@export_range(0.0, 1.0, 0.01) var flicker := 0.3
## How fast the flame moves.
@export_range(0.1, 20.0, 0.1) var speed := 6.0
## Metres the light wanders around its place. This makes its shadows move,
## which costs a shadow pass a frame, so it only does so near the camera.
@export_range(0.0, 0.2, 0.005) var sway := 0.035
## Metres from the camera within which it wanders.
@export_range(0.0, 100.0, 1.0) var sway_within := 22.0
## What holds the flame (the lantern's own model): this light throws no shadow
## of it, or a lamp would stand in the shade of its own cage. No fire light
## throws a shadow of a housing, the moon does.
@export var housing: Array[NodePath] = []

## The render layer a housing is on, and the only one: a light throws a shadow
## of whatever shares a layer with its caster mask, so a housing that also
## stayed on layer 1 would still shade its own flame. Cameras and lights see
## every layer, so the housing is drawn and lit as before.
const HOUSING_LAYER := 11

## Whether the flame may wander: `beeld/beeld.gd` allows it to the nearest few,
## because every one that does draws its shadows anew each frame.
var may_sway := true

var _energy := 1.0
var _place := Vector3.ZERO
var _phase := 0.0


func _ready() -> void:
	set_process(DisplayServer.get_name() != "headless")
	_energy = light_energy
	_place = position
	# Every flame its own rhythm, the same one each time the level loads.
	_phase = float(hash(str(get_path())) % 4096) * 0.173
	shadow_caster_mask &= ~(1 << (HOUSING_LAYER - 1))
	for path in housing:
		var held := get_node_or_null(path)
		if held == null:
			continue
		for part in held.find_children("*", "GeometryInstance3D", true, false) + [held]:
			if part is GeometryInstance3D:
				(part as GeometryInstance3D).layers = 1 << (HOUSING_LAYER - 1)


func _process(_delta: float) -> void:
	var t := Clock.now() * speed + _phase
	var flame := sin(t) * 0.5 + sin(t * 2.31 + 1.7) * 0.3 + sin(t * 5.13 + 0.3) * 0.2
	light_energy = _energy * (1.0 - flicker * (0.5 + 0.5 * flame))
	if sway <= 0.0:
		return
	var camera := get_viewport().get_camera_3d()
	if not may_sway or camera == null or camera.global_position.distance_squared_to(global_position) > sway_within * sway_within:
		if position != _place:
			position = _place
		return
	position = _place + Vector3(sin(t * 0.71), sin(t * 0.93 + 2.0), sin(t * 0.63 + 4.0)) * sway
