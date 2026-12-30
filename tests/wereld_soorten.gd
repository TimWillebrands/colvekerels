extends SceneTree
## wereld/soorten.slarp against the exports it is written from: the text is what
## tools/schrijf_soorten.gd would write now, every default is the one that Godot has,
## and everything in the levels is of a known kind, with known keys and values in
## range. Prints WERELD_SOORTEN PASS or FAIL: why.
##
##   godot --headless --path . --script res://tests/wereld_soorten.gd

const Lezer = preload("res://tests/wereld_lezer.gd")
const Soorten = preload("res://modules/werkplaats/bouwer_soorten.gd")
const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")
const Schrijf = preload("res://tools/schrijf_soorten.gd")

const HEADS: PackedStringArray = ["level", "prefab", "track", "campaign"]

var _problems: PackedStringArray = []
var _kinds: Soorten
var _words := {}
var _reader := Lezer.new()
var _things := 0
var _values := 0


func _initialize() -> void:
	var there := FileAccess.get_file_as_string("res://wereld/soorten.slarp").split("\n")
	var now := Schrijf.text().split("\n")
	_problems.append_array(Schrijf.problems)
	for index in maxi(there.size(), now.size()):
		var a := there[index] if index < there.size() else "(nothing)"
		var b := now[index] if index < now.size() else "(nothing)"
		if a != b:
			_problems.append("soorten.slarp:%d is not what the exports say; run tools/schrijf_soorten.slarp\n  there: %s\n  now:   %s" % [index + 1, a.left(150), b.left(150)])
			break
	_kinds = Soorten.new(_reader.read_kinds("res://wereld/soorten.slarp"))
	_reader.read_folder("res://wereld")
	_problems.append_array(_reader.problems)
	for param: Dictionary in _kinds.of("namen")["params"].values():
		_words[param["name"]] = param["keys"]["of"]
	_words["level"] = _reader.files.values().filter(func(thing: Dictionary) -> bool: return thing["kind"] == "level").map(func(thing: Dictionary) -> Variant: return StringName(thing["name"]))
	var numbers := 0
	for name: String in _kinds.names():
		if name != "namen":
			numbers += _check_kind(name)
	for path: String in _reader.files:
		# What a track is made of has kinds of its own, which no export describes.
		if _reader.files[path]["kind"] in ["level", "campaign", "prefab"]:
			_check_thing(_reader.files[path], path)
	print("[wereld] %d kinds with %d numbers; %d things with %d values" % [_kinds.names().size(), numbers, _things, _values])
	print("WERELD_SOORTEN PASS" if _problems.is_empty() else "WERELD_SOORTEN FAIL: " + "; ".join(_problems.slice(0, 12)))
	quit(0 if _problems.is_empty() else 1)


## Every number of a kind is a property, and those of a script have its default.
func _check_kind(name: String) -> int:
	var bare := _kinds._bare(name)
	var script: Script = bare.get_script()
	var own := {}
	for row in script.get_script_property_list() if script != null else []:
		own[row["name"]] = true
	for param: Dictionary in _kinds.of(name)["params"].values():
		var full := "%s.%s" % [name, param["name"]]
		if str(param["name"]) in Plaats.KEYS + Plaats.LINE_KEYS:
			_problems.append("%s has a name that a file uses for something else" % full)
		if name == "vorm":
			continue
		if _kinds.property(name, param["prop"]).is_empty():
			_problems.append("%s: Godot has no such property" % full)
			continue
		if not param["keys"].has("default"):
			continue
		_check_value(full, param, param["keys"]["default"])
		if own.has(param["prop"]):
			var wanted: Variant = _kinds.value_of(name, param, param["keys"]["default"])
			if not _kinds._same(wanted, bare.get(param["prop"])):
				_problems.append("%s: the default is %s, not %s" % [full, bare.get(param["prop"]), wanted])
	var count: int = _kinds.of(name)["params"].size()
	if bare is Node:
		(bare as Node).free()
	return count


func _check_thing(thing: Dictionary, path: String) -> void:
	_things += 1
	var kind: String = thing["kind"]
	var here := "%s/%s" % [path, thing["name"] if thing["name"] != "" else kind]
	if _kinds.has(kind):
		var params: Dictionary = _kinds.of(kind)["params"]
		for key: String in thing["keys"]:
			_values += 1
			if params.has(key):
				_check_value("%s.%s" % [here, key], params[key], thing["keys"][key])
			elif not key in Plaats.KEYS + Plaats.LINE_KEYS:
				_problems.append("%s has no '%s'" % [here, key])
	elif not kind in HEADS:
		_problems.append("%s: there is no kind '%s'" % [here, kind])
	for part: Dictionary in thing["parts"]:
		_check_thing(part, here)


func _check_value(here: String, param: Dictionary, value: Variant) -> void:
	var keys: Dictionary = param["keys"]
	var good := false
	match str(param["sort"]):
		"number":
			good = (value is int or value is float) and value >= keys.get("from", -INF) and value <= keys.get("to", INF)
		"switch":
			good = value is bool
		"text":
			good = value is String
		"choice":
			good = value is StringName and value in keys["of"]
		"ref":
			good = value is StringName and value in _words[str(keys["to"])]
		"list":
			good = value is Array
	if not good:
		_problems.append("%s: %s is no good %s" % [here, value, param["sort"]])
