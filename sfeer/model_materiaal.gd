@tool
extends RefCounted
## Dresses a Crocotile model in the look of the game (docs/design.md): every
## surface gets the shared model material (sfeer/model.gdshader), and the
## model's 16-pixel atlas becomes fine paint with a relief in it.
## sfeer/model_import.gd does this when Godot imports a .glb; a tool that reads
## a .glb itself calls dress() too.
##
## What it prepares for the shader:
##   - the paint: every tile a model uses, SCALE times as fine. Stair-stepped
##     pixel edges become slanted ones, the edge of a cut-out becomes round,
##     edges between tones wander a little as a brush does,
##     and grain, streaks and blotches are painted in, so a flat brown tile
##     becomes weathered wood and no 16-pixel block is left to count;
##   - the relief of that paint: which way each texel leans (so lamps rake
##     over planks, mortar and grain) and how deep it lies (grooves are dark);
##   - a lamp picture: white where the atlas has the lamp colour;
##   - per vertex in CUSTOM0 the atlas rectangle of its face, and in UV2 how
##     high it stands in the model (0 at the foot, 1 at FOOT metres or the
##     top) and a number per flat facet.
##
## The same atlas always gives the same paint: the grain comes from the
## tile's place in the atlas, not from chance.
##
## After changing this file run tools/herimporteer_modellen.slarp: Godot does not
## import a model again because its import script changed.

const SHADER := preload("res://sfeer/model.gdshader")
const Palet = preload("res://sfeer/palet.gd")

## Atlas pixels per tile; CLAUDE.md fixes tile_size at 16.
const TILE := 16
## Each atlas pixel becomes this many texels across: 64 to the metre.
const SCALE := 4
## A texel this close (per channel, 0..1) to the lamp colour is a lamp.
const LAMP := Palet.BARNSTEEN
const LAMP_TOLERANCE := 0.04
## Metres over which the damp at a model's foot fades.
const FOOT := 1.8

## What the wind of the hour bends (sfeer/uur.gd, "Weather"), by the name of the
## model: metres sideways for each metre up when it blows 10 metres per second.
## What is not here stands stiff.
const SWAY := {
	"helm": 0.3, "graspol": 0.22, "riet": 0.26, "bloemen": 0.24,
	"struik": 0.06, "duindoorn": 0.06, "heg": 0.012,
	"boom": 0.018, "den": 0.016, "den_krom": 0.014, "knotwilg": 0.02, "dode_boom": 0.008,
}

## Leaves that glow when the light stands behind them, by the name of the model: the
## share that shines through. Brown paint counts as wood and lets none through.
const THIN := {
	"helm": 0.9, "graspol": 0.9, "riet": 0.8, "bloemen": 0.9,
	"struik": 0.7, "duindoorn": 0.7, "heg": 0.4,
	"boom": 0.7, "den": 0.7, "den_krom": 0.7, "knotwilg": 0.7,
}

## Models whose lamp texels are windows, by name: metres deep of the room behind them.
const ROOM := {
	"boerderij_lang": 2.4, "huis_klein": 2.2, "huis_scheef": 2.4, "huis_trapgevel": 2.6,
	"kerk_stroe": 4.0, "kerk_wiron": 5.0, "koepel": 3.0, "waag": 3.0, "tochtpoort": 2.0,
	"korps_dakkapel": 2.0, "korps_erker": 3.0, "korps_traptoren": 2.0,
	"muurtoren": 2.0, "stadspoort": 2.0, "pakhuis": 3.0,
	"stadshuis_hout": 2.4, "stadshuis_laag": 2.2, "stadshuis_steen": 2.6,
}

## Texels an edge between two tones may wander from where the atlas has it.
const WANDER := 1.3
## How far paint may lie from the atlas tone, as a share of it: slow blotches,
## streaks along the grain, and single texels.
const BLOTCH := 0.11
const STREAK := 0.1
const SPECK := 0.045
## How far a blotch pulls the tone warm or cold.
const WARMTH := 0.035
## How steep the relief is where the paint goes from dark to light.
const STEEPNESS := 2.6
## How much of the relief is grain, beside the painted shapes.
const GRAIN_DEPTH := 0.35


