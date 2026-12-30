extends "res://core/module.gd"
## Checks the web every player grows on (modules/aanwas/groeiweb.tres) and the
## looks it lends the doll. It needs no match, only the resources:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/oefenbaan.tscn --with=test:res://tests/web_module.gd
##
## One web, six starts, one for every class. Every node is reached from every
## start; each class but the Ratelaar, a guest between two others, has three masters at 10 to 12 points, and no other class
## comes to them sooner. De Hoge Boog, a section between two classes, has one more master, and its
## big node (Uittreding) is near to both. It is a web, not a bundle of spokes: no dead ends, any
## one link may go and all still hangs together, and who holds one master has
## the next one near. Every key is read by some module or stands in docs/spelontwerp.md,
## where it is promised. Every node shows on the doll, no two big ones the
## same, and nothing sits on top of the head. A doll takes any set of nodes
## without an error and shows every trimming of it.
## Prints WEB PASS or WEB FAIL and exits 0 or 1.

const CLASSES := "res://modules/ambachten/ambachten.tscn"
const DESIGN := "res://docs/spelontwerp.md"
const SEED := 20
## Nodes of the section between two classes: the fewest and the most points to them for the nearest two.
const SECTION := {"uittreding": [5, 8], "oog_van_de_storm": [10, 12]}
## Random sets of nodes given to the doll of every class.
const DOLLS := 12
## Nothing may hang over the middle of the head: metres around it, and above
## this height, by the model's own measures.
const HEAD_RADIUS := 0.12
const HEAD_TOP := 1.84

