extends RefCounted
## Keeps the nodes of one open file equal to the document, whoever changes it
## (docs/werkplaats.md). It compares what the file makes now with what stands, and
## changes only what is other: a key, a name, or a thing that came, went or moved.
##
##   var follower := Volger.new(workshop, physics)
##   follower.open("veldtochten/wiron/stroe", self)    the root goes below this node
##   follower.follow()                                 after "workshop.changed"
##   follower.builder.node_of(id), id_of(node), follower.root_id
##
## The parts of a prefab that is used have ids of the file of that prefab, and two uses
## have the same. So they get numbers below zero here, and what belongs to them is the
## thing that uses it.

const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")
const Natuur = preload("res://core/natuur.gd")
const Beurt = preload("res://modules/werkplaats/wereld_beurt.gd")
## Pieces that are made another way while somebody works on them.
const INSTEAD := {"res://bouwdoos/veld.gd": "res://modules/werkplaats/wereld_veld.gd"}

## Something was built, taken away or changed: these things, by who. "" for the opening.
signal changed(ids: Array, who: String)
## The ground was made again.
signal ground_changed
signal closed(why: String)
## The file of some prefab is other, this one or another.
signal prefabs_changed

const FIELD := &"veld"
## What the ground, what is solid of it and the mist follow from. It comes, goes or
## changes: the fields build again.
const GROUND: Array[StringName] = [&"landvorm", &"pad", &"sloot", &"dek", &"vaste_grond", &"water", FIELD]
## What stands where there is no such thing.
const KEEPS_OFF := &"bouwverbod"

var path := ""
var builder: Bouwer
var root: Node3D
var root_id := 0
## How long the last change and the last opening took here, without the ground.
var spent_ms := 0.0
## How often the file was built anew since it opened.
var anew := 0

var _workshop: Object
var _physics: Natuur
var _under: Node3D
var _kinds: Array = []
var _paths := {}              # kind of a prefab -> its file
var _revision := -1
var _used := {}               # id of a use -> the parts it makes, as the document tells them
var _alias := 0
var _ground := false
var _scatter := false
var _later: Array[Node] = []  # what lies or grows on the ground and is still to be made again
var _at_it := false
var _fields: Array[Node] = []
var _knows_fields := false


func _init(workshop: Object, physics: Natuur) -> void:
	_workshop = workshop
	_physics = physics


func open(file: String, under: Node3D) -> bool:
	close()
	path = file
	_under = under
	anew = 0
	return _build("")


func close() -> void:
	path = ""
	_drop_root()


## Comes up to the document as it is now.
func follow() -> void:
	if path == "":
		return
	var began := Time.get_ticks_usec()
	var news := _ask({"do": "since", "rev": _revision})
	_revision = int(news.get("rev", _revision))
	var files := {}
	var who := ""
	for change: Dictionary in news.get("sets", []):
		who = str(change["who"])
		for file: String in change["touched"]["files"]:
			files[file] = true
	if files.has("soorten"):
		_build("the kinds are other")
		return
	files.erase("notities")
	if files.is_empty():
		return
	# Another file only counts here when it holds a prefab, and that is what it did.
	if not (files.size() == 1 and files.has(path)):
		_read_kinds()
	if files.keys().any(func(file: String) -> bool: return _paths.values().has(file)):
		prefabs_changed.emit()
	var now := _made()
	if now.is_empty():
		var why := "%s is not there any more" % path
		close()
		closed.emit(why)
		return
	if root == null or int(now["id"]) != root_id:
		_build("its root is another thing")
		return
	var ids := _become(now)
	spent_ms = (Time.get_ticks_usec() - began) / 1000.0
	if not ids.is_empty():
		changed.emit(ids, who)


## The thing of the document that this node belongs to, or 0: of a prefab that is used
## it is the use.
func id_of(node: Node) -> int:
	while node != null and node != _under:
		var id := builder.id_of(node)
		if id > 0:
			return id
		node = node.get_parent()
	return 0


## Every thing of the open file, those in a prefab that is used left out.
func ids() -> Array[int]:
	var found: Array[int] = []
	if builder != null and root_id != 0:
		_gather(builder.thing_of(root_id), found)
	return found


## The thing around this one, or 0.
func above(id: int) -> int:
	var node := builder.node_of(id) as Node
	return id_of(node.get_parent()) if node != null and id != root_id else 0


## The file of a prefab, or "" when this kind is none.
func file_of(kind: String) -> String:
	return str(_paths.get(kind, ""))


func kinds() -> Array:
	return _kinds


