extends RefCounted
## Keeps the scene of the lantern (slarp/toverlantaarn/) in sync with the 3D world of a
## viewport: sends everything once, and then every change. The scene tree stays the only
## truth: a level is made of ordinary nodes in the editor, and this shell reads them.
##
## It knows meshes and MultiMeshes, Label3D and Sprite3D, their materials by the shader they
## use (KINDS), GPUParticles3D (`particles.gd`), OmniLight3D, the fog of a bog, the hour
## (`sfeer/uur.gd`) and the camera. The names of a material's parameters and of an hour's
## exports come from the lantern itself (`fields`), so they are declared once.

# The commands, with the numbers of slarp/toverlantaarn/scene.slarp.
const TEXTURE := 1
const MATERIAL := 2
const UPDATE_MATERIAL := 3
const GEOMETRY := 4
const MESH := 5
const INSTANCES := 6
const TRANSFORMS := 7
const TINT := 8
const REMOVE := 9
const LIGHTS := 10
const HOUR := 11
const SKY := 12
const DRAW := 13
const CLEAR := 14
const BOG := 15
const WAKES := 16
const EMITTER := 17
const EMITTER_COMMAND := 18
const FREE_MESH := 19

# The material kinds of slarp/toverlantaarn/shaders/materials.glsl, by shader, and which of
# the shader's parameters are textures: true for colour (sRGB), false for data (linear).
const KINDS := {
	"res://sfeer/model.gdshader": [0, {"albedo_texture": true, "relief_texture": false, "lamp_texture": false}],
	"res://bouwdoos/landschap.gdshader": [1, {}],
	"res://bouwdoos/veld.gdshader": [2, {}],
	"res://bouwdoos/keien.gdshader": [3, {}],
	"res://bouwdoos/water.gdshader": [4, {}],
	"res://bouwdoos/zee.gdshader": [5, {}],
	"res://modules/effecten/vonken/ster.gdshader": [7, {}],
	"res://modules/effecten/vonken/streep.gdshader": [8, {}],
}
const STANDARD := 6
const STAR := 7
const STREAK := 8
const SKY_BLOCK := 10
const HOUR_BLOCK := 11
const BOG_BLOCK := 12
const EMITTER_BLOCK := 13
const BOG_SHADER := "res://bouwdoos/veennevel.gdshader"
## The instance masks (shaders/tracing.glsl), and the flag of an alpha-tested geometry.
const SOLID := 1
const NO_SHADOW := 2
const WATER := 4
const HOUSING := 8
const TRANSPARENT := 16
const ALPHA_TESTED := 1
## The billboard modes.
const BILLBOARD_NONE := 0
const BILLBOARD_FACING := 1
const BILLBOARD_Y := 2
const BILLBOARD_FIXED_SIZE := 3
const Fire = preload("res://sfeer/vuurlicht.gd")
const Hour = preload("res://sfeer/uur.gd")
const Particles = preload("res://sfeer/toverlantaarn/particles.gd")

static var EMPTY := PackedByteArray()
## An instance of the level that does not move is checked for changes once in this many
## frames. All others are checked every frame.
const STATIC_INTERVAL := 45
## Frames for which an instance of the level that did move is checked every frame.
const ACTIVE_FRAMES := 240

var lantern: SlarpLantern

var _fields := {}     # kind -> [[name, float count], ...]
var _textures := {}   # Texture2D, or the RID of one -> number
var _materials := {}     # Material -> MaterialEntry
var _runtime_materials: Array[MaterialEntry] = []	# materials without a file: they may change at run time
var _free_materials: Array[int] = []
var _meshes := {}     # Mesh -> MeshEntry
var _instances := {}     # node -> Instance
var _lights: Array[OmniLight3D] = []
var _hour: Node
var _static: Array[Instance] = []	# the instances of the level
var _next_static := 0
var _active: Array[Instance] = []
var _bogs: Array[MeshInstance3D] = []
var _particles: Particles
var _white := -1
var _frame := 0