## Gives every mesh under `scene` the model material and the data it reads. `model`
## is its name, for what depends on which one it is.
static func dress(scene: Node, model := "") -> void:
	var bounds := _bounds(scene, scene, Transform3D.IDENTITY)
	var meshes: Array[MeshInstance3D] = []
	var done := {}  # ArrayMesh -> true
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var mesh := instance.mesh as ArrayMesh
		if mesh == null or done.has(mesh):
			continue
		done[mesh] = true
		meshes.append(instance)
	# Only the tiles a model shows are painted: an atlas is mostly empty.
	var used := {}  # imported material -> { Vector2i tile: true }
	for instance in meshes:
		_note_tiles(instance.mesh as ArrayMesh, used)
	var materials := {}  # imported material -> ShaderMaterial
	for source: BaseMaterial3D in used:
		materials[source] = _material(source, used[source])
		if SWAY.has(model):
			materials[source].set_shader_parameter("sway", SWAY[model])
		if THIN.has(model):
			materials[source].set_shader_parameter("thin", THIN[model])
		if ROOM.has(model):
			materials[source].set_shader_parameter("room", ROOM[model])
	for instance in meshes:
		_dress_mesh(instance.mesh as ArrayMesh, _to_root(instance, scene), bounds, materials)


## Marks in `used` the atlas tiles that the faces of `mesh` lie in.
static func _note_tiles(mesh: ArrayMesh, used: Dictionary) -> void:
	for surface in mesh.get_surface_count():
		var source := mesh.surface_get_material(surface) as BaseMaterial3D
		if source == null:
			continue
		if not used.has(source):
			used[source] = {}
		var tiles := _atlas_tiles(source)
		var arrays := mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_TEX_UV] == null or tiles == Vector2.ZERO \
				or mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			used[source][Vector2i(-1, -1)] = true  # all of them
			continue
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var index: PackedInt32Array
		if arrays[Mesh.ARRAY_INDEX] != null:
			index = arrays[Mesh.ARRAY_INDEX]
		else:
			index = PackedInt32Array(range(uvs.size()))
		for first in range(0, index.size() - 2, 3):
			var a := uvs[index[first]]
			var b := uvs[index[first + 1]]
			var c := uvs[index[first + 2]]
			var low := Vector2i((a.min(b).min(c) * tiles + Vector2(0.01, 0.01)).floor())
			var high := Vector2i((a.max(b).max(c) * tiles - Vector2(0.01, 0.01)).ceil())
			for y in range(low.y, maxi(high.y, low.y + 1)):
				for x in range(low.x, maxi(high.x, low.x + 1)):
					used[source][Vector2i(x, y)] = true


static func _atlas_tiles(source: BaseMaterial3D) -> Vector2:
	if source.albedo_texture == null:
		return Vector2.ZERO
	return Vector2(source.albedo_texture.get_size()) / float(TILE)


static func _dress_mesh(mesh: ArrayMesh, to_root: Transform3D, bounds: AABB, materials: Dictionary) -> void:
	var surfaces: Array[Dictionary] = []
	var rebuild := mesh.get_blend_shape_count() == 0
	for surface in mesh.get_surface_count():
		var material: Material = mesh.surface_get_material(surface)
		if materials.has(material):
			material = materials[material]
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


static func _material(source: BaseMaterial3D, used: Dictionary) -> ShaderMaterial:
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
	var painted := paint(atlas, used)
	material.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(painted[0]))
	material.set_shader_parameter("relief_texture", ImageTexture.create_from_image(painted[1]))
	material.set_shader_parameter("lamp_texture", ImageTexture.create_from_image(painted[2]))
	material.set_shader_parameter("tiles", Vector2(atlas.get_size()) / float(TILE))
	return material


static func _tiles(material: Material) -> Vector2:
	var shaded := material as ShaderMaterial
	var tiles: Variant = shaded.get_shader_parameter("tiles") if shaded != null else null
	return tiles if tiles is Vector2 else Vector2(8.0, 8.0)


