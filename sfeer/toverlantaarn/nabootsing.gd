extends RefCounted
## Tells the lantern (slarp/toverlantaarn/) what the 3D world of a viewport holds,
## and keeps telling it what changes. The scene tree stays the only truth: a level
## is made of ordinary nodes in the editor, and this shell reads them.
##
## It knows meshes and MultiMeshes, Label3D and Sprite3D, their materials by the
## shader they use (KINDS), GPUParticles3D (`vonken.gd`), OmniLight3D, the mist of a
## bog, the hour (`sfeer/uur.gd`) and the camera. The names of a material's
## parameters and of an hour's exports come from the lantern itself (`fields`), so
## they are written down once.

# What can be asked; the numbers of slarp/toverlantaarn/toneel.slarp.
const PICTURE := 1
const PAINT := 2
const REPAINT := 3
const PART := 4
const MESH := 5
const THINGS := 6
const PLACE := 7
const LOOK := 8
const DROP := 9
const LAMPS := 10
const HOUR := 11
const SKY := 12
const DRAW := 13
const WIPE := 14
const BOG := 15
const STIRS := 16
const SPARKS := 17
const SPARK := 18
const FORGET := 19

# The kinds of paint of slarp/toverlantaarn/glas/verf.glsl, by shader, and which of
# its parameters are pictures: true for colours, false for numbers.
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
const PLAIN := 6
const STAR := 7
const STREAK := 8
const OF_SKY := 10
const OF_HOUR := 11
const OF_BOG := 12
const OF_SPARKS := 13
const BOG_SHADER := "res://bouwdoos/veennevel.gdshader"
## Which rays meet a thing (glas/wereld.glsl).
const SOLID := 1
const SHOWN := 2
const WATERS := 4
const HOUSING := 8
const VEIL := 16
const HOLES := 1
## How a thing turns to the eye.
const AS_IT_STANDS := 0
const TO_THE_EYE := 1
const UPRIGHT := 2
const AS_LARGE := 3
const Fire = preload("res://sfeer/vuurlicht.gd")
const Hour = preload("res://sfeer/uur.gd")
const Sparks = preload("res://sfeer/toverlantaarn/vonken.gd")

static var NONE := PackedByteArray()
## What belongs to the level and stood still is looked at once in this many frames,
## to see whether it still does. All else is looked at every frame.
const ROUND := 45
## Frames for which something of the level that moved is looked at every frame.
const LIVELY := 240

var lantern: SlarpLantern

var _fields := {}     # kind -> [[name, how many floats], ...]
var _pictures := {}   # Texture2D, or the RID of one -> number
var _paints := {}     # Material -> Paint
var _own_paints: Array[Paint] = []	# of materials that no file holds: they may change
var _idle_paints: Array[int] = []
var _meshes := {}     # Mesh -> Shape
var _things := {}     # node -> Thing
var _lights: Array[OmniLight3D] = []
var _hour: Node
var _still: Array[Thing] = []	# things of the level
var _next := 0
var _lively: Array[Thing] = []
var _bogs: Array[MeshInstance3D] = []
var _sparks: Sparks
var _white := -1
var _frame := 0

class Thing:
	var node: GeometryInstance3D
	var group := -1
	var veil := -1			# the group of its overlay
	var stood: Transform3D
	var mesh: Mesh
	var over: Material
	var overlay: Material
	var awake := 0
	var still := false
	var shapes: Array[Mesh] = []	# what it holds on to
	var paints: Array[Material] = []
	var letters := -1			# the mesh of a label, its own
	var letter_paints: Array[int] = []
	var says := 0				# what a label said, as a hash
	var turn := AS_IT_STANDS

class Paint:
	var material: Material
	var number := -1
	var users := 0
	var now := []

class Shape:
	var number := -1
	var users := 0
	var stale := false


func _init(of: SlarpLantern) -> void:
	lantern = of
	_sparks = Sparks.new(self)


## Everything under `root` that is there now.
func take_all(root: Node) -> void:
	# The hour first: it says what the level is.
	for node in root.find_children("*", "Node3D", true, false):
		if node is Hour:
			_hour = node
	_take_under(root)


