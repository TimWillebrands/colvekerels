extends SceneTree
## The tracks of modules/muziek/stukken/ as files of the workshop, and back.
## tools/stukken_naar_wereld.slarp starts it; docs/werkplaats.md has the format.
##
##   -- schrijf FOLDER   writes a file for each track there, and soorten_stukken.slarp
##   -- terug FILE.json  makes tracks of what the workshop read (the things as JSON) and
##                       compares them with the .tres, value by value

const Orkest = preload("res://modules/muziek/orkest.gd")
const FOLDER := "res://modules/muziek/stukken"
const WIDTH := 132
## A file uses these names for where a thing stands.
const OTHER_NAME := {"act.scale": "mode", "control.curve": "bend"}
const KINDS := [
	["track", "res://modules/muziek/stuk.gd", "id", []],
	["act", "res://modules/muziek/bedrijf.gd", "label", ["track"]],
	["phrase", "res://modules/muziek/zin.gd", "id", ["act", "track"]],
	["part", "res://modules/muziek/partij.gd", "label", ["track"]],
	["control", "res://modules/muziek/sturing.gd", "", ["track"]],
	["sting", "res://modules/muziek/steek.gd", "", ["track"]],
]
## What the value of an export names, where that is no text of its own.
const NAMES := {
	"track.instruments": "instrument", "act.order": "phrase", "act.rest_order": "phrase", "part.instrument": "instrument",
	"part.singer": "stem", "part.line": "line", "part.phrases": "phrase", "control.instrument": "instrument", "sting.instrument": "instrument",
}
## Said by the things in it, or by the name.
const ELSEWHERE := [
	"track.id", "track.acts", "track.parts", "track.controls", "track.stingers", "track.ending_won", "track.ending_lost", "track.engine",
	"act.phrases", "act.rest_phrases", "act.bridge", "act.cadence", "act.pickup", "phrase.id", "phrase.lines", "phrase.lyrics",
]
const ACT_ROLES := {"flood": "phrases", "bridge": "bridge", "rest": "rest_phrases", "cadence": "cadence", "pickup": "pickup"}
const TRACK_ROLES := {"won": "ending_won", "lost": "ending_lost"}

var wrong: PackedStringArray = []
var values := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0] in ["schrijf", "terug"]:
		printerr("Expected: schrijf FOLDER, or terug FILE.json")
		quit(2)
		return
	if args[0] == "schrijf":
		_write_all(args[1])
	else:
		_compare_all(args[1])
	for line in wrong:
		printerr("[stukken] ", line)
	quit(0 if wrong.is_empty() else 1)


static func track_files() -> PackedStringArray:
	var out: PackedStringArray = []
	for file in DirAccess.get_files_at(FOLDER):
		if file.ends_with(".tres"):
			out.append(file.get_basename())
	out.sort()
	return out


# --- writing -----------------------------------------------------------------

func _write_all(folder: String) -> void:
	var made := {"soorten_stukken": _kinds()}
	for file in track_files():
		made[file] = _track(load("%s/%s.tres" % [FOLDER, file]) as Stuk)
	if not wrong.is_empty():
		return
	for file: String in made:
		var out := FileAccess.open(folder.path_join(file + ".slarp"), FileAccess.WRITE)
		if out == null or not out.store_string(made[file]):
			wrong.append("cannot write %s.slarp" % file)
			return
		out.close()
		print("[stukken] ", file, ".slarp")