class Instance:
	var node: GeometryInstance3D
	var group := -1
	var overlay_group := -1			# the group that draws its material overlay
	var transform: Transform3D
	var mesh: Mesh
	var material_override: Material
	var material_overlay: Material
	var active_frames := 0
	var is_static := false
	var meshes: Array[Mesh] = []	# the meshes and materials that it uses
	var materials: Array[Material] = []
	var text_mesh := -1			# the mesh of a label, which only this instance uses
	var text_materials: Array[int] = []
	var text_hash := 0				# of everything about a label that its mesh depends on
	var billboard := BILLBOARD_NONE

class MaterialEntry:
	var material: Material
	var number := -1
	var users := 0
	var snapshot := []

class MeshEntry:
	var number := -1
	var users := 0
	var stale := false


func _init(of: SlarpLantern) -> void:
	lantern = of
	_particles = Particles.new(self)


## Adds everything under `root` that is there now.
func add_all(root: Node) -> void:
	# The hour first: its owner is the level.
	for node in root.find_children("*", "Node3D", true, false):
		if node is Hour:
			_hour = node
	_add_subtree(root)


func _add_subtree(root: Node) -> void:
	add(root)
	for child in root.get_children(true):
		if child is not SubViewport:
			_add_subtree(child)


func add(node: Node) -> void:
	if node is OmniLight3D:
		_lights.append(node)
	elif node is GPUParticles3D:
		_particles.add(node)
	elif node is MeshInstance3D and _shader_of((node as MeshInstance3D).material_override) == BOG_SHADER:
		_bogs.append(node)
	elif node is MeshInstance3D or node is MultiMeshInstance3D or node is Label3D or node is SpriteBase3D:
		if not _instances.has(node):
			var instance := Instance.new()
			instance.node = node
			instance.is_static = _hour != null and _hour.owner != null and _hour.owner.is_ancestor_of(node) and node is not Label3D
			_instances[node] = instance
			if instance.is_static:
				_static.append(instance)
			_activate(instance, 2)
			node.visibility_changed.connect(_activate.bind(instance, 2))
	elif node is Hour:
		_hour = node


func remove(node: Node) -> void:
	if node is OmniLight3D:
		_lights.erase(node)
	elif node is GPUParticles3D:
		_particles.remove(node)
	elif _instances.has(node):
		var instance: Instance = _instances[node]
		_free_instance(instance)
		node.visibility_changed.disconnect(_activate.bind(instance, 2))
		instance.node = null
		_instances.erase(node)
		if instance.is_static:
			_static.erase(instance)
		_active.erase(instance)
	elif node == _hour:
		_hour = null
	elif node is MeshInstance3D:
		_bogs.erase(node)


## Once a frame, before it is rendered: sends what moved, appeared, disappeared or changed.
func sync() -> void:
	_frame += 1
	_sync_materials()
	for i in range(_active.size() - 1, -1, -1):
		var instance := _active[i]
		var changed := _sync_instance(instance)
		if changed:
			instance.active_frames = ACTIVE_FRAMES
		instance.active_frames -= 1
		# An instance that is not of the level is checked for as long as it is visible.
		if instance.active_frames <= 0 and (instance.is_static or not instance.node.is_visible_in_tree()):
			instance.active_frames = 0
			_active.remove_at(i)
	if not _static.is_empty():
		for i in ceili(_static.size() / float(STATIC_INTERVAL)):
			_next_static = (_next_static + 1) % _static.size()
			var instance := _static[_next_static]
			if instance.active_frames <= 0 and _sync_instance(instance):
				_activate(instance, ACTIVE_FRAMES)
	_particles.sync()
	_sync_bogs()
	_sync_lights()
	_sync_hour()


## The camera in the layout that DRAW takes: see `set-camera!` in lantaarn.slarp.
func camera_block(camera: Camera3D, time: float, step: float) -> PackedFloat32Array:
	var at := camera.get_global_transform_interpolated()
	var b := at.basis.orthonormalized()
	return PackedFloat32Array([at.origin.x, at.origin.y, at.origin.z, b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z,
			-b.z.x, -b.z.y, -b.z.z, camera.fov, time, step])