## The paint, the relief and the lamp picture of an atlas, all SCALE times as
## large and with mipmaps: [paint (RGBA8), relief (RGB8: lean across, lean
## down, depth), lamps (L8)]. `used` names the tiles to paint, as Vector2i
## keys; empty, or with (-1, -1) in it, is all of them.
static func paint(atlas: Image, used: Dictionary = {}) -> Array[Image]:
	var width := atlas.get_width()
	var height := atlas.get_height()
	var source := atlas.get_data()
	var all := used.is_empty() or used.has(Vector2i(-1, -1))
	var wide := width * SCALE
	var high := height * SCALE
	var colour := PackedByteArray()
	colour.resize(wide * high * 4)
	var relief := PackedByteArray()
	relief.resize(wide * high * 3)
	relief.fill(128)
	var lamp := PackedByteArray()
	lamp.resize(wide * high)
	for tile_y in range(0, height, TILE):
		for tile_x in range(0, width, TILE):
			@warning_ignore("integer_division")
			var tile := Vector2i(tile_x / TILE, tile_y / TILE)
			if tile_x + TILE > width or tile_y + TILE > height:
				continue
			if all or used.has(tile):
				_paint_tile(source, width, tile, colour, relief, lamp, wide)
	return [
		_with_mipmaps(Image.create_from_data(wide, high, false, Image.FORMAT_RGBA8, colour)),
		_with_mipmaps(Image.create_from_data(wide, high, false, Image.FORMAT_RGB8, relief)),
		_with_mipmaps(Image.create_from_data(wide, high, false, Image.FORMAT_L8, lamp)),
	]


## Paints one tile of the atlas `source` (RGBA8, `width` pixels wide) into the
## large pictures, which are `wide` texels wide.
static func _paint_tile(source: PackedByteArray, width: int, tile: Vector2i,
		colour: PackedByteArray, relief: PackedByteArray, lamp: PackedByteArray, wide: int) -> void:
	# The tile as one number per pixel, so that pixels of one colour compare
	# equal; -1 is a cut-out. Under a cut-out the atlas holds any colour: such
	# a texel takes the tile's mean, so that mipmaps bring no dark rim.
	var keys := PackedInt32Array()
	keys.resize(TILE * TILE)
	var sum := Vector3.ZERO
	var solid := 0
	var light := PackedFloat32Array()
	light.resize(TILE * TILE)
	for y in TILE:
		for x in TILE:
			var at := ((tile.y * TILE + y) * width + tile.x * TILE + x) * 4
			if source[at + 3] < 128:
				keys[y * TILE + x] = -1
				continue
			keys[y * TILE + x] = source[at] << 16 | source[at + 1] << 8 | source[at + 2]
			sum += Vector3(source[at], source[at + 1], source[at + 2])
			solid += 1
	if solid == 0:
		return
	var mean := sum / float(solid)
	var mean_light := (mean.x * 0.299 + mean.y * 0.587 + mean.z * 0.114) / 255.0
	for at in TILE * TILE:
		var key := keys[at]
		light[at] = mean_light if key < 0 else \
				((key >> 16) * 0.299 + (key >> 8 & 255) * 0.587 + (key & 255) * 0.114) / 255.0
	# Which way the tile's lines run: planks and courses have a grain.
	var across := 0.0
	var down := 0.0
	for y in TILE:
		for x in TILE - 1:
			across += absf(light[y * TILE + x + 1] - light[y * TILE + x])
			down += absf(light[(x + 1) * TILE + y] - light[x * TILE + y])
	var grain := Vector2i(8, 8)  # blotches of the streak field across and down the tile
	if down > across * 1.3:
		grain = Vector2i(3, 28)  # lines run across: long streaks across
	elif across > down * 1.3:
		grain = Vector2i(28, 3)

	var size := TILE
	while size * 2 <= TILE * SCALE:
		keys = _scale2x(keys, size)
		size *= 2
	if size != TILE * SCALE:
		keys = _nearest(keys, size, TILE * SCALE)
		size = TILE * SCALE
	if solid < TILE * TILE:
		keys = _smooth_cut(keys, size)

	var noise := RandomNumberGenerator.new()
	noise.seed = hash(tile) + 77
	var wander_x := _field(noise, 6, 6, size)
	var wander_y := _field(noise, 6, 6, size)
	var blotch := _field(noise, 3, 3, size)
	var warmth := _field(noise, 2, 2, size)
	var streak := _field(noise, grain.x, grain.y, size)
	var fine := _field(noise, size / 2, size / 2, size)

	var lamp_rgb := [roundi(LAMP.r * 255.0), roundi(LAMP.g * 255.0), roundi(LAMP.b * 255.0)]
	var near := roundi(LAMP_TOLERANCE * 255.0)
	var depth := PackedFloat32Array()
	depth.resize(size * size)
	var left := tile.x * TILE * SCALE
	var top := tile.y * TILE * SCALE
	for y in size:
		for x in size:
			var at := y * size + x
			# The edge of a tone wanders; a cut-out and a lamp keep their place.
			var from_x := clampi(x + roundi(wander_x[at] * WANDER), 0, size - 1)
			var from_y := clampi(y + roundi(wander_y[at] * WANDER), 0, size - 1)
			var key := keys[from_y * size + from_x]
			var here := keys[at]
			if here < 0 or key < 0 or _is_lamp(here, lamp_rgb, near) or _is_lamp(key, lamp_rgb, near):
				key = here
			var to := ((top + y) * wide + left + x) * 4
			if key < 0:
				colour[to] = roundi(mean.x)
				colour[to + 1] = roundi(mean.y)
				colour[to + 2] = roundi(mean.z)
				colour[to + 3] = 0
				depth[at] = mean_light
				continue
			var red := float(key >> 16)
			var green := float(key >> 8 & 255)
			var blue := float(key & 255)
			colour[to + 3] = 255
			if _is_lamp(key, lamp_rgb, near):
				colour[to] = key >> 16
				colour[to + 1] = key >> 8 & 255
				colour[to + 2] = key & 255
				lamp[(top + y) * wide + left + x] = 255
				depth[at] = mean_light
				continue
			var speck := noise.randf() * 2.0 - 1.0
			var tone := 1.0 + blotch[at] * BLOTCH + streak[at] * STREAK + (fine[at] * 0.6 + speck * 0.4) * SPECK
			var warm := warmth[at] * WARMTH
			colour[to] = clampi(roundi(red * tone * (1.0 + warm)), 0, 255)
			colour[to + 1] = clampi(roundi(green * tone), 0, 255)
			colour[to + 2] = clampi(roundi(blue * tone * (1.0 - warm)), 0, 255)
			depth[at] = (red * 0.299 + green * 0.587 + blue * 0.114) / 255.0 \
					+ (streak[at] * 0.7 + fine[at] * 0.3) * GRAIN_DEPTH * 0.12

	# The relief: which way a texel leans, and how deep it lies below what is
	# around it.
	var soft := _blurred(depth, size, 1)
	var wide_soft := _blurred(soft, size, 3)
	for y in size:
		for x in size:
			var at := y * size + x
			var lean_x := soft[y * size + maxi(x - 1, 0)] - soft[y * size + mini(x + 1, size - 1)]
			var lean_y := soft[maxi(y - 1, 0) * size + x] - soft[mini(y + 1, size - 1) * size + x]
			var deep := (soft[at] - wide_soft[at]) * 3.0
			var to := ((top + y) * wide + left + x) * 3
			relief[to] = clampi(roundi(127.5 + lean_x * STEEPNESS * 127.5), 0, 255)
			relief[to + 1] = clampi(roundi(127.5 + lean_y * STEEPNESS * 127.5), 0, 255)
			relief[to + 2] = clampi(roundi(127.5 + deep * 127.5), 0, 255)