func _track(stuk: Stuk) -> String:
	var parts: PackedStringArray = []
	if not stuk.engine.is_empty():
		var keys: PackedStringArray = []
		for parameter in stuk.engine:
			keys.append("%s %s" % [parameter, var_to_str(stuk.engine[parameter])])
		parts.append(_thing("engine", keys, [], 1))
	# A phrase that more acts play stands in the track, and each of them uses it.
	var times := {}
	for act in stuk.acts:
		for row: Array in _phrases(act, ACT_ROLES):
			times[row[1]] = int(times.get(row[1], 0)) + 1
	var shared := {}
	for act in stuk.acts:
		for row: Array in _phrases(act, ACT_ROLES):
			if times[row[1]] > 1 and not shared.has(row[1]):
				if shared.values().has(row[1].id):
					wrong.append("%s: two phrases that more acts play are called %s" % [stuk.id, row[1].id])
				shared[row[1]] = row[1].id
				parts.append(_phrase(row[1], "flood", 1))
	for act in stuk.acts:
		var held: PackedStringArray = []
		for row: Array in _phrases(act, ACT_ROLES):
			if shared.has(row[1]):
				held.append(_thing("use", _roled(["phrase " + _word(row[1].id)], row[0]), [], 2))
			else:
				held.append(_phrase(row[1], row[0], 2))
		parts.append(_thing("act " + _quoted(act.label), _keys("act", act), held, 1))
	for row: Array in _phrases(stuk, TRACK_ROLES):
		parts.append(_phrase(row[1], row[0], 1))
	var labels := {}
	for part in stuk.parts:
		labels[part.label] = int(labels.get(part.label, 0)) + 1
	for part in stuk.parts:
		var keys := _keys("part", part)
		var head := "part"
		# A name is there once; parts with the same label have it as a key.
		if labels[part.label] == 1 and part.label != "":
			head += " " + _quoted(part.label)
		elif part.label != "":
			keys.insert(0, "label " + _quoted(part.label))
		parts.append(_thing(head, keys, [], 1))
	for control in stuk.controls:
		parts.append(_thing("control", _keys("control", control), [], 1))
	for sting in stuk.stingers:
		parts.append(_thing("sting", _keys("sting", sting), [], 1))
	return _thing("track " + _word(stuk.id), _keys("track", stuk), parts, 0) + "\n"


## [role, phrase] of everything an act or a track plays.
static func _phrases(of: Resource, roles: Dictionary) -> Array:
	var out := []
	for role: String in roles:
		var value: Variant = of.get(roles[role])
		if value is Array:
			for zin: Zin in value:
				out.append([role, zin])
		elif value != null:
			out.append([role, value])
	return out


static func _roled(keys: PackedStringArray, role: String) -> PackedStringArray:
	if role != "flood":
		keys.append("role " + role)
	return keys


func _phrase(zin: Zin, role: String, deep: int) -> String:
	var lines: PackedStringArray = []
	for line in zin.lines:
		var keys: PackedStringArray = ["notes " + _list(_bars(zin.lines[line]))]
		if zin.lyrics.has(line):
			keys.append("lyrics " + _list(zin.lyrics[line]))
		lines.append(_thing("line " + _quoted(line), keys, [], deep + 1))
	for line in zin.lyrics:
		if not zin.lines.has(line):
			wrong.append("%s: words for '%s', which has no notes" % [zin.id, line])
	return _thing("phrase " + _quoted(zin.id), _roled([], role) + _keys("phrase", zin), lines, deep)


## The bars of a pattern, a text for each.
func _bars(text: String) -> PackedStringArray:
	if text == "":
		return []
	var out := text.split(" | ")
	for bar in out:
		if bar.contains("|") or bar != bar.strip_edges():
			wrong.append("this pattern has other spaces around its | than one: '%s'" % text)
	return out


## The exports that are not what the script has by itself.
func _keys(kind: String, of: Resource) -> PackedStringArray:
	var out: PackedStringArray = []
	var fresh: Resource = (of.get_script() as GDScript).new()
	for row in _exports(kind):
		var prop: String = row["name"]
		var value: Variant = of.get(prop)
		if value != fresh.get(prop):
			out.append("%s %s" % [_key(kind, prop), _value(kind, row, value)])
	return out


static func _key(kind: String, prop: String) -> String:
	return OTHER_NAME.get("%s.%s" % [kind, prop], prop)


static func _exports(kind: String) -> Array:
	var found: Array = KINDS.filter(func(row: Array) -> bool: return row[0] == kind)[0]
	return (load(found[1]) as GDScript).get_script_property_list().filter(func(row: Dictionary) -> bool:
		var full := "%s.%s" % [kind, row["name"]]
		return int(row["usage"]) & PROPERTY_USAGE_EDITOR and int(row["type"]) != TYPE_NIL and not full in ELSEWHERE and full != "part.label" and full != "act.label")