## Spawns a particle at each of these world positions. It mirrors
## `GPUParticles3D.emit_particle`, which leaves nothing behind to read afterwards.
func emit_at(emitter: GPUParticles3D, positions: PackedVector3Array) -> void:
	_particles.emit_at(emitter, positions)


func restart(emitter: GPUParticles3D) -> void:
	_particles.restart(emitter)


func command(what: int, numbers := PackedFloat64Array(), blobs: Array[PackedByteArray] = []) -> int:
	var b := blobs.duplicate()
	assert(b.size() <= 8)
	while b.size() < 8:
		b.append(EMPTY)
	return lantern.command(what, numbers, b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7])


# --- instances ----------------------------------------------------------------

func _activate(instance: Instance, frames: int) -> void:
	if instance.active_frames <= 0 and not _active.has(instance):
		_active.append(instance)
	instance.active_frames = maxi(instance.active_frames, frames)


## Sends the changes of an instance. True when it moved or changed.
func _sync_instance(instance: Instance) -> bool:
	var node := instance.node
	var visible := node.is_visible_in_tree()
	if visible != (instance.group >= 0) or (visible and _is_outdated(instance)):
		_free_instance(instance)
		if visible:
			_create_instance(instance)
		return visible and instance.group >= 0
	if not visible:
		return false
	var transform := node.get_global_transform_interpolated()
	var multimesh_node := node as MultiMeshInstance3D
	if transform == instance.transform and (multimesh_node == null or instance.is_static or multimesh_node.multimesh.visible_instance_count == 0):
		return false
	instance.transform = transform
	var transforms := _transforms_of(instance)
	command(TRANSFORMS, [instance.group, 0], transforms)
	if instance.overlay_group >= 0:
		command(TRANSFORMS, [instance.overlay_group, 0], transforms)
	return true


func _is_outdated(instance: Instance) -> bool:
	var node := instance.node
	if node is Label3D or node is SpriteBase3D:
		return _text_hash(node) != instance.text_hash
	return node.material_override != instance.material_override or node.material_overlay != instance.material_overlay \
			or (node is MeshInstance3D and (node as MeshInstance3D).mesh != instance.mesh) \
			or (instance.mesh != null and _meshes.has(instance.mesh) and (_meshes[instance.mesh] as MeshEntry).stale)


func _free_instance(instance: Instance) -> void:
	for group: int in [instance.group, instance.overlay_group]:
		if group >= 0:
			command(REMOVE, [group])
	instance.group = -1
	instance.overlay_group = -1
	for mesh in instance.meshes:
		var entry: MeshEntry = _meshes[mesh]
		entry.users -= 1
		if entry.users == 0 and (entry.stale or mesh.resource_path == ""):
			if entry.number >= 0:
				command(FREE_MESH, [entry.number])
			if mesh.changed.is_connected(_mesh_changed.bind(mesh)):
				mesh.changed.disconnect(_mesh_changed.bind(mesh))
			_meshes.erase(mesh)
	instance.meshes.clear()
	for material in instance.materials:
		var entry: MaterialEntry = _materials[material]
		entry.users -= 1
		if entry.users == 0 and material != null and material.resource_path == "":
			if entry.number >= 0:
				_free_materials.append(entry.number)
			_runtime_materials.erase(entry)
			_materials.erase(material)
	instance.materials.clear()
	if instance.text_mesh >= 0:
		command(FREE_MESH, [instance.text_mesh])
		instance.text_mesh = -1
	_free_materials.append_array(instance.text_materials)
	instance.text_materials.clear()