## Rounds the edge of a cut-out. A leaf or a blade is drawn in 16 pixels to the metre, and
## against the sky even slanted pixel edges read as a saw. The outline follows the mean over
## half an atlas pixel, a little to the wide side, so that a stalk of one pixel stays.
static func _smooth_cut(keys: PackedInt32Array, size: int) -> PackedInt32Array:
	var mask := PackedFloat32Array()
	mask.resize(size * size)
	for at in size * size:
		mask[at] = 0.0 if keys[at] < 0 else 1.0
	var soft := _blurred(_blurred(mask, size, 2), size, 2)
	var made := keys.duplicate()
	for y in size:
		for x in size:
			var at := y * size + x
			if soft[at] < 0.42:
				made[at] = -1
			elif keys[at] < 0:
				made[at] = _nearest_solid(keys, size, x, y)
	return made


static func _nearest_solid(keys: PackedInt32Array, size: int, x: int, y: int) -> int:
	var found := -1
	var best := 1000
	for down in range(maxi(y - 4, 0), mini(y + 5, size)):
		for across in range(maxi(x - 4, 0), mini(x + 5, size)):
			var far := (across - x) * (across - x) + (down - y) * (down - y)
			if far < best and keys[down * size + across] >= 0:
				best = far
				found = keys[down * size + across]
	return found


