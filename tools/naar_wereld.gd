extends SceneTree
## Writes the levels and the campaign of wereld/ from the scenes; see
## tools/naar_wereld.slarp. Godot loads the scenes, so every value is the one that
## the game has. The comments come from the scripts that first made the levels.

const Tekst = preload("res://tools/schrijf_soorten_tekst.gd")
const Lezer = preload("res://tests/wereld_lezer.gd")
const Soorten = preload("res://modules/werkplaats/bouwer_soorten.gd")
const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")
const Bouwer = preload("res://modules/werkplaats/bouwer.gd")

const WIDE := 130
## File -> its name, and what the converter does not find in a script.
const LEVELS := {
	"thuis/korpshuis": "The house of the Grafelijk Korps at Medemblik, where players wait, pick a hat and a campaign, and race up to the bell.",
	"thuis/proefbaan": "The test range: every system of the campaign with no match around it.",
	"thuis/muziekkamer": "The music room: the music of the match with nothing around it.",
	"veldtochten/wiron/duinen": "",
	"veldtochten/wiron/stroe": "",
	"veldtochten/wiron/wiron": "",
}
## Written first, before where a thing stands.
const FIRST: PackedStringArray = ["model", "kind", "title", "text", "size", "radius"]
const BEFORE_PLACE: PackedStringArray = ["model", "kind", "title", "text"]
## Comments on the script itself, which say nothing about the level.
const ABOUT_THE_SCRIPT: PackedStringArray = ["lane, its line, and the height of its dike"]

var _kinds: Soorten
var _bouwer: Bouwer
var _by_shell := {}
var _problems: PackedStringArray = []
var _campaign: Resource
var _names := {}   # the nodes of the scene at hand: index -> name


func _initialize() -> void:
	var things := Lezer.new().read_kinds("res://wereld/soorten.slarp")
	_kinds = Soorten.new(things)
	_bouwer = Bouwer.new(things)
	for name: String in _kinds.names():
		var kind := _kinds.of(name)
		if name != "story" and name != "namen":
			_by_shell[kind["keys"].get("shell", kind["node"])] = name
	_campaign = load("res://veldtochten/wiron.tres")
	for path: String in LEVELS:
		_write(path, _level(path))
	_write("veldtochten/wiron/veldtocht", _campaign_file())
	for problem in _problems:
		printerr("[naar_wereld] ", problem)
	quit(0 if _problems.is_empty() else 1)


func _write(path: String, text: String) -> void:
	var file := "res://wereld/%s.slarp" % path
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	FileAccess.open(file, FileAccess.WRITE).store_string(text)
	print("[naar_wereld] %s: %d lines" % [file, text.count("\n")])


# --- a level ---------------------------------------------------------------

func _level(path: String) -> String:
	var name := path.get_file()
	var notes := _notes(name)
	var out := PackedStringArray()
	for line: String in notes[""][1] if notes.has("") else [LEVELS[path]]:
		out.append(("; " + line).strip_edges())
	out.append("(level " + name)
	for chapter: Hoofdstuk in _campaign.get(&"chapters"):
		if chapter.id == name:
			_story(out, chapter)
	var rules := load("res://rulesets/%s.tscn" % name) as PackedScene
	out.append_array(_nodes(rules.get_state(), "rules", {}))
	if ResourceLoader.exists("res://levels/%s.tscn" % name):
		out.append("")
		out.append_array(_nodes((load("res://levels/%s.tscn" % name) as PackedScene).get_state(), "place", notes))
	out[-1] += ")"
	return "\n".join(out) + "\n"


func _story(out: PackedStringArray, chapter: Resource) -> void:
	var pairs := []
	for prop: String in _kinds.of("story")["params"]:
		pairs.append([prop, Tekst.quoted(str(chapter.get(prop)))])
	_put(out, 1, "(story", pairs, true)
	out[-1] += ")"
	out.append("")


## The lines of a scene: its root is `kind`. A scene names its nodes in any order,
## as long as the parent comes first.
func _nodes(state: SceneState, kind: String, notes: Dictionary) -> PackedStringArray:
	var below := {}   # index -> those of its parts
	var last := {}    # path -> index of the last node there: levels/wiron.tscn has two of one name
	_names = {}
	for index in state.get_node_count():
		var name := str(state.get_node_name(index))
		if index > 0:
			var parent: int = last[str(state.get_node_path(index, true))]
			var beside: Array = below.get_or_add(parent, [])
			var number := 2
			while beside.any(func(other: int) -> bool: return _names[other] == name):
				name = str(state.get_node_name(index)) + str(number)
				number += 1
				print("[naar_wereld] a second %s is now %s" % [state.get_node_path(index), name])
			beside.append(index)
		_names[index] = name
		last[str(state.get_node_path(index))] = index
	return _node(state, 0, kind, below, notes, 0)


