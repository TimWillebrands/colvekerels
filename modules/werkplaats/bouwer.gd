extends RefCounted
## Makes nodes of the things in the document, as the request `made` gives them
## (docs/werkplaats.md, "Requests"), and changes them one at a time, so that who
## edits a level does not wait for the rest of it.
##
##   var builder := Bouwer.new(kinds)            what the request `kinds` gives
##   Bouwer.new(kinds, {script: another})        makes another in the place of some
##   builder.build(place, parent)                a thing with all its parts
##   builder.set_key(id, "crest", 4.0)           one number; null for the default
##   builder.rename(id, "Westdonk")
##   builder.move(id, into, index)               below another thing
##   builder.remove(id)
##   builder.node_of(id), builder.id_of(node)
##
## A thing whose kind is a resource (a wave, a point of the agenda) is no node: it
## goes into the list of the thing around it that is `of` its kind. A thing whose
## kind is not in the list is a prefab, and becomes a Node3D with its parts.

const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")
const Soorten = preload("res://modules/werkplaats/bouwer_soorten.gd")

var kinds: Soorten

var _things: Dictionary[int, Dictionary] = {}   # id -> the thing, with "parts" as they are now
var _made: Dictionary[int, Object] = {}         # id -> its node or resource
var _above: Dictionary[int, int] = {}           # id -> the id of the thing around it, 0 for none
var _ids: Dictionary[int, int] = {}             # instance id -> id


func _init(all_kinds: Array, instead := {}) -> void:
	kinds = Soorten.new(all_kinds, instead)


## Makes a thing with all its parts. `parent` is where its node goes; leave it out
## for a scene of its own. `index` counts among the nodes of the parent.
func build(thing: Dictionary, parent: Node = null, index := -1) -> Object:
	var above := id_of(parent) if parent != null else 0
	var made := _build(thing, above)
	if above != 0:
		_insert(above, _things[int(thing["id"])], index)
	if made is Node and parent != null:
		parent.add_child(made as Node, true)
		if index >= 0:
			parent.move_child(made as Node, index)
		_own(made as Node, parent.owner if parent.owner != null else parent)
	elif made is Node:
		for child in (made as Node).get_children():
			_own(child, made as Node)
	return made


func node_of(id: int) -> Object:
	return _made.get(id)


## The id of the thing that made this node, or 0.
func id_of(node: Object) -> int:
	return _ids.get(node.get_instance_id(), 0) if node != null else 0


## The thing as it is now.
func thing_of(id: int) -> Dictionary:
	return _things.get(id, {})


## One key other. A null takes it away: the default counts again.
func set_key(id: int, key: String, value: Variant) -> void:
	var thing := _things[id]
	var keys: Dictionary = thing["keys"]
	if value == null:
		keys.erase(key)
	else:
		keys[key] = value
	if key in Plaats.KEYS:
		_place(_made[id], keys)
	elif key in Plaats.LINE_KEYS:
		_made[id].set(&"curve", Plaats.curve_of(keys))
	elif thing["kind"] == "vorm":
		(_made[id] as CollisionShape3D).shape = _shape(keys)
	elif kinds.has(thing["kind"]):
		var param: Dictionary = kinds.of(thing["kind"])["params"][key]
		_made[id].set(param["prop"], kinds.default_of(thing["kind"], param["prop"]) if value == null
				else kinds.value_of(thing["kind"], param, value))


func rename(id: int, name: String) -> void:
	_things[id]["name"] = name
	_name(_things[id], _made[id])


## Below another thing, at this place among its parts; at the end without one.
func move(id: int, into: int, index := -1) -> void:
	var thing := _things[id]
	var from := _above[id]
	if from != 0:
		(_things[from]["parts"] as Array).erase(thing)
	_insert(into, thing, index)
	_above[id] = into
	if _made[id] is Node:
		var node := _made[id] as Node
		var parent := _made[into] as Node
		var root := parent.owner if parent.owner != null else parent
		node.get_parent().remove_child(node)
		_disown(node)
		parent.add_child(node, true)
		parent.move_child(node, _node_index(into, id))
		_own(node, root)
	if from != 0:
		_fill_lists(from)
	_fill_lists(into)


func remove(id: int) -> void:
	var above := _above[id]
	var made := _made[id]
	if above != 0:
		(_things[above]["parts"] as Array).erase(_things[id])
	_forget(_things[id])
	if made is Node:
		var node := made as Node
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()
	if above != 0:
		_fill_lists(above)


## The resource of a campaign. A chapter is told in its level, so `levels` has the
## level of each: name -> thing.
func campaign(thing: Dictionary, levels: Dictionary) -> Resource:
	var made := build(thing) as Resource
	made.set(&"id", thing["name"])
	for part: Dictionary in thing["parts"]:
		if part["kind"] != "hoofdstuk":
			continue
		for told: Dictionary in levels[part["keys"]["level"]]["parts"]:
			if told["kind"] == "story":
				_fill(told, _made[int(part["id"])])
	return made


