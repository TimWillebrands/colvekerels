extends SceneTree
## Writes wereld/soorten.slarp; tools/schrijf_soorten.slarp starts it. The test
## tests/wereld_soorten.gd asks `text()` too, and compares.

const Tekst = preload("res://tools/schrijf_soorten_tekst.gd")
const Lezer = preload("res://tests/wereld_lezer.gd")
const Soorten = preload("res://modules/werkplaats/bouwer_soorten.gd")

const OUT := "res://wereld/soorten.slarp"
const BY_HAND := "res://tools/schrijf_soorten_zelf.slarp"

## Pieces of bouwdoos/ by what they are for. A piece that is not here stops the tool.
const GROUPS := {
	"grond": ["dijk", "golving", "heuvel", "pad", "sloot", "veld", "water", "zee", "keienweg", "plein", "straat"],
	"groei": ["begroeiing", "strooisel", "rij", "op_grond"],
	"bouw": ["blok", "huis", "model", "muur", "schip", "steektrap", "steiger", "toren", "wenteltrap", "samen", "doorzicht"],
	"merk": ["aanleg", "aansluiting", "ader", "agendaplek", "bouwdak", "bouwverbod", "bouwwerk", "geestenbron", "have", "kegelveld",
			"kiempunt", "nestplek", "oefenpop", "slaper", "startplek", "bordje"],
	"ding": ["etensbel", "gildetafel", "kaarttafel", "korpsklok", "kroniek", "lesbord", "praatvat", "prater", "tijdenbord", "tochtpoort"],
	"licht": ["stadslicht"],
}
## What other pieces are made of, and no piece itself. baan.gd is the kind `place`.
const NO_PIECE: PackedStringArray = ["kit", "metsel", "landvorm", "baan"]
## Scenes of sfeer/ that are part of others. The hours are the light of a level.
const NO_SCENE: PackedStringArray = ["uur_basis", "lens", "zweefsel"]
## A Path3D that needs no line: these have a middle and a radius.
const NO_LINE: PackedStringArray = ["heuvel", "golving"]
const HOURS: PackedStringArray = ["nacht", "ochtend", "schemer", "stormnacht", "veennacht", "zeeochtend"]
## The workshop is no part of a level.
const NO_MODULE: PackedStringArray = ["werkplaats"]
## A module whose name a level has too: a level is a kind as well, so they would clash.
const MODULE_NAME := {"muziekkamer": "muziekkamer_module"}
## Kinds of a script that is neither: script, group, the property that the name goes
## to, and the exports it has (none named: all).
const OTHERS := {
	"place": ["res://bouwdoos/baan.gd", "level", "", [&""]],
	"rules": ["res://core/match.gd", "level", "", []],
	"story": ["res://modules/veldtocht/hoofdstuk.gd", "level", "", [&"title", &"place", &"intro", &"won_text", &"lost_text"]],
	"golf": ["res://modules/golven/golf.gd", "level", "label", []],
	"groep": ["res://modules/golven/golf_groep.gd", "level", "", []],
	"agendapunt": ["res://modules/agenda/agendapunt.gd", "level", "id", []],
	"campaign": ["res://modules/veldtocht/veldtocht_verhaal.gd", "campaign", "id", []],
	"hoofdstuk": ["res://modules/veldtocht/hoofdstuk.gd", "campaign", "id", [&"map_at", &"ruleset", &"requires", &"advance_points", &"advance_team_points"]],
	"peil": ["res://modules/veldtocht/peil.gd", "campaign", "id", []],
}
## A name that a file already uses for something else (docs/werkplaats.md), or that
## says it better there.
const OTHER_NAME := {"rij.turn": "turned", "hoofdstuk.ruleset": "level"}
## A text that names something: kind.property -> what.
const NAMES := {
	"groep.kind": "geest", "geestenbron.kind": "geest", "nestplek.kind": "geest", "oefenpop.kind": "geest", "slaper.kind": "geest",
	"bouwwerk.kind": "bouwsel", "muziek.track": "track", "praatvat.voice": "stem", "prater.voice": "stem", "praatvat.mood": "gemoed",
	"prater.mood": "gemoed", "campaign.hub": "level", "campaign.peil_at_start": "", "hoofdstuk.ruleset": "level",
}
## What the document says by where a thing stands: the level of an arena is the one it is in.
const SAID_ELSEWHERE: PackedStringArray = ["arena.level"]
const CLASS_NAMES := {"PackedScene": "model", "Font": "letter", "Texture2D": "kaart", "Veldtocht": "campaign"}
## A list of resources that are things of their own.
const PARTS := {"Golf": "golf", "GolfGroep": "groep", "Agendapunt": "agendapunt", "Hoofdstuk": "hoofdstuk", "Peil": "peil"}
## Kind.property -> [from, to], where a level goes further than the slider of the
## export. A file may not hold a value outside its range.
const WIDER := {"heuvel.radius": [1.0, 200.0], "heuvel.top": [0.0, 200.0], "veld.cell": [0.25, 4.0],
		"begroeiing.water_margin": [-2.0, 20.0], "nacht.ground_mist_height": [-10.0, 20.0]}
