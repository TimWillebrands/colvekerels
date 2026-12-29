extends RefCounted
## The emitters of the nabootsing: tells the lantern what each GPUParticles3D throws,
## where it stands and when it begins. The lantern moves the particles itself
## (slarp/toverlantaarn/vonken.slarp); what the graphics card does with them for Godot
## cannot be read.
##
## It knows a ParticleProcessMaterial as far as the game uses it, and the first draw
## pass. A new use may need a word in vonken.slarp and in the block Vonk.

const STOP := 0
const BEGIN := 1
const STAND := 2
const LAY := 3
const END := 4
## Samples in the curves of colour and size: STEPS in vonken.slarp.
const STEPS := 32
const BY_ITSELF := 0
const FACING := 1
const ALONG := 2

var _mirror: RefCounted
var _all := {}		# GPUParticles3D -> Emitter

class Emitter:
	var number := -1
	var emits := false
	var stood := Transform3D(Basis.IDENTITY, Vector3.INF)
	var fails := false


func _init(mirror: RefCounted) -> void:
	_mirror = mirror


func take(node: GPUParticles3D) -> void:
	if not _all.has(node):
		_all[node] = Emitter.new()


func lose(node: GPUParticles3D) -> void:
	if _all.has(node):
		_tell(_all[node], END)
		_all.erase(node)


func tell() -> void:
	for node: GPUParticles3D in _all:
		var emitter: Emitter = _all[node]
		# A burst that is all at once stops emitting within the frame it began in, so for
		# those there is `burst`. They go on for as long as they show.
		var emits := node.is_visible_in_tree() and (node.emitting or (node.one_shot and emitter.emits))
		if emits and emitter.number < 0 and not emitter.fails:
			_make(node, emitter)
		if emitter.number < 0:
			continue
		if emits or emitter.emits:
			_stand(node, emitter)
		if emits != emitter.emits:
			emitter.emits = emits
			_tell(emitter, BEGIN if emits else STOP)


## What `GPUParticles3D.restart` does: it begins anew.
func burst(node: GPUParticles3D) -> void:
	take(node)
	var emitter: Emitter = _all[node]
	if emitter.number < 0 and not emitter.fails:
		_make(node, emitter)
	_stand(node, emitter)
	emitter.emits = true
	_tell(emitter, BEGIN)


func lay(node: GPUParticles3D, places: PackedVector3Array) -> void:
	take(node)
	var emitter: Emitter = _all[node]
	if emitter.number < 0 and not emitter.fails:
		_make(node, emitter)
	_stand(node, emitter)
	_tell(emitter, LAY, [places.to_byte_array()])


func _tell(emitter: Emitter, what: int, blocks: Array[PackedByteArray] = []) -> void:
	if emitter.number >= 0:
		_mirror.ask(_mirror.SPARK, PackedFloat64Array([emitter.number, what]), blocks)


func _stand(node: GPUParticles3D, emitter: Emitter) -> void:
	var stands := node.get_global_transform_interpolated()
	if stands != emitter.stood:
		emitter.stood = stands
		var row: PackedByteArray = _mirror.row_of(stands)
		_tell(emitter, STAND, [row])


func _make(node: GPUParticles3D, emitter: Emitter) -> void:
	emitter.fails = true
	var way := node.process_material as ParticleProcessMaterial
	var mesh := node.draw_pass_1
	if way == null or mesh == null or mesh.get_surface_count() == 0:
		return
	var material := node.material_override if node.material_override != null else mesh.surface_get_material(0)
	var paint: int = _mirror.paint_number(material)
	var shape: int = _mirror.mesh_number(mesh)
	if paint < 0 or shape < 0:
		return
	var facing := BY_ITSELF
	if _mirror.kind_of(material) == _mirror.STREAK:
		facing = ALONG
	elif _mirror.kind_of(material) == _mirror.STAR or (material is BaseMaterial3D and (material as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED):
		facing = FACING
	var paints := PackedInt32Array()
	paints.resize(mesh.get_surface_count())
	paints.fill(paint)
	var colours := PackedFloat32Array()
	var sizes := PackedFloat32Array()
	for i in STEPS:
		var at := i / float(STEPS - 1)
		var c := way.color
		if way.color_ramp is GradientTexture1D:
			c *= (way.color_ramp as GradientTexture1D).gradient.sample(at)
		colours.append_array([c.r, c.g, c.b, c.a])
		sizes.append((way.scale_curve as CurveTexture).curve.sample(at) if way.scale_curve is CurveTexture else 1.0)
	var throws: PackedByteArray = _mirror.block_of(_mirror.OF_SPARKS, func(name: String) -> Variant:
		if name.begins_with("turbulence") and not way.turbulence_enabled:
			return 0.0
		return node.get(name) if name in node else way.get(name))
	var blocks: Array[PackedByteArray] = [paints.to_byte_array(), throws, colours.to_byte_array(), sizes.to_byte_array()]
	var numbers := PackedFloat64Array([shape, node.amount, _mirror.VEIL if _mirror.is_veil(material) else _mirror.SHOWN, facing])
	emitter.number = _mirror.ask(_mirror.SPARKS, numbers, blocks)

