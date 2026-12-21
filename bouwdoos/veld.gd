@tool
class_name Veld
extends StaticBody3D
## The ground of a level: one big field of grass. It wears to bare earth beside
## every `Pad` and sinks along every `Sloot` in the same level, so drawing a
## road or a stream is all it takes; the field follows when they change.
## Its origin is the middle of the field, at ground height (y = 0).
##
## Grass, earth and mud are painted by a shader, in the 16 pixels per metre
## of the models.
##
## A `boggy` field is in group "drassig": a kolver that stands on it sinks in,
## except where a piece in group "vaste_grond" (a `Plein`, a firm `Straat`)
## covers it.
##
## A boggy field also lays a low mist over the bog, so a player sees where
## walking is slow: GPU particles born only on bog, faded by a mask of the bog
## at the firm ground and over open water (a `Water` sheet above the ground).
## The mist is built with the field and follows when a road, a stream or a
## firm piece moves in the editor. A headless host builds none. Its look is
## the Mist group.

const PAD_GROUP := &"pad"
const SLOOT_GROUP := &"sloot"
const BOG_GROUP := &"drassig"
const FIRM_GROUP := &"vaste_grond"
const WATER_GROUP := &"water"
const SHADER := preload("res://bouwdoos/veld.gdshader")
const MIST_SHADER := preload("res://bouwdoos/veennevel.gdshader")
## Metres between the points of the bog mask the mist is built from.
const MIST_PITCH := 1.0
## Seconds one puff lives: it swells in, drifts and fades out.
const MIST_LIFETIME := 16.0

## Width (x) and depth (z) of the field, in whole metres.
@export var size := Vector2i(140, 120):
	set(value):
		size = Vector2i(maxi(value.x, 2), maxi(value.y, 2))
		_queue_rebuild()
## Distance between the points of the ground's mesh. Smaller is smoother
## banks and more triangles. Collision is always one metre.
@export_range(0.25, 2.0, 0.25) var cell := 0.5:
	set(value):
		cell = value
		_queue_rebuild()
## Metres of trodden earth beside a road, on each side.
@export_range(0.0, 8.0, 0.1) var wear_width := 2.2:
	set(value):
		wear_width = value
		_queue_rebuild()
## Where a road crosses a stream the ground under the road stays up, like a
## dam with a culvert, so the road stays level.
@export var dam_under_roads := true:
	set(value):
		dam_under_roads = value
		_queue_rebuild()
## A hole in the middle, x by z metres, where no ground is made: for a
## coarse far field around a fine one that lies in the hole.
@export var hole := Vector2.ZERO:
	set(value):
		hole = value
		_queue_rebuild()
## Off: nothing collides with it, as for a far field outside the walls.
@export var solid := true:
	set(value):
		solid = value
		_queue_rebuild()
## On: the field is a bog that holds a kolver fast, outside the firm pieces.
@export var boggy := false:
	set(value):
		boggy = value
		if boggy:
			add_to_group(BOG_GROUP)
		elif is_in_group(BOG_GROUP):
			remove_from_group(BOG_GROUP)
		_queue_mist()
## Rebuilds the field after a road or stream was moved, should it miss it.
@export_tool_button("Opnieuw bouwen") var rebuild_button := _rebuild

@export_group("Mist")
## On: a low mist lies on the bog of a `boggy` field and stops where the
## ground is firm.
@export var mist := true:
	set(value):
		mist = value
		_queue_mist()
## The colour of the mist where the sun lights it.
@export var mist_colour := Color("e4eaee"):
	set(value):
		mist_colour = value
		_apply_mist()
## How thick the mist is: 0 clear, 1 milk.
@export_range(0.0, 1.0, 0.01) var mist_thickness := 0.5:
	set(value):
		mist_thickness = value
		_apply_mist()
## How high the mist reaches above the field, in metres. It is thickest low
## down and thins to nothing at this height. A deck's top is 0.5 m up.
@export_range(0.1, 3.0, 0.05) var mist_height := 0.7:
	set(value):
		mist_height = value
		_queue_mist()
## How wide one puff is, in metres. Its height is half that.
@export_range(0.5, 10.0, 0.1) var mist_puff_size := 6.0:
	set(value):
		mist_puff_size = value
		_queue_mist()
## Metres between puffs, on average. Wider is thinner and cheaper.
@export_range(1.0, 10.0, 0.1) var mist_spacing := 2.2:
	set(value):
		mist_spacing = value
		_queue_mist()
