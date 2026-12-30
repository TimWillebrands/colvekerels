extends RefCounted
## What of a thing has a place and a size in the world: its heart (where you see it and
## where its handles are), its outline, and the numbers of its kind that you can pull.
## The kind says which numbers there are; their name says which way they go.

const Volger = preload("res://modules/werkplaats/wereld_volger.gd")
const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")

## From the middle to the side, both ways across, up, and down.
const AROUND: PackedStringArray = ["radius", "omni_range"]
const INNER := "top"
const ACROSS: PackedStringArray = ["width", "crest"]
const UP: PackedStringArray = ["height"]
const DOWN: PackedStringArray = ["depth"]
## The kinds whose `size` is around their middle. That of the others stands on its foot.
const AROUND_THE_MIDDLE: PackedStringArray = ["blok", "vorm"]
## A `size` that is no metres.
const NO_METRES: PackedStringArray = ["rij"]
const ANY := 100000.0
const RING := 72
## What is wider than this has no corners but one edge over the ground: lines of tens of
## metres through the view say nothing.
const WIDE := 30.0
## The longest line of a corner, and the metres between two points of an edge.
const CORNER := 1.2
const EDGE := 2.0
## Nothing of their own: the edge around them is that of what is in them.
const FOLDERS: PackedStringArray = ["map", "knoop", "prefab", "samen", "op_grond"]
const SHEETS: PackedStringArray = ["veld", "water", "zee"]

var _follower: Volger


func _init(follower: Volger) -> void:
	_follower = follower


func has_line(id: int) -> bool:
	var keys: Dictionary = _follower.builder.thing_of(id)["keys"]
	return (keys.get("way", keys.get("curve", [])) as Array).size() > 1


## The points of the line, in the space of the thing.
func line_of(id: int) -> Array:
	var keys: Dictionary = _follower.builder.thing_of(id)["keys"]
	return keys.get("way", keys.get("curve", []))


## Where one sees the thing. Of a line it is beside its middle, clear of its points.
func heart(id: int) -> Vector3:
	var node := _follower.builder.node_of(id) as Node3D
	if node == null:
		return Vector3.ZERO
	if has_line(id):
		return _on_line(node, line_of(id), 0.25)
	var at := node.global_position
	if node is Landvorm:
		at.y = maxf(at.y, _ground(at))
	elif node is StaticBody3D and node.get_child_count() > 0 and _follower.builder.thing_of(id)["kind"] == "lichaam":
		at = (node.get_child(0) as Node3D).global_position
	return at


## A place on the middle stretch of the line, on the ground where that is higher.
func _on_line(node: Node3D, rows: Array, share: float) -> Vector3:
	var first := maxi((rows.size() - 1) / 2, 0)
	var at := node.global_transform * Plaats.vector(rows[first]).lerp(Plaats.vector(rows[mini(first + 1, rows.size() - 1)]), share)
	if _lies(node):
		at.y = maxf(at.y, _ground(at))
	return at


static func _lies(node: Node) -> bool:
	return node is Landvorm or node is Pad or node is Sloot


func _ground(at: Vector3) -> float:
	var found: Variant = _follower.ground_at(at)
	return found if found != null else at.y