## Hears what the engine complains of.
class Ears extends Logger:
	var heard: Array[String] = []

	func _log_error(function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		heard.append("%s: %s" % [function, rationale if rationale != "" else code])


var _failed := false
var _web: Groeiweb = load("res://modules/aanwas/groeiweb.tres")
var _kinds: Array = []


func _module_start() -> void:
	var classes := (load(CLASSES) as PackedScene).instantiate()
	_kinds = classes.get(&"ambachten")
	_shape()
	_weave()
	_masters()
	_keys()
	await _looks()
	classes.free()
	print("WEB FAIL" if _failed else "WEB PASS")
	get_tree().quit(1 if _failed else 0)


func _shape() -> void:
	var ids := {}
	var starts := {}
	var count := {}
	for knoop in _web.nodes:
		ids[knoop.id] = knoop
		count[knoop.size] = int(count.get(knoop.size, 0)) + 1
		if knoop.size == "start":
			starts[knoop.start_for] = knoop.id
	_expect("every node has its own id", ids.size() == _web.nodes.size(), ids.size())
	_expect("about 160 nodes, 16 of them masters", absi(ids.size() - 160) <= 10 and count["meester"] == 16 and count["groot"] == 16, count)
	var without := _kinds.filter(func(kind: Resource) -> bool: return not starts.has(kind.get("id")))
	_expect("a start for each of six classes", _kinds.size() == 6 and starts.size() == 6 and without.is_empty(), starts)
	var loose: Array[String] = []
	for kind: Resource in _kinds:
		for id: String in ids:
			if ids[id].size != "start" and _web.route(kind.get("id"), id).is_empty():
				loose.append("%s from %s" % [id, kind.get("id")])
	_expect("every class can come to every node", loose.is_empty(), loose)
	var labels := {}
	for knoop in _web.nodes:
		labels[knoop.label] = true
	_expect("no two nodes share a name", labels.size() == _web.nodes.size(), labels.size())


## How well it hangs together.
func _weave() -> void:
	var near := {}
	var pairs: Array[Array] = []
	for knoop in _web.nodes:
		for other in knoop.links:
			pairs.append([knoop.id, other])
			(near.get_or_add(knoop.id, []) as Array).append(other)
			(near.get_or_add(other, []) as Array).append(knoop.id)
	var ends := near.keys().filter(func(id: String) -> bool: return (near[id] as Array).size() < 2)
	_expect("no dead ends", ends.is_empty(), ends)
	_expect("half as many links again as nodes", pairs.size() >= _web.nodes.size() * 1.5, pairs.size())
	var threads: Array[Array] = []
	for pair in pairs:
		if _reached(near, pair[0], pair).size() != near.size():
			threads.append(pair)
	_expect("any one link may go", threads.is_empty(), threads)
	# From one master to the nearest other: a few points, not back to the start.
	var worst := 0
	for knoop in _web.nodes:
		if knoop.size == "meester":
			var steps := _reached(near, knoop.id, [])
			var nearest := 99
			for other in _web.nodes:
				if other.size == "meester" and other != knoop:
					nearest = mini(nearest, steps[other.id])
			worst = maxi(worst, nearest)
	_expect("the next master is near", worst <= 5, "%d points at most" % worst)


## Steps to all that can be reached from a node without the link `cut`.
func _reached(near: Dictionary, from: String, cut: Array) -> Dictionary:
	var steps := {from: 0}
	var todo: Array[String] = [from]
	while not todo.is_empty():
		var here: String = todo.pop_front()
		for other: String in near[here]:
			if not steps.has(other) and not (cut.has(here) and cut.has(other)):
				steps[other] = int(steps[here]) + 1
				todo.append(other)
	return steps


## The three masters on the web's edge that lie straight out from a class's start.
func _own_masters(kind: String) -> Array[String]:
	var start: Webknoop = _web.nodes.filter(func(n: Webknoop) -> bool: return n.start_for == kind)[0]
	var found: Array[String] = []
	for knoop in _web.nodes:
		if knoop.size == "meester" and absf(knoop.position.angle_to(start.position)) < PI / 5.0:
			found.append(knoop.id)
	return found


func _masters() -> void:
	var taken := {}
	for kind: Resource in _kinds:
		var near: Array[String] = []
		for knoop in _web.nodes:
			if knoop.size == "meester":
				var points := _web.route(kind.get("id"), knoop.id).size()
				if points < 10:
					_expect("no short cut to %s" % knoop.id, false, points)
		var reach := func(id: String) -> int: return _web.route(kind.get("id"), id).size()
		near = _own_masters(kind.get("id"))
		_expect("%s has three masters of its own at 10 to 12 points" % kind.get("id"), near.size() == 3 and near.all(func(id: String) -> bool: return reach.call(id) <= 12), near.map(reach))
		for id in near:
			taken[id] = true
	_expect("and they are all different", taken.size() == 15, taken.size())
	for id: String in SECTION:
		var ways := {}
		for kind: Resource in _kinds:
			ways[kind.get("id")] = _web.route(kind.get("id"), id).size()
		var near: Array = ways.values()
		near.sort()
		_expect("%s lies between two classes" % id, near[1] >= SECTION[id][0] and near[1] <= SECTION[id][1] and near[-1] >= near[0] + 3, ways)
	var seen := {}
	for master: String in taken:
		var knoop: Webknoop = _web.nodes.filter(func(n: Webknoop) -> bool: return n.id == master)[0]
		seen[str(knoop.mods)] = true
	_expect("no two masters give the same", seen.size() == taken.size(), seen.size())


func _keys() -> void:
	var source := FileAccess.get_file_as_string(DESIGN) + _scripts("res://modules")
	var in_core := _core_keys()
	var unread: Array[String] = []
	var silent: Array[String] = []
	for knoop in _web.nodes:
		if knoop.mods.is_empty() or knoop.description == "":
			silent.append(knoop.id)
		for key: String in knoop.mods:
			# Or read by its first half: "bouw.toren_" + which.
			var half := key.left(key.rfind("_") + 1)
			var read := source.contains('"%s"' % key) or source.contains("`%s`" % key) \
					or (half != "" and source.contains('"%s"' % half)) or in_core.any(func(known: String) -> bool: return key.match(known))
			if not read and not unread.has(key):
				unread.append(key)
	_expect("every node gives something and says what", silent.is_empty(), silent)
	_expect("every key has a reader or is promised in the design", unread.is_empty(), unread)


## The keys that the core reads. It names them with _ for the first dot.
func _core_keys() -> Array[String]:
	var keys: Array[String] = []
	var towers := Kern.make(&"SlarpTowers")
	for told: String in [towers.team_names(), towers.player_names(),
			Kern.make(&"SlarpSupply").bonus_names(), Kern.make(&"SlarpMobs").bonus_names(),
			Kern.make(&"SlarpStroke").bonus_names(), Kern.make(&"SlarpMinds").bonus_names()]:
		for key in Kern.names(told):
			keys.append(".".join(key.split("_", true, 1)))
	for key in Kern.names(towers.kind_names()):
		keys.append("toren.*." + key)
	return keys


## The text, without comments, of every script that could read a key: not those that hand it out.
func _scripts(folder: String) -> String:
	var text := ""
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			for line in FileAccess.get_file_as_string(folder.path_join(file)).split("\n"):
				if not line.strip_edges().begins_with("#"):
					text += line + "\n"
	for inner in DirAccess.get_directories_at(folder):
		if inner != "aanwas" and inner != "ambachten":
			text += _scripts(folder.path_join(inner))
	return text


func _looks() -> void:
	var ears := Ears.new()
	OS.add_logger(ears)
	var dice := RandomNumberGenerator.new()
	dice.seed = SEED
	var bare: Array[String] = []
	var big := {}
	for knoop in _web.nodes:
		if knoop.size == "start":
			continue
		if knoop.shows.is_empty():
			bare.append(knoop.id)
		if knoop.size == "groot" or knoop.size == "meester":
			big[str(knoop.shows.keys().filter(func(dress: String) -> bool: return float(knoop.shows[dress]) >= 1.0))] = true
	_expect("every node has a look", bare.is_empty(), bare)
	_expect("no two big nodes or masters show the same", big.size() == 32, big.size())
	for kind: Resource in _kinds:
		var wrong: Array[String] = []
		for turn in DOLLS:
			var held: Array[String] = []
			for knoop in _web.nodes:
				# The last doll wears the whole web.
				if turn == DOLLS - 1 or dice.randf() < 0.05 * (turn + 1):
					held.append(knoop.id)
			var doll := (kind.get("look") as PackedScene).instantiate() as Node3D
			add_child(doll)
			var traits := _web.traits_of(held)
			traits["face"] = turn + 1
			doll.call(&"show_traits", traits)
			await get_tree().process_frame
			var parts: Array = doll.call(&"look")["parts"]
			var trimmings: Dictionary = doll.get(&"trimmings")
			for dress: String in trimmings:
				for part: String in trimmings[dress]:
					var lent: bool = traits["shows"].has(dress)
					if lent != parts.has(part) and not (doll.get(&"kit") as PackedStringArray).has(part):
						wrong.append("%s of %s" % [part, dress])
					elif lent and _over_the_head(doll, part):
						wrong.append("%s is on top of the head" % part)
			doll.queue_free()
		_expect("a doll of the %s wears any set of nodes" % kind.get("id"), wrong.is_empty(), wrong)
	_expect("none of it raises an error", ears.heard.is_empty(), ears.heard)
	OS.remove_logger(ears)


## Whether a part has a corner above the crown of the head: the hat's place.
func _over_the_head(doll: Node3D, part: String) -> bool:
	var root := doll.find_child(part, true, false) as Node3D
	if root == null:
		return false
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for mesh: MeshInstance3D in meshes:
		for corner in mesh.mesh.get_faces():
			var at := doll.global_transform.affine_inverse() * (mesh.global_transform * corner)
			if at.y > HEAD_TOP and Vector2(at.x, at.z).length() < HEAD_RADIUS:
				return true
	return false


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[web] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true