## Where the names of each `to` are: a folder and an ending.
const FOLDERS := {
	"model": [["res://sfeer", ".tscn"], ["res://modellen", ".glb"]],
	"letter": [["res://sfeer/papier/letters", ".tres"], ["res://sfeer/papier/letters", ".ttf"], ["res://sfeer/papier/letters", ".otf"]],
	"kaart": [["res://veldtochten", ".jpg"]],
	"campaign": [["res://veldtochten", ".tres"]],
	"track": [["res://modules/muziek/stukken", ".tres"]],
	"stem": [["res://modules/muziek/stemmen", ".tres"]],
	"gemoed": [["res://modules/muziek/gemoederen", ".tres"]],
	"geest": [["res://modules/geesten/soorten", ".tres"]],
	"bouwsel": [["res://modules/bouwsels", ".tscn"], ["res://modules/torens", ".tscn"]],
}
const RESERVED: PackedStringArray = ["at", "yaw", "turn", "scale", "basis", "way", "curve"]

static var problems: PackedStringArray = []


func _initialize() -> void:
	var made := text()
	for problem in problems:
		printerr("[soorten] ", problem)
	if not problems.is_empty():
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute("res://wereld")
	FileAccess.open(OUT, FileAccess.WRITE).store_string(made)
	print("[soorten] %d kinds in %s" % [made.count("\n(kind "), OUT])
	quit()


static func text() -> String:
	problems.clear()
	var by_hand := FileAccess.get_file_as_string(BY_HAND)
	var taken := {}
	for thing: Dictionary in Lezer.new().read_text(by_hand, BY_HAND):
		taken[thing["name"]] = true
	var out := PackedStringArray(["; Every kind of thing that can be in the document, with its numbers.\n;"
			+ "\n; tools/schrijf_soorten.slarp writes this file from the exports of bouwdoos/, sfeer/ and"
			+ "\n; modules/, and from tools/schrijf_soorten_zelf.slarp. Do not change it here.\n"])
	out.append(_heading("what a level and a campaign are made of"))
	for name: String in OTHERS:
		_add(out, taken, name, OTHERS[name][0], OTHERS[name][1], OTHERS[name][2], OTHERS[name][3])
	for group: String in GROUPS:
		out.append(_heading("pieces: " + group))
		for name: String in GROUPS[group]:
			if not taken.has(name):
				_add(out, taken, name, "res://bouwdoos/%s.gd" % name, group)
	for name in _files("res://bouwdoos", ".gd"):
		if not taken.has(name) and not name in NO_PIECE:
			problems.append("bouwdoos/%s.gd is in no group of tools/schrijf_soorten.gd" % name)
	out.append(_heading("scenes of sfeer/"))
	for name in _files("res://sfeer", ".tscn"):
		if not name in NO_SCENE:
			_add(out, taken, name, "res://sfeer/%s.tscn" % name, "uur" if name in HOURS else "ding")
	out.append(_heading("modules, for `rules`"))
	for name in DirAccess.get_directories_at("res://modules"):
		var shell := "res://modules/%s/%s.tscn" % [name, name]
		if not name in NO_MODULE and ResourceLoader.exists(shell):
			_add(out, taken, MODULE_NAME.get(name, name), shell, "module")
	out.append(_heading("names"))
	out.append(_names())
	out.append(_heading("by hand"))
	out.append(by_hand.strip_edges() + "\n")
	return "\n".join(out)