func _value(kind: String, row: Dictionary, value: Variant) -> String:
	var full := "%s.%s" % [kind, row["name"]]
	if full == "phrase.chords":
		return _list(_bars(value))
	if NAMES.has(full):
		if value is Array or value is PackedStringArray:
			return "[%s]" % " ".join(Array(value).map(_word_of))
		return _word_of(value)
	var words := _choices(row)
	if not words.is_empty():
		return words[value] if value is int else _word(value)
	match typeof(value):
		TYPE_STRING, TYPE_STRING_NAME:
			return _quoted(value)
		TYPE_PACKED_STRING_ARRAY:
			return _list(value)
		TYPE_PACKED_INT32_ARRAY:
			return "[%s]" % " ".join(Array(value).map(func(n: int) -> String: return str(n)))
		TYPE_PACKED_FLOAT32_ARRAY:
			# As short as 32 bits need.
			return "[%s]" % " ".join(Array(value).map(func(n: float) -> String: return var_to_str(PackedFloat32Array([n])).get_slice("(", 1).trim_suffix(")")))
		TYPE_INT, TYPE_FLOAT, TYPE_BOOL:
			return var_to_str(value)
	wrong.append("%s: no way to write %s" % [full, value])
	return ""


static func _choices(row: Dictionary) -> PackedStringArray:
	if int(row["hint"]) != PROPERTY_HINT_ENUM:
		return []
	return PackedStringArray(Array(str(row["hint_string"]).split(",")).map(func(entry: String) -> String: return entry.get_slice(":", 0).to_snake_case()))


## A resource with a file is called by it; an instrument has the same id.
func _word_of(value: Variant) -> String:
	if not value is Resource:
		return _word(value)
	var name := (value as Resource).resource_path.get_file().get_basename()
	if name == "" or (value.resource_path as String).contains("::") or name != str(value.id):
		wrong.append("'%s' has no file with its own name" % value.id)
	return _word(name)


func _word(name: String) -> String:
	if RegEx.create_from_string("^[A-Za-z_][A-Za-z0-9_.-]*$").search(name) == null:
		wrong.append("'%s' cannot be a word" % name)
	return name


static func _quoted(text: String) -> String:
	return "\"%s\"" % text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t")


static func _list(texts: PackedStringArray) -> String:
	return "[%s]" % " ".join(Array(texts).map(_quoted))


## A thing: its head, its keys on as many lines as they need, then what is in it.
static func _thing(head: String, keys: PackedStringArray, parts: PackedStringArray, deep: int) -> String:
	var out := "\t".repeat(deep).replace("\t", "  ") + "(" + head
	var inner := "  ".repeat(deep + 2)
	var used := out.length()
	for key in keys:
		if used + 2 + key.length() > WIDTH and used > inner.length() + 1:
			out += "\n" + inner
			used = inner.length()
		else:
			out += "  "
			used += 2
		if used + key.length() > WIDTH and key.contains(" [\""):
			key = _wrapped(key, used)
		out += key
		used = key.length() - key.rfind("\n") - 1 if key.contains("\n") else used + key.length()
	for part in parts:
		out += "\n" + part
	return out + ")"


## A long list of texts over more lines, each under the first.
static func _wrapped(key: String, from: int) -> String:
	var open := key.find("[") + 1
	var indent := " ".repeat(from + open)
	var texts := RegEx.create_from_string("\"(\\\\.|[^\"\\\\])*\"").search_all(key).map(func(found: RegExMatch) -> String: return found.get_string())
	var out := key.substr(0, open)
	var used := from + open
	for i in texts.size():
		if i > 0:
			if used + 1 + texts[i].length() > WIDTH:
				out += "\n" + indent
				used = indent.length()
			else:
				out += " "
				used += 1
		out += texts[i]
		used += texts[i].length()
	return out + "]"


# --- the kinds ---------------------------------------------------------------