## What can be pulled: {key, part (of a list, or -1), foot, way, per, value, low, high,
## step}, as SlarpWorkshopGrips wants it.
func sizes(id: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var thing := _follower.builder.thing_of(id)
	var node := _follower.builder.node_of(id) as Node3D
	if node == null or not _follower.builder.kinds.has(thing["kind"]):
		return found
	var params: Dictionary = _follower.builder.kinds.of(thing["kind"])["params"]
	var basis := node.global_basis
	var foot := node.global_position
	var line := has_line(id)
	for name: String in params:
		var field: Dictionary = params[name]["keys"]
		var value: Variant = (thing["keys"] as Dictionary).get(name, field.get("default"))
		if params[name]["sort"] == "number":
			var at := _on_line(node, line_of(id), 0.75) if line else foot
			if AROUND.has(name) or name == INNER and params.has("radius"):
				# The inner one goes the other way, so that the two never lie on each other.
				var side := basis.x * (-1.0 if name == INNER else 1.0)
				at.y = _ground(at + side * float(value)) if node is Landvorm else at.y
				found.append(_size(name, -1, field, at, side, 1.0, value))
			elif ACROSS.has(name):
				var way := basis.x
				if line:
					var rows := line_of(id)
					var first := maxi((rows.size() - 1) / 2, 0)
					way = (basis * (Plaats.vector(rows[first + 1]) - Plaats.vector(rows[first]))).cross(Vector3.UP).normalized()
				found.append(_size(name, -1, field, at, way, 2.0, value))
			elif UP.has(name) and not line:
				# Of a hill the heart lies on its top, so this stands beside it.
				var aside := basis.z * float(_value(thing["kind"], thing["keys"], "radius")) * 0.3 if node is Landvorm else Vector3.ZERO
				found.append(_size(name, -1, field, foot + aside, basis.y, 1.0, value))
			elif UP.has(name):
				at.y = (node.global_transform * Plaats.vector(line_of(id)[0])).y
				found.append(_size(name, -1, field, at, Vector3.UP, 1.0, value))
			elif DOWN.has(name):
				found.append(_size(name, -1, field, at, Vector3.DOWN, 1.0, value))
		elif params[name]["sort"] == "list" and name == "size" and value is Array and not NO_METRES.has(thing["kind"]):
			var ways: Array = [basis.x, basis.z] if (value as Array).size() == 2 else [basis.x, basis.y, basis.z]
			var whole := int(_follower.builder.kinds.property(thing["kind"], params[name]["prop"]).get("type", 0)) == TYPE_VECTOR2I
			for part in (value as Array).size():
				var upright: bool = ways.size() == 3 and part == 1 and not AROUND_THE_MIDDLE.has(thing["kind"])
				var row := field.duplicate()
				row.merge({"from": 1.0 if whole else 0.05, "step": 1.0 if whole else 0.05})
				found.append(_size(name, part, row, foot, ways[part], 1.0 if upright else 2.0, value[part]))
	return found


static func _size(key: String, part: int, field: Dictionary, foot: Vector3, way: Vector3, share: float, value: float) -> Dictionary:
	return {"key": key, "part": part, "foot": foot, "way": way.normalized(), "per": share / maxf(way.length(), 0.0001), "value": value,
			"low": float(field.get("from", -ANY)), "high": float(field.get("to", ANY)), "step": float(field.get("step", 0.1))}


# --- the outline -----------------------------------------------------------

## The lines that show how large a thing is, in the world, each a row of points. `moved`
## is where the thing stands while somebody drags it, and `other` the keys that differ
## then. `plain` is for one of many: a single line.
func outline(id: int, moved: Variant = null, other := {}, plain := false) -> Array[PackedVector3Array]:
	var lines: Array[PackedVector3Array] = []
	var thing := _follower.builder.thing_of(id)
	var node := _follower.builder.node_of(id) as Node3D
	if node == null:
		return lines
	var space: Transform3D = moved if moved != null else node.global_transform
	var keys: Dictionary = (thing["keys"] as Dictionary).merged(other, true)
	var rows: Array = keys.get("way", keys.get("curve", []))
	if thing["kind"] == "place":
		return lines      # all of the level: that needs no line
	if FOLDERS.has(thing["kind"]) or SHEETS.has(thing["kind"]):
		_edge(lines, extent(id, keys), space, not thing["kind"] in ["water", "zee"])
	elif rows.size() > 1:
		_along(lines, node, space, keys, thing["kind"], plain)
	elif _value(thing["kind"], keys, "radius") != null:
		var radius := float(_value(thing["kind"], keys, "radius"))
		var narrow: Variant = _value(thing["kind"], keys, "roundness")
		var flat := float(narrow) if narrow != null else 1.0
		lines.append(_ring(node, space, radius, flat))
		var top: Variant = _value(thing["kind"], keys, INNER)
		if top != null and float(top) > 0.0 and not plain:
			lines.append(_ring(node, space, float(top), flat))
	else:
		_box(lines, node, space, plain)
	return lines


func _value(kind: String, keys: Dictionary, name: String) -> Variant:
	if not _follower.builder.kinds.has(kind):
		return null
	var params: Dictionary = _follower.builder.kinds.of(kind)["params"]
	return keys.get(name, params[name]["keys"].get("default")) if params.has(name) else null


func _ring(node: Node3D, space: Transform3D, radius: float, flat: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for step in RING + 1:
		var angle := TAU * step / RING
		var at := space * Vector3(cos(angle) * radius, 0.0, sin(angle) * radius * flat)
		if not node is Light3D:
			at.y = maxf(at.y, _ground(at)) if not node is Landvorm else _ground(at)
		ring.append(at)
	return ring


func _along(lines: Array[PackedVector3Array], node: Node3D, space: Transform3D, keys: Dictionary, kind: String, plain: bool) -> void:
	var curve := Plaats.curve_of(keys)
	var length := curve.get_baked_length()
	var many := clampi(ceili(length), 2, 240)
	var middle := PackedVector3Array()
	for index in many + 1:
		var at := space * curve.sample_baked(length * index / many, true)
		if _lies(node):
			at.y = maxf(at.y, _ground(at)) if not node is Sloot else _ground(at)
		middle.append(at)
	lines.append(middle)
	var wide: Variant = null
	for name in ACROSS:
		wide = _value(kind, keys, name) if wide == null else wide
	if plain or wide == null or float(wide) <= 0.0:
		return
	for side: float in [-0.5, 0.5]:
		var edge := PackedVector3Array()
		for index in middle.size():
			var way := middle[mini(index + 1, middle.size() - 1)] - middle[maxi(index - 1, 0)]
			way.y = 0.0
			var at := middle[index] + way.normalized().cross(Vector3.UP) * float(wide) * side
			if _lies(node):
				at.y = _ground(at)
			edge.append(at)
		lines.append(edge)


## The box around a thing with all that is in it, in its own space, from its numbers where
## it has no more to see than those.
func extent(id: int, keys := {}) -> AABB:
	var thing := _follower.builder.thing_of(id)
	var node := _follower.builder.node_of(id)
	var here: Dictionary = keys if not keys.is_empty() else thing["keys"]
	if SHEETS.has(thing["kind"]):
		var size: Array = _value(thing["kind"], here, "size")
		return AABB(Vector3(-size[0], 0.0, -size[1]) * 0.5, Vector3(size[0], 0.0, size[1]))
	if FOLDERS.has(thing["kind"]):
		var all := AABB()
		var none := true
		for part: Dictionary in thing["parts"]:
			var inner := _follower.builder.node_of(int(part["id"])) as Node
			if inner == null:
				continue
			var space := (inner as Node3D).transform if inner is Node3D else Transform3D.IDENTITY
			var its := space * extent(int(part["id"]))
			all = its if none else all.merge(its)
			none = false
		return all
	var line: Array = here.get("way", here.get("curve", []))
	if line.size() > 1:
		var box := AABB(Plaats.vector(line[0]), Vector3.ZERO)
		for row: Array in line:
			box = box.expand(Plaats.vector(row))
		return box
	var radius: Variant = _value(thing["kind"], here, "radius")
	if radius != null and _lies(node):
		return AABB(Vector3(-radius, 0.0, -radius), Vector3(radius, 0.0, radius) * 2.0)
	return bounds(node as Node3D) if node is Node3D else AABB()


## The four sides of a box seen from above, over the ground when `laid`.
func _edge(lines: Array[PackedVector3Array], box: AABB, space: Transform3D, laid: bool) -> void:
	var corners := [Vector3(box.position.x, box.position.y, box.position.z), Vector3(box.end.x, box.position.y, box.position.z),
			Vector3(box.end.x, box.position.y, box.end.z), Vector3(box.position.x, box.position.y, box.end.z)]
	var line := PackedVector3Array()
	for side in 4:
		var from: Vector3 = space * corners[side]
		var to: Vector3 = space * corners[(side + 1) % 4]
		var many := clampi(ceili(from.distance_to(to) / EDGE), 1, 80) if laid else 1
		for step in many:
			line.append(from.lerp(to, float(step) / many))
	line.append(line[0])
	if laid:
		for index in line.size():
			# A hair to the inside, or the ground ends just before it.
			line[index].y = _ground(line[index].lerp(space * box.get_center(), 0.0005)) + 0.03
	lines.append(line)


## The corners of the box around all that one sees of it.
func _box(lines: Array[PackedVector3Array], node: Node3D, space: Transform3D, plain: bool) -> void:
	var box := bounds(node)
	if not box.has_volume() and box.size == Vector3.ZERO:
		box = AABB(Vector3.ONE * -0.25, Vector3.ONE * 0.5)
	box = box.grow(0.03)
	if plain or maxf(box.size.x, box.size.z) > WIDE:
		_edge(lines, box, space, maxf(box.size.x, box.size.z) > WIDE)
		return
	for corner in 8:
		var at := box.get_endpoint(corner)
		for axis in 3:
			var end := at
			var far := box.get_center()[axis] * 2.0 - at[axis]
			end[axis] = move_toward(at[axis], far, minf(absf(far - at[axis]) * 0.22, CORNER))
			lines.append(PackedVector3Array([space * at, space * end]))


## The box around all that is drawn of a node, in its own space.
static func bounds(node: Node3D) -> AABB:
	var found: Array[AABB] = []
	_bounds(node, node.global_transform.affine_inverse(), found)
	var all := AABB()
	for index in found.size():
		all = found[index] if index == 0 else all.merge(found[index])
	return all


static func _bounds(node: Node, back: Transform3D, found: Array[AABB]) -> void:
	if node is VisualInstance3D and not node is Light3D and not node is FogVolume and (node as Node3D).is_visible_in_tree():
		found.append(back * (node as Node3D).global_transform * (node as VisualInstance3D).get_aabb())
	elif node is CollisionShape3D and (node as CollisionShape3D).shape is BoxShape3D:
		var size := ((node as CollisionShape3D).shape as BoxShape3D).size
		found.append(back * (node as Node3D).global_transform * AABB(size * -0.5, size))
	for child in node.get_children(true):
		_bounds(child, back, found)