## The most puffs this field shows, however much bog it has: the bound on the
## mist's cost.
@export_range(16, 8000, 1) var mist_max_puffs := 2500:
	set(value):
		mist_max_puffs = value
		_queue_mist()
## Which way the mist drifts and how fast, in metres per second (x, z).
@export var mist_drift := Vector2(0.12, 0.05):
	set(value):
		mist_drift = value
		_apply_mist()
## Metres from the camera within which the mist thins away, so it never
## blinds a player who wades in it.
@export_range(0.0, 20.0, 0.1) var mist_clear_near := 4.0:
	set(value):
		mist_clear_near = value
		_apply_mist()

@export_group("Colours")
@export var grass := Color("6a9a3c"):
	set(value):
		grass = value
		_apply_colours()
@export var grass_shade := Color("3f6e33"):
	set(value):
		grass_shade = value
		_apply_colours()
@export var grass_light := Color("8fb84a"):
	set(value):
		grass_light = value
		_apply_colours()
## Bare, trodden ground beside the roads.
@export var earth := Color("8a6a48"):
	set(value):
		earth = value
		_apply_colours()
## Wet ground on the banks and the bed of the water.
@export var mud := Color("5a4a36"):
	set(value):
		mud = value
		_apply_colours()
## How patchy the grass is: 0 even, 1 very patchy.
@export_range(0.0, 1.0, 0.05) var patchiness := 0.6:
	set(value):
		patchiness = value
		_apply_colours()

var _material: ShaderMaterial
var _pending := false
var _watched: Array[Path3D] = []
var _watched_firm: Array[Node] = []
## The height of every point of the mesh, from the last rebuild, and how many
## points there are along x and z.
var _ground := PackedFloat32Array()
var _grid := Vector2i.ZERO
var _mist: GPUParticles3D
var _mist_material: ShaderMaterial
var _mist_pending := false


func _ready() -> void:
	_rebuild()


func _exit_tree() -> void:
	_unwatch()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(&"bouwsel"):
			remove_child(child)
			child.queue_free()
	_mist = null

	var pads := _level_paths(PAD_GROUP)
	var slooten := _level_paths(SLOOT_GROUP)
	if Engine.is_editor_hint():
		_watch(pads + slooten, _level_nodes(FIRM_GROUP))

	var nx := int(round(size.x / cell)) + 1
	var nz := int(round(size.y / cell)) + 1
	var count := nx * nz
	var lowering := PackedFloat32Array()
	lowering.resize(count)
	var wear := PackedFloat32Array()
	wear.resize(count)
	var wet := PackedFloat32Array()
	wet.resize(count)
	# How far each point is from the nearest road edge (negative: on the road).
	var road := PackedFloat32Array()
	road.resize(count)
	road.fill(INF)
	var to_local := global_transform.affine_inverse()
	var origin := Vector2(-size.x * 0.5, -size.y * 0.5)

	for pad in pads:
		var half := float(pad.get(&"width")) * 0.5
		var near := _nearest(pad, half + wear_width + cell, to_local, origin, nx, nz)
		for index: int in near:
			var edge: float = near[index] - half
			road[index] = minf(road[index], edge)
			if wear_width > 0.0:
				wear[index] = maxf(wear[index], clampf(1.0 - edge / wear_width, 0.0, 1.0))

	for sloot in slooten:
		var reach := float(sloot.get(&"width")) * 0.5 + float(sloot.get(&"bank"))
		var near := _nearest(sloot, reach + 1.5, to_local, origin, nx, nz)
		for index: int in near:
			var d: float = near[index]
			lowering[index] = maxf(lowering[index], sloot.lowering(d))
			wet[index] = maxf(wet[index], clampf(1.0 - (d - reach) / 1.5, 0.0, 1.0))

	var heights := PackedFloat32Array()
	heights.resize(count)
	for index in count:
		var low := lowering[index]
		if dam_under_roads and low > 0.0 and road[index] < 1.5:
			low *= smoothstep(0.5, 1.5, road[index])
		heights[index] = -low

	_build_mesh(nx, nz, origin, heights, wear, wet)
	if solid:
		_build_collision(nx, nz, origin, heights)
	_ground = heights
	_grid = Vector2i(nx, nz)
	_build_mist()


## Where the puffs of the mist are born, in the world: about one point per
## square metre of bog that is bog all round, at the height of a puff's
## middle. Empty unless the field is boggy with `mist` on.
func mist_sources() -> PackedVector3Array:
	var points := PackedVector3Array()
	for point in _mist_sources(_bog_mask()):
		points.append(global_transform * point)
	return points


