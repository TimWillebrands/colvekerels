extends RefCounted
## What lies under the pointer: which things a ray goes through, nearest first. What you
## see counts, to the triangle, solid or not. What has nothing to see, or has a meaning
## that you do not see, has a small sign, and that goes before all the rest.
##
##   chooser.look_again()                  after a change: which signs there are
##   chooser.signs(eye, chosen)            the ones that show now
##   chooser.under(eye, at) -> [ids]       `at` in pixels of the window
##   chooser.within(eye, box) -> [ids]     what stands in a box in the window

const Volger = preload("res://modules/werkplaats/wereld_volger.gd")
const Maten = preload("res://modules/werkplaats/wereld_maten.gd")
const Oog = preload("res://modules/werkplaats/wereld_oog.gd")

## Signs further away than this are not shown and not met, and neither does a box take
## what stands there.
const FAR := 160.0
## Pixels: from the middle of a sign to its edge, and what a hand may be beside it.
const SIGN := 10.0
const SLACK := 4.0
## Kinds that are only a folder or a look: the tree has them.
const NO_SIGN: PackedStringArray = ["place", "map", "knoop", "prefab", "vorm", "op_grond", "samen", "doorzicht"]
const HOUR := "uur"
## Metres that the ground may go up and down.
const DEEP := 100.0
## Words in the world can be read as they are.
const WORDS: PackedStringArray = ["bordje", "opschrift"]
const GATES: PackedStringArray = ["geestenbron", "nestplek", "slaper"]
const STARTS: PackedStringArray = ["startplek"]
## A box never takes these: they are what the rest stands on.
const GROUND: PackedStringArray = ["veld", "water", "zee"]

enum Look { PLACE, HILL, LINE, LIGHT, SOLID, GATE, START, ZONE }

## id -> [place in the world, Look]
var marks: Dictionary[int, Array] = {}

var _follower: Volger
var _sizes: Maten


func _init(follower: Volger, sizes: Maten) -> void:
	_follower = follower
	_sizes = sizes


func look_again() -> void:
	marks.clear()
	for id in _follower.ids():
		var kind := str(_follower.builder.thing_of(id)["kind"])
		var node := _follower.builder.node_of(id) as Node3D
		if node == null or NO_SIGN.has(kind) or _group(kind) == HOUR:
			continue
		if has_sign(kind, node):
			marks[id] = [_sizes.heart(id), look_of(kind, node)]


func has_sign(kind: String, node: Node) -> bool:
	return _group(kind) == "merk" and not WORDS.has(kind) or _is_bare(node, true)


## Which sign a thing of this kind has.
func look_of(kind: String, node: Node) -> Look:
	if GATES.has(kind):
		return Look.GATE
	if STARTS.has(kind):
		return Look.START
	if node is Light3D:
		return Look.LIGHT
	if kind == "lichaam":
		return Look.SOLID
	if node is Landvorm and _follower.builder.kinds.of(kind)["params"].has("radius"):
		return Look.HILL
	if node is Path3D:
		return Look.LINE
	if _follower.builder.kinds.has(kind) and _follower.builder.kinds.of(kind)["params"].has("radius"):
		return Look.ZONE
	return Look.PLACE


## The marks stand on the ground, which was made again.
func settle() -> void:
	for id: int in marks:
		marks[id][0] = _sizes.heart(id)


## id -> [place in the window, Look, how clear it is]. Of two that would lie on each other
## only the nearest shows; what is chosen always does.
func signs(eye: Oog, chosen: Array[int]) -> Dictionary[int, Array]:
	var near: Array[Array] = []
	var window := eye.get_viewport().get_visible_rect().grow(SIGN)
	for id: int in marks:
		var far := eye.global_position.distance_to(marks[id][0])
		if far > FAR or eye.is_position_behind(marks[id][0]):
			continue
		var at := eye.unproject_position(marks[id][0])
		if window.has_point(at):
			near.append([-1.0 if chosen.has(id) else far, id, at])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var shown: Dictionary[int, Array] = {}
	var taken: Array[Vector2] = []
	for one in near:
		var here: Vector2 = one[2]
		if one[0] >= 0.0 and taken.any(func(other: Vector2) -> bool: return other.distance_squared_to(here) < 4.0 * SIGN * SIGN):
			continue
		taken.append(here)
		shown[one[1]] = [here, marks[one[1]][1], lerpf(1.0, 0.4, clampf(float(one[0]) / FAR, 0.0, 1.0))]
	return shown


func under(eye: Oog, at: Vector2, chosen: Array[int] = []) -> Array[int]:
	var met: Array[Array] = []
	var here := signs(eye, chosen)
	for id: int in here:
		var beside := at.distance_to(here[id][0])
		if beside < SIGN + SLACK:
			met.append([beside - 1000.0, id])      # before all that is there
	_meet(_follower.root, eye.global_position, eye.towards(at), met)
	met.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var ids: Array[int] = []
	for one in met:
		if one[1] != 0 and one[1] != _follower.root_id and not ids.has(one[1]):
			ids.append(one[1])
	return ids


