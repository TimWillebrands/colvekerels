extends RefCounted
## A small reader of the files in wereld/, apart from the real one in
## slarp/werkplaats/: it checks that one, and the tools and tests use it. It gives
## things as the request `made` does, with prefabs filled in, and a definition is a
## thing too: {"id", "kind", "name", "at", "keys", "parts"}.
##
##   var reader := Lezer.new()
##   reader.read_folder("res://wereld")      # `files`: path -> thing
##   reader.made("veldtochten/wiron/stroe")

## Whose name is a word: a definition, and the number of a kind.
const HEADS: PackedStringArray = ["prefab", "level", "track", "campaign", "kind", "note",
		"number", "switch", "choice", "text", "ref", "list"]

var files := {}
var problems: PackedStringArray = []

var _next := 1
var _tokens: Array = []   # [sort, value, line]; sort is "(", ")", "[", "]", "text", "word" or "number"
var _here := 0
var _path := ""
var _scanner := RegEx.create_from_string("\\s+|;[^\\n]*|\"(?:[^\"\\\\]|\\\\.)*\"|[()\\[\\]]|[^\\s()\\[\\]\";]+")


func read_folder(folder: String) -> void:
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".slarp"):
			var path := folder.path_join(name)
			for thing: Dictionary in read_text(FileAccess.get_file_as_string(path), path.trim_prefix("res://wereld/").trim_suffix(".slarp")):
				files[path.trim_prefix("res://wereld/").trim_suffix(".slarp")] = thing
	for name in DirAccess.get_directories_at(folder):
		read_folder(folder.path_join(name))


## The kinds of a file such as wereld/soorten.slarp, as the request `kinds` gives them.
func read_kinds(path: String) -> Array:
	var kinds: Array = []
	for thing: Dictionary in read_text(FileAccess.get_file_as_string(path), path):
		var fields: Array = []
		for part: Dictionary in thing["parts"]:
			fields.append({"sort": part["kind"], "name": part["name"]}.merged(part["keys"]))
		kinds.append({"kind": thing["name"], "fields": fields}.merged(thing["keys"]))
	return kinds


## Every form of a text.
func read_text(text: String, path := "text") -> Array:
	_path = path
	_tokens = []
	_here = 0
	var line := 1
	var end := 0
	for found in _scanner.search_all(text):
		if found.get_start() != end:
			_fault(line, "cannot read this")
		end = found.get_end()
		var part := found.get_string()
		var first := part.unicode_at(0)
		if part.strip_edges() == "" or first == 59:
			pass
		elif part in ["(", ")", "[", "]"]:
			_tokens.append([part, part, line])
		elif first == 34:
			_tokens.append(["text", part.substr(1, part.length() - 2).c_unescape(), line])
		elif part.is_valid_float():
			_tokens.append(["number", part.to_float() if part.contains(".") or part.contains("e") else part.to_int(), line])
		else:
			_tokens.append(["word", part, line])
		line += part.count("\n")
	if end != text.length():
		_fault(line, "cannot read this")
	var things := []
	while _here < _tokens.size():
		if _sort() != "(":
			_fault(_tokens[_here][2], "a thing begins with (")
			return things
		things.append(_thing(path + ":"))
	return things


## The thing of a file, with every prefab that it uses filled in.
func made(path: String) -> Dictionary:
	return _filled(files[path], {}, [])


func level(name: String) -> Dictionary:
	for path: String in files:
		if files[path]["kind"] == "level" and files[path]["name"] == name:
			return made(path)
	return {}


# --- reading ---------------------------------------------------------------

func _sort(ahead := 0) -> String:
	return _tokens[_here + ahead][0] if _here + ahead < _tokens.size() else ""


func _take() -> Variant:
	_here += 1
	return _tokens[_here - 1][1] if _here <= _tokens.size() else null


func _thing(above: String) -> Dictionary:
	var line: int = _tokens[_here][2]
	_take()
	if _sort() != "word":
		_fault(line, "a kind is missing")
		_here = _tokens.size()
		return {}
	var thing := {"id": _next, "kind": _take(), "name": "", "keys": {}, "parts": []}
	_next += 1
	if _sort() == "text" or (_sort() == "word" and thing["kind"] in HEADS):
		thing["name"] = _take()
	var top := above.ends_with(":")
	thing["at"] = above if top else above + str(thing["name"] if thing["name"] != "" else thing["kind"])
	if top and thing["kind"] == "prefab" and _sort() == "[":
		var row: Array = _value()
		for index in range(0, row.size(), 2):
			thing["numbers"] = thing.get("numbers", {})
			thing["numbers"][str(row[index])] = row[index + 1]
	while _sort() == "word":
		var key := str(_take())
		if thing["keys"].has(key):
			_fault(line, "%s stands there twice" % key)
		thing["keys"][key] = _value()
	var taken := {}
	while _sort() == "(":
		var part := _thing(thing["at"] + ("" if top else "/"))
		if part.is_empty():
			return thing
		if part["name"] != "" and taken.has(part["name"]) and thing["kind"] != "kind":
			_fault(line, "two parts are called '%s'" % part["name"])
		taken[part["name"]] = true
		thing["parts"].append(part)
	if _sort() != ")":
		_fault(line, "%s does not end" % thing["kind"])
		_here = _tokens.size()
	_take()
	return thing


func _value() -> Variant:
	if _sort() == "[":
		_take()
		var list := []
		while _sort() != "]" and _sort() != "" and _sort() != "(" and _sort() != ")":
			list.append(_value())
		if _sort() != "]":
			_fault(_tokens[mini(_here, _tokens.size() - 1)][2], "a list does not end")
		_take()
		return list
	if _sort() == "word":
		var word := str(_take())
		# A StringName, so that a word is not taken for a text that reads the same.
		return word == "true" if word in ["true", "false"] else StringName(word)
	if _sort() in ["text", "number"]:
		return _take()
	_fault(_tokens[mini(_here, _tokens.size() - 1)][2], "a value is missing")
	return null


func _fault(line: int, why: String) -> void:
	problems.append("%s:%d: %s" % [_path, line, why])


# --- prefabs ---------------------------------------------------------------

func _prefab(name: String) -> Dictionary:
	for path: String in files:
		if files[path]["name"] == name and files[path]["kind"] in ["prefab", "level"]:
			return files[path]
	return {}


## With `numbers` for the words that stand for them, and new ids for what a prefab makes.
func _filled(thing: Dictionary, numbers: Dictionary, inside: Array) -> Dictionary:
	var out := {"id": thing["id"], "kind": thing["kind"], "name": thing["name"], "at": thing["at"], "keys": {}, "parts": []}
	if not inside.is_empty():
		out["id"] = _next
		_next += 1
	for key: String in thing["keys"]:
		out["keys"][key] = _number(thing["keys"][key], numbers)
	for part: Dictionary in thing["parts"]:
		out["parts"].append(_filled(part, numbers, inside))
	var used := _prefab(thing["kind"])
	if not used.is_empty():
		if thing["kind"] in inside:
			problems.append("%s: %s holds itself" % [thing["at"], thing["kind"]])
			return out
		var own: Dictionary = used.get("numbers", {}).duplicate()
		for key: String in out["keys"]:
			if own.has(key):
				own[key] = out["keys"][key]
		for part: Dictionary in used["parts"]:
			out["parts"].append(_filled(part, own, inside + [thing["kind"]]))
	return out


func _number(value: Variant, numbers: Dictionary) -> Variant:
	if value is Array:
		return (value as Array).map(func(entry: Variant) -> Variant: return _number(entry, numbers))
	return numbers[str(value)] if value is StringName and numbers.has(value) else value