func _take_under(root: Node) -> void:
	take(root)
	for child in root.get_children(true):
		if child is not SubViewport:
			_take_under(child)


func take(node: Node) -> void:
	if node is OmniLight3D:
		_lights.append(node)
	elif node is GPUParticles3D:
		_sparks.take(node)
	elif node is MeshInstance3D and _shader_of((node as MeshInstance3D).material_override) == BOG_SHADER:
		_bogs.append(node)
	elif node is MeshInstance3D or node is MultiMeshInstance3D or node is Label3D or node is SpriteBase3D:
		if not _things.has(node):
			var thing := Thing.new()
			thing.node = node
			thing.still = _hour != null and _hour.owner != null and _hour.owner.is_ancestor_of(node) and node is not Label3D
			_things[node] = thing
			if thing.still:
				_still.append(thing)
			_wake(thing, 2)
			node.visibility_changed.connect(_wake.bind(thing, 2))
	elif node is Hour:
		_hour = node


func lose(node: Node) -> void:
	if node is OmniLight3D:
		_lights.erase(node)
	elif node is GPUParticles3D:
		_sparks.lose(node)
	elif _things.has(node):
		var thing: Thing = _things[node]
		_hide(thing)
		node.visibility_changed.disconnect(_wake.bind(thing, 2))
		thing.node = null
		_things.erase(node)
		if thing.still:
			_still.erase(thing)
		_lively.erase(thing)
	elif node == _hour:
		_hour = null
	elif node is MeshInstance3D:
		_bogs.erase(node)


## Once a frame, before it is drawn: what moved, came, went or shines otherwise.
func tell() -> void:
	_frame += 1
	_tell_paints()
	for i in range(_lively.size() - 1, -1, -1):
		var thing := _lively[i]
		var changed := _look_at(thing)
		if changed:
			thing.awake = LIVELY
		thing.awake -= 1
		# What is not of the level is looked at for as long as it shows.
		if thing.awake <= 0 and (thing.still or not thing.node.is_visible_in_tree()):
			thing.awake = 0
			_lively.remove_at(i)
	if not _still.is_empty():
		for i in ceili(_still.size() / float(ROUND)):
			_next = (_next + 1) % _still.size()
			var thing := _still[_next]
			if thing.awake <= 0 and _look_at(thing):
				_wake(thing, LIVELY)
	_sparks.tell()
	_tell_bogs()
	_tell_lights()
	_tell_hour()


## The camera as the lantern wants it: see `aim!` in lantaarn.slarp.
func camera_row(camera: Camera3D, time: float, step: float) -> PackedFloat32Array:
	var at := camera.get_global_transform_interpolated()
	var b := at.basis.orthonormalized()
	return PackedFloat32Array([at.origin.x, at.origin.y, at.origin.z, b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z,
			-b.z.x, -b.z.y, -b.z.z, camera.fov, time, step])


## A particle begins at each of these places in the world: what
## `GPUParticles3D.emit_particle` does, which nothing can be asked about later.
func lay(emitter: GPUParticles3D, places: PackedVector3Array) -> void:
	_sparks.lay(emitter, places)


func burst(emitter: GPUParticles3D) -> void:
	_sparks.burst(emitter)


func ask(what: int, numbers := PackedFloat64Array(), blocks: Array[PackedByteArray] = []) -> int:
	var b := blocks.duplicate()
	assert(b.size() <= 8)
	while b.size() < 8:
		b.append(NONE)
	return lantern.ask(what, numbers, b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7])


# --- things -------------------------------------------------------------------

func _wake(thing: Thing, frames: int) -> void:
	if thing.awake <= 0 and not _lively.has(thing):
		_lively.append(thing)
	thing.awake = maxi(thing.awake, frames)