func _node(state: SceneState, index: int, kind: String, below: Dictionary, notes: Dictionary, deep: int) -> PackedStringArray:
	var out := PackedStringArray()
	var node := _values(state, index)
	var name: String = _names[index]
	var head := "(" + kind
	if index == 0:
		node.erase("ruleset")
	elif name != _bouwer.default_name(kind):
		head += " " + Tekst.quoted(name)
	if deep == 1 and kind == "map":
		out.append("")
	# A heading belongs to a folder of the level itself.
	if deep > 0 and notes.has(name) and (deep == 1 or not notes[name][0]):
		for line: String in notes[name][1]:
			out.append("  ".repeat(deep + 1) + "; " + line)
		notes.erase(name)
	var parts := PackedStringArray()
	var place := {}
	if node.has("transform"):
		place = _place(state, index, node["transform"], below)
	_put(out, deep + 1, head, _pairs(kind, node, parts, deep + 2, place))
	out.append_array(parts)
	for child: int in below.get(index, []):
		var own := _kind_of(state, child, _values(state, child))
		out.append_array(_node(state, child, own, below, notes, deep + 1))
	out[-1] += ")"
	return out


## A turn in whole degrees is a little off from the four decimals of the scenes. What
## lies far out in a turned folder would then shift, so such a folder keeps its nine
## numbers.
func _place(state: SceneState, index: int, transform: Transform3D, below: Dictionary) -> Dictionary:
	var keys := Plaats.keys_of(transform)
	var said := Plaats.transform_of(keys)
	for at in _spots(state, index, below):
		var off := (transform * at - said * at).abs()
		if maxf(off.x, maxf(off.y, off.z)) > 0.00008:
			print("[naar_wereld] %s keeps its basis: %s would shift a part %.6f m" % [state.get_node_path(index), keys, off.length()])
			for key in ["yaw", "turn", "scale"]:
				keys.erase(key)
			keys["basis"] = Plaats.rows_of(transform.basis)
			break
	return keys


## Where everything below a node stands, seen from that node.
func _spots(state: SceneState, index: int, below: Dictionary) -> PackedVector3Array:
	var spots := PackedVector3Array()
	for child: int in below.get(index, []):
		var at: Transform3D = _values(state, child).get("transform", Transform3D())
		spots.append(at.origin)
		for spot in _spots(state, child, below):
			spots.append(at * spot)
	return spots


func _values(state: SceneState, index: int) -> Dictionary:
	var values := {}
	for place in state.get_node_property_count(index):
		values[str(state.get_node_property_name(index, place))] = state.get_node_property_value(index, place)
	return values


func _kind_of(state: SceneState, index: int, values: Dictionary) -> String:
	var shell := str(state.get_node_type(index))
	if state.get_node_instance(index) != null:
		shell = state.get_node_instance(index).resource_path
	elif values.has("script"):
		shell = (values["script"] as Script).resource_path
	if not _by_shell.has(shell):
		_problems.append("%s: there is no kind for %s" % [state.get_node_path(index), shell])
	return _by_shell.get(shell, "map")


## What a thing says: [key, value] for each, without what its kind says already.
## Resources that are things of their own come in `parts`, as lines.
func _pairs(kind: String, values: Dictionary, parts: PackedStringArray, deep: int, place := {}) -> Array:
	var said := {}
	var params: Dictionary = _kinds.of(kind)["params"]
	var by_prop := {}
	for param: Dictionary in params.values():
		by_prop[param["prop"]] = param
	for prop: String in values:
		var value: Variant = values[prop]
		if prop in ["script", "transform"] or (kind == "arena" and prop == "level"):
			continue
		if prop == "curve":
			place.merge(Plaats.keys_of_curve(value))
			continue
		if prop == "shape":
			if value is BoxShape3D:
				said["size"] = Tekst.list(_row((value as BoxShape3D).size))
			else:
				said["points"] = Tekst.list(Array((value as ConvexPolygonShape3D).points).map(_row))
			continue
		if not by_prop.has(prop):
			_problems.append("%s has no '%s'" % [kind, prop])
			continue
		var param: Dictionary = by_prop[prop]
		var held: Variant = param["keys"].get("of")
		if param["sort"] == "list" and (held is String or held is StringName) and _kinds.has(str(held)):
			for entry: Resource in value:
				_resource(parts, str(held), entry, deep)
			continue
		if _alike(value, _kinds.default_of(kind, prop)):
			continue
		var row := _kinds.property(kind, prop)
		var written := {"sort": param["sort"], "keys": param["keys"].duplicate()}
		written["keys"]["whole"] = int(row["type"]) == TYPE_INT
		said[param["name"]] = Tekst.value(value, written)
		if param["sort"] == "number":
			_check_range(kind, param, value)
		if value is Resource and Soorten.path_of(param["keys"]["to"], said[param["name"]]) != (value as Resource).resource_path:
			_problems.append("'%s' is not %s" % [said[param["name"]], (value as Resource).resource_path])
	var pairs := []
	for key in BEFORE_PLACE:
		if said.has(key):
			pairs.append([key, said[key]])
	for key: String in Plaats.KEYS + Plaats.LINE_KEYS:
		if place.has(key):
			pairs.append([key, Tekst.any(place[key])])
	for key in params:
		if said.has(key) and not key in BEFORE_PLACE:
			pairs.append([key, said[key]])
	return pairs