func _kinds() -> String:
	var out := "; The kinds of things in a track, in the form of wereld/soorten.slarp. tools/stukken_naar_wereld.slarp writes\n" \
			+ "; this file from the exports in modules/muziek/. Do not change it here.\n"
	for row: Array in KINDS:
		var kind: String = row[0]
		var docs := _docs(row[1])
		out += "\n(kind %s  group track  shell %s  node \"Resource\"" % [kind, _quoted(row[1])]
		if row[2] != "":
			out += "  named " + row[2]
		if not (row[3] as Array).is_empty():
			out += "  in [%s]" % " ".join(row[3])
		out += "\n  help " + _quoted(docs[""])
		if kind == "part":
			out += "\n  (text label  default \"\"  help \"Its name, for a part that shares it with another part.\")"
		if kind == "phrase":
			out += "\n  " + _role(ACT_ROLES.keys() + TRACK_ROLES.keys(), "What it is in the act: one of its phrases, or what plays once on the way to the next act, in the lull, when a wave is beaten, or just before the flood. In the track itself: what plays when the match is won or lost.")
		var fresh: Resource = (load(row[1]) as GDScript).new()
		for export: Dictionary in _exports(kind):
			out += "\n  " + _field(kind, export, fresh.get(export["name"]), docs.get(export["name"], ""))
		out += ")\n"
	out += "\n(kind line  group track  in [phrase]\n  help \"A line of a phrase, which the parts that ask for it play. Its name is what they ask for.\"" \
			+ "\n  (list notes  default []  of text  help \"A text for each bar, in the notation of modules/muziek/patroon.gd. It starts over when the phrase is longer.\")" \
			+ "\n  (list lyrics  default []  of text  help %s))\n" % _quoted(_docs(KINDS[2][1])["lyrics"])
	out += "\n(kind use  group track  in [act]\n  help \"A phrase that stands in the track itself, because more than one act plays it.\"" \
			+ "\n  (ref phrase  to phrase)\n  " + _role(ACT_ROLES.keys(), "What it is in this act.") + ")\n"
	out += "\n(kind engine  group track  in [track]\n  help \"Where the engine's own effects stand before any control moves them. What is not there stands where the engine has it.\""
	for parameter: StringName in [&"delay_beats"] + Orkest.ENGINE_REST.keys():
		out += "\n  (number %s  help %s)" % [parameter, _quoted("The time of the delay in beats, instead of delay_time." if parameter == &"delay_beats" else "Without it %s." % var_to_str(Orkest.ENGINE_REST[parameter]))]
	return out + ")\n"


static func _role(words: Array, help: String) -> String:
	return "(choice role  of [%s]  default flood  help %s)" % [" ".join(words), _quoted(help)]


func _field(kind: String, row: Dictionary, value: Variant, help: String) -> String:
	var prop: String = row["name"]
	var full := "%s.%s" % [kind, prop]
	var hints := str(row["hint_string"])
	var words := _choices(row)
	var many := value is Array or typeof(value) >= TYPE_PACKED_BYTE_ARRAY
	var sort := "number"
	var tail := ""
	if NAMES.has(full):
		sort = "list" if many else "ref"
		tail = ("  of ref" if many else "") + "  to " + NAMES[full]
	elif not words.is_empty():
		sort = "choice"
		tail = "  of [%s]" % " ".join(words)
	elif full == "phrase.chords" or value is PackedStringArray:
		sort = "list"
		tail = "  of text"
	elif many:
		sort = "list"
		tail = "  of number"
	elif value is String or value is StringName:
		sort = "text"
	elif value is bool:
		sort = "switch"
	elif int(row["hint"]) == PROPERTY_HINT_RANGE:
		var bounds := Array(hints.split(",")).filter(func(bound: String) -> bool: return bound.is_valid_float())
		if value is int:
			bounds = bounds.map(func(bound: String) -> String: return str(int(bound)))
		elif prop == "length":
			bounds[1] = "8.0"  # The tracks have notes of 6 steps, past the 4 of the slider in partij.gd.
		tail = "  from %s  to %s  step %s" % [bounds[0], bounds[1], bounds[2] if bounds.size() > 2 else "1"]
	elif value is int:
		tail = "  step 1"
	var out := "(%s %s" % [sort, _key(kind, prop)]
	if _key(kind, prop) != prop:
		out += "  prop " + _quoted(prop)
	if sort != "ref":
		out += "  default " + _value(kind, row, value)
	out += tail
	if hints.contains("suffix:"):
		out += "  unit " + _quoted(hints.get_slice("suffix:", 1).get_slice(",", 0))
	return out + ("  help " + _quoted(help) if help != "" else "") + ")"


## The comments of a script: export -> text, and "" -> its first paragraph.
static func _docs(path: String) -> Dictionary:
	var docs := {}
	var held: PackedStringArray = []
	var own := RegEx.create_from_string("^@export.*?\\bvar (\\w+)")
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("##"):
			held.append(line.trim_prefix("##").strip_edges())
			continue
		var found := own.search(line)
		if found != null:
			docs[found.get_string(1)] = " ".join(held).strip_edges()
		elif not held.is_empty() and not docs.has(""):
			docs[""] = "\n".join(held).split("\n\n")[0].replace("\n", " ")
		held.clear()
	return docs


# --- and back ----------------------------------------------------------------

