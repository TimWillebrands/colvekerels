@tool
extends RefCounted
## Dresses a Crocotile model in the look of the game (docs/design.md): every
## surface gets the shared model material (sfeer/model.gdshader), and the
## model's pixel atlas becomes paint. sfeer/model_import.gd does this when
## Godot imports a .glb; a tool that reads a .glb itself calls dress() too.
##
## What it prepares for the shader:
##   - the atlas, each tile enlarged smoothly on its own, so that no tile
##     bleeds into the next and the mipmaps of a tile hold only that tile;
##   - a lamp picture: white where the atlas has the lamp colour;
##   - per vertex in CUSTOM0 the atlas rectangle of its face, and in UV2 how
##     high it stands in the model (0 at the foot, 1 at FOOT metres or the
##     top) and a number per flat facet.
##
## After changing this file run tools/herimporteer_modellen.sh: Godot does not
## import a model again because its import script changed.

const SHADER := preload("res://sfeer/model.gdshader")
const Palet = preload("res://sfeer/palet.gd")

## Atlas pixels per tile; CLAUDE.md fixes tile_size at 16.
const TILE := 16
## Each atlas pixel becomes this many across.
const SCALE := 4
## A texel this close (per channel, 0..1) to the lamp colour is a lamp.
const LAMP := Palet.BARNSTEEN
const LAMP_TOLERANCE := 0.04
## Metres over which the shade at a model's foot fades.
const FOOT := 1.5


## Gives every mesh under `scene` the model material and the data it reads.
static func dress(scene: Node) -> void:
	var bounds := _bounds(scene, scene, Transform3D.IDENTITY)
	var materials := {}  # imported material -> ShaderMaterial
	var done := {}  # ArrayMesh -> true
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var mesh := instance.mesh as ArrayMesh
		if mesh == null or done.has(mesh):
			continue
		done[mesh] = true
		_dress_mesh(mesh, _to_root(instance, scene), bounds, materials)


static func _dress_mesh(mesh: ArrayMesh, to_root: Transform3D, bounds: AABB, materials: Dictionary) -> void:
	var surfaces: Array[Dictionary] = []
	var rebuild := mesh.get_blend_shape_count() == 0
	for surface in mesh.get_surface_count():
		var material: Material = mesh.surface_get_material(surface)
		var source := material as BaseMaterial3D
		if source != null:
			if not materials.has(source):
				materials[source] = _material(source)
			material = materials[source]
		surfaces.append({
			"arrays": mesh.surface_get_arrays(surface),
			"primitive": mesh.surface_get_primitive_type(surface),
			"name": mesh.surface_get_name(surface),
			"material": material,
		})
		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			rebuild = false
	if not rebuild:
		# A mesh this cannot take apart keeps its vertices; the shader then
		# finds the tile of a fragment by itself.
		for surface in surfaces.size():
			mesh.surface_set_material(surface, surfaces[surface]["material"])
		return
	mesh.clear_surfaces()
	mesh.shadow_mesh = null
	for surface in surfaces.size():
		var entry := surfaces[surface]
		var tiles := _tiles(entry["material"])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _per_face(entry["arrays"], to_root, bounds, tiles),
				[], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		mesh.surface_set_name(surface, entry["name"])
		mesh.surface_set_material(surface, entry["material"])