## Things with their middle in this box of the window.
func within(eye: Oog, box: Rect2) -> Array[int]:
	var found: Array[int] = []
	for id in _follower.ids():
		var kind := str(_follower.builder.thing_of(id)["kind"])
		var node := _follower.builder.node_of(id) as Node3D
		if node == null or id == _follower.root_id or NO_SIGN.has(kind) or GROUND.has(kind) or _group(kind) == HOUR or not node.is_visible_in_tree():
			continue
		var at: Vector3 = marks[id][0] if marks.has(id) else node.global_transform * Maten.bounds(node).get_center()
		if eye.global_position.distance_to(at) <= FAR and not eye.is_position_behind(at) and box.has_point(eye.unproject_position(at)):
			found.append(id)
	return found


func _group(kind: String) -> String:
	return str(_follower.builder.kinds.of(kind)["keys"].get("group", "")) if _follower.builder.kinds.has(kind) else ""


## Nothing to see of this thing itself; what else is in it does not count.
func _is_bare(node: Node, first := false) -> bool:
	if not first and _follower.builder.id_of(node) > 0:
		return true
	if node is GeometryInstance3D:
		return false
	for child in node.get_children(true):
		if not _is_bare(child):
			return false
	return true


func _meet(node: Node, eye: Vector3, way: Vector3, met: Array[Array]) -> void:
	if node is Node3D and not (node as Node3D).visible:
		return
	var id := _follower.builder.id_of(node)
	if id > 0 and _group(_follower.builder.thing_of(id)["kind"]) == HOUR:
		return
	if node is Veld:
		# Its heights are there already. The triangles of its meshes would have to be sorted
		# for this first, each time that it is made again.
		var deep := _on_ground(node as Veld, eye, way)
		if deep >= 0.0:
			met.append([deep, _follower.id_of(node)])
	elif node is GeometryInstance3D and not node.get_parent() is Veld:
		var far := _far(node as GeometryInstance3D, eye, way)
		if far >= 0.0:
			met.append([far, _follower.id_of(node)])
	for child in node.get_children(true):
		_meet(child, eye, way, met)


## Metres to where the ray goes into the ground, or -1.
static func _on_ground(field: Veld, eye: Vector3, way: Vector3) -> float:
	var back := field.global_transform.affine_inverse()
	var from := back * eye
	var along := back.basis * way
	var half := Vector2(field.size) * 0.5
	var box := AABB(Vector3(-half.x, -DEEP, -half.y), Vector3(half.x, DEEP, half.y) * 2.0)
	var enters: Variant = from if box.has_point(from) else box.intersects_ray(from, along)
	if enters == null:
		return -1.0
	var far := from.distance_to(enters) + 0.001
	var before := far
	while box.has_point(from + along * far):
		var above := eye.y + way.y * far - field.ground_at(eye + way * far)
		if above <= 0.0:
			if far == before:
				return -1.0      # it came in from below or from the side
			for half_step in 12:
				var between := (before + far) * 0.5
				if eye.y + way.y * between > field.ground_at(eye + way * between):
					before = between
				else:
					far = between
			return far
		before = far
		# Nowhere is it so steep that this goes through a ridge that counts.
		far += maxf(above * 0.4, 0.2)
	return -1.0


## Metres to where the ray meets what this draws, or -1.
static func _far(drawn: GeometryInstance3D, eye: Vector3, way: Vector3) -> float:
	var space := drawn.global_transform
	if is_zero_approx(space.basis.determinant()):
		return -1.0
	if drawn.visibility_range_end > 0.0 and space.origin.distance_to(eye) > drawn.visibility_range_end:
		return -1.0
	var back := space.affine_inverse()
	var from := back * eye
	var along := back.basis * way
	var box := drawn.get_aabb()
	var hit: Variant = box.intersects_ray(from, along)
	if hit == null and not box.has_point(from):
		return -1.0
	if drawn is MeshInstance3D:
		return _on_mesh((drawn as MeshInstance3D).mesh, space, eye, way)
	if drawn is MultiMeshInstance3D and (drawn as MultiMeshInstance3D).multimesh != null:
		var many := (drawn as MultiMeshInstance3D).multimesh
		var nearest := -1.0
		var one := many.mesh.get_aabb() if many.mesh != null else AABB()
		for index in many.instance_count:
			var at := many.get_instance_transform(index)
			var into := at.affine_inverse()
			if one.intersects_ray(into * from, into.basis * along) != null:
				var far := _on_mesh(many.mesh, space * at, eye, way)
				if far >= 0.0 and (nearest < 0.0 or far < nearest):
					nearest = far
		return nearest
	return (space * (hit as Vector3)).distance_to(eye) if hit != null else -1.0


static func _on_mesh(mesh: Mesh, space: Transform3D, eye: Vector3, way: Vector3) -> float:
	if mesh == null:
		return -1.0
	var faces := mesh.generate_triangle_mesh()
	if faces == null:
		return -1.0
	var back := space.affine_inverse()
	var hit := faces.intersect_ray(back * eye, (back.basis * way).normalized())
	return (space * (hit["position"] as Vector3)).distance_to(eye) if not hit.is_empty() else -1.0