static func _heading(title: String) -> String:
	return "; %s %s\n" % ["-".repeat(60), title]


static func _files(folder: String, ending: String) -> PackedStringArray:
	var names: PackedStringArray = []
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(ending):
			names.append(name.trim_suffix(ending))
	return names


## What a word can be, for each `to` that is not in the document itself.
static func _names() -> String:
	var lines := PackedStringArray(["(kind namen  group namen  help \"No thing: the words that a ref may be, by what it is `to`.\""])
	for to: String in FOLDERS:
		var words: PackedStringArray = []
		for place: Array in FOLDERS[to]:
			for name in _files(place[0], place[1]):
				# Of the folders of modules only what can be built or named.
				if not name in words and name != "bouwsels" and name != "torens" and not (to == "model" and name in NO_SCENE + HOURS):
					words.append(name)
		words.sort()
		lines.append("  (choice %s of [%s])" % [to, " ".join(words)])
	return "\n".join(lines) + ")\n"


static func _add(out: PackedStringArray, taken: Dictionary, name: String, shell: String, group: String, named := "", only: Array = []) -> void:
	if taken.has(name):
		problems.append("there are two kinds '%s'" % name)
		return
	taken[name] = true
	var fresh: Object = null
	var script: Script = null
	if shell.ends_with(".tscn"):
		fresh = (load(shell) as PackedScene).instantiate()
		script = fresh.get_script()
	else:
		script = load(shell)
		fresh = ClassDB.instantiate(script.get_instance_base_type())
		fresh.set_script(script)
	var docs := _docs(script)
	var line := "(kind %s  group %s  shell %s" % [name, group, Tekst.quoted(shell)]
	if not shell.ends_with(".tscn"):
		line += "  node \"%s\"" % script.get_instance_base_type()
	if fresh is Path3D and not name in NO_LINE:
		line += "  line true"
	if named != "":
		line += "  named " + named
	var lines := PackedStringArray([line])
	if docs.has(""):
		lines.append("  help " + Tekst.quoted(docs[""]))
	var stays: PackedStringArray = []
	for row in script.get_script_property_list() if script != null else []:
		var prop := str(row["name"])
		var full := "%s.%s" % [name, prop]
		if not (int(row["usage"]) & PROPERTY_USAGE_EDITOR) or int(row["type"]) in [TYPE_NIL, TYPE_CALLABLE] or prop == named \
				or (not only.is_empty() and not StringName(prop) in only) or full in SAID_ELSEWHERE:
			continue
		var param := _param(full, row, fresh.get(prop), docs.get(prop, ""))
		if param == "":
			stays.append(prop)
		else:
			lines.append("  " + param)
	lines[-1] += ")"
	if not stays.is_empty():
		lines.append("  ; not in the document, it stays in Godot: %s" % ", ".join(stays))
	out.append("\n".join(lines) + "\n")
	if fresh is Node:
		(fresh as Node).free()