static func _is_lamp(key: int, lamp_rgb: Array, near: int) -> bool:
	return key >= 0 and absi((key >> 16) - lamp_rgb[0]) <= near \
			and absi((key >> 8 & 255) - lamp_rgb[1]) <= near and absi((key & 255) - lamp_rgb[2]) <= near


## A square picture of `size` pixels, twice as large: a stair of pixels
## becomes a slant, a field of one colour stays that colour (Scale2x). It
## makes no new colour, so a lamp texel stays a lamp texel.
static func _scale2x(keys: PackedInt32Array, size: int) -> PackedInt32Array:
	var large := PackedInt32Array()
	large.resize(size * size * 4)
	for y in size:
		for x in size:
			var here := keys[y * size + x]
			var up := keys[maxi(y - 1, 0) * size + x]
			var right := keys[y * size + mini(x + 1, size - 1)]
			var left := keys[y * size + maxi(x - 1, 0)]
			var down := keys[mini(y + 1, size - 1) * size + x]
			var to := y * 2 * size * 2 + x * 2
			large[to] = up if left == up and left != down and up != right else here
			large[to + 1] = right if up == right and up != left and right != down else here
			large[to + size * 2] = left if down == left and down != right and left != up else here
			large[to + size * 2 + 1] = down if right == down and right != up and down != left else here
	return large


static func _nearest(keys: PackedInt32Array, size: int, to_size: int) -> PackedInt32Array:
	var large := PackedInt32Array()
	large.resize(to_size * to_size)
	for y in to_size:
		for x in to_size:
			@warning_ignore("integer_division")
			large[y * to_size + x] = keys[(y * size / to_size) * size + x * size / to_size]
	return large


## Soft noise over a square of `size` texels, -1 to 1, with `across` blotches
## from left to right and `down` from top to bottom. Its right edge meets its
## left and its bottom its top, so a wall of one tile shows no seam.
static func _field(noise: RandomNumberGenerator, across: int, down: int, size: int) -> PackedFloat32Array:
	across = clampi(across, 1, size)
	down = clampi(down, 1, size)
	var lattice := PackedFloat32Array()
	lattice.resize(across * down)
	for at in across * down:
		lattice[at] = noise.randf() * 2.0 - 1.0
	var field := PackedFloat32Array()
	field.resize(size * size)
	for y in size:
		var v := (y + 0.5) * down / size
		var row := int(v)
		var part_y := v - row
		part_y = part_y * part_y * (3.0 - 2.0 * part_y)
		var row_next := (row + 1) % down
		row %= down
		for x in size:
			var u := (x + 0.5) * across / size
			var column := int(u)
			var part_x := u - column
			part_x = part_x * part_x * (3.0 - 2.0 * part_x)
			var column_next := (column + 1) % across
			column %= across
			field[y * size + x] = lerpf(
					lerpf(lattice[row * across + column], lattice[row * across + column_next], part_x),
					lerpf(lattice[row_next * across + column], lattice[row_next * across + column_next], part_x),
					part_y)
	return field


## `values` (a square of `size`) averaged over `reach` texels to each side.
static func _blurred(values: PackedFloat32Array, size: int, reach: int) -> PackedFloat32Array:
	var rows := PackedFloat32Array()
	rows.resize(size * size)
	var share := 1.0 / float(reach * 2 + 1)
	for y in size:
		for x in size:
			var total := 0.0
			for step in range(-reach, reach + 1):
				total += values[y * size + clampi(x + step, 0, size - 1)]
			rows[y * size + x] = total * share
	var both := PackedFloat32Array()
	both.resize(size * size)
	for y in size:
		for x in size:
			var total := 0.0
			for step in range(-reach, reach + 1):
				total += rows[clampi(y + step, 0, size - 1) * size + x]
			both[y * size + x] = total * share
	return both


## `image` with mipmaps. Those of the paint are mixed as light (linear), so a
## tile of dark and light texels keeps the brightness the eye saw in it.
static func _with_mipmaps(image: Image) -> Image:
	if image.get_format() != Image.FORMAT_RGBA8:
		image.generate_mipmaps()
		return image
	image.convert(Image.FORMAT_RGBAH)
	image.srgb_to_linear()
	image.generate_mipmaps()
	image.linear_to_srgb()
	image.convert(Image.FORMAT_RGBA8)
	return image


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