func _resource(out: PackedStringArray, kind: String, held: Resource, deep: int) -> void:
	var values := {}
	for param: Dictionary in _kinds.of(kind)["params"].values():
		values[param["prop"]] = held.get(param["prop"])
	if kind == "hoofdstuk":
		values["ruleset"] = str(values["ruleset"]).get_file().get_basename()
	var head := "(" + kind
	var named := str(_kinds.of(kind)["named"])
	if named != "":
		head += " " + Tekst.quoted(str(held.get(named)))
	var parts := PackedStringArray()
	var pairs := _pairs(kind, values, parts, deep + 1)
	_put(out, deep, head, pairs)
	out.append_array(parts)
	out[-1] += ")"


## A line with a thing, and more lines when it gets too long: not closed.
func _put(out: PackedStringArray, deep: int, head: String, pairs: Array, each := false) -> void:
	var line := "  ".repeat(deep) + head
	for pair: Array in pairs:
		var next := "  %s %s" % pair
		var text_line: bool = str(pair[1]).length() > 60 and str(pair[1]).begins_with("\"")
		if line.strip_edges() != head and (each or text_line or line.length() + next.length() > WIDE):
			out.append(line)
			line = "  ".repeat(deep + 1) + next.strip_edges()
		else:
			line += next
	out.append(line)


func _check_range(kind: String, param: Dictionary, value: float) -> void:
	var keys: Dictionary = param["keys"]
	if value < float(keys.get("from", -INF)) - 0.00001 or value > float(keys.get("to", INF)) + 0.00001:
		print("[naar_wereld] out of range: %s %s %s is not from %s to %s" % [kind, param["name"], value, keys.get("from"), keys.get("to")])


func _alike(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(a - b) < 0.0000005
	if a is Color and b is Color:
		return a.is_equal_approx(b)
	if a is Resource and b is Resource:
		return a.resource_path == b.resource_path and a.resource_path != ""
	if (a is String or a is StringName) and (b is String or b is StringName):
		return str(a) == str(b)
	return typeof(a) == typeof(b) and a == b


func _row(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


# --- the campaign ----------------------------------------------------------

func _campaign_file() -> String:
	var out := PackedStringArray(["; The campaign: the difficulties to choose from, and the chapters in the order of the",
			"; story. What is told of a chapter stands in its level."])
	var values := {}
	for param: Dictionary in _kinds.of("campaign")["params"].values():
		values[param["prop"]] = _campaign.get(param["prop"])
	values["hub"] = str(values["hub"]).get_file().get_basename()
	var parts := PackedStringArray()
	var pairs := _pairs("campaign", values, parts, 1)
	_put(out, 0, "(campaign " + str(_campaign.get(&"id")), pairs, true)
	out.append_array(parts)
	out[-1] += ")"
	return "\n".join(out) + "\n"


# --- comments --------------------------------------------------------------

## From the script that made a level: "" -> its plan, and the name of a node -> the
## comment that stands before it, as [is it a heading, its lines]. Only what stands right before a line that makes a
## node by its name.
func _notes(name: String) -> Dictionary:
	var notes := {}
	var path := "res://levels/%s/maak_baan.slarp" % name
	if not FileAccess.file_exists(path):
		return notes
	var lines := FileAccess.get_file_as_string(path).split("\n")
	var plan := PackedStringArray()
	var in_plan := false
	var held := PackedStringArray()
	var heading := false
	var maker := RegEx.create_from_string("^\\s*\\((?:group|heuvel|dijk|pad|sloot|node|prop|marker|strew|vein|ban)[^\"]*k (?:\"[^\"]*\" )?\"([A-Za-z0-9]+)\"")
	var row := RegEx.create_from_string("^\\s*\\[\\[\"([A-Za-z0-9]+)\"")
	for line in lines:
		if line.contains("seen from above"):
			in_plan = true
		if in_plan and not line.begins_with(";"):
			in_plan = false
		if in_plan:
			plan.append(line.trim_prefix(";").trim_prefix(" ").strip_edges(false))
			continue
		if line.begins_with("    ") and line.strip_edges().begins_with(";"):
			var words := line.strip_edges().trim_prefix(";").strip_edges().lstrip("- ")
			if held.is_empty():
				heading = line.contains("; ----")
			if not words in ABOUT_THE_SCRIPT:
				held.append(words)
			continue
		if held.is_empty() or line.strip_edges() == "" or line.contains("(each-row"):
			continue
		var found := maker.search(line)
		if found == null:
			found = row.search(line)
		if found != null and not notes.has(found.get_string(1)):
			notes[found.get_string(1)] = [heading, held.duplicate()]
		held.clear()
	if not plan.is_empty():
		notes[""] = [true, plan]
	return notes