## True when it moved or changed.
func _look_at(thing: Thing) -> bool:
	var node := thing.node
	var seen := node.is_visible_in_tree()
	if seen != (thing.group >= 0) or (seen and _looks_otherwise(thing)):
		_hide(thing)
		if seen:
			_show(thing)
		return seen and thing.group >= 0
	if not seen:
		return false
	var stands := node.get_global_transform_interpolated()
	var many := node as MultiMeshInstance3D
	if stands == thing.stood and (many == null or thing.still or many.multimesh.visible_instance_count == 0):
		return false
	thing.stood = stands
	var rows := _where(thing)
	ask(PLACE, [thing.group, 0], rows)
	if thing.veil >= 0:
		ask(PLACE, [thing.veil, 0], rows)
	return true


func _looks_otherwise(thing: Thing) -> bool:
	var node := thing.node
	if node is Label3D or node is SpriteBase3D:
		return _said(node) != thing.says
	return node.material_override != thing.over or node.material_overlay != thing.overlay \
			or (node is MeshInstance3D and (node as MeshInstance3D).mesh != thing.mesh) \
			or (thing.mesh != null and _meshes.has(thing.mesh) and (_meshes[thing.mesh] as Shape).stale)


func _hide(thing: Thing) -> void:
	for group: int in [thing.group, thing.veil]:
		if group >= 0:
			ask(DROP, [group])
	thing.group = -1
	thing.veil = -1
	for mesh in thing.shapes:
		var shape: Shape = _meshes[mesh]
		shape.users -= 1
		if shape.users == 0 and (shape.stale or mesh.resource_path == ""):
			if shape.number >= 0:
				ask(FORGET, [shape.number])
			if mesh.changed.is_connected(_mesh_changed.bind(mesh)):
				mesh.changed.disconnect(_mesh_changed.bind(mesh))
			_meshes.erase(mesh)
	thing.shapes.clear()
	for material in thing.paints:
		var paint: Paint = _paints[material]
		paint.users -= 1
		if paint.users == 0 and material != null and material.resource_path == "":
			if paint.number >= 0:
				_idle_paints.append(paint.number)
			_own_paints.erase(paint)
			_paints.erase(material)
	thing.paints.clear()
	if thing.letters >= 0:
		ask(FORGET, [thing.letters])
		thing.letters = -1
	_idle_paints.append_array(thing.letter_paints)
	thing.letter_paints.clear()


func _show(thing: Thing) -> void:
	var node := thing.node
	thing.over = node.material_override
	thing.overlay = node.material_overlay
	if node is Label3D or node is SpriteBase3D:
		_show_letters(thing)
		return
	thing.mesh = _mesh_of(node)
	if thing.mesh == null or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return
	var paints := PackedInt32Array()
	var mask := HOUSING if node.layers == 1 << (Fire.HOUSING_LAYER - 1) else SOLID
	if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		mask = SHOWN
	var veils := 0
	thing.turn = AS_IT_STANDS
	for i in thing.mesh.get_surface_count():
		var material: Material = node.material_override
		if material == null and node is MeshInstance3D:
			material = (node as MeshInstance3D).get_surface_override_material(i)
		if material == null:
			material = thing.mesh.surface_get_material(i)
		var paint := _paint(material, thing)
		if paint < 0:
			return
		var kind := kind_of(material)
		if kind == 4 or kind == 5:
			mask = WATERS
		veils += 1 if is_veil(material) else 0
		if material is BaseMaterial3D:
			thing.turn = turn_of((material as BaseMaterial3D).billboard_mode, (material as BaseMaterial3D).fixed_size)
		paints.append(paint)
	if veils == paints.size():
		mask = VEIL
	var mesh := _mesh(thing.mesh, thing)
	if mesh < 0:
		return
	thing.stood = node.get_global_transform_interpolated()
	var rows := _where(thing)
	var many := node as MultiMeshInstance3D
	var count := many.multimesh.instance_count if many != null else 1
	if count == 0:
		return
	var blocks: Array[PackedByteArray] = [paints.to_byte_array()]
	blocks.append_array(rows)
	thing.group = ask(THINGS, [mesh, count, mask, thing.turn], blocks)
	var variation: Variant = node.get_instance_shader_parameter(&"variation")
	if variation is float and variation > 0.0:
		ask(LOOK, [thing.group], [PackedFloat32Array([1, 1, 1, 1, variation]).to_byte_array()])
	if thing.overlay != null and is_veil(thing.overlay):
		paints.fill(_paint(thing.overlay, thing))
		blocks[0] = paints.to_byte_array()
		thing.veil = ask(THINGS, [mesh, count, VEIL, thing.turn], blocks)


