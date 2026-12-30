extends RefCounted
## A track of the document (the `thing` of a look) as the conductor takes it: a Stuk. Beside
## it which thing each phrase and each part is, because the sheet speaks in ids.
##
## What is wrong in a track stays silent here: a word that says nothing plays nothing, and an
## instrument without a file is not in it.

const KLANKEN := "res://modules/muziek/klanken/%s.tres"
const STEMMEN := "res://modules/muziek/stemmen/%s.tres"
const Speelplan = preload("res://modules/muziek/speelplan.gd")
const Rol = Speelplan.Rol
## The keys that have another name in the script.
const OTHER := {"act.mode": "scale", "control.bend": "curve"}
const ROLES := {"flood": Rol.SPEL, "bridge": Rol.BRUG, "rest": Rol.RUST, "cadence": Rol.CADENS, "pickup": Rol.OPMAAT}

var stuk := Stuk.new()
## The ids of the parts, in the order of the track.
var parts: Array[int] = []
## Of each act its id; the endings of the track have the id of the track itself.
var acts: Array[int] = []
var track_id := -1
## [act id, phrase id] -> [act, Rol, Zin]
var verses: Dictionary[Array, Array] = {}

static var _choices: Dictionary = {}   # script -> {property: its words}


func _init(thing: Dictionary) -> void:
	track_id = int(thing["id"])
	_fill(stuk, "track", thing["keys"])
	stuk.id = thing.get("name", "")
	stuk.instruments.assign(_loaded(thing["keys"].get("instruments", []), KLANKEN))
	var shared := {}
	var last := 0
	for piece: Dictionary in thing["parts"]:
		if piece["kind"] == "act":
			last += 1
		elif piece["kind"] == "phrase":
			shared[piece["name"]] = [piece, _zin(piece)]
	for piece: Dictionary in thing["parts"]:
		var keys: Dictionary = piece["keys"]
		match piece["kind"]:
			"engine":
				for key: String in keys:
					stuk.engine[StringName(key)] = float(keys[key])
			"phrase":
				var zin: Zin = shared[piece["name"]][1]
				match str(keys.get("role", "")):
					"won":
						stuk.ending_won = zin
						verses[[track_id, int(piece["id"])]] = [last - 1, Rol.SLOT, zin]
					"lost":
						stuk.ending_lost = zin
						verses[[track_id, int(piece["id"])]] = [last - 1, Rol.SLOT, zin]
			"part":
				var part := Partij.new()
				_fill(part, "part", keys)
				part.label = keys.get("label", piece.get("name", ""))
				var voice := _loaded([keys.get("singer", "")], STEMMEN)
				part.singer = voice[0] if not voice.is_empty() else null
				stuk.parts.append(part)
				parts.append(int(piece["id"]))
			"control":
				stuk.controls.append(_fill(Sturing.new(), "control", keys))
			"sting":
				stuk.stingers.append(_fill(Steek.new(), "sting", keys))
			"act":
				_act(piece, shared)


func _act(piece: Dictionary, shared: Dictionary) -> void:
	var act: Bedrijf = _fill(Bedrijf.new(), "act", piece["keys"])
	act.label = piece.get("name", "")
	for held: Dictionary in piece["parts"]:
		var found: Array = [held, null]
		if held["kind"] == "use":
			found = shared.get(held["keys"].get("phrase", ""), [])
		if found.is_empty():
			continue
		var zin: Zin = found[1] if found[1] != null else _zin(held)
		var role: Rol = ROLES.get(held["keys"].get("role", "flood"), Rol.SPEL)
		match role:
			Rol.SPEL:
				act.phrases.append(zin)
			Rol.RUST:
				act.rest_phrases.append(zin)
			Rol.BRUG:
				act.bridge = zin
			Rol.CADENS:
				act.cadence = zin
			Rol.OPMAAT:
				act.pickup = zin
		verses[[int(piece["id"]), int(found[0]["id"])]] = [stuk.acts.size(), role, zin]
	acts.append(int(piece["id"]))
	stuk.acts.append(act)


func _zin(piece: Dictionary) -> Zin:
	var zin: Zin = _fill(Zin.new(), "phrase", piece["keys"])
	zin.id = piece.get("name", "")
	zin.chords = " | ".join(piece["keys"].get("chords", ["I"]))
	for line: Dictionary in piece["parts"]:
		zin.lines[StringName(line["name"])] = " | ".join(line["keys"].get("notes", []))
		if line["keys"].has("lyrics"):
			zin.lyrics[StringName(line["name"])] = PackedStringArray(line["keys"]["lyrics"])
	return zin


static func _loaded(names: Array, where: String) -> Array:
	return names.filter(func(name: String) -> bool: return name.is_valid_filename() and ResourceLoader.exists(where % name)) \
		.map(func(name: String) -> Resource: return load(where % name))


## Puts the keys that are plain values into the properties of the same name.
static func _fill(made: Resource, kind: String, keys: Dictionary) -> Resource:
	var script: Script = made.get_script()
	if not _choices.has(script):
		var words := {}
		for row in script.get_script_property_list():
			if int(row["hint"]) == PROPERTY_HINT_ENUM and int(row["type"]) == TYPE_INT:
				words[row["name"]] = Array(str(row["hint_string"]).split(",")).map(func(entry: String) -> String: return entry.get_slice(":", 0).to_snake_case())
		_choices[script] = words
	for key: String in keys:
		var prop: String = OTHER.get("%s.%s" % [kind, key], key)
		var now: Variant = made.get(prop)
		if now == null or key in ["instruments", "singer", "chords"]:
			continue
		var words: Array = _choices[script].get(prop, [])
		made.set(prop, maxi(words.find(keys[key]), 0) if not words.is_empty() else type_convert(keys[key], typeof(now)))
	return made
