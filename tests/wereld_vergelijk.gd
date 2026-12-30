extends RefCounted
## Compares two trees of nodes: one from a scene, one that bouwer.gd made of the
## same thing in wereld/. Neither is in the scene tree, so nothing has run yet.

var nodes := 0
var values := 0
## Nodes with the name of a neighbour, which have a 2 behind it now.
var doubles := 0
## The greatest difference between two numbers, and in a place in the world.
var worst := 0.0
var worst_at := ""
var worst_world := 0.0
var worst_world_at := ""
var problems: PackedStringArray = []
## "Node.property" -> true: what may differ, and is checked elsewhere.
var except := {}

const SLACK := 0.0001


func trees(a: Node, b: Node, path := "", world_a := Transform3D(), world_b := Transform3D()) -> void:
	nodes += 1
	var here := path + "/" + str(a.name)
	# levels/wiron.tscn has two nodes of one name side by side; the document may not.
	var twice := false
	for index in a.get_index() if a.get_parent() != null else 0:
		twice = twice or a.get_parent().get_child(index).name == a.name
	if twice and str(b.name) == str(a.name) + "2":
		doubles += 1
	else:
		_expect(a.name == b.name, "%s is called %s" % [here, b.name])
	_expect(a.get_class() == b.get_class(), "%s is a %s, not a %s" % [here, b.get_class(), a.get_class()])
	_expect(a.scene_file_path == b.scene_file_path or path == "", "%s comes from '%s', not '%s'" % [here, b.scene_file_path, a.scene_file_path])
	objects(a, b, here)
	if a is Node3D and b is Node3D:
		world_a *= (a as Node3D).transform
		world_b *= (b as Node3D).transform
		for part: Array in [[world_a.origin, world_b.origin], [world_a.basis.x, world_b.basis.x], [world_a.basis.y, world_b.basis.y], [world_a.basis.z, world_b.basis.z]]:
			var off: Vector3 = (part[0] - part[1]).abs()
			var most := maxf(off.x, maxf(off.y, off.z))
			if most > worst_world:
				worst_world = most
				worst_world_at = here
			_expect(most <= SLACK, "%s stands %.6f off in the world" % [here, most])
	if a.get_child_count() != b.get_child_count():
		problems.append("%s has %d children, not %d" % [here, b.get_child_count(), a.get_child_count()])
		return
	for index in a.get_child_count():
		trees(a.get_child(index), b.get_child(index), here, world_a, world_b)


func objects(a: Object, b: Object, here: String) -> void:
	for row in a.get_property_list():
		if not (int(row["usage"]) & PROPERTY_USAGE_STORAGE) or row["name"] == "name":
			continue
		var prop := str(row["name"])
		if except.has("%s.%s" % [here.get_file(), prop]):
			continue
		same(a.get(prop), b.get(prop), here + ":" + prop)


func same(a: Variant, b: Variant, here: String) -> void:
	values += 1
	if a is Object and b is Object:
		if a is Resource and b is Resource:
			var path := (a as Resource).resource_path
			if path != "" and not path.contains("::"):
				_expect(path == (b as Resource).resource_path, "%s is %s, not %s" % [here, (b as Resource).resource_path, path])
				return
		_expect(a.get_class() == b.get_class(), "%s is a %s, not a %s" % [here, b.get_class(), a.get_class()])
		for row in a.get_property_list():
			if int(row["usage"]) & PROPERTY_USAGE_STORAGE and not row["name"] in ["resource_path", "resource_scene_unique_id"]:
				same(a.get(row["name"]), b.get(row["name"]), "%s.%s" % [here, row["name"]])
		return
	if typeof(a) != typeof(b):
		problems.append("%s is %s, not %s" % [here, b, a])
		return
	if a is Array or (typeof(a) >= TYPE_PACKED_BYTE_ARRAY and typeof(a) < TYPE_MAX):
		if a.size() != b.size():
			problems.append("%s has %d entries, not %d" % [here, b.size(), a.size()])
			return
		for index in a.size():
			same(a[index], b[index], "%s[%d]" % [here, index])
		return
	if a is Dictionary:
		_expect(a.size() == b.size(), "%s has %d entries, not %d" % [here, b.size(), a.size()])
		for key: Variant in a:
			if b.has(key):
				same(a[key], b[key], "%s[%s]" % [here, key])
			else:
				problems.append("%s has no %s" % [here, key])
		return
	if a == b:
		return   # also two that are both infinite
	var off := _apart(a, b)
	if off < 0.0:
		_expect(a == b, "%s is %s, not %s" % [here, b, a])
		return
	if off > worst:
		worst = off
		worst_at = here
	_expect(off <= SLACK, "%s is %s, not %s" % [here, b, a])


## -1 for what is not made of numbers.
func _apart(a: Variant, b: Variant) -> float:
	match typeof(a):
		TYPE_FLOAT:
			return absf(a - b)
		TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR4:
			var off: Variant = (a - b).abs()
			return off[off.max_axis_index()]
		TYPE_COLOR:
			return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), maxf(absf(a.b - b.b), absf(a.a - b.a)))
		TYPE_RECT2:
			return maxf(_apart(a.position, b.position), _apart(a.size, b.size))
		TYPE_BASIS:
			return maxf(_apart(a.x, b.x), maxf(_apart(a.y, b.y), _apart(a.z, b.z)))
		TYPE_TRANSFORM3D:
			return maxf(_apart(a.basis, b.basis), _apart(a.origin, b.origin))
		TYPE_QUATERNION:
			return maxf(_apart(a.x, b.x), maxf(_apart(a.y, b.y), maxf(_apart(a.z, b.z), _apart(a.w, b.w))))
	return -1.0


func _expect(good: bool, problem: String) -> void:
	if not good:
		problems.append(problem)