## One number of a kind, or "" when a file cannot say it.
static func _param(full: String, row: Dictionary, value: Variant, help: String) -> String:
	var prop := str(row["name"])
	var type: int = row["type"]
	var hint: int = row["hint"]
	var hints := str(row["hint_string"])
	var key: String = OTHER_NAME.get(full, prop)
	if key in RESERVED:
		problems.append("%s: a file uses this name for something else" % full)
	var param := {"sort": "", "keys": {}}
	var tail := ""
	if NAMES.has(full) and NAMES[full] != "":
		param["sort"] = "ref"
		tail = "  to " + NAMES[full]
	elif hint == PROPERTY_HINT_ENUM and type in [TYPE_STRING, TYPE_INT]:
		param["sort"] = "choice"
		var words := Array(hints.split(",")).map(func(entry: String) -> String: return entry.get_slice(":", 0).to_snake_case().replace(" ", "_"))
		param["keys"]["of"] = words
		tail = "  of [%s]" % " ".join(words)
	else:
		match type:
			TYPE_BOOL:
				param["sort"] = "switch"
			TYPE_STRING, TYPE_STRING_NAME:
				param["sort"] = "text"
			TYPE_INT, TYPE_FLOAT:
				param["sort"] = "number"
				param["keys"]["whole"] = type == TYPE_INT
				if hint == PROPERTY_HINT_RANGE:
					tail = _range(full, hints, type == TYPE_FLOAT)
				elif type == TYPE_INT:
					tail = "  step 1"
			TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_VECTOR3, TYPE_COLOR:
				param["sort"] = "list"
				tail = "  of number"
			TYPE_PACKED_STRING_ARRAY:
				param["sort"] = "list"
				tail = "  of text"
			TYPE_DICTIONARY:
				if hints != "" and not hints.ends_with(":") or value.values().any(func(entry: Variant) -> bool: return entry is Object):
					return ""
				param["sort"] = "list"
				tail = "  of row"
			TYPE_ARRAY:
				param["sort"] = "list"
				if hints.contains("/") and hints.contains(":"):
					var held := hints.get_slice(":", hints.get_slice_count(":") - 1)
					return "(list %s  of %s%s)" % [key, PARTS[held], _help(help)] if PARTS.has(held) else ""
				if not int(hints.get_slice(":", 0)) in [TYPE_RECT2, TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH]:
					return ""
				tail = "  of row" if int(hints.get_slice(":", 0)) == TYPE_RECT2 else "  of text"
			TYPE_OBJECT:
				if not CLASS_NAMES.has(hints):
					return ""
				var to: String = CLASS_NAMES[hints]
				if value != null and Soorten.path_of(to, Tekst.word(value)) != (value as Resource).resource_path:
					return ""
				param["sort"] = "ref"
				tail = "  to " + to
			_:
				return ""
	var written := Tekst.value(value, param)
	if param["sort"] == "ref" and full == "campaign.hub":
		written = ""
	var line := "(%s %s" % [param["sort"], key]
	if key != prop:
		line += "  prop \"%s\"" % prop
	if param["sort"] in ["choice", "ref", "list"]:
		line += tail
		tail = ""
	if written != "":
		line += "  default " + written
	line += tail
	var unit := _unit(prop, type, hints, help)
	if unit != "":
		line += "  unit " + Tekst.quoted(unit)
	return line + _help(help) + ")"


static func _help(help: String) -> String:
	return "  help " + Tekst.quoted(help) if help != "" else ""


static func _range(full: String, hints: String, real: bool) -> String:
	var parts := Array(hints.split(",")).filter(func(part: String) -> bool: return part.is_valid_float())
	var from := float(parts[0])
	var to := float(parts[1])
	if WIDER.has(full):
		from = minf(from, WIDER[full][0])
		to = maxf(to, WIDER[full][1])
	var line := "  from " + Tekst.number(from, real)
	if not hints.contains("or_greater"):
		line += "  to " + Tekst.number(to, real)
	return line + "  step " + (Tekst.number(float(parts[2]), real) if parts.size() > 2 else "1")


static func _unit(prop: String, type: int, hints: String, help: String) -> String:
	if type == TYPE_COLOR:
		return "colour"
	if hints.contains("suffix:"):
		return hints.get_slice("suffix:", 1).get_slice(",", 0)
	if prop.ends_with("_seconds") or help.begins_with("Seconds"):
		return "s"
	if help.begins_with("Metres a second"):
		return "m/s"
	if prop.ends_with("_metres") or help.begins_with("Metres"):
		return "m"
	return "degrees" if help.begins_with("Degrees") else ""


## The comments in a script and in those it extends: export -> text, and "" -> what
## the script itself is, its first paragraph.
static func _docs(script: Script) -> Dictionary:
	var docs := {}
	var own := RegEx.create_from_string("^@export.*?\\bvar (\\w+)")
	while script != null:
		var held: PackedStringArray = []
		var told := false
		for line in FileAccess.get_file_as_string(script.resource_path).split("\n"):
			if line.begins_with("##"):
				held.append(line.trim_prefix("##").strip_edges())
				continue
			var found := own.search(line)
			if found != null and not docs.has(found.get_string(1)):
				docs[found.get_string(1)] = " ".join(held).strip_edges()
			elif not told and not held.is_empty():
				told = true
				if not docs.has(""):
					docs[""] = "\n".join(held).split("\n\n")[0].replace("\n", " ")
			held.clear()
		script = script.get_base_script()
	return docs