func _create_instance(instance: Instance) -> void:
	var node := instance.node
	instance.material_override = node.material_override
	instance.material_overlay = node.material_overlay
	if node is Label3D or node is SpriteBase3D:
		_create_text(instance)
		return
	instance.mesh = _mesh_of(node)
	if instance.mesh == null or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return
	var materials := PackedInt32Array()
	var mask := HOUSING if node.layers == 1 << (Fire.HOUSING_LAYER - 1) else SOLID
	if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		mask = NO_SHADOW
	var transparent_surfaces := 0
	instance.billboard = BILLBOARD_NONE
	for i in instance.mesh.get_surface_count():
		var material: Material = node.material_override
		if material == null and node is MeshInstance3D:
			material = (node as MeshInstance3D).get_surface_override_material(i)
		if material == null:
			material = instance.mesh.surface_get_material(i)
		var number := _use_material(material, instance)
		if number < 0:
			return
		var kind := kind_of(material)
		if kind == 4 or kind == 5:
			mask = WATER
		transparent_surfaces += 1 if is_transparent(material) else 0
		if material is BaseMaterial3D:
			instance.billboard = billboard_of((material as BaseMaterial3D).billboard_mode, (material as BaseMaterial3D).fixed_size)
		materials.append(number)
	if transparent_surfaces == materials.size():
		mask = TRANSPARENT
	var mesh := _use_mesh(instance.mesh, instance)
	if mesh < 0:
		return
	instance.transform = node.get_global_transform_interpolated()
	var transforms := _transforms_of(instance)
	var multimesh_node := node as MultiMeshInstance3D
	var count := multimesh_node.multimesh.instance_count if multimesh_node != null else 1
	if count == 0:
		return
	var blobs: Array[PackedByteArray] = [materials.to_byte_array()]
	blobs.append_array(transforms)
	instance.group = command(INSTANCES, [mesh, count, mask, instance.billboard], blobs)
	var variation: Variant = node.get_instance_shader_parameter(&"variation")
	if variation is float and variation > 0.0:
		command(TINT, [instance.group], [PackedFloat32Array([1, 1, 1, 1, variation]).to_byte_array()])
	if instance.material_overlay != null and is_transparent(instance.material_overlay):
		materials.fill(_use_material(instance.material_overlay, instance))
		blobs[0] = materials.to_byte_array()
		instance.overlay_group = command(INSTANCES, [mesh, count, TRANSPARENT, instance.billboard], blobs)


func _mesh_of(node: GeometryInstance3D) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	var multimesh := (node as MultiMeshInstance3D).multimesh
	return multimesh.mesh if multimesh != null else null


static func billboard_of(mode: int, fixed_size: bool) -> int:
	match mode:
		BaseMaterial3D.BILLBOARD_ENABLED:
			return BILLBOARD_FIXED_SIZE if fixed_size else BILLBOARD_FACING
		BaseMaterial3D.BILLBOARD_FIXED_Y:
			return BILLBOARD_Y
	return BILLBOARD_NONE


## The transform blobs of INSTANCES and TRANSFORMS: a row-major 3x4 matrix for each
## instance, as a MultiMesh stores them, their parent transform, and maybe a colour for
## each.
func _transforms_of(instance: Instance) -> Array[PackedByteArray]:
	if instance.node is not MultiMeshInstance3D:
		return [EMPTY if is_zero_approx(instance.transform.basis.determinant()) else transform_block(instance.transform)]
	var multimesh := (instance.node as MultiMeshInstance3D).multimesh
	var transforms := multimesh.buffer
	var colours := PackedFloat32Array()
	var stride := 12 + (4 if multimesh.use_colors else 0) + (4 if multimesh.use_custom_data else 0)
	var count := multimesh.instance_count if multimesh.visible_instance_count < 0 else multimesh.visible_instance_count
	if stride > 12:
		var packed := PackedFloat32Array()
		for i in count:
			packed.append_array(transforms.slice(i * stride, i * stride + 12))
			if multimesh.use_colors:
				colours.append_array(transforms.slice(i * stride + 12, i * stride + 16))
		transforms = packed
	elif count < multimesh.instance_count:
		transforms = transforms.slice(0, count * 12)
	return [transforms.to_byte_array(), transform_block(instance.transform), colours.to_byte_array()]


static func transform_block(t: Transform3D) -> PackedByteArray:
	var b := t.basis
	var o := t.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z]).to_byte_array()


# --- text ---------------------------------------------------------------------

