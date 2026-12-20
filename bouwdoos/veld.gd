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

const PAD_GROUP := &"pad"
const SLOOT_GROUP := &"sloot"
const BOG_GROUP := &"drassig"
const SHADER := preload("res://bouwdoos/veld.gdshader")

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
## Rebuilds the field after a road or stream was moved, should it miss it.
@export_tool_button("Opnieuw bouwen") var rebuild_button := _rebuild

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

	var pads := _level_paths(PAD_GROUP)
	var slooten := _level_paths(SLOOT_GROUP)
	if Engine.is_editor_hint():
		_watch(pads + slooten)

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
	var root: Node = owner if owner != null else get_parent()
	if root == null:
		return found
	for node in get_tree().get_nodes_in_group(group):
		if node is Path3D and (root == node or root.is_ancestor_of(node)):
			found.append(node)
	return found


## In the editor: rebuild when a road or stream is redrawn.
func _watch(paths: Array[Path3D]) -> void:
	_unwatch()
	for path in paths:
		if not path.curve_changed.is_connected(_queue_rebuild):
			path.curve_changed.connect(_queue_rebuild)
		_watched.append(path)


func _unwatch() -> void:
	for path in _watched:
		if is_instance_valid(path) and path.curve_changed.is_connected(_queue_rebuild):
			path.curve_changed.disconnect(_queue_rebuild)
	_watched.clear()