func _compare_all(file: String) -> void:
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not read is Dictionary:
		wrong.append("no JSON in " + file)
		return
	for name in track_files():
		if not read.has(name):
			wrong.append("%s is not there" % name)
			continue
		values = 0
		_same(name, _stuk(read[name]), load("%s/%s.tres" % [FOLDER, name]))
		print("[stukken] ", name, " back: ", values, " values")


## The track that a file says. A thing is {"kind", "name", "keys", "parts"}.
func _stuk(data: Dictionary) -> Stuk:
	var stuk := _made("track", data) as Stuk
	stuk.id = data["name"]
	var shared := {}
	for thing: Dictionary in data["parts"]:
		match thing["kind"]:
			"engine":
				for key: String in thing["keys"]:
					stuk.engine[StringName(key)] = float(thing["keys"][key])
			"phrase":
				var zin := _zin(thing)
				var role: String = thing["keys"].get("role", "flood")
				if TRACK_ROLES.has(role):
					stuk.set(TRACK_ROLES[role], zin)
				else:
					shared[thing["name"]] = zin
			"part":
				var part := _made("part", thing) as Partij
				part.label = thing["keys"].get("label", thing["name"])
				stuk.parts.append(part)
			"control":
				stuk.controls.append(_made("control", thing))
			"sting":
				stuk.stingers.append(_made("sting", thing))
			"act":
				var act := _made("act", thing) as Bedrijf
				act.label = thing["name"]
				for held: Dictionary in thing["parts"]:
					var zin: Zin = shared[held["keys"]["phrase"]] if held["kind"] == "use" else _zin(held)
					var prop: String = ACT_ROLES[held["keys"].get("role", "flood")]
					if act.get(prop) is Array:
						act.get(prop).append(zin)
					else:
						act.set(prop, zin)
				stuk.acts.append(act)
	return stuk


func _zin(thing: Dictionary) -> Zin:
	var zin := _made("phrase", thing) as Zin
	zin.id = thing["name"]
	for line: Dictionary in thing["parts"]:
		zin.lines[StringName(line["name"])] = " | ".join(line["keys"]["notes"])
		if line["keys"].has("lyrics"):
			zin.lyrics[StringName(line["name"])] = PackedStringArray(line["keys"]["lyrics"])
	return zin


func _made(kind: String, thing: Dictionary) -> Resource:
	var script := load(KINDS.filter(func(row: Array) -> bool: return row[0] == kind)[0][1]) as GDScript
	var made: Resource = script.new()
	for row in _exports(kind):
		var prop: String = row["name"]
		var key := _key(kind, prop)
		if not thing["keys"].has(key):
			continue
		var value: Variant = thing["keys"][key]
		var full := "%s.%s" % [kind, prop]
		var words := _choices(row)
		if full == "phrase.chords":
			made.set(prop, " | ".join(value))
		elif full == "track.instruments":
			for name: String in value:
				made.get(prop).append(load("res://modules/muziek/klanken/%s.tres" % name))
		elif full == "part.singer":
			made.set(prop, load("res://modules/muziek/stemmen/%s.tres" % value))
		elif not words.is_empty() and int(row["type"]) == TYPE_INT:
			made.set(prop, words.find(value))
		else:
			made.set(prop, type_convert(value, row["type"]))
	return made


func _same(where: String, a: Variant, b: Variant) -> void:
	values += 1
	if typeof(a) != typeof(b):
		wrong.append("%s: %s is not %s" % [where, a, b])
	elif a is Resource and b is Resource and (b as Resource).resource_path.contains("::"):
		_same_exports(where, a, b)
	elif a is Stuk and b is Stuk:
		_same_exports(where, a, b)
	elif a is Array and (a.size() == b.size()):
		if not a.is_same_typed(b):
			wrong.append("%s: other types" % where)
		for i in a.size():
			_same("%s.%d" % [where, i], a[i], b[i])
	elif a != b:
		wrong.append("%s: %s is not %s" % [where, a, b])


func _same_exports(where: String, a: Resource, b: Resource) -> void:
	if a.get_script() != b.get_script():
		wrong.append("%s: another script" % where)
		return
	for row in (b.get_script() as GDScript).get_script_property_list():
		if int(row["usage"]) & PROPERTY_USAGE_STORAGE:
			_same("%s.%s" % [where, row["name"]], a.get(row["name"]), b.get(row["name"]))
