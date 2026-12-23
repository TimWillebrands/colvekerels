@tool
class_name Strooisel
extends Node3D
## Strews many copies of one model over a circle: grass tufts, flowers,
## bushes, pebbles. It keeps off roads, water and no-build circles in the same
## level, and the same seed always gives the same strewing. The copies are
## drawn in one go and are not solid.
##
## Move it, set the radius and the count, try seeds until it looks right.

const PAD_GROUP := &"pad"
const SLOOT_GROUP := &"sloot"
const BOUWVERBOD_GROUP := &"bouwverbod"

@export var model: PackedScene:
	set(value):
		model = value
		_queue_rebuild()
@export_range(1, 5000) var count := 40:
	set(value):
		count = value
		_queue_rebuild()
## The circle it strews over, in metres.
@export_range(0.5, 100.0, 0.1) var radius := 8.0:
	set(value):
		radius = value
		_queue_rebuild()
## Squash the circle: 1 round, less is an ellipse along x.
@export_range(0.05, 1.0, 0.01) var roundness := 1.0:
	set(value):
		roundness = value
		_queue_rebuild()
@export var random_seed := 1:
	set(value):
		random_seed = value
		_queue_rebuild()
## Copies thin out toward the rim: 0 even, 1 mostly near the middle.
@export_range(0.0, 1.0, 0.05) var falloff := 0.3:
	set(value):
		falloff = value
		_queue_rebuild()
## How far the paint of one copy may differ from the next
## (sfeer/model.gdshader, `variation`).
@export_range(0.0, 0.3, 0.01) var variation := 0.1:
	set(value):
		variation = value
		_queue_rebuild()
@export_group("Size")
@export_range(0.1, 5.0, 0.05) var scale_min := 0.8:
	set(value):
		scale_min = value
		_queue_rebuild()
@export_range(0.1, 5.0, 0.05) var scale_max := 1.2:
	set(value):
		scale_max = value
		_queue_rebuild()
## Lean a little this way or that, in degrees.
@export_range(0.0, 30.0, 0.5) var tilt := 4.0:
	set(value):
		tilt = value
		_queue_rebuild()
@export_group("Keep off")
## Metres to stay clear of a road's edge. Negative: never mind roads.
@export_range(-1.0, 20.0, 0.1) var road_margin := 0.6:
	set(value):
		road_margin = value
		_queue_rebuild()
## Metres to stay clear of water and its bank. Negative: never mind water.
@export_range(-1.0, 20.0, 0.1) var water_margin := 0.3:
	set(value):
		water_margin = value
		_queue_rebuild()
@export var keep_off_bouwverbod := false:
	set(value):
		keep_off_bouwverbod = value
		_queue_rebuild()
## Strew again, should it miss a change to a road.
@export_tool_button("Opnieuw strooien") var rebuild_button := _rebuild

var _pending := false


func _ready() -> void:
	_rebuild()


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
	if model == null:
		return

	# The model's meshes, each with where it sits inside the model.
	var parts: Array[Array] = []
	var sample := model.instantiate()
	_collect(sample, Transform3D.IDENTITY, parts)
	sample.free()
	if parts.is_empty():
		return

	var spots := _spots()
	for part in parts:
		var mesh: Mesh = part[0]
		var inner: Transform3D = part[1]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = spots.size()
		for index in spots.size():
			many.set_instance_transform(index, spots[index] * inner)
		var drawn := MultiMeshInstance3D.new()
		drawn.multimesh = many
		drawn.set_instance_shader_parameter(&"variation", variation)
		drawn.set_meta(&"bouwsel", true)
		add_child(drawn, false, Node.INTERNAL_MODE_BACK)


## Where the copies go, in this node's space.
func _spots() -> Array[Transform3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var pads := _level_markers(PAD_GROUP) if road_margin >= 0.0 else []
	var slooten := _level_markers(SLOOT_GROUP) if water_margin >= 0.0 else []
	var verboden := _level_markers(BOUWVERBOD_GROUP) if keep_off_bouwverbod else []
	var spots: Array[Transform3D] = []
	var tries := count * 8
	while spots.size() < count and tries > 0:
		tries -= 1
		var angle := rng.randf() * TAU
		var reach := pow(rng.randf(), 0.5 + falloff) * radius
		var local := Vector3(cos(angle) * reach, 0.0, sin(angle) * reach * roundness)
		var world := global_transform * local
		var blocked := false
		for pad in pads:
			if pad.covers(world, road_margin):
				blocked = true
				break
		if not blocked:
			for sloot in slooten:
				if sloot.covers(world, water_margin):
					blocked = true
					break
		if not blocked:
			for verbod in verboden:
				if verbod.contains(world):
					blocked = true
					break
		if blocked:
			continue
		var size := rng.randf_range(scale_min, scale_max)
		var lean := deg_to_rad(tilt)
		var turn := Basis.from_euler(Vector3(rng.randf_range(-lean, lean), rng.randf() * TAU, rng.randf_range(-lean, lean)))
		spots.append(Transform3D(turn.scaled(Vector3.ONE * size), local))
	return spots


func _collect(node: Node, parent_space: Transform3D, parts: Array[Array]) -> void:
	var space := parent_space
	if node is Node3D:
		space = parent_space * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		parts.append([(node as MeshInstance3D).mesh, space])
	for child in node.get_children():
		_collect(child, space, parts)


func _level_markers(group: StringName) -> Array:
	var found: Array = []
	var root: Node = owner if owner != null else get_parent()
	if root == null:
		return found
	for node in get_tree().get_nodes_in_group(group):
		if root.is_ancestor_of(node):
			found.append(node)
	return found