func _mesh_of(node: GeometryInstance3D) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	var many := (node as MultiMeshInstance3D).multimesh
	return many.mesh if many != null else null


static func turn_of(billboard: int, as_large: bool) -> int:
	match billboard:
		BaseMaterial3D.BILLBOARD_ENABLED:
			return AS_LARGE if as_large else TO_THE_EYE
		BaseMaterial3D.BILLBOARD_FIXED_Y:
			return UPRIGHT
	return AS_IT_STANDS


## What THINGS and PLACE take behind the paints: three rows of four for each thing, as
## a MultiMesh keeps them, where those stand together, and maybe a colour for each.
func _where(thing: Thing) -> Array[PackedByteArray]:
	if thing.node is not MultiMeshInstance3D:
		return [NONE if is_zero_approx(thing.stood.basis.determinant()) else row_of(thing.stood)]
	var many := (thing.node as MultiMeshInstance3D).multimesh
	var rows := many.buffer
	var colours := PackedFloat32Array()
	var wide := 12 + (4 if many.use_colors else 0) + (4 if many.use_custom_data else 0)
	var count := many.instance_count if many.visible_instance_count < 0 else many.visible_instance_count
	if wide > 12:
		var plain := PackedFloat32Array()
		for i in count:
			plain.append_array(rows.slice(i * wide, i * wide + 12))
			if many.use_colors:
				colours.append_array(rows.slice(i * wide + 12, i * wide + 16))
		rows = plain
	elif count < many.instance_count:
		rows = rows.slice(0, count * 12)
	return [rows.to_byte_array(), row_of(thing.stood), colours.to_byte_array()]


static func row_of(t: Transform3D) -> PackedByteArray:
	var b := t.basis
	var o := t.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z]).to_byte_array()


# --- letters ------------------------------------------------------------------

## Everything about a label that its mesh depends on.
func _said(node: GeometryInstance3D) -> int:
	if node is Label3D:
		var label := node as Label3D
		return hash([label.text, label.modulate, label.outline_modulate, label.font_size, label.pixel_size, label.width, label.no_depth_test, label.offset])
	var sprite := node as SpriteBase3D
	return hash([sprite.modulate, sprite.pixel_size, sprite.no_depth_test, sprite.get("texture"), sprite.get("frame")])


## A label or a sprite makes its mesh by itself, in the engine: that is asked for it.
## It does so at the end of the frame in which it changed, so that is awaited.
func _show_letters(thing: Thing) -> void:
	var node := thing.node
	var says := _said(node)
	if thing.says != says:
		thing.says = says
		thing.awake = maxi(thing.awake, 2)
		return
	var base := node.get_base()
	var paints := PackedInt32Array()
	var solid := bool(node.get("no_depth_test")) == false
	var outline: Color = (node as Label3D).outline_modulate if node is Label3D else Color.TRANSPARENT
	for i in RenderingServer.mesh_get_surface_count(base):
		var arrays := RenderingServer.mesh_surface_get_arrays(base, i)
		var letters: Variant = RenderingServer.material_get_param(RenderingServer.mesh_surface_get_material(base, i), "texture_albedo")
		var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if places.is_empty() or letters is not RID:
			continue
		_part(arrays, null)
		var behind: bool = node is Label3D and arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR][0] as Color).is_equal_approx(outline)
		var number := _letters_paint(_picture_of(letters, node), float(node.get("render_priority")) - (0.5 if behind else 0.0), not solid)
		paints.append(number)
		thing.letter_paints.append(number)
	if paints.is_empty():
		return
	thing.letters = ask(MESH)
	thing.stood = node.get_global_transform_interpolated()
	thing.turn = turn_of(node.get("billboard"), node.get("fixed_size"))
	thing.group = ask(THINGS, [thing.letters, 1, VEIL, thing.turn], [paints.to_byte_array(), row_of(thing.stood)])


