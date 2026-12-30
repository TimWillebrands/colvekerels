extends RefCounted
## The kinds of `wereld/soorten.slarp` as the builder needs them: what to make for
## a thing, and how a value of the document becomes one of Godot.
##
## A kind comes in as the request `kinds` gives it: {"kind": "dijk", "shell": ...,
## "node": ..., "fields": [{"sort": "number", "name": "crest", "default": ...}]}.
## A prefab is in that answer too; what one makes is a plain folder here.

const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")

const LETTERS := "res://sfeer/papier/letters/"

## Kind -> {"name", "keys", "params": {name -> {"sort", "name", "prop", "keys"}}, "named", "node"}
var _kinds := {}
## Kind -> a fresh object of it, whose values are the defaults.
var _fresh := {}
## Kind -> an object of it as Godot makes it, and {property -> its row of get_property_list()}
var _bares := {}
var _properties := {}
## The script of a kind -> the one that is made in its place.
var _instead := {}


func _init(kinds: Array, instead := {}) -> void:
	_instead = instead
	for kind: Dictionary in kinds:
		if kind.has("path"):
			continue
		var params := {}
		for field: Dictionary in kind["fields"]:
			params[field["name"]] = {"sort": field["sort"], "name": field["name"], "prop": field.get("prop", field["name"]), "keys": field}
		_kinds[kind["kind"]] = {"name": kind["kind"], "keys": kind, "params": params,
				"named": kind.get("named", ""), "node": kind.get("node", "")}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for made: Variant in _fresh.values() + _bares.values():
			if made is Node:
				(made as Node).free()


func has(kind: String) -> bool:
	return _kinds.has(kind)


func of(kind: String) -> Dictionary:
	return _kinds[kind]


func names() -> Array:
	return _kinds.keys()


## A new node or resource of this kind, with the defaults of the kind on it.
func make(kind: String) -> Object:
	var made := _bare(kind)
	for param: Dictionary in _kinds[kind]["params"].values():
		# Where the kind and Godot do not agree, the kind counts.
		if param["keys"].has("default") and property(kind, param["prop"]) != {}:
			var wanted: Variant = value_of(kind, param, param["keys"]["default"])
			if not _same(wanted, made.get(param["prop"])):
				made.set(param["prop"], wanted)
	return made


## What this property is when nobody says anything.
func default_of(kind: String, prop: String) -> Variant:
	if not _fresh.has(kind):
		_fresh[kind] = make(kind)
	var value: Variant = (_fresh[kind] as Object).get(prop)
	return value.duplicate() if value is Array or value is Dictionary else value


## The row of get_property_list() for a property, or {}.
func property(kind: String, prop: String) -> Dictionary:
	if not _properties.has(kind):
		var rows := {}
		var bare := _bare(kind)
		for row in bare.get_property_list():
			rows[row["name"]] = row
		_bares[kind] = bare
		_properties[kind] = rows
	return _properties[kind].get(prop, {})


## A value of the document as this property takes it.
func value_of(kind: String, param: Dictionary, value: Variant) -> Variant:
	var row := property(kind, param["prop"])
	match int(row["type"]):
		TYPE_FLOAT:
			return float(value)
		TYPE_INT:
			if param["sort"] == "choice":
				return _enum_values(row, param)[(param["keys"]["of"] as Array).find(value)]
			return int(value)
		TYPE_BOOL:
			return bool(value)
		TYPE_STRING:
			return str(value)
		TYPE_STRING_NAME:
			return StringName(str(value))
		TYPE_OBJECT:
			return resource(param["keys"]["to"], str(value))
		TYPE_ARRAY:
			# A copy of the one that is there keeps the type of what may be in it.
			var list: Array = (_bares[kind].get(param["prop"]) as Array).duplicate()
			list.clear()
			for entry: Variant in value:
				list.append(_plain(entry, list.get_typed_builtin()))
			return list
		TYPE_PACKED_STRING_ARRAY:
			return PackedStringArray(value)
		TYPE_PACKED_VECTOR3_ARRAY:
			return PackedVector3Array((value as Array).map(Plaats.vector))
		TYPE_DICTIONARY:
			var pairs: Dictionary = (_bares[kind].get(param["prop"]) as Dictionary).duplicate()
			pairs.clear()
			for pair: Array in value:
				pairs[pair[0]] = PackedStringArray(pair[1]) if pair[1] is Array else pair[1]
			return pairs
	return _plain(value, int(row["type"]))


## The resource that a word names.
static func resource(to: String, word: String) -> Resource:
	if word == "":
		return null
	var path := path_of(to, word)
	if path == "":
		push_error("[bouwer] there is no %s called '%s'" % [to, word])
		return null
	return load(path)


## Its file, or "". A scene in sfeer/ goes before the model it is made of.
static func path_of(to: String, word: String) -> String:
	var paths: Array = []
	match to:
		"model":
			paths = ["res://sfeer/%s.tscn" % word, "res://modellen/%s.glb" % word]
		"letter":
			paths = [LETTERS + word + ".tres", LETTERS + word + ".ttf", LETTERS + word + ".otf"]
		"kaart":
			paths = ["res://veldtochten/%s.jpg" % word]
		"campaign":
			paths = ["res://veldtochten/%s.tres" % word]
	for path: String in paths:
		if ResourceLoader.exists(path):
			return path
	return ""


func _bare(kind: String) -> Object:
	var keys: Dictionary = _kinds[kind]["keys"]
	var shell := str(_instead.get(keys.get("shell", ""), keys.get("shell", "")))
	if shell.ends_with(".tscn"):
		return (load(shell) as PackedScene).instantiate()
	var made: Object = ClassDB.instantiate(StringName(str(keys["node"])))
	if shell != "":
		made.set_script(load(shell))
	return made


## The number behind each word of an enum: "Add:0,Highest:1" or "Add,Highest".
func _enum_values(row: Dictionary, param: Dictionary) -> Array:
	var values := []
	if int(row["hint"]) == PROPERTY_HINT_ENUM:
		for entry in str(row["hint_string"]).split(","):
			values.append(int(entry.get_slice(":", 1)) if entry.contains(":") else values.size())
	else:
		values = range((param["keys"]["of"] as Array).size())
	return values


func _plain(value: Variant, type: int) -> Variant:
	match type:
		TYPE_VECTOR2:
			return Vector2(value[0], value[1])
		TYPE_VECTOR2I:
			return Vector2i(int(value[0]), int(value[1]))
		TYPE_VECTOR3:
			return Plaats.vector(value)
		TYPE_COLOR:
			return Color(value[0], value[1], value[2], value[3] if (value as Array).size() > 3 else 1.0)
		TYPE_RECT2:
			return Rect2(value[0], value[1], value[2], value[3])
		TYPE_NODE_PATH:
			return NodePath(str(value))
		TYPE_STRING_NAME:
			return StringName(str(value))
	return value


## Colours stand in the list with four decimals: that is no other default.
func _same(a: Variant, b: Variant) -> bool:
	if a is Color and b is Color:
		return Vector4(a.r - b.r, a.g - b.g, a.b - b.b, a.a - b.a).length() < 0.0002
	if a is float and b is float:
		return is_equal_approx(a, b)
	if (a is Vector2 or a is Vector3) and typeof(a) == typeof(b):
		return a.is_equal_approx(b)
	return typeof(a) == typeof(b) and a == b
