extends Node
## Plays a track of the document for one person: the conductor and the instruments of the
## game, on an audio bus as a match has it. Where there is no sound it keeps time in silence.
## It is quiet as soon as it leaves the tree.
##
##   var spel := preload("res://modules/werkplaats/muziekblad_spel.gd").new()
##   add_child(spel)
##   spel.play(stuk, [act id, phrase id], bar)     # "" or why it cannot
##   spel.place() -> [act id, phrase id, place in bars, round], or [] when nothing sounds

const Dirigent = preload("res://modules/werkplaats/muziekblad_dirigent.gd")
const Orkest = preload("res://modules/muziek/orkest.gd")
const StilOrkest = preload("res://modules/muziek/stil_orkest.gd")
const Mine = preload("res://modules/werkplaats/muziekblad_stuk.gd")
const BUS := &"Muziekblad"

## Babbel asks its module who talks in the level. On the sheet that is nobody.
class Nobody:
	func markers(_group: StringName) -> Array:
		return []

var dirigent := Dirigent.new()
var orkest: Orkest
## Babbel reads these two from the node it stands under.
var bus := BUS
var volume_db := 0.0
var _babbel: Node
var _track: Mine
var _next: Mine                     # what the conductor goes over to at the next bar
var _silent: Array = []             # ids of the parts that are not heard
var _bars: Dictionary[int, Array] = {}     # the number of a bar: [act id, phrase id, bar, round]
var _ahead := 0.0
var _loop := {}


func _init() -> void:
	dirigent.bar_started.connect(_on_bar)


func _exit_tree() -> void:
	stop()
	if _babbel != null:
		_babbel.close()
	if orkest != null:
		orkest.close()
	var index := AudioServer.get_bus_index(BUS)
	if index > 0:
		AudioServer.remove_bus(index)


func play(track: Mine, verse: Array, bar: int) -> String:
	if not track.verses.has(verse):
		return "this phrase is in no act"
	if orkest == null:
		_open()
	_track = track
	_next = null
	_bars.clear()
	_set_loop()
	var why := dirigent.begin(track.stuk, orkest, track.verses[verse], bar)
	if why == "":
		_mute()
	return why


func stop() -> void:
	dirigent.stop()
	_bars.clear()


func is_playing() -> bool:
	return dirigent.is_playing()


## The track was changed: heard from the next bar.
func change(track: Mine) -> String:
	if not is_playing():
		return ""
	var why := dirigent.change(track.stuk)
	if why == "":
		_next = track
	return why


func numbers(progress: float, pressure: float, rest: float) -> void:
	dirigent.progress = progress
	dirigent.pressure = pressure
	dirigent.rest = rest


## {"on", "act", "phrase", "from", "to"}
func loop(what: Dictionary) -> void:
	_loop = what
	if _track != null:
		_set_loop()


func silent(parts: Array) -> void:
	_silent = parts
	if is_playing():
		_mute()


## What is heard now. The place counts on within the phrase: 2.5 is halfway its third bar.
func place() -> Array:
	if not is_playing():
		return []
	var at := dirigent.place(_ahead)
	var now: Array = _bars.get(floori(at) + 1, [])
	return [now[0], now[1], now[2] + at - floorf(at), now[3]] if not now.is_empty() else []


func _open() -> void:
	# The module of the game says how loud, how far ahead and with which voices.
	var game := (load("res://modules/muziek/muziek.tscn") as PackedScene).instantiate()
	var heard: bool = Orkest.available() and DisplayServer.get_name() != "headless"
	orkest = Orkest.new() if heard else StilOrkest.new()
	add_child(orkest)
	if heard:
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, &"Master")
		AudioServer.set_bus_volume_db(index, game.bus_volume_db)
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = game.ceiling_db
		AudioServer.add_bus_effect(index, limiter)
		_ahead = game.lookahead
	volume_db = game.volume_db
	orkest.open(BUS, volume_db, game.lookahead)
	dirigent.human = game.human
	_babbel = game.get_node_or_null(^"Babbel")
	if _babbel != null:
		game.remove_child(_babbel)
		_babbel.owner = null
		add_child(_babbel)
		_babbel.open(Nobody.new(), orkest, dirigent, heard)
		if heard:
			dirigent.sing = _babbel.sing
	game.free()


func _set_loop() -> void:
	var verse: Array = _track.verses.get([int(_loop.get("act", -1)), int(_loop.get("phrase", -1))], []) if _loop.get("on", false) else []
	dirigent.loop = [verse[0], verse[1], verse[2].id, int(_loop["from"]), int(_loop["to"])] if not verse.is_empty() else []


func _mute() -> void:
	for i in _track.parts.size():
		dirigent.mute_part(i, float(_track.parts[i]) in _silent or _track.parts[i] in _silent)


func _on_bar(state: Dictionary) -> void:
	if _next != null and dirigent.track() == _next.stuk:
		_track = _next
		_next = null
		_set_loop()
	var act := _track.track_id if dirigent.sheet()["role"] == Mine.Rol.SLOT else _track.acts[int(state["act"]) - 1]
	for verse in _track.verses:
		if verse[0] == act and _track.verses[verse][2].id == state["phrase"]:
			_bars[int(state["bar_count"])] = [act, verse[1], int(state["bar"]) - 1, int(dirigent.sheet()["round"])]
	_bars.erase(int(state["bar_count"]) - 4)