# --- making ----------------------------------------------------------------

func _build(given: Dictionary, above: int) -> Object:
	var id := int(given["id"])
	var thing := {"id": id, "kind": given["kind"], "name": given.get("name", ""),
			"keys": (given.get("keys", {}) as Dictionary).duplicate(), "parts": []}
	var made: Object = kinds.make(thing["kind"]) if kinds.has(thing["kind"]) else Node3D.new()
	_things[id] = thing
	_made[id] = made
	_above[id] = above
	_ids[made.get_instance_id()] = id
	_name(thing, made)
	_fill(thing, made)
	for part: Dictionary in given.get("parts", []):
		var child := _build(part, id)
		(thing["parts"] as Array).append(_things[int(part["id"])])
		if child is Node:
			(made as Node).add_child(child as Node, true)
	_fill_lists(id)
	return made


func _fill(thing: Dictionary, made: Object) -> void:
	var keys: Dictionary = thing["keys"]
	_place(made, keys)
	if made is Path3D:
		(made as Path3D).curve = Plaats.curve_of(keys)
	if thing["kind"] == "vorm":
		(made as CollisionShape3D).shape = _shape(keys)
		return
	if not kinds.has(thing["kind"]):
		return
	var params: Dictionary = kinds.of(thing["kind"])["params"]
	for key: String in keys:
		if params.has(key):
			made.set(params[key]["prop"], kinds.value_of(thing["kind"], params[key], keys[key]))
		elif not (key in Plaats.KEYS or key in Plaats.LINE_KEYS):
			push_error("[bouwer] %s has no '%s'" % [thing["kind"], key])


func _place(made: Object, keys: Dictionary) -> void:
	if made is Node3D:
		(made as Node3D).transform = Plaats.transform_of(keys)


func _name(thing: Dictionary, made: Object) -> void:
	var name := str(thing["name"])
	var named := str(kinds.of(thing["kind"])["named"]) if kinds.has(thing["kind"]) else ""
	if named != "":
		made.set(named, name)
	elif made is Node:
		(made as Node).name = name if name != "" else default_name(thing["kind"])


## What a thing without a name is called: `veennacht` becomes Veennacht. A module
## keeps the name that its scene has.
func default_name(kind: String) -> String:
	if kinds.has(kind) and kinds.of(kind)["keys"].get("group") == "module":
		return kind
	return kind.to_pascal_case()


## A box with a size, or the hull around points.
func _shape(keys: Dictionary) -> Shape3D:
	if keys.has("points"):
		var hull := ConvexPolygonShape3D.new()
		hull.points = PackedVector3Array((keys["points"] as Array).map(Plaats.vector))
		return hull
	var box := BoxShape3D.new()
	if keys.has("size"):
		box.size = Plaats.vector(keys["size"])
	return box


## The lists of a thing that hold its own parts: the waves, the files of a wave.
func _fill_lists(id: int) -> void:
	var thing := _things[id]
	if not kinds.has(thing["kind"]):
		return
	for param: Dictionary in kinds.of(thing["kind"])["params"].values():
		var held: Variant = param["keys"].get("of")
		if param["sort"] != "list" or not held is String or not kinds.has(held):
			continue
		var list: Array = kinds.default_of(thing["kind"], param["prop"])
		var parts: Array = (thing["parts"] as Array).filter(func(part: Dictionary) -> bool: return part["kind"] == held)
		if not parts.is_empty():
			list.clear()
			for part: Dictionary in parts:
				list.append(_made[int(part["id"])])
		_made[id].set(param["prop"], list)


func _insert(into: int, thing: Dictionary, index: int) -> void:
	var parts: Array = _things[into]["parts"]
	parts.insert(index if index >= 0 else parts.size(), thing)


## Which child of its parent a thing is: as many as there are nodes before it.
func _node_index(into: int, id: int) -> int:
	var count := 0
	for part: Dictionary in _things[into]["parts"]:
		if int(part["id"]) == id:
			return count
		if _made[int(part["id"])] is Node:
			count += 1
	return count


func _forget(thing: Dictionary) -> void:
	for part: Dictionary in thing["parts"]:
		_forget(part)
	var id := int(thing["id"])
	_ids.erase(_made[id].get_instance_id())
	_things.erase(id)
	_made.erase(id)
	_above.erase(id)


## As in a scene: every node of the document belongs to the root of it, and what a
## scene brought in belongs to that scene.
func _own(node: Node, root: Node) -> void:
	if not _ids.has(node.get_instance_id()):
		return
	node.owner = root
	for child in node.get_children():
		_own(child, root)


func _disown(node: Node) -> void:
	if not _ids.has(node.get_instance_id()):
		return
	node.owner = null
	for child in node.get_children():
		_disown(child)