## A thing of this kind on its own, as `made` gives it, for who wants to show one that is
## not in the document. Its ids are nobody's.
func loose(kind: String, keys: Dictionary) -> Dictionary:
	var parts: Array = []
	if _paths.has(kind):
		parts = _ask({"do": "made", "at": _paths[kind]}).get("thing", {}).get("parts", [])
	return _aliased({"kind": kind, "name": "", "keys": keys, "parts": parts})


func fields() -> Array[Node]:
	if not _knows_fields:
		_fields = _in_group(FIELD)
		_knows_fields = true
	return _fields


## How high the ground lies at a place in the world, or null where no field is.
func ground_at(point: Vector3) -> Variant:
	for field in fields():
		var half: Vector2 = Vector2(field.get(&"size")) * 0.5
		var local: Vector3 = (field as Node3D).global_transform.affine_inverse() * point
		if field.get(&"solid") and absf(local.x) <= half.x and absf(local.z) <= half.y:
			return field.call(&"ground_at", point)
	return null


## False while the ground, or what lies on it, is still being made again.
func is_settled() -> bool:
	return _later.is_empty() and not _is_making() and not fields().any(func(field: Node) -> bool: return field.call(&"is_misting"))


func _is_making() -> bool:
	return fields().any(func(field: Node) -> bool: return field.call(&"is_busy"))


## Whether the ground follows from this node or from something in it.
func is_ground(node: Node) -> bool:
	return _holds(node, GROUND)


# --- building it anew ------------------------------------------------------

func _build(why: String) -> bool:
	var began := Time.get_ticks_usec()
	if why != "":
		print("[wereld] builds %s anew: %s" % [path, why])
		anew += 1
	_revision = _workshop.revision()
	_read_kinds()
	builder = Bouwer.new(_kinds, INSTEAD)
	var thing := _made()
	_drop_root()
	if thing.is_empty():
		closed.emit("%s holds nothing that can stand in the world" % path)
		return false
	root_id = int(thing["id"])
	root = builder.build(_own_numbers(thing)) as Node3D
	root.name = "Bestand"
	_under.add_child(root)
	_knows_fields = false
	_listen()
	spent_ms = (Time.get_ticks_usec() - began) / 1000.0
	changed.emit(ids(), "")
	return true


func _drop_root() -> void:
	_used.clear()
	_knows_fields = false
	_later.clear()
	root_id = 0
	if root != null:
		_under.remove_child(root)
		root.queue_free()
		root = null


func _read_kinds() -> void:
	_kinds = _ask({"do": "kinds"}).get("kinds", [])
	_paths.clear()
	for kind: Dictionary in _kinds:
		if kind.has("path"):
			_paths[kind["kind"]] = kind["path"]


## What of the file stands in the world: the place of a level, or all of a prefab.
func _made() -> Dictionary:
	var thing: Dictionary = _ask({"do": "made", "at": path}).get("thing", {})
	match thing.get("kind"):
		"prefab":
			return thing
		"level":
			for part: Dictionary in thing["parts"]:
				if part["kind"] == "place":
					return part
	return {}


func _ask(request: Dictionary) -> Dictionary:
	var got: Array = []
	_workshop.ask(JSON.stringify(request), func(answer: String) -> void: got.append(JSON.parse_string(answer)))
	if got.is_empty() or not got[0] is Dictionary:
		return {}
	if not got[0].get("ok", false):
		push_warning("[wereld] %s: %s" % [request, got[0].get("why", "")])
	return got[0]


## The same thing, with the parts of every use under numbers of their own.
func _own_numbers(thing: Dictionary) -> Dictionary:
	var made := thing.duplicate()
	if _paths.has(thing["kind"]):
		_used[int(thing["id"])] = thing["parts"]
		made["parts"] = (thing["parts"] as Array).map(_aliased)
	else:
		made["parts"] = (thing["parts"] as Array).map(_own_numbers)
	return made


func _aliased(thing: Dictionary) -> Dictionary:
	var made := thing.duplicate()
	_alias -= 1
	made["id"] = _alias
	made["parts"] = (thing["parts"] as Array).map(_aliased)
	return made


# --- one change ------------------------------------------------------------

func _become(now: Dictionary) -> Array:
	var touched := {}
	var places := {}      # id -> [the thing as it should be, the id around it]
	_place_all(now, 0, places)
	for id in ids():
		if builder.node_of(id) == null:
			continue      # it went with what it was in
		var was := builder.thing_of(id)
		if places.has(id) and places[id][1] == (above(id) if id != root_id else 0) \
				and places[id][0]["kind"] == was["kind"] and not _makes_other(id, places[id][0]):
			continue
		touched[id] = true
		var gone := builder.node_of(id) as Node
		_mark(gone)
		builder.remove(id)
		_used.erase(id)
	_update(now, touched)
	_knows_fields = false
	_make_ground()
	return touched.keys()