func _letters_paint(picture: int, priority: float, over_all: bool) -> int:
	var row := block_of(PLAIN, func(name: String) -> Variant:
		match name:
			"albedo_color":
				return Color.WHITE
			"vertex_colour", "unshaded", "two_sided", "smooth_", "srgb_tint":
				return 1.0
			"over_all":
				return 1.0 if over_all else 0.0
			"priority":
				return priority
		return 0.0)
	return _new_paint([PLAIN, picture, 0, 0], row)


## A picture that only the engine knows, by its RID. The page of letters of a font
## grows as new ones are used, so it is read again when its text is new.
var _letters_read := {}		# RID -> what was written with it
func _picture_of(rid: RID, node: Node) -> int:
	var known: String = _letters_read.get(rid, "")
	var fresh := ""
	if node is Label3D:
		var label := node as Label3D
		for letter in label.text:
			var key := "%s%d/%d " % [letter, label.font_size, label.outline_size]
			if not known.contains(key) and not fresh.contains(key):
				fresh += key
	if _pictures.has(rid) and fresh == "":
		return _pictures[rid]
	_letters_read[rid] = known + fresh
	var image := RenderingServer.texture_2d_get(rid)
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	_pictures[rid] = ask(PICTURE, [image.get_width(), image.get_height(), 1], [image.get_data()])
	return _pictures[rid]


# --- meshes -------------------------------------------------------------------

func _mesh(mesh: Mesh, user: Thing) -> int:
	if not _meshes.has(mesh):
		var shape := Shape.new()
		var parts := 0
		for i in mesh.get_surface_count():
			if _part(mesh.surface_get_arrays(i), mesh.surface_get_material(i)):
				parts += 1
		if parts > 0 and parts == mesh.get_surface_count():
			shape.number = ask(MESH)
		_meshes[mesh] = shape
		if mesh.resource_path == "":
			mesh.changed.connect(_mesh_changed.bind(mesh))
	var known: Shape = _meshes[mesh]
	known.users += 1
	user.shapes.append(mesh)
	return known.number


func _mesh_changed(mesh: Mesh) -> void:
	(_meshes[mesh] as Shape).stale = true


