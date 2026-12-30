extends RefCounted
## The emitters for `scene_sync.gd`: sends the parameters of each GPUParticles3D to the
## lantern, its transform, and when it starts and stops. The lantern simulates the particles
## itself (slarp/toverlantaarn/particles.slarp), because what Godot simulates on the GPU
## cannot be read back.
##
## It supports a ParticleProcessMaterial as far as the game uses it, and the first draw
## pass. To support more, extend particles.slarp and the block EmitterParams.

const STOP := 0
const START := 1
const SET_TRANSFORM := 2
const EMIT_AT := 3
const FREE := 4
## Samples in the colour ramp and the size curve: CURVE-SAMPLES in particles.slarp.
const CURVE_SAMPLES := 32
const FACE_NONE := 0
const FACE_CAMERA := 1
const FACE_VELOCITY := 2

var _sync: RefCounted
var _emitters := {}		# GPUParticles3D -> Emitter

class Emitter:
	var number := -1
	var emitting := false
	var transform := Transform3D(Basis.IDENTITY, Vector3.INF)
	var unsupported := false


func _init(sync: RefCounted) -> void:
	_sync = sync


func add(node: GPUParticles3D) -> void:
	if not _emitters.has(node):
		_emitters[node] = Emitter.new()


func remove(node: GPUParticles3D) -> void:
	if _emitters.has(node):
		_command(_emitters[node], FREE)
		_emitters.erase(node)


func sync() -> void:
	for node: GPUParticles3D in _emitters:
		var emitter: Emitter = _emitters[node]
		# A one-shot emitter with explosiveness 1 stops emitting in the frame that it started in,
		# so for those there is `restart`. They go on for as long as they are visible.
		var emitting := node.is_visible_in_tree() and (node.emitting or (node.one_shot and emitter.emitting))
		if emitting and emitter.number < 0 and not emitter.unsupported:
			_create(node, emitter)
		if emitter.number < 0:
			continue
		if emitting or emitter.emitting:
			_set_transform(node, emitter)
		if emitting != emitter.emitting:
			emitter.emitting = emitting
			_command(emitter, START if emitting else STOP)


## Mirrors `GPUParticles3D.restart`.
func restart(node: GPUParticles3D) -> void:
	add(node)
	var emitter: Emitter = _emitters[node]
	if emitter.number < 0 and not emitter.unsupported:
		_create(node, emitter)
	_set_transform(node, emitter)
	emitter.emitting = true
	_command(emitter, START)


func emit_at(node: GPUParticles3D, positions: PackedVector3Array) -> void:
	add(node)
	var emitter: Emitter = _emitters[node]
	if emitter.number < 0 and not emitter.unsupported:
		_create(node, emitter)
	_set_transform(node, emitter)
	_command(emitter, EMIT_AT, [positions.to_byte_array()])


func _command(emitter: Emitter, what: int, blobs: Array[PackedByteArray] = []) -> void:
	if emitter.number >= 0:
		_sync.command(_sync.EMITTER_COMMAND, PackedFloat64Array([emitter.number, what]), blobs)


func _set_transform(node: GPUParticles3D, emitter: Emitter) -> void:
	var transform := node.get_global_transform_interpolated()
	if transform != emitter.transform:
		emitter.transform = transform
		var block: PackedByteArray = _sync.transform_block(transform)
		_command(emitter, SET_TRANSFORM, [block])


func _create(node: GPUParticles3D, emitter: Emitter) -> void:
	emitter.unsupported = true
	var process_material := node.process_material as ParticleProcessMaterial
	var mesh := node.draw_pass_1
	if process_material == null or mesh == null or mesh.get_surface_count() == 0:
		return
	var material := node.material_override if node.material_override != null else mesh.surface_get_material(0)
	var material_number: int = _sync.material_number(material)
	var mesh_number: int = _sync.mesh_number(mesh)
	if material_number < 0 or mesh_number < 0:
		return
	var facing := FACE_NONE
	if _sync.kind_of(material) == _sync.STREAK:
		facing = FACE_VELOCITY
	elif _sync.kind_of(material) == _sync.STAR or (material is BaseMaterial3D and (material as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED):
		facing = FACE_CAMERA
	var materials := PackedInt32Array()
	materials.resize(mesh.get_surface_count())
	materials.fill(material_number)
	var colours := PackedFloat32Array()
	var sizes := PackedFloat32Array()
	for i in CURVE_SAMPLES:
		var at := i / float(CURVE_SAMPLES - 1)
		var c := process_material.color
		if process_material.color_ramp is GradientTexture1D:
			c *= (process_material.color_ramp as GradientTexture1D).gradient.sample(at)
		colours.append_array([c.r, c.g, c.b, c.a])
		sizes.append((process_material.scale_curve as CurveTexture).curve.sample(at) if process_material.scale_curve is CurveTexture else 1.0)
	var params: PackedByteArray = _sync.block_of(_sync.EMITTER_BLOCK, func(name: String) -> Variant:
		if name.begins_with("turbulence") and not process_material.turbulence_enabled:
			return 0.0
		return node.get(name) if name in node else process_material.get(name))
	var blobs: Array[PackedByteArray] = [materials.to_byte_array(), params, colours.to_byte_array(), sizes.to_byte_array()]
	var ints := PackedFloat64Array([mesh_number, node.amount, _sync.TRANSPARENT if _sync.is_transparent(material) else _sync.NO_SHADOW, facing])
	emitter.number = _sync.command(_sync.EMITTER, ints, blobs)