## A hash of everything about a label that its mesh depends on.
func _text_hash(node: GeometryInstance3D) -> int:
	if node is Label3D:
		var label := node as Label3D
		return hash([label.text, label.modulate, label.outline_modulate, label.font_size, label.pixel_size, label.width, label.no_depth_test, label.offset])
	var sprite := node as SpriteBase3D
	return hash([sprite.modulate, sprite.pixel_size, sprite.no_depth_test, sprite.get("texture"), sprite.get("frame")])


## A label or a sprite builds its mesh inside the engine, so we read it back from there. The
## engine builds it at the end of the frame in which the text changed, so we wait for that.
func _create_text(instance: Instance) -> void:
	var node := instance.node
	var text_hash := _text_hash(node)
	if instance.text_hash != text_hash:
		instance.text_hash = text_hash
		instance.active_frames = maxi(instance.active_frames, 2)
		return
	var base := node.get_base()
	var materials := PackedInt32Array()
	var depth_test := bool(node.get("no_depth_test")) == false
	var outline: Color = (node as Label3D).outline_modulate if node is Label3D else Color.TRANSPARENT
	for i in RenderingServer.mesh_get_surface_count(base):
		var arrays := RenderingServer.mesh_surface_get_arrays(base, i)
		var glyph_texture: Variant = RenderingServer.material_get_param(RenderingServer.mesh_surface_get_material(base, i), "texture_albedo")
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if positions.is_empty() or glyph_texture is not RID:
			continue
		_add_geometry(arrays, null)
		var is_outline: bool = node is Label3D and arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR][0] as Color).is_equal_approx(outline)
		var number := _add_text_material(_texture_of_rid(glyph_texture, node), float(node.get("render_priority")) - (0.5 if is_outline else 0.0), not depth_test)
		materials.append(number)
		instance.text_materials.append(number)
	if materials.is_empty():
		return
	instance.text_mesh = command(MESH)
	instance.transform = node.get_global_transform_interpolated()
	instance.billboard = billboard_of(node.get("billboard"), node.get("fixed_size"))
	instance.group = command(INSTANCES, [instance.text_mesh, 1, TRANSPARENT, instance.billboard], [materials.to_byte_array(), transform_block(instance.transform)])


func _add_text_material(texture: int, priority: float, no_depth_test: bool) -> int:
	var block := block_of(STANDARD, func(name: String) -> Variant:
		match name:
			"albedo_color":
				return Color.WHITE
			"vertex_colour", "unshaded", "two_sided", "smooth_", "srgb_tint":
				return 1.0
			"over_all":
				return 1.0 if no_depth_test else 0.0
			"priority":
				return priority
		return 0.0)
	return _add_material([STANDARD, texture, 0, 0], block)


## A texture that only the engine knows, by its RID. The glyph atlas of a font grows as new
## characters are used, so it is read again when a text has new ones.
var _glyphs_read := {}		# RID -> the characters that it was read with
func _texture_of_rid(rid: RID, node: Node) -> int:
	var known: String = _glyphs_read.get(rid, "")
	var added := ""
	if node is Label3D:
		var label := node as Label3D
		for character in label.text:
			var key := "%s%d/%d " % [character, label.font_size, label.outline_size]
			if not known.contains(key) and not added.contains(key):
				added += key
	if _textures.has(rid) and added == "":
		return _textures[rid]
	_glyphs_read[rid] = known + added
	var image := RenderingServer.texture_2d_get(rid)
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	_textures[rid] = command(TEXTURE, [image.get_width(), image.get_height(), 1], [image.get_data()])
	return _textures[rid]


# --- meshes -------------------------------------------------------------------

func _use_mesh(mesh: Mesh, user: Instance) -> int:
	if not _meshes.has(mesh):
		var entry := MeshEntry.new()
		var geometry_count := 0
		for i in mesh.get_surface_count():
			if _add_geometry(mesh.surface_get_arrays(i), mesh.surface_get_material(i)):
				geometry_count += 1
		if geometry_count > 0 and geometry_count == mesh.get_surface_count():
			entry.number = command(MESH)
		_meshes[mesh] = entry
		if mesh.resource_path == "":
			mesh.changed.connect(_mesh_changed.bind(mesh))
	var used: MeshEntry = _meshes[mesh]
	used.users += 1
	user.meshes.append(mesh)
	return used.number