## The bog seen from above, one texel per `MIST_PITCH`: white where a kolver
## would sink in, black where the ground is firm, under open water or in the
## hole. Null unless the field is boggy with `mist` on.
func _bog_mask() -> Image:
	if not (boggy and mist) or _ground.is_empty() or not is_inside_tree():
		return null
	var step := maxi(int(round(MIST_PITCH / cell)), 1)
	var width := (_grid.x - 1) / step + 1
	var depth := (_grid.y - 1) / step + 1
	var firm := _level_nodes(FIRM_GROUP)
	var waters: Array[Array] = []
	for water in _level_nodes(WATER_GROUP):
		waters.append([water.global_transform.affine_inverse(), Vector2(water.get(&"size")) * 0.5])
	var origin := Vector2(-size.x * 0.5, -size.y * 0.5)
	var in_hole := hole.x > 0.0 and hole.y > 0.0
	var data := PackedByteArray()
	data.resize(width * depth)
	for j in depth:
		for i in width:
			var gx := i * step
			var gz := j * step
			var local := Vector3(origin.x + gx * cell, _ground[gz * _grid.x + gx], origin.y + gz * cell)
			if in_hole and absf(local.x) <= hole.x * 0.5 and absf(local.z) <= hole.y * 0.5:
				continue
			var at := global_transform * local
			if _is_firm(at, firm) or _under_water(at, waters):
				continue
			data[j * width + i] = 255
	return Image.create_from_data(width, depth, false, Image.FORMAT_L8, data)


func _is_firm(point: Vector3, firm: Array[Node]) -> bool:
	for piece in firm:
		if piece.has_method(&"covers") and bool(piece.call(&"covers", point)):
			return true
	return false


## True when a `Water` sheet lies over the point: open water.
func _under_water(point: Vector3, waters: Array[Array]) -> bool:
	for water in waters:
		var local: Vector3 = water[0] * point
		var half: Vector2 = water[1]
		if local.y < 0.0 and absf(local.x) <= half.x and absf(local.z) <= half.y:
			return true
	return false


## The birth points of the puffs in the field's space: a jittered point in
## every texel of the mask that is bog with its four neighbours, so a puff is
## born at least a metre inside the bog.
func _mist_sources(mask: Image) -> PackedVector3Array:
	var points := PackedVector3Array()
	if mask == null:
		return points
	var pitch := maxi(int(round(MIST_PITCH / cell)), 1) * cell
	var origin := Vector2(-size.x * 0.5, -size.y * 0.5)
	var width := mask.get_width()
	var depth := mask.get_height()
	var data := mask.get_data()
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for j in range(1, depth - 1):
		for i in range(1, width - 1):
			var at := j * width + i
			if data[at] == 0 or data[at - 1] == 0 or data[at + 1] == 0 or data[at - width] == 0 or data[at + width] == 0:
				continue
			points.append(Vector3(origin.x + (i + random.randf_range(-0.5, 0.5)) * pitch, mist_height * 0.3,
					origin.y + (j + random.randf_range(-0.5, 0.5)) * pitch))
	return points


func _queue_mist() -> void:
	if not is_inside_tree() or _mist_pending or _pending:
		return
	_mist_pending = true
	_build_mist.call_deferred()


