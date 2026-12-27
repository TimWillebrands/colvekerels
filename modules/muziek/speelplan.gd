extends RefCounted
## The numeric tables for one Stuk, shared by live playback and the browser
## exporter. A repeated phrase in the order keeps its id and round counter.
enum Rol { SPEL, BRUG, RUST, CADENS, OPMAAT, SLOT, VERLOREN }

const MODULE := "res://modules/muziek/music.wasm"

static func available() -> bool:
	return ClassDB.class_exists(&"Wasm") and FileAccess.file_exists(MODULE)


var acts: Array[Array] = []
var layers: Array[Array] = []
var phrases: Array[Array] = []
var bindings: Array[Array] = []
var zinnen: Array[Zin] = []
var roles: Array[Rol] = []
var owners: Array[int] = []
var error := ""


func _init(piece: Stuk) -> void:
	for p in piece.parts:
		if p == null:
			error = "empty part"
			return
		layers.append([p.axis, p.from, p.to, p.enter_every, p.fade, p.velocity, p.velocity_rise, p.loose, p.wander])
	for a in piece.acts:
		if a == null:
			error = "empty act"
			return
		acts.append([a.beats, a.tempo, a.tempo_rise, a.tempo_build, a.build_from,
				a.force_low, a.force_high, a.madness_low, a.madness_high, a.madness_build])
		_order(a.phrases, a.order, Rol.SPEL)
		_order(a.rest_phrases, a.rest_order, Rol.RUST)
		_phrase(a.bridge, Rol.BRUG)
		_phrase(a.cadence, Rol.CADENS)
		_phrase(a.pickup, Rol.OPMAAT)
		_phrase(piece.ending_won, Rol.SLOT)
		_phrase(piece.ending_lost, Rol.VERLOREN)
	for id in zinnen.size():
		for i in piece.parts.size():
			if _belongs(id, piece.parts[i]):
				bindings.append([id, i])


func _order(list: Array[Zin], order: PackedStringArray, role: Rol) -> void:
	var by_name: Dictionary[StringName, Zin] = {}
	for z in list:
		if z == null:
			error = "empty phrase"
			return
		by_name[z.id] = z
		if order.is_empty():
			_phrase(z, role)
	var seen := {}
	for name in order:
		if not by_name.has(StringName(name)):
			error = "unknown phrase '%s'" % name
			return
		if seen.has(name):
			phrases.append(seen[name])
		else:
			_phrase(by_name[StringName(name)], role)
			seen[name] = phrases.back()


func _phrase(z: Zin, role: Rol) -> void:
	if z == null:
		return
	var act := acts.size() - 1
	phrases.append([act, role, zinnen.size(), z.bars, z.pressure_from, z.pressure_to])
	zinnen.append(z)
	owners.append(act)
	# The network sheet uses one role for both endings.
	roles.append(Rol.SLOT if role == Rol.VERLOREN else role)


func _belongs(id: int, part: Partij) -> bool:
	var named := part.phrases.has(String(zinnen[id].id))
	if roles[id] == Rol.SLOT:
		return named
	if not part.acts.is_empty() and not part.acts.has(owners[id] + 1):
		return false
	match roles[id]:
		Rol.CADENS, Rol.OPMAAT:
			return named
		Rol.RUST:
			return part.tide != Partij.Tij.VLOED and (named or part.phrases.is_empty())
	return part.tide != Partij.Tij.EB and (named or part.phrases.is_empty())


func find_phrase(act: int, role: int, name: StringName) -> int:
	for id in zinnen.size():
		if owners[id] == act and roles[id] == role and zinnen[id].id == name:
			return id
	return -1


func start(progress: float, seed_value: int, interval: int, linger: bool) -> Object:
	if error != "":
		return null
	if not available():
		error = "missing godot-wasm or " + MODULE
		return null
	var player: Object = ClassDB.instantiate(&"Wasm")
	player.extensions = []
	if player.load(FileAccess.get_file_as_bytes(MODULE), {}) != OK:
		error = "cannot load " + MODULE
		return null
	var tables := {"music_act": acts, "music_layer": layers, "music_phrase": phrases, "music_bind": bindings}
	for method: String in tables:
		var rows: Array = tables[method]
		for i in rows.size():
			if player.function(method, rows[i]) != 1:
				error = "%s rejected row %d" % [method, i]
				return null
	if player.function("music_play", [progress, seed_value, interval, int(linger)]) != 1:
		error = "invalid start or act without a playable phrase"
		return null
	return player