func _mesh_changed(mesh: Mesh) -> void:
	(_meshes[mesh] as MeshEntry).stale = true


func _add_geometry(arrays: Array, material: Material) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices = PackedInt32Array(range(positions.size() - positions.size() % 3))
	if positions.is_empty() or indices.is_empty():
		return false
	var colours := EMPTY
	if arrays[Mesh.ARRAY_COLOR] != null:
		colours = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).to_byte_array()
	var rects := EMPTY
	if arrays[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array:
		rects = (arrays[Mesh.ARRAY_CUSTOM0] as PackedFloat32Array).to_byte_array()
	var alpha_test := _alpha_test_of(material)
	command(GEOMETRY, alpha_test.slice(0, 3), [positions.to_byte_array(), _bytes(arrays[Mesh.ARRAY_NORMAL]), _bytes(arrays[Mesh.ARRAY_TEX_UV]),
			_bytes(arrays[Mesh.ARRAY_TEX_UV2]), colours, rects, indices.to_byte_array(), alpha_test[3]])
	return true


## The number of a mesh that stays in use, for a user that is not an Instance.
func mesh_number(mesh: Mesh) -> int:
	return _use_mesh(mesh, Instance.new())


func _bytes(block: Variant) -> PackedByteArray:
	return block.to_byte_array() if block != null else EMPTY


# --- materials ----------------------------------------------------------------

func _shader_of(material: Material) -> String:
	var own := material as ShaderMaterial
	return own.shader.resource_path if own != null and own.shader != null else ""


func kind_of(material: Material) -> int:
	if material is ShaderMaterial:
		var known: Array = KINDS.get(_shader_of(material), [-1])
		return known[0]
	return STANDARD if material == null or material is BaseMaterial3D else -1


## Whether it is transparent, so that it is drawn over the opaque scene.
func is_transparent(material: Material) -> bool:
	var standard := material as BaseMaterial3D
	if standard != null:
		return standard.blend_mode != BaseMaterial3D.BLEND_MODE_MIX or standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA \
				or standard.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	var kind := kind_of(material)
	return kind == STAR or kind == STREAK


var _alpha_test_info := {}	# Texture2D -> what `_alpha_test_of` gives for it


## What GEOMETRY needs for alpha testing: ALPHA_TESTED or 0, and of the texture with the
## alpha its width, height and pixels. Cobbles compute their cutouts in the shader, without
## a texture.
func _alpha_test_of(material: Material) -> Array:
	var kind := kind_of(material)
	var texture: Texture2D
	if kind == 3:
		return [ALPHA_TESTED, 0, 0, EMPTY]
	if kind == 0:
		texture = (material as ShaderMaterial).get_shader_parameter(&"albedo_texture") as Texture2D
	elif kind == STANDARD and material != null and (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		texture = (material as BaseMaterial3D).albedo_texture
	if texture == null:
		return [0, 0, 0, EMPTY]
	if not _alpha_test_info.has(texture):
		var image := _image(texture)
		if image.detect_alpha() == Image.ALPHA_NONE:
			_alpha_test_info[texture] = [0, 0, 0, EMPTY]
		else:
			image = image.duplicate() as Image
			image.clear_mipmaps()
			image.convert(Image.FORMAT_RGBA8)
			_alpha_test_info[texture] = [ALPHA_TESTED, image.get_width(), image.get_height(), image.get_data()]
	return _alpha_test_info[texture]


## The number of a material in the lantern, or -1 for one that it does not support.
func _use_material(material: Material, user: Instance) -> int:
	if not _materials.has(material):
		var block := _material_block(material)
		var entry := MaterialEntry.new()
		entry.material = material
		if not block.is_empty():
			entry.number = _add_material(block[0], block[1])
			if material != null and material.resource_path == "":
				entry.snapshot = _snapshot(material, block)
				_runtime_materials.append(entry)
		_materials[material] = entry
	var used: MaterialEntry = _materials[material]
	used.users += 1
	user.materials.append(material)
	return used.number


## The number of a material that stays in use, for a user that is not an Instance.
func material_number(material: Material) -> int:
	return _use_material(material, Instance.new())


func _add_material(ints: Array, block: PackedByteArray) -> int:
	if _free_materials.is_empty():
		return command(MATERIAL, ints, [block])
	return command(UPDATE_MATERIAL, [_free_materials.pop_back()] + ints, [block])


## What to compare to see whether a material changed. Of a StandardMaterial3D that is just
## what the game changes at run time, because it is read every frame.
func _snapshot(material: Material, block: Array) -> Array:
	var standard := material as BaseMaterial3D
	return [standard.albedo_color, standard.emission, standard.emission_energy_multiplier] if standard != null else block


func _sync_materials() -> void:
	if _runtime_materials.is_empty():
		return
	var index := _frame % _runtime_materials.size()
	for i in _runtime_materials.size():
		var entry := _runtime_materials[i]
		var standard := entry.material as BaseMaterial3D
		if standard == null and i != index:
			continue
		var snapshot := _snapshot(standard, []) if standard != null else _material_block(entry.material)
		if snapshot != entry.snapshot:
			entry.snapshot = snapshot
			var block := _material_block(entry.material)
			command(UPDATE_MATERIAL, [entry.number] + block[0], [block[1]])


## What MATERIAL takes: [[kind, three textures], the block], or [] when it is not supported.
func _material_block(material: Material) -> Array:
	var kind := kind_of(material)
	if kind < 0:
		return []
	if kind == STANDARD:
		return _standard_block(material as BaseMaterial3D)
	var ints := [kind, 0, 0, 0]
	var shader_material := material as ShaderMaterial
	var texture_params: Dictionary = KINDS[shader_material.shader.resource_path][1]
	var i := 1
	for name: String in texture_params:
		ints[i] = _texture(shader_material.get_shader_parameter(name) as Texture2D, texture_params[name])
		i += 1
	return [ints, _shader_block(kind, shader_material)]


## The block of a material, from the parameters of its shader.
func _shader_block(kind: int, from: ShaderMaterial) -> PackedByteArray:
	return block_of(kind, func(name: String) -> Variant:
		var value: Variant = from.get_shader_parameter(name)
		return value if value != null else RenderingServer.shader_get_parameter_default(from.shader.get_rid(), name))


func _standard_block(material: BaseMaterial3D) -> Array:
	if material == null:
		material = StandardMaterial3D.new()
	var texture := _texture(material.albedo_texture, true) if material.albedo_texture != null else 0
	return [[STANDARD, texture, 0, 0], block_of(STANDARD, func(name: String) -> Variant:
		match name:
			"vertex_colour":
				return material.vertex_color_use_as_albedo
			"srgb_tint":
				return material.vertex_color_is_srgb
			"unshaded":
				return material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			"emission":
				return material.emission if material.emission_enabled else Color.BLACK
			"added":
				return material.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			"priority":
				return material.render_priority
			"over_all":
				return material.no_depth_test
			"two_sided":
				return material.cull_mode == BaseMaterial3D.CULL_DISABLED or material.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED
			"fade_near":
				return material.proximity_fade_distance if material.proximity_fade_enabled else 0.0
			"smooth_":
				return material.texture_filter != BaseMaterial3D.TEXTURE_FILTER_NEAREST \
						and material.texture_filter != BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			"roughness", "metallic", "metallic_specular", "albedo_color", "emission_energy_multiplier", "alpha_scissor_threshold":
				return material.get(name)
		return 0.0)]


## A block, which is all floats: `value_of` gives the value of each field. Colours are
## converted to linear, except the ones named in `srgb`. A field without a value, such as
## the zeevonk of still water, is 0.
func block_of(kind: int, value_of: Callable, srgb: Array[String] = []) -> PackedByteArray:
	var out := PackedFloat32Array()
	for field: Array in _fields_of(kind):
		var value: Variant = value_of.call(field[0])
		var at := out.size()
		if value is Color:
			var c: Color = value if srgb.has(field[0]) else (value as Color).srgb_to_linear()
			out.append_array([c.r, c.g, c.b, c.a])
		elif value is Vector2:
			out.append_array([value.x, value.y])
		elif value is Vector3:
			out.append_array([value.x, value.y, value.z])
		elif value is Vector4:
			out.append_array([value.x, value.y, value.z, value.w])
		elif value is Projection:
			for i in 4:
				out.append_array([value[i].x, value[i].y, value[i].z])
		elif value is Texture2D:
			out.append(_texture(value, false))
		elif value != null:
			out.append(float(value))
		out.resize(at + field[1])
	return out.to_byte_array()


func _fields_of(kind: int) -> Array:
	if not _fields.has(kind):
		var list := []
		for text: String in lantern.fields(kind).trim_prefix("((").trim_suffix("))").split(") ("):
			var words := text.split(" ")
			list.append([words[1], {"float": 1, "vec2": 2, "vec3": 3, "vec4": 4, "mat4x3": 12}[words[0]]])
		_fields[kind] = list
	return _fields[kind]


func _image(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	return image


func _texture(texture: Texture2D, colours: bool) -> int:
	if texture == null:
		if _white < 0:
			_white = command(TEXTURE, [1, 1, 0], [PackedByteArray([255, 255, 255, 255])])
		return _white
	if not _textures.has(texture):
		var image := _image(texture).duplicate() as Image
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGBA8)
		_textures[texture] = command(TEXTURE, [image.get_width(), image.get_height(), 1 if colours else 0], [image.get_data()])
	return _textures[texture]


# --- the fog on a bog ---------------------------------------------------------

## The parameters of a bog are read again now and then: they change only in the editor. The
## wakes in it are sent every frame. (Two bogs share the wakes; each kolver is in one of
## them.)
func _sync_bogs() -> void:
	var wakes := PackedFloat32Array()
	for i in _bogs.size():
		var material := _bogs[i].material_override as ShaderMaterial
		if material == null:
			continue
		if _frame % STATIC_INTERVAL == 1:
			command(BOG, [i], [_shader_block(BOG_BLOCK, material)])
		var places: Variant = material.get_shader_parameter(&"stir_place")
		var strengths: Variant = material.get_shader_parameter(&"stir_strength")
		var count: Variant = material.get_shader_parameter(&"stirs")
		if places == null or strengths == null or count == null:
			continue
		for k in mini(count, places.size()):
			var p: Vector4 = places[k]
			wakes.append_array([p.x, p.y, p.z, p.w, strengths[k]])
	if not _bogs.is_empty():
		command(WAKES, [], [wakes.to_byte_array()])


# --- lights -------------------------------------------------------------------

func _sync_lights() -> void:
	var lights := PackedFloat32Array()
	for light in _lights:
		if not light.is_visible_in_tree() or light.light_energy <= 0.0:
			continue
		var at := light.get_global_transform_interpolated().origin
		var c := light.light_color.srgb_to_linear() * light.light_energy
		lights.append_array([at.x, at.y, at.z, light.omni_range, c.r, c.g, c.b, light.omni_attenuation, maxf(light.light_size, 0.06),
				light.light_specular, light.light_volumetric_fog_energy])
		lights.append(1.0 if _casts_shadow(light) else 0.0)
	command(LIGHTS, [], [lights.to_byte_array()])


## `beeld.gd` turns the shadow of most lights off, because Godot cannot render them all.
func _casts_shadow(light: OmniLight3D) -> bool:
	if light.shadow_enabled:
		return true
	var beeld := light.get_tree().get_first_node_in_group(&"beeld")
	return beeld != null and beeld.throws(light)


func _sync_hour() -> void:
	if _hour == null:
		return
	command(HOUR, [], [block_of(HOUR_BLOCK, func(name: String) -> Variant: return _hour.get(name), ["grade_shadow", "grade_middle", "grade_light"])])
	var sky: ShaderMaterial = _hour.get("sky")
	if sky != null:
		command(SKY, [], [_shader_block(SKY_BLOCK, sky)])