## Builds the mist anew from the bog: one GPUParticles3D, born at the sources,
## at most `mist_max_puffs` puffs, no shadows, no collision.
func _build_mist() -> void:
	_mist_pending = false
	if _mist != null:
		remove_child(_mist)
		_mist.queue_free()
		_mist = null
	if DisplayServer.get_name() == "headless":
		return
	var mask := _bog_mask()
	var sources := _mist_sources(mask)
	if sources.is_empty():
		return
	var pitch := maxi(int(round(MIST_PITCH / cell)), 1) * cell
	var count := sources.size()
	var columns := mini(count, 4096)
	var rows := ceili(float(count) / columns)
	var floats := PackedFloat32Array()
	floats.resize(columns * rows * 3)
	for index in count:
		floats[index * 3] = sources[index].x
		floats[index * 3 + 1] = sources[index].y
		floats[index * 3 + 2] = sources[index].z
	var points := ImageTexture.create_from_image(
			Image.create_from_data(columns, rows, false, Image.FORMAT_RGBF, floats.to_byte_array()))

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	process.emission_point_texture = points
	process.emission_point_count = count
	process.gravity = Vector3.ZERO
	process.flatness = 1.0
	process.spread = 30.0
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.scale_min = 0.75
	process.scale_max = 1.25
	process.lifetime_randomness = 0.3
	var swell := Curve.new()
	swell.add_point(Vector2(0.0, 0.7))
	swell.add_point(Vector2(1.0, 1.15))
	process.scale_curve = CurveTexture.new()
	process.scale_curve.curve = swell
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp

	if _mist_material == null:
		_mist_material = ShaderMaterial.new()
		_mist_material.shader = MIST_SHADER
	var mask_texture := ImageTexture.create_from_image(mask)
	_mist_material.set_shader_parameter(&"bog", mask_texture)
	var origin := Vector2(-size.x * 0.5, -size.y * 0.5)
	var to_mask := Transform3D(
			Basis.from_scale(Vector3(1.0 / (pitch * mask.get_width()), 1.0, 1.0 / (pitch * mask.get_height()))),
			Vector3((0.5 - origin.x / pitch) / mask.get_width(), 0.0, (0.5 - origin.y / pitch) / mask.get_height()))
	_mist_material.set_shader_parameter(&"bog_from_world", Projection(to_mask * global_transform.affine_inverse()))

	_mist = GPUParticles3D.new()
	_mist.name = "Veennevel"
	_mist.amount = clampi(int(count * pitch * pitch / (mist_spacing * mist_spacing)), 1, mist_max_puffs)
	_mist.lifetime = MIST_LIFETIME
	_mist.preprocess = MIST_LIFETIME
	_mist.local_coords = false
	_mist.process_material = process
	_mist.draw_pass_1 = QuadMesh.new()
	_mist.material_override = _mist_material
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var reach := mist_puff_size * 1.5
	_mist.visibility_aabb = AABB(Vector3(origin.x - reach, -2.0, origin.y - reach),
			Vector3(size.x + reach * 2.0, mist_height + 4.0, size.y + reach * 2.0))
	_mist.set_meta(&"bouwsel", true)
	add_child(_mist, false, Node.INTERNAL_MODE_BACK)
	_apply_mist()


## Puts the Mist group's look on the mist that is built.
func _apply_mist() -> void:
	if _mist == null:
		return
	(_mist.draw_pass_1 as QuadMesh).size = Vector2(mist_puff_size, mist_puff_size * 0.5)
	var process := _mist.process_material as ParticleProcessMaterial
	var speed := mist_drift.length()
	process.direction = Vector3(mist_drift.x, 0.0, mist_drift.y).normalized() if speed > 0.0 else Vector3.RIGHT
	process.initial_velocity_min = speed * 0.6
	process.initial_velocity_max = speed * 1.4
	_mist_material.set_shader_parameter(&"colour", mist_colour)
	_mist_material.set_shader_parameter(&"thickness", mist_thickness)
	_mist_material.set_shader_parameter(&"top", mist_height)
	_mist_material.set_shader_parameter(&"drift", mist_drift)
	_mist_material.set_shader_parameter(&"clear_near", Vector2(mist_clear_near * 0.3, mist_clear_near))


## Every grid point within `reach` of the path's middle line, seen from
## above: grid index -> distance.
func _nearest(path: Path3D, reach: float, to_local: Transform3D, origin: Vector2, nx: int, nz: int) -> Dictionary:
	var best := {}
	if path.curve == null or path.curve.point_count < 2:
		return best
	var length := path.curve.get_baked_length()
	var step := cell * 0.5
	var span := int(ceil(reach / cell))
	var space := to_local * path.global_transform
	var distance := 0.0
	while distance <= length:
		var p := space * path.curve.sample_baked(distance, true)
		var cx := int(round((p.x - origin.x) / cell))
		var cz := int(round((p.z - origin.y) / cell))
		for gz in range(maxi(cz - span, 0), mini(cz + span, nz - 1) + 1):
			for gx in range(maxi(cx - span, 0), mini(cx + span, nx - 1) + 1):
				var d := Vector2(origin.x + gx * cell - p.x, origin.y + gz * cell - p.z).length()
				if d > reach:
					continue
				var index := gz * nx + gx
				if d < float(best.get(index, INF)):
					best[index] = d
		distance += step
	return best