func _part(arrays: Array, material: Material) -> bool:
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		order = arrays[Mesh.ARRAY_INDEX]
	if order.is_empty():
		order = PackedInt32Array(range(places.size() - places.size() % 3))
	if places.is_empty() or order.is_empty():
		return false
	var tints := NONE
	if arrays[Mesh.ARRAY_COLOR] != null:
		tints = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).to_byte_array()
	var rects := NONE
	if arrays[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array:
		rects = (arrays[Mesh.ARRAY_CUSTOM0] as PackedFloat32Array).to_byte_array()
	var holes := _holes_of(material)
	ask(PART, holes.slice(0, 3), [places.to_byte_array(), _bytes(arrays[Mesh.ARRAY_NORMAL]), _bytes(arrays[Mesh.ARRAY_TEX_UV]),
			_bytes(arrays[Mesh.ARRAY_TEX_UV2]), tints, rects, order.to_byte_array(), holes[3]])
	return true


## A mesh for good, for what is no Thing.
func mesh_number(mesh: Mesh) -> int:
	return _mesh(mesh, Thing.new())


func _bytes(row: Variant) -> PackedByteArray:
	return row.to_byte_array() if row != null else NONE


# --- paints -------------------------------------------------------------------

func _shader_of(material: Material) -> String:
	var own := material as ShaderMaterial
	return own.shader.resource_path if own != null and own.shader != null else ""


func kind_of(material: Material) -> int:
	if material is ShaderMaterial:
		var known: Array = KINDS.get(_shader_of(material), [-1])
		return known[0]
	return PLAIN if material == null or material is BaseMaterial3D else -1


## Whether it lets light through, so that it lies over the picture.
func is_veil(material: Material) -> bool:
	var plain := material as BaseMaterial3D
	if plain != null:
		return plain.blend_mode != BaseMaterial3D.BLEND_MODE_MIX or plain.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA \
				or plain.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	var kind := kind_of(material)
	return kind == STAR or kind == STREAK


var _with_holes := {}	# Texture2D -> what _holes_of says of it


## What PART wants to know of the holes in a paint: HOLES or 0, and of the picture that
## holds them how wide and high it is and its pixels. Cobbles make their holes without.
func _holes_of(material: Material) -> Array:
	var kind := kind_of(material)
	var picture: Texture2D
	if kind == 3:
		return [HOLES, 0, 0, NONE]
	if kind == 0:
		picture = (material as ShaderMaterial).get_shader_parameter(&"albedo_texture") as Texture2D
	elif kind == PLAIN and material != null and (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		picture = (material as BaseMaterial3D).albedo_texture
	if picture == null:
		return [0, 0, 0, NONE]
	if not _with_holes.has(picture):
		var image := _image(picture)
		if image.detect_alpha() == Image.ALPHA_NONE:
			_with_holes[picture] = [0, 0, 0, NONE]
		else:
			image = image.duplicate() as Image
			image.clear_mipmaps()
			image.convert(Image.FORMAT_RGBA8)
			_with_holes[picture] = [HOLES, image.get_width(), image.get_height(), image.get_data()]
	return _with_holes[picture]


## The number of a material in the lantern, or -1 for one that it cannot show.
func _paint(material: Material, user: Thing) -> int:
	if not _paints.has(material):
		var row := _paint_row(material)
		var paint := Paint.new()
		paint.material = material
		if not row.is_empty():
			paint.number = _new_paint(row[0], row[1])
			if material != null and material.resource_path == "":
				paint.now = _glance(material, row)
				_own_paints.append(paint)
		_paints[material] = paint
	var known: Paint = _paints[material]
	known.users += 1
	user.paints.append(material)
	return known.number


## A paint for good, for what is no Thing.
func paint_number(material: Material) -> int:
	return _paint(material, Thing.new())


func _new_paint(numbers: Array, row: PackedByteArray) -> int:
	if _idle_paints.is_empty():
		return ask(PAINT, numbers, [row])
	return ask(REPAINT, [_idle_paints.pop_back()] + numbers, [row])


## What tells whether a material changed. Of a plain one it is what the game changes
## while it runs, for it is asked every frame.
func _glance(material: Material, row: Array) -> Array:
	var plain := material as BaseMaterial3D
	return [plain.albedo_color, plain.emission, plain.emission_energy_multiplier] if plain != null else row


func _tell_paints() -> void:
	if _own_paints.is_empty():
		return
	var turn := _frame % _own_paints.size()
	for i in _own_paints.size():
		var paint := _own_paints[i]
		var plain := paint.material as BaseMaterial3D
		if plain == null and i != turn:
			continue
		var now := _glance(plain, []) if plain != null else _paint_row(paint.material)
		if now != paint.now:
			paint.now = now
			var row := _paint_row(paint.material)
			ask(REPAINT, [paint.number] + row[0], [row[1]])


## What PAINT takes: [[kind, three pictures], the block], or [] for none.
func _paint_row(material: Material) -> Array:
	var kind := kind_of(material)
	if kind < 0:
		return []
	if kind == PLAIN:
		return _plain_row(material as BaseMaterial3D)
	var numbers := [kind, 0, 0, 0]
	var from := material as ShaderMaterial
	var pictures: Dictionary = KINDS[from.shader.resource_path][1]
	var i := 1
	for name: String in pictures:
		numbers[i] = _picture(from.get_shader_parameter(name) as Texture2D, pictures[name])
		i += 1
	return [numbers, _shader_row(kind, from)]


## The block of a kind, from the parameters of a shader.
func _shader_row(kind: int, from: ShaderMaterial) -> PackedByteArray:
	return block_of(kind, func(name: String) -> Variant:
		var value: Variant = from.get_shader_parameter(name)
		return value if value != null else RenderingServer.shader_get_parameter_default(from.shader.get_rid(), name))


func _plain_row(material: BaseMaterial3D) -> Array:
	if material == null:
		material = StandardMaterial3D.new()
	var picture := _picture(material.albedo_texture, true) if material.albedo_texture != null else 0
	return [[PLAIN, picture, 0, 0], block_of(PLAIN, func(name: String) -> Variant:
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


## The block of a kind, all floats: `value_of` says what each field holds. Colours
## become linear light; `raw` names those that stay as they are. What nothing is
## said of, as the zeevonk of still water, is 0.
func block_of(kind: int, value_of: Callable, raw: Array[String] = []) -> PackedByteArray:
	var out := PackedFloat32Array()
	for field: Array in _fields_of(kind):
		var value: Variant = value_of.call(field[0])
		var at := out.size()
		if value is Color:
			var c: Color = value if raw.has(field[0]) else (value as Color).srgb_to_linear()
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
			out.append(_picture(value, false))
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


func _image(picture: Texture2D) -> Image:
	var image := picture.get_image()
	if image.is_compressed():
		image.decompress()
	return image


func _picture(picture: Texture2D, colours: bool) -> int:
	if picture == null:
		if _white < 0:
			_white = ask(PICTURE, [1, 1, 0], [PackedByteArray([255, 255, 255, 255])])
		return _white
	if not _pictures.has(picture):
		var image := _image(picture).duplicate() as Image
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGBA8)
		_pictures[picture] = ask(PICTURE, [image.get_width(), image.get_height(), 1 if colours else 0], [image.get_data()])
	return _pictures[picture]


# --- the mist on a bog --------------------------------------------------------

## Its look is read again now and then: it changes only in an editor. Who wades in it
## is told every frame. (Two bogs share the wakes; each kolver is in one of them.)
func _tell_bogs() -> void:
	var wakes := PackedFloat32Array()
	for i in _bogs.size():
		var from := _bogs[i].material_override as ShaderMaterial
		if from == null:
			continue
		if _frame % ROUND == 1:
			ask(BOG, [i], [_shader_row(OF_BOG, from)])
		var places: Variant = from.get_shader_parameter(&"stir_place")
		var strengths: Variant = from.get_shader_parameter(&"stir_strength")
		var count: Variant = from.get_shader_parameter(&"stirs")
		if places == null or strengths == null or count == null:
			continue
		for k in mini(count, places.size()):
			var p: Vector4 = places[k]
			wakes.append_array([p.x, p.y, p.z, p.w, strengths[k]])
	if not _bogs.is_empty():
		ask(STIRS, [], [wakes.to_byte_array()])


# --- light --------------------------------------------------------------------

func _tell_lights() -> void:
	var rows := PackedFloat32Array()
	for light in _lights:
		if not light.is_visible_in_tree() or light.light_energy <= 0.0:
			continue
		var at := light.get_global_transform_interpolated().origin
		var c := light.light_color.srgb_to_linear() * light.light_energy
		rows.append_array([at.x, at.y, at.z, light.omni_range, c.r, c.g, c.b, light.omni_attenuation, maxf(light.light_size, 0.06),
				light.light_specular, light.light_volumetric_fog_energy])
		rows.append(1.0 if _throws(light) else 0.0)
	ask(LAMPS, [], [rows.to_byte_array()])


## `beeld.gd` takes the shadow from most lights, because Godot cannot draw them all.
func _throws(light: OmniLight3D) -> bool:
	if light.shadow_enabled:
		return true
	var beeld := light.get_tree().get_first_node_in_group(&"beeld")
	return beeld != null and beeld.throws(light)


func _tell_hour() -> void:
	if _hour == null:
		return
	ask(HOUR, [], [block_of(OF_HOUR, func(name: String) -> Variant: return _hour.get(name), ["grade_shadow", "grade_middle", "grade_light"])])
	var sky: ShaderMaterial = _hour.get("sky")
	if sky != null:
		ask(SKY, [], [_shader_row(OF_SKY, sky)])