## The arrays of a surface with no vertex shared between triangles, and the
## data of each face on its three vertices.
static func _per_face(arrays: Array, to_root: Transform3D, bounds: AABB, tiles: Vector2) -> Array:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array
	if arrays[Mesh.ARRAY_INDEX] != null:
		index = arrays[Mesh.ARRAY_INDEX]
	else:
		index = PackedInt32Array(range(positions.size()))
	var made: Array = []
	made.resize(Mesh.ARRAY_MAX)
	for kind in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		if arrays[kind] != null:
			made[kind] = _spread(arrays[kind], index, positions.size())

	var count := index.size()
	var uvs: PackedVector2Array = made[Mesh.ARRAY_TEX_UV] if made[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var spread: PackedVector3Array = made[Mesh.ARRAY_VERTEX]
	var rects := PackedFloat32Array()
	rects.resize(count * 4)
	var extra := PackedVector2Array()
	extra.resize(count)
	var foot := maxf(minf(bounds.size.y, FOOT), 0.01)
	for first in range(0, count - 2, 3):
		var low := Vector2.ZERO
		var high := Vector2.ZERO
		if uvs.size() == count:
			low = uvs[first].min(uvs[first + 1]).min(uvs[first + 2])
			high = uvs[first].max(uvs[first + 1]).max(uvs[first + 2])
			# The whole tiles the face lies in.
			low = (low * tiles + Vector2(0.01, 0.01)).floor() / tiles
			high = (high * tiles - Vector2(0.01, 0.01)).ceil() / tiles
		var a := to_root * spread[first]
		var b := to_root * spread[first + 1]
		var c := to_root * spread[first + 2]
		var normal := (b - a).cross(c - a).normalized()
		var facet := _facet(normal, normal.dot(a))
		for corner in 3:
			var at := first + corner
			rects[at * 4] = low.x
			rects[at * 4 + 1] = low.y
			rects[at * 4 + 2] = high.x
			rects[at * 4 + 3] = high.y
			var height := ((to_root * spread[at]).y - bounds.position.y) / foot
			extra[at] = Vector2(clampf(height, 0.0, 1.0), facet)
	made[Mesh.ARRAY_CUSTOM0] = rects
	made[Mesh.ARRAY_TEX_UV2] = extra
	return made


## `values` (one per vertex, or `per` numbers per vertex) in the order of `index`.
static func _spread(values: Variant, index: PackedInt32Array, vertices: int) -> Variant:
	var per: int = values.size() / vertices
	var made: Variant = values.duplicate()
	made.resize(index.size() * per)
	for at in index.size():
		for part in per:
			made[at * per + part] = values[index[at] * per + part]
	return made


## One number, 0 to 1, for all faces in one plane.
static func _facet(normal: Vector3, distance: float) -> float:
	var key := Vector4i(roundi(normal.x * 40.0), roundi(normal.y * 40.0), roundi(normal.z * 40.0), roundi(distance * 16.0))
	return float(hash(key) % 1024) / 1023.0


static func _material(source: BaseMaterial3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = source.resource_name
	material.shader = SHADER
	material.set_shader_parameter("albedo_color", source.albedo_color)
	material.set_shader_parameter("alpha_scissor", source.alpha_scissor_threshold)
	var atlas := source.albedo_texture.get_image() if source.albedo_texture != null else null
	if atlas == null or atlas.is_empty():
		return material
	if atlas.is_compressed():
		atlas.decompress()
	atlas.convert(Image.FORMAT_RGBA8)
	var painted := paint(atlas)
	material.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(painted[0]))
	material.set_shader_parameter("lamp_texture", ImageTexture.create_from_image(painted[1]))
	material.set_shader_parameter("tiles", Vector2(atlas.get_size()) / float(TILE))
	return material


static func _tiles(material: Material) -> Vector2:
	var shaded := material as ShaderMaterial
	var tiles: Variant = shaded.get_shader_parameter("tiles") if shaded != null else null
	return tiles if tiles is Vector2 else Vector2(8.0, 8.0)


## The paint and the lamp picture of an atlas: [paint (RGBA8), lamps (L8)],
## both SCALE times as large, with mipmaps.
static func paint(atlas: Image) -> Array[Image]:
	var width := atlas.get_width()
	var height := atlas.get_height()
	var colour := atlas.get_data()
	var lamp := PackedByteArray()
	lamp.resize(width * height)
	var lamp_rgb := [roundi(LAMP.r * 255.0), roundi(LAMP.g * 255.0), roundi(LAMP.b * 255.0)]
	var near := roundi(LAMP_TOLERANCE * 255.0)
	for tile_y in range(0, height, TILE):
		for tile_x in range(0, width, TILE):
			# Under a cut-out the atlas holds any colour. Give those texels the
			# tile's own mean, so that smoothing brings no dark rim.
			var sum := Vector3.ZERO
			var solid := 0
			var open: PackedInt32Array = []
			for y in range(tile_y, mini(tile_y + TILE, height)):
				for x in range(tile_x, mini(tile_x + TILE, width)):
					var at := (y * width + x) * 4
					if colour[at + 3] < 128:
						open.append(at)
						continue
					solid += 1
					sum += Vector3(colour[at], colour[at + 1], colour[at + 2])
					if absi(colour[at] - lamp_rgb[0]) <= near and absi(colour[at + 1] - lamp_rgb[1]) <= near \
							and absi(colour[at + 2] - lamp_rgb[2]) <= near:
						lamp[y * width + x] = 255
			if solid > 0:
				var mean := sum / float(solid)
				for at in open:
					colour[at] = roundi(mean.x)
					colour[at + 1] = roundi(mean.y)
					colour[at + 2] = roundi(mean.z)
	return [
		_enlarged(Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, colour)),
		_enlarged(Image.create_from_data(width, height, false, Image.FORMAT_L8, lamp)),
	]


## `image` SCALE times as large, each tile smoothed on its own. The mipmaps
## of a colour picture are mixed as light (linear), so a tile of dark and
## light texels keeps the brightness the eye saw in it.
static func _enlarged(image: Image) -> Image:
	var large := Image.create(image.get_width() * SCALE, image.get_height() * SCALE, false, image.get_format())
	var size := Vector2i.ONE * TILE
	for tile_y in range(0, image.get_height(), TILE):
		for tile_x in range(0, image.get_width(), TILE):
			var tile := image.get_region(Rect2i(Vector2i(tile_x, tile_y), size))
			tile.resize(TILE * SCALE, TILE * SCALE, Image.INTERPOLATE_CUBIC)
			large.blit_rect(tile, Rect2i(Vector2i.ZERO, size * SCALE), Vector2i(tile_x, tile_y) * SCALE)
	if image.get_format() != Image.FORMAT_RGBA8:
		large.generate_mipmaps()
		return large
	# Image.resize falls back to nearest on half floats, so only this step is
	# done in them.
	large.convert(Image.FORMAT_RGBAH)
	large.srgb_to_linear()
	large.generate_mipmaps()
	large.linear_to_srgb()
	large.convert(Image.FORMAT_RGBA8)
	return large


static func _to_root(node: Node3D, root: Node) -> Transform3D:
	var space := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != root:
		if at is Node3D:
			space = (at as Node3D).transform * space
		at = at.get_parent()
	return space


## The box around every mesh under `root`, in the space of `root`.
static func _bounds(node: Node, root: Node, parent_space: Transform3D) -> AABB:
	var space := parent_space
	if node is Node3D and node != root:
		space = parent_space * (node as Node3D).transform
	var found := AABB()
	var any := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		found = space * (node as MeshInstance3D).mesh.get_aabb()
		any = true
	for child in node.get_children():
		var inner := _bounds(child, root, space)
		if inner.size != Vector3.ZERO:
			found = inner if not any else found.merge(inner)
			any = true
	return found
