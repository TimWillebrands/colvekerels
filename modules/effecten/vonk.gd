extends Node3D
## Root of one effect scene: a few particle emitters and glow meshes that
## play once and end by themselves. The effects module keeps a few of each
## and plays them again; outside it (or with pooled off) the scene frees
## itself when done.
##
## Children that take part:
##   GPUParticles3D   restarted on play, or particles_delay seconds later; set
##                    them one_shot in the scene.
##   MeshInstance3D   a glow that grows from grow_from to grow_to times its
##                    size, rises by rise metres and fades, over glow_seconds.
##                    Give it a StandardMaterial3D with alpha in
##                    material_override; each instance gets its own copy.
##   OmniLight3D      a flash that lights what is near (docs/design.md,
##                    "Light"): it starts at the energy it has in the scene
##                    and dies over flash_seconds.

## Seconds until the effect is over and its nodes rest.
@export var seconds := 1.0
@export_group("Glow meshes")
@export var glow_seconds := 0.3
@export var grow_from := 0.4
@export var grow_to := 1.4
@export var rise := 0.0
## How the glow goes from grow_from to grow_to: below 1 fast then slow (the
## default, 1/3, is a cubic ease-out), above 1 slow then fast.
@export_exp_easing var glow_easing := 1.0 / 3.0
## Off: a glow keeps its alpha until it ends, for a ring that closes in.
@export var glows_fade := true
@export_group("Flash")
## Seconds a flash (an OmniLight3D child) takes to die.
@export var flash_seconds := 0.3
@export_group("")
## Seconds after play before the particles start, for a burst after a glow.
@export var particles_delay := 0.0
## Play once when the scene enters the tree by itself (for trying it alone).
@export var autoplay := false

## Set by the effects module: hide instead of freeing when done.
var pooled := false
## True from play until the effect is over.
var busy := false

var _left := 0.0
var _burst_left := 0.0
var _particles: Array[GPUParticles3D] = []
var _glows: Array[MeshInstance3D] = []
var _glow_scale: Array[Vector3] = []
var _glow_y: PackedFloat32Array = []
var _glow_alpha: PackedFloat32Array = []
var _flashes: Array[OmniLight3D] = []
var _flash_energy: PackedFloat32Array = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for child in get_children():
		if child is GPUParticles3D:
			var emitter := child as GPUParticles3D
			emitter.emitting = false
			_particles.append(emitter)
		elif child is MeshInstance3D:
			var glow := child as MeshInstance3D
			var material := glow.material_override as StandardMaterial3D
			if material != null:
				glow.material_override = material.duplicate()
				_glow_alpha.append(material.albedo_color.a)
			else:
				_glow_alpha.append(1.0)
			_glows.append(glow)
			_glow_scale.append(glow.scale)
			_glow_y.append(glow.position.y)
			glow.visible = false
		elif child is OmniLight3D:
			var flash := child as OmniLight3D
			_flashes.append(flash)
			_flash_energy.append(flash.light_energy)
			flash.visible = false
	set_process(false)
	if autoplay and not pooled:
		play()


## Start the effect. strength is passed on to nothing yet but kept for
## scenes that want it: the module already scales the node by it.
func play(_strength: float = 1.0) -> void:
	visible = true
	busy = true
	_left = seconds
	_burst_left = particles_delay
	if particles_delay <= 0.0:
		_burst()
	for glow in _glows:
		glow.visible = true
	_animate_glows(0.0)
	_animate_flashes(0.0)
	set_process(true)


## Stop at once and rest, for a match that starts over.
func stop() -> void:
	for emitter in _particles:
		emitter.emitting = false
	_left = 0.0
	_burst_left = 0.0
	_finish()


func _process(delta: float) -> void:
	_left -= delta
	if _burst_left > 0.0:
		_burst_left -= delta
		if _burst_left <= 0.0:
			_burst()
	_animate_glows(seconds - _left)
	_animate_flashes(seconds - _left)
	if _left <= 0.0:
		_finish()


func _animate_glows(elapsed: float) -> void:
	if _glows.is_empty():
		return
	var t := clampf(elapsed / maxf(glow_seconds, 0.01), 0.0, 1.0)
	var grown := lerpf(grow_from, grow_to, ease(t, glow_easing))
	for i in _glows.size():
		var glow := _glows[i]
		glow.visible = t < 1.0
		glow.scale = _glow_scale[i] * grown
		glow.position.y = _glow_y[i] + rise * t
		var material := glow.material_override as StandardMaterial3D
		if material != null:
			material.albedo_color.a = _glow_alpha[i] * ((1.0 - t) * (1.0 - t) if glows_fade else 1.0)


func _animate_flashes(elapsed: float) -> void:
	var left := 1.0 - clampf(elapsed / maxf(flash_seconds, 0.01), 0.0, 1.0)
	for i in _flashes.size():
		_flashes[i].visible = left > 0.0
		_flashes[i].light_energy = _flash_energy[i] * left * left


func _burst() -> void:
	for emitter in _particles:
		emitter.restart()
		get_tree().call_group(&"toverlantaarn", &"restart", emitter)


func _finish() -> void:
	busy = false
	set_process(false)
	visible = false
	for flash in _flashes:
		flash.visible = false
	if not pooled:
		queue_free()