func _build_mesh(nx: int, nz: int, origin: Vector2, heights: PackedFloat32Array, wear: PackedFloat32Array, wet: PackedFloat32Array) -> void:
	var count := nx * nz
	var vertices := PackedVector3Array()
	vertices.resize(count)
	var normals := PackedVector3Array()
	normals.resize(count)
	var colors := PackedColorArray()
	colors.resize(count)
	for gz in nz:
		for gx in nx:
			var index := gz * nx + gx
			vertices[index] = Vector3(origin.x + gx * cell, heights[index], origin.y + gz * cell)
			var left := heights[gz * nx + maxi(gx - 1, 0)]
			var right := heights[gz * nx + mini(gx + 1, nx - 1)]
			var back := heights[maxi(gz - 1, 0) * nx + gx]
			var front := heights[mini(gz + 1, nz - 1) * nx + gx]
			normals[index] = Vector3(left - right, 2.0 * cell, back - front).normalized()
			colors[index] = Color(wear[index], wet[index], 0.0, 1.0)
	var indices := PackedInt32Array()
	indices.resize((nx - 1) * (nz - 1) * 6)
	var at := 0
	var hole_x := hole.x * 0.5
	var hole_z := hole.y * 0.5
	for gz in nz - 1:
		for gx in nx - 1:
			if hole_x > 0.0 and hole_z > 0.0:
				var x0 := absf(origin.x + gx * cell)
				var x1 := absf(origin.x + (gx + 1) * cell)
				var z0 := absf(origin.y + gz * cell)
				var z1 := absf(origin.y + (gz + 1) * cell)
				if maxf(x0, x1) <= hole_x and maxf(z0, z1) <= hole_z:
					continue
			var a := gz * nx + gx
			var b := a + 1
			var c := a + nx
			var d := c + 1
			indices[at] = a
			indices[at + 1] = b
			indices[at + 2] = c
			indices[at + 3] = b
			indices[at + 4] = d
			indices[at + 5] = c
			at += 6
	indices.resize(at)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	_apply_colours()
	mesh.surface_set_material(0, _material)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.set_meta(&"bouwsel", true)
	add_child(visual, false, Node.INTERNAL_MODE_BACK)


## A height field with one point per metre, sampled from the mesh's points.
func _build_collision(nx: int, nz: int, origin: Vector2, heights: PackedFloat32Array) -> void:
	var width := size.x + 1
	var depth := size.y + 1
	var data := PackedFloat32Array()
	data.resize(width * depth)
	for z in depth:
		for x in width:
			var gx := clampi(int(round(x / cell)), 0, nx - 1)
			var gz := clampi(int(round(z / cell)), 0, nz - 1)
			data[z * width + x] = heights[gz * nx + gx]
	var shape := HeightMapShape3D.new()
	shape.map_width = width
	shape.map_depth = depth
	shape.map_data = data
	var collider := CollisionShape3D.new()
	collider.shape = shape
	# The height field is centred on its middle point.
	collider.position = Vector3(origin.x + size.x * 0.5, 0.0, origin.y + size.y * 0.5)
	collider.set_meta(&"bouwsel", true)
	add_child(collider, false, Node.INTERNAL_MODE_BACK)


func _apply_colours() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"grass", grass)
	_material.set_shader_parameter(&"grass_shade", grass_shade)
	_material.set_shader_parameter(&"grass_light", grass_light)
	_material.set_shader_parameter(&"earth", earth)
	_material.set_shader_parameter(&"mud", mud)
	_material.set_shader_parameter(&"patchiness", patchiness)


## The paths of one group that belong to the same level as this field.
func _level_paths(group: StringName) -> Array[Path3D]:
	var found: Array[Path3D] = []
	for node in _level_nodes(group):
		if node is Path3D:
			found.append(node)
	return found


## The nodes of one group that belong to the same level as this field.
func _level_nodes(group: StringName) -> Array[Node]:
	var found: Array[Node] = []
	var root: Node = owner if owner != null else get_parent()
	if root == null:
		return found
	for node in get_tree().get_nodes_in_group(group):
		if root == node or root.is_ancestor_of(node):
			found.append(node)
	return found


## In the editor: rebuild when a road or stream is redrawn, and lay the mist
## again when a firm piece moves or changes.
func _watch(paths: Array[Path3D], firm: Array[Node]) -> void:
	_unwatch()
	for path in paths:
		if not path.curve_changed.is_connected(_queue_rebuild):
			path.curve_changed.connect(_queue_rebuild)
		_watched.append(path)
	for piece in firm:
		if piece.has_signal(&"ground_changed") and not piece.is_connected(&"ground_changed", _queue_mist):
			piece.connect(&"ground_changed", _queue_mist)
			_watched_firm.append(piece)


func _unwatch() -> void:
	for path in _watched:
		if is_instance_valid(path) and path.curve_changed.is_connected(_queue_rebuild):
			path.curve_changed.disconnect(_queue_rebuild)
	_watched.clear()
	for piece in _watched_firm:
		if is_instance_valid(piece) and piece.is_connected(&"ground_changed", _queue_mist):
			piece.disconnect(&"ground_changed", _queue_mist)
	_watched_firm.clear()