func _place_all(thing: Dictionary, around: int, places: Dictionary) -> void:
	var id := int(thing["id"])
	places[id] = [thing, around]
	if not _paths.has(thing["kind"]):
		for part: Dictionary in thing["parts"]:
			_place_all(part, id, places)


## A use whose prefab or whose numbers changed is made again.
func _makes_other(id: int, thing: Dictionary) -> bool:
	return _used.has(id) and _used[id] != thing["parts"]


## This one stands; everything in it may still be missing, or be other.
func _update(thing: Dictionary, touched: Dictionary) -> void:
	var id := int(thing["id"])
	var was := builder.thing_of(id)
	var node := builder.node_of(id) as Node
	if was["name"] != thing.get("name", ""):
		builder.rename(id, thing.get("name", ""))
		touched[id] = true
	var before: Dictionary = (was["keys"] as Dictionary).duplicate()
	var keys: Dictionary = thing["keys"]
	var other := false
	for key: String in before:
		if not keys.has(key):
			builder.set_key(id, key, null)
			other = true
	for key: String in keys:
		if not before.has(key) or before[key] != keys[key]:
			builder.set_key(id, key, keys[key])
			other = true
	if other:
		touched[id] = true
		_mark(node)
		_physics.moved(node.get_parent() if node is CollisionShape3D else node)
	if _paths.has(thing["kind"]):
		return
	var order: Array = []
	var shuffled := false
	for part: Dictionary in thing["parts"]:
		var part_id := int(part["id"])
		if builder.node_of(part_id) == null:
			_mark(builder.build(_own_numbers(part), node) as Node)
			touched[part_id] = true
			shuffled = true
		else:
			_update(part, touched)
		order.append(builder.thing_of(part_id))
	if shuffled or not _same_order(was["parts"], order):
		(was["parts"] as Array).assign(order)
		_order(node, order)


func _same_order(a: Array, b: Array) -> bool:
	for index in b.size():
		if index >= a.size() or a[index]["id"] != b[index]["id"]:
			return false
	return a.size() == b.size()


## The nodes of the parts stand in the order of the document, behind what the scene of
## the thing brought itself. The ground is laid in that order.
func _order(node: Node, parts: Array) -> void:
	var at := node.get_child_count() - parts.size()
	for part: Dictionary in parts:
		var child := builder.node_of(int(part["id"])) as Node
		if child.get_index() != at:
			node.move_child(child, at)
			_mark(child)
		at += 1


# --- the ground ------------------------------------------------------------

func _mark(node: Node) -> void:
	_ground = _ground or is_ground(node)
	_scatter = _scatter or _holds(node, [KEEPS_OFF])


func _make_ground() -> void:
	if _ground:
		_listen()
		for field in fields():
			field.call(&"_queue_rebuild")
	if _ground or _scatter:
		_again()
	_ground = false
	_scatter = false


## Makes again what is laid on the ground or strewn over it, also what came before the
## field did: one after the other, once the ground itself is there.
func _again() -> void:
	_later.clear()
	_find_later(root)
	if _at_it:
		return
	_at_it = true
	var tree := root.get_tree()
	await tree.process_frame
	while not _later.is_empty():
		while _is_making():
			await tree.process_frame
		await Beurt.room(tree)
		var node: Variant = _later.pop_front()
		if is_instance_valid(node) and (node as Node).is_inside_tree():
			var began := Time.get_ticks_usec()
			(node as Node).call(&"_rebuild")
			Beurt.took(began)
	_at_it = false


func _find_later(node: Node) -> void:
	if node is Strooisel or node is Rij or node is Straat:
		_later.append(node)
	for child in node.get_children():
		_find_later(child)


func _listen() -> void:
	for field in fields():
		for what: StringName in [&"rebuilt", &"made"]:
			if not field.is_connected(what, ground_changed.emit):
				field.connect(what, ground_changed.emit)


func _holds(node: Node, groups: Array) -> bool:
	for group: StringName in groups:
		if node.is_in_group(group):
			return true
	for child in node.get_children():
		if _holds(child, groups):
			return true
	return false


func _in_group(group: StringName) -> Array[Node]:
	var found: Array[Node] = []
	if root != null and root.is_inside_tree():
		for node in root.get_tree().get_nodes_in_group(group):
			if root.is_ancestor_of(node):
				found.append(node)
	return found


func _gather(thing: Dictionary, found: Array[int]) -> void:
	found.append(int(thing["id"]))
	if not _used.has(int(thing["id"])):
		for part: Dictionary in thing["parts"]:
			_gather(part, found)
