extends "res://core/module.gd"
## Tries the effects module with stand-in bus events, so it needs none of the
## modules that really send them. Three ways:
##
##   headless: a storm of every event the effects table knows; passes when
##   nothing breaks and the effects module made no node and no audio bus. Then
##   a second effects module that thinks it has a window, next to the real
##   music: what the music answers must not sound twice.
##     godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/oefenbaan.tscn \
##       --with=effecten:res://modules/effecten/effecten.tscn \
##       --with=muziek:res://modules/muziek/muziek.tscn --muziek-zonder-beeld \
##       --with=test:res://tests/effecten_module.gd
##
##   --effecten-shots=DIR (in a window, under xvfb-run): plays each effect in
##   front of the kolver's camera and saves DIR/NN_name.png at its best moment.
##   --effecten-keus=nest,hart takes only those.
##
##   --effecten-stress (in a window): idles, then storms for a while; prints
##   frame times of both and how many nodes the effects module holds.
##
## Prints EFFECTEN PASS or EFFECTEN FAIL: why, and exits 0 or 1.

const EFFECTEN := "res://modules/effecten/effecten.tscn"
## Events of modules that may not be in the tree yet: what they begin with, and
## the module. Once that module is there they are looked up like any other.
const TO_COME := {"arts.": "res://modules/kunsten", "race.": "res://modules/parcours", "kolver.airjumped": "res://modules/kunsten"}
## Sources of "mob.hit" that are told by an event of their own, or tick.
const TOLD_ELSEWHERE := ["bal.vuur", "bal.barn", "slag.jacht", "toren.vuurbaak", "toren.windmolen"]


## A tower that says where it is.
class NepTorens extends RefCounted:
	func info(id: int) -> Dictionary: return {"id": id, "pos": Vector3(id, 0, 0)}

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := -0.12

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


var _effecten: Node
var _me := 1
var _front := Vector3.ZERO  # a point on the ground in front of the camera
var _right := Vector3.RIGHT
var _ahead := Vector3.FORWARD


func _module_start() -> void:
	_effecten = get_parent().get_node_or_null(^"effecten")
	_me = ctx.net.local_id()
	if _effecten == null:
		_finish("no effecten module next to the test; add it with --with=effecten:...")
		return
	if ctx.headless:
		_headless()
	elif ctx.args.has("effecten-shots"):
		_shots(str(ctx.args["effecten-shots"]))
	elif ctx.args.has("effecten-stress"):
		_stress()
	else:
		_finish("in a window, pass --effecten-shots=DIR or --effecten-stress")


# --- headless ----------------------------------------------------------------

func _headless() -> void:
	var buses := AudioServer.bus_count
	await _ticks(10)
	for frame in 120:
		_storm(Vector3(randf_range(-20, 20), 1.0, randf_range(-20, 20)), 6)
		await get_tree().physics_frame
	_bus(&"match.reset", {})
	await _ticks(5)
	var problems: Array[String] = []
	if _effecten.get_child_count() != 0:
		problems.append("effecten made %d nodes" % _effecten.get_child_count())
	if AudioServer.bus_count != buses or AudioServer.get_bus_index(&"Effecten") != -1:
		problems.append("audio buses were added")
	var stats: Dictionary = _effecten.get(&"stats")
	if stats == null or int(stats["scenes"]) + int(stats["texts"]) + int(stats["sounds"]) != 0:
		problems.append("effects were made: %s" % [stats])
	problems.append_array(_table())
	problems.append_array(await _next_to_the_music())
	problems.append_array(await _playback())
	_finish(", ".join(problems))


## What sounds and what the music answers instead, in a flood, in a lull and
## without music. A stinger of the music itself is checked in muziek_module.gd.
func _next_to_the_music() -> Array[String]:
	var problems: Array[String] = []
	var music := ctx.service(&"music")
	if music == null or not bool(music.call(&"available")):
		return ["no music to try the sounds next to; start with --with=muziek:... --muziek-zonder-beeld"]
	var heard: Node = (load(EFFECTEN) as PackedScene).instantiate()
	var own := Context.new()
	own.net = ctx.net
	own.bus = ctx.bus
	own.args = ctx.args
	own.headless = false
	for service_name: StringName in ctx.service_names():
		own.provide(service_name, ctx.service(service_name))
	if own.service(&"towers") == null:
		own.provide(&"towers", NepTorens.new())
	heard.set(&"ctx", own)
	add_child(heard)
	heard.call(&"_module_setup")
	heard.call(&"_module_start")

	var at := Vector3.UP
	var tower := {"id": 1, "kind": &"pijltoren", "pos": at, "refund": 4, "by": _me}
	var hit := ["mob.hit", {"id": 1, "kind": &"nekker", "pos": at, "amount": 30.0, "by": _me, "source": &"bal", "left": 1.0}]
	var answered_in_a_lull := [
		["tower.built", tower], ["tower.sold", tower],
		["treasury.picked", {"pos": at, "amount": 5, "peer": _me}],
		["treasury.picked", {"pos": at, "amount": 5, "peer": 0}],
	]
	var always_answered := [
		["mob.leaked", {"id": 1, "kind": &"nekker", "pos": at, "steals": 1}],
		["waves.cleared", {"wave": 1, "bonus": 5}],
		["progress.levelup", {"peer": _me, "level": 2}],
		["progress.unlocked", {"node": &"molenaars", "unlocks": &"windmolen"}],
		["progress.unlocked", {"node": &"gilde", "unlocks": ""}],
		["waves.phase", {"phase": &"vloed", "wave": 1, "of": 6, "seconds": 0.0}],
	]
	var endings := [
		["waves.phase", {"phase": &"gewonnen", "wave": 6, "of": 6, "seconds": 0.0}],
		["waves.phase", {"phase": &"verloren", "wave": 6, "of": 6, "seconds": 0.0}],
	]
	# The music rings the bell of these; the crash is still the game's own.
	var kanjer := ["tower.fed", _fed("ijzer", &"kanjer")]
	var fallen := ["nest.broken", {"label": "Nest", "pos": at, "left": 2, "heart": false}]
	var never_answered := [hit, ["tower.ready", tower], ["ui.sound", {"name": &"klik"}],
		["structure.built", {"id": 1, "kind": &"vlonder", "pos": at, "by": _me}]]

	_bus(&"waves.phase", {"phase": &"vloed", "wave": 1, "of": 6, "seconds": 0.0})
	await _ticks(60)
	problems.append_array(await _sounds(heard, "with music, the clonk and the crash of", [kanjer], 2))
	problems.append_array(await _sounds(heard, "with music, the crash of", [fallen], 1))
	problems.append_array(await _sounds(heard, "in the flood", always_answered, 0))
	problems.append_array(await _sounds(heard, "in the flood", answered_in_a_lull + never_answered, 1))
	_bus(&"waves.phase", {"phase": &"eb", "wave": 2, "of": 6, "seconds": 60.0})
	await _ticks(120)
	problems.append_array(await _sounds(heard, "in a lull", answered_in_a_lull, 0))
	problems.append_array(await _sounds(heard, "in a lull", never_answered, 1))
	problems.append_array(await _sounds(heard, "in a lull", always_answered + endings, 0))
	music.call(&"stop")
	_bus(&"waves.phase", {"phase": &"eb", "wave": 2, "of": 6, "seconds": 60.0})
	await _ticks(120)
	problems.append_array(await _sounds(heard, "in a lull with the music stopped", answered_in_a_lull + never_answered, 1))
	problems.append_array(await _sounds(heard, "with the music stopped", always_answered + endings, 0))
	own.withdraw(&"music")
	problems.append_array(await _sounds(heard, "without music, clonk, crash and bell of", [kanjer], 3))
	problems.append_array(await _sounds(heard, "without music", [fallen], 1))
	var by_count := _new_events(at)
	for wanted: int in by_count:
		problems.append_array(await _sounds(heard, "alone", by_count[wanted], wanted))
	problems.append_array(await _sounds(heard, "without a music module", answered_in_a_lull + never_answered, 1))
	problems.append_array(await _sounds(heard, "without a music module", always_answered + endings, 0))

	await _hush(heard)
	heard.call(&"_module_teardown")
	heard.queue_free()
	return problems


func _fed(stof: String, call: StringName, by: int = 1) -> Dictionary:
	return {"id": 1, "kind": "pijltoren", "stof": stof, "by": by, "shots": 6.0, "metres": 65.0, "call": call, "pos": Vector3.UP}


## Everything the campaign brought, as its modules send it: how many sounds
## each makes -> the events.
func _new_events(at: Vector3) -> Dictionary:
	var one: Array = []
	var two: Array = []
	for stof: String in ["ijzer", "turf", "barnsteen"]:
		one.append(["tower.fed", _fed(stof, &"raak")])
	two.append(["tower.fed", _fed("turf", &"verre")])
	one.append(["tower.hungry", {"id": 1, "kind": "pijltoren", "pos": at, "stof": "ijzer"}])
	one.append(["tower.slept", {"id": 1, "kind": "pijltoren", "pos": at, "seconds": 9.0}])
	for kind: String in ["vuurbaak", "donderbus", "blijde", "weerlicht"]:
		one.append(["tower.fired", {"id": 1, "kind": kind, "pos": at, "target": at}])
	for source: StringName in [&"toren.donderbus", &"toren.blijde", &"toren.weerlicht"]:
		one.append(["mob.hit", {"id": 1, "kind": "nekker", "pos": at, "amount": 9.0, "by": _me, "source": source, "left": 1.0}])
	one.append(["mob.arc", {"id": 2, "from": at, "pos": at + Vector3.RIGHT * 4.0, "by": _me, "amount": 9.0}])
	one.append(["mob.burning", {"id": 2, "pos": at, "seconds": 4.0, "by": _me}])
	one.append(["mob.burst", {"pos": at, "radius": 3.5, "by": _me, "amount": 9.0}])
	one.append(["mob.chained", {"ball": 1, "pos": at, "to": at + Vector3.RIGHT, "by": _me, "left": 1}])
	one.append(["mob.blocked", {"id": 2, "kind": "drenkeling", "pos": at, "by": _me, "amount": 2.0}])
	var wolf := {"id": 21, "kind": "weerwolf", "pos": at, "to": at, "seconds": 1.0, "peer": _me, "hit": 0}
	for event: String in ["mob.howl", "mob.leapt", "mob.landed", "mob.foiled"]:
		one.append([event, wolf])
	one.append(["mob.gaze", {"id": 22, "kind": "mare", "pos": at, "tower": 1, "to": at, "seconds": 2.4}])
	one.append(["mob.gaze_end", {"id": 22, "kind": "mare", "pos": at, "done": false}])
	for kind: String in ["bullebak", "schipper"]:
		one.append(["mob.raised", {"id": 23, "kind": kind, "pos": at, "radius": 5.5, "seconds": 1.1}])
		one.append(["mob.stamped", {"id": 23, "kind": kind, "pos": at, "radius": 5.5}])
	one.append(["mob.called", {"id": 24, "kind": "schipper", "pos": at, "count": 5}])
	one.append(["mob.phase", {"id": 24, "kind": "schipper", "pos": at, "phase": 2, "of": 3}])
	for event: String in ["mob.stole", "mob.dropped", "mob.carried_off"]:
		one.append([event, {"id": 25, "kind": "aardman", "pos": at, "stof": "ijzer"}])
	one.append(["kolver.dazed", {"peer": _me, "seconds": 1.5, "by": "weerwolf"}])
	one.append(["nest.broken", {"label": "Hart", "pos": at, "left": 0, "heart": true}])
	one.append(["supply.ball", {"ball": 1, "stof": "ijzer", "pos": at}])
	one.append(["relay.caught", {"id": 1, "stof": "ijzer", "held": 1}])
	one.append(["relay.struck", {"id": 2, "ball": 1, "stof": "ijzer", "from": at, "to": at, "held": 0}])
	one.append(["waves.lost", {"left": 10, "max": 20, "lost": 1, "pos": at}])
	for event: String in ["arts.vault", "arts.ride", "arts.launched", "arts.denied", "kolver.airjumped", "race.started", "race.bell"]:
		one.append([event, {"peer": _me, "pos": at, "left": 1.0}])
	one.append(["race.checkpoint", {"peer": _me, "order": 2, "of": 5, "seconds": 12.0}])
	one.append(["race.finished", {"peer": _me, "seconds": 40.0, "best": 40.0}])
	# The tower makes these; the screen's own word for them stays silent.
	var none: Array = [["ui.sound", {"name": "verre"}], ["ui.sound", {"name": "kanjer"}],
		["mob.gaze_end", {"id": 22, "kind": "mare", "pos": at, "done": true}],
		["mob.died", {"id": 26, "kind": "nest", "pos": at, "by": _me, "source": &"bal", "reward": 0}]]
	for source: String in TOLD_ELSEWHERE:
		none.append(["mob.hit", {"id": 1, "kind": "nekker", "pos": at, "amount": 9.0, "by": 0, "source": StringName(source), "left": 1.0}])
	return {0: none, 1: one, 2: two}


## The table against the code: every event is one that somebody sends, every
## source of a hit shows once at most, and nothing speaks of cheese.
func _table() -> Array[String]:
	var problems: Array[String] = []
	var sent := {}
	var emitted := RegEx.create_from_string("emit\\(\\s*&\"([a-z_]+\\.[a-z_]+)\"")
	for path in _scripts("res://modules") + _scripts("res://core"):
		for found: RegExMatch in emitted.search_all(FileAccess.get_file_as_string(path)):
			sent[found.get_string(1)] = true
	if sent.size() < 40:
		problems.append("only %d events found in the code" % sent.size())
	var labels := {}
	var effects: Array = _effecten.get(&"effects")
	for effect: Uitwerking in effects:
		labels[effect.label] = true
		var event := str(effect.event)
		var waits := false
		for start: String in TO_COME:
			waits = waits or (event.begins_with(start) and not DirAccess.dir_exists_absolute(TO_COME[start]))
		if not sent.has(event) and not waits:
			problems.append("'%s' reacts to %s, which nobody sends" % [effect.label, event])
		if (effect.label + effect.text).to_lower().contains("kaas"):
			problems.append("'%s' speaks of cheese" % effect.label)
		if effect.important and effect.max_voices == 0 and effect.max_alive > 2:
			problems.append("'%s' is important and has no max_voices" % effect.label)
	for effect: Uitwerking in effects:
		for label in effect.ends_sounds:
			if not labels.has(label):
				problems.append("'%s' ends the sound of '%s', which is not there" % [effect.label, label])
	var sources: Array[String] = ["bal", "slag.inslag", "toren.iets_nieuws"]
	sources.append_array(TOLD_ELSEWHERE)
	for path in DirAccess.get_files_at("res://modules/torens"):
		var tower := FileAccess.get_file_as_string("res://modules/torens/" + path)
		var id := RegEx.create_from_string("\nid = \"([a-z_]+)\"").search(tower)
		if id != null and tower.contains("schiettoren.gd"):
			sources.append("toren." + id.get_string(1))
	for source in sources:
		var shown := 0
		for effect: Uitwerking in effects:
			if effect.event == &"mob.hit" and effect.text == "" and effect.matches({"source": source, "amount": 9.0, "by": 0}, _me):
				shown += 1
		if shown != (0 if TOLD_ELSEWHERE.has(source) else 1):
			problems.append("a hit by %s sets off %d reactions" % [source, shown])
	return problems


func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir + "/" + name)
	for name in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + name))
	return out


## The rules of the voices, on a small module of its own: how many at once,
## who may be cut, what ends a sound, how a bolt reaches.
func _playback() -> Array[String]:
	var problems: Array[String] = []
	var long: AudioStream = load("res://modules/effecten/geluid/nest_breekt.wav")
	var many := _reaction(&"proef.veel", long)
	many.max_voices = 2
	var alarm := _reaction(&"proef.alarm", long)
	alarm.important = true
	alarm.label = "alarm"
	alarm.carries = 5.0
	var din := _reaction(&"proef.herrie", long)
	var hush := _reaction(&"proef.stil", null)
	hush.ends_sounds = ["alarm"]
	var bolt := _reaction(&"proef.schicht", null)
	bolt.scene = load("res://modules/effecten/vonken/bliksem.tscn")
	bolt.stretch_key = "from"
	var others := _reaction(&"proef.ander", long)
	others.local_key = "peer"
	others.local_negate = true
	var heard: Node = (load(EFFECTEN) as PackedScene).instantiate()
	var own := Context.new()
	own.net = ctx.net
	own.bus = ctx.bus
	own.args = ctx.args
	own.headless = false
	heard.set(&"ctx", own)
	heard.set(&"voices_3d", 4)
	heard.set(&"ambience", null)
	var list: Array[Uitwerking] = [many, alarm, din, hush, bolt, others]
	heard.set(&"effects", list)
	add_child(heard)
	heard.call(&"_module_setup")
	heard.call(&"_module_start")
	var made := func(event: StringName, data: Dictionary) -> int:
		var before := int(heard.get(&"stats")["sounds"])
		_bus(event, data)
		return int(heard.get(&"stats")["sounds"]) - before
	var at := {"id": 7, "pos": Vector3.UP, "peer": _me}
	if made.call(&"proef.ander", at) != 0 or made.call(&"proef.ander", {"id": 7, "pos": Vector3.UP, "peer": _me + 1}) != 1:
		problems.append("local_negate lets the wrong ones through")
	await _hush(heard)
	var count := 0
	for i in 5:
		count += made.call(&"proef.veel", at)
	if count != 2:
		problems.append("max_voices 2 let %d through" % count)
	await _hush(heard)
	made.call(&"proef.alarm", at)
	var alarms := func() -> Array:
		return heard.get(&"_voices_3d").filter(func(voice: AudioStreamPlayer3D) -> bool:
			return voice.playing and is_equal_approx(voice.unit_size, float(heard.get(&"unit_size")) * 5.0))
	for i in 9:
		made.call(&"proef.herrie", at)
	if alarms.call().size() != 1:
		problems.append("an important sound was cut by others")
	_bus(&"proef.stil", {"id": 8})
	if alarms.call().size() != 1:
		problems.append("ends_sounds stopped the sound of another id")
	_bus(&"proef.stil", {"id": 7})
	if alarms.call().size() != 0:
		problems.append("ends_sounds did not stop its sound")
	for i in 4:
		made.call(&"proef.alarm", at)
	if made.call(&"proef.herrie", at) != 0:
		problems.append("a common sound cut an important one")
	if made.call(&"proef.alarm", at) != 1:
		problems.append("an important sound found no voice")
	var from := Vector3(3, 5, -2)
	_bus(&"proef.schicht", {"pos": Vector3.UP, "from": from})
	var node: Node3D = heard.get(&"_pools")[bolt][0]
	if not (node.global_transform * Vector3(0, 0, -1)).is_equal_approx(from):
		problems.append("a bolt ends at %s, not %s" % [node.global_transform * Vector3(0, 0, -1), from])
	await _hush(heard)
	heard.call(&"_module_teardown")
	heard.queue_free()
	return problems


func _reaction(event: StringName, sound: AudioStream) -> Uitwerking:
	var out := Uitwerking.new()
	out.event = event
	out.min_seconds = 0.0
	if sound != null:
		var list: Array[AudioStream] = [sound]
		out.sounds = list
	return out


## Sends each event by itself; a problem for each that did not make `wanted` sounds.
func _sounds(heard: Node, when: String, events: Array, wanted: int) -> Array[String]:
	var problems: Array[String] = []
	for event: Array in events:
		await _ticks(15)
		var before := int(heard.get(&"stats")["sounds"])
		_bus(StringName(event[0]), event[1])
		var made := int(heard.get(&"stats")["sounds"]) - before
		if made != wanted:
			problems.append("%s %s made %d sounds, not %d" % [event[0], when, made, wanted])
	return problems


# --- screenshots -------------------------------------------------------------

func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await _look()
	var ground := _front
	var air := _front + Vector3.UP * 1.0
	var plan: Array = [
		["raak", 0.07, func() -> void: _hit(air, 22.0, &"bal")],
		["raak_groot", 0.07, func() -> void: _hit(air, 75.0, &"bal")],
		["voltreffer", 0.08, func() -> void: _direct(air, &"drijf", 52.0)],
		["raak_pijl", 0.06, func() -> void: _hit(air, 8.0, &"toren.pijltoren")],
		["ijsscherven", 0.12, func() -> void: _hit(air, 45.0, &"toren.ijspegeltoren")],
		["vervliegen", 0.35, func() -> void: _died(air, &"nekker")],
		["vervliegen_bullebak", 0.45, func() -> void: _died(air + Vector3.UP * 0.6, &"bullebak")],
		["verlies", 0.35, func() -> void: _bus(&"mob.leaked", {"id": 7, "kind": &"nekker", "pos": ground, "steals": 1})],
		["windvlagen", 0.15, func() -> void:
			for i in 3:
				_bus(&"mob.pushed", {"id": i, "pos": air + _right * (i - 1) * 1.5, "metres": 5.0})],
		["verschijnen", 0.3, func() -> void: _bus(&"mob.spawned", {"id": 9, "kind": &"nekker", "pos": air})],
		["toren_gezet", 0.35, func() -> void: _bus(&"tower.built", {"id": 1, "kind": &"pijltoren", "pos": ground, "by": _me})],
		["toren_klaar", 0.6, func() -> void: _bus(&"tower.ready", {"id": 1, "kind": &"pijltoren", "pos": ground, "by": _me})],
		["toren_verkocht", 0.3, func() -> void: _bus(&"tower.sold", {"id": 1, "kind": &"pijltoren", "pos": ground, "refund": 42, "by": _me})],
		["duit", 0.18, func() -> void:
			_bus(&"treasury.dropped", {"id": 3, "pos": ground + _right * 1.5 + Vector3.UP * 0.3, "amount": 5})
			_bus(&"treasury.picked", {"pos": ground + Vector3.UP * 0.3, "amount": 5, "peer": _me})],
		["niveau", 0.45, func() -> void: _bus(&"progress.levelup", {"peer": _me, "level": 3})],
		["ontgrendeld", 0.6, func() -> void: _bus(&"progress.unlocked", {"node": &"molenaars", "unlocks": &"windmolen"})],
		["zwiep", 0.05, func() -> void: _strike(air, Vector3.ZERO)],
		["spoor", 0.35, func() -> void: _strike(_front - _right * 8.0 + Vector3.UP * 1.5, _right * 38.0 + Vector3.UP * 4.0)],
		["knal", 0.15, func() -> void: _bus(&"world.blast", {"pos": ground, "radius": 5.0, "speed": 15.0, "by": _me})],
		["inslag_zuig", 0.15, func() -> void: _bus(&"mob.impact", {"pos": ground, "radius": 3.5, "by": _me, "smak": 120.0})],
		["inslag_barst", 0.55, func() -> void: _bus(&"mob.impact", {"pos": ground, "radius": 3.5, "by": _me, "smak": 120.0})],
		["bak_raak", 0.12, func() -> void: _bus(&"tower.fed", _fed_at(ground, "ijzer", &"raak"))],
		["bak_verre", 0.18, func() -> void: _bus(&"tower.fed", _fed_at(ground, "turf", &"verre"))],
		["bak_kanjer", 0.18, func() -> void: _bus(&"tower.fed", _fed_at(ground, "barnsteen", &"kanjer"))],
		["honger", 0.5, func() -> void: _bus(&"tower.hungry", {"id": 1, "kind": "pijltoren", "pos": ground, "stof": "ijzer"})],
		["slaap", 0.25, func() -> void: _bus(&"tower.slept", {"id": 1, "kind": "pijltoren", "pos": ground, "seconds": 9.0})],
		["nest", 0.12, func() -> void: _bus(&"nest.broken", {"label": "Nest", "pos": ground, "left": 2, "heart": false})],
		["nest_later", 0.6, func() -> void: _bus(&"nest.broken", {"label": "Nest", "pos": ground, "left": 2, "heart": false})],
		["hart", 0.3, func() -> void: _bus(&"nest.broken", {"label": "Hart", "pos": ground, "left": 0, "heart": true})],
		["bliksem", 0.04, func() -> void: _bus(&"mob.arc", {"id": 1, "from": air - _right * 3.0, "pos": air + _right * 2.0, "by": _me, "amount": 9.0})],
		["vlammen", 0.25, func() -> void: _bus(&"mob.burning", {"id": 1, "pos": air, "seconds": 4.0, "by": _me})],
		["schild", 0.05, func() -> void: _bus(&"mob.blocked", {"id": 1, "kind": "drenkeling", "pos": air, "by": _me, "amount": 2.0})],
		["suf", 0.4, func() -> void:
			var stars: Node3D = (load("res://modules/effecten/vonken/suf.tscn") as PackedScene).instantiate()
			add_child(stars)
			stars.global_position = air + Vector3.UP
			stars.call(&"play")],
		["fase", 0.2, func() -> void: _bus(&"mob.phase", {"id": 1, "kind": "schipper", "pos": air, "phase": 2, "of": 3})],
		["drukte", 0.2, func() -> void:
			for i in 6:
				var at := air + _right * randf_range(-5, 5) + _ahead * randf_range(-1, 6)
				_hit(at, randf_range(8, 80), &"bal")
			_died(air + _right * 2.5, &"nekker")
			_died(air - _right * 2.5 + _ahead * 3.0, &"dwaallicht")],
	]
	var wanted := str(ctx.args.get("effecten-keus", "")).split(",", false)
	if not wanted.is_empty():
		plan = plan.filter(func(step: Array) -> bool: return wanted.has(step[0]))
	var index := 1
	for step: Array in plan:
		_bus(&"match.reset", {})
		await get_tree().create_timer(0.4).timeout
		var make: Callable = step[2]
		make.call()
		await get_tree().create_timer(float(step[1])).timeout
		await RenderingServer.frame_post_draw
		var path := "%s/%02d_%s.png" % [dir, index, step[0]]
		get_viewport().get_texture().get_image().save_png(path)
		index += 1
	print("[effecten] %d shots in %s; stats %s" % [plan.size(), dir, _effecten.get(&"stats")])
	_finish("")


# --- stress ------------------------------------------------------------------

func _stress() -> void:
	await _look()
	await _ticks(30)
	var idle := await _measure(3.0, false)
	var storm := await _measure(6.0, true)
	var nodes := _effecten.get_child_count()
	print("[effecten] idle: %s" % _describe(idle))
	print("[effecten] storm: %s" % _describe(storm))
	print("[effecten] nodes held by effecten: %d, stats %s" % [nodes, _effecten.get(&"stats")])
	var problems: Array[String] = []
	if nodes > 400:
		problems.append("too many nodes: %d" % nodes)
	if float(storm["mean"]) > float(idle["mean"]) * 1.5 + 4.0:
		problems.append("storm frames too slow")
	_finish(", ".join(problems))


func _measure(seconds: float, storming: bool) -> Dictionary:
	var times: PackedFloat32Array = []
	var handling := 0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < int(seconds * 1000000.0):
		if storming:
			# About 60 hits, 10 deaths, 10 coins, 20 shots and 10 pushes a second
			# at 60 frames a second.
			var at := _front + _right * randf_range(-12, 12) + _ahead * randf_range(-2, 20) + Vector3.UP
			var before := Time.get_ticks_usec()
			_storm(at, 1)
			handling += Time.get_ticks_usec() - before
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in times:
		total += t
	return {"frames": times.size(), "mean": total / maxf(times.size(), 1), "p99": sorted[int(sorted.size() * 0.99)],
		"max": sorted[-1], "handling": handling / 1000.0 / maxf(times.size(), 1)}


func _describe(m: Dictionary) -> String:
	return "%d frames, mean %.2f ms, p99 %.2f ms, max %.2f ms, reacting to events %.3f ms a frame" % [
		m["frames"], m["mean"], m["p99"], m["max"], m["handling"]]


# --- stand-in events -----------------------------------------------------------

## One frame's worth of a busy wave at a point; `weight` multiplies it.
func _storm(at: Vector3, weight: int) -> void:
	for i in weight:
		_hit(at, randf_range(5, 70), &"bal" if randf() < 0.5 else &"toren.pijltoren")
		if randf() < 0.2:
			_hit(at, 45.0, &"toren.ijspegeltoren")
		if randf() < 0.17:
			_died(at, &"nekker" if randf() < 0.9 else &"bullebak")
		if randf() < 0.17:
			_bus(&"treasury.picked", {"pos": at, "amount": 5, "peer": _me if randf() < 0.7 else 0})
		if randf() < 0.33:
			_bus(&"tower.fired", {"id": 1, "kind": [&"pijltoren", &"windmolen", &"ijspegeltoren"].pick_random(), "pos": at, "target": at})
		if randf() < 0.17:
			_bus(&"mob.pushed", {"id": 2, "pos": at, "metres": 5.0})
		if randf() < 0.05:
			_bus(&"mob.impact", {"pos": at, "radius": 3.5, "by": _me, "smak": 100.0})
		if randf() < 0.3:
			_direct(at, [&"drijf", &"boog", &"rol"].pick_random(), randf_range(2, 60))
		if randf() < 0.05:
			_bus(&"stroke.denied", {"peer": _me, "left": 1.0})
			_bus(&"stroke.selected", {"peer": _me, "kind": &"rol"})
		if randf() < 0.05:
			_bus(&"mob.leaked", {"id": 3, "kind": &"nekker", "pos": at, "steals": 1})
			_bus(&"waves.lost", {"left": 10, "max": 20, "lost": 1, "pos": at})
		if randf() < 0.6:
			var kinds: Dictionary = _new_events(at)
			var event: Array = (kinds[[0, 1, 1, 1, 2].pick_random()] as Array).pick_random()
			_bus(StringName(event[0]), event[1])
		if randf() < 0.05:
			_bus(&"mob.spawned", {"id": 4, "kind": &"nekker", "pos": at})
		if randf() < 0.02:
			_bus(&"ui.sound", {"name": [&"klik", &"open", &"dicht", &"fout"].pick_random()})
		if randf() < 0.01:
			_bus(&"waves.phase", {"phase": &"vloed", "wave": randi_range(1, 6), "of": 6, "seconds": 0.0})


func _hit(at: Vector3, amount: float, source: StringName) -> void:
	_bus(&"mob.hit", {"id": 1, "kind": &"nekker", "pos": at, "amount": amount, "by": _me, "source": source, "left": 10.0})


func _fed_at(at: Vector3, stof: String, call: StringName) -> Dictionary:
	var out := _fed(stof, call)
	out["pos"] = at
	return out


## A direct hit of a struck ball, after so many metres through the air.
func _direct(at: Vector3, stroke: StringName, flown: float) -> void:
	_bus(&"mob.struck", {"id": 1, "pos": at, "by": _me, "stroke": stroke, "amount": 90.0, "flown": flown, "rolled": 0.0, "heat": 0.0})
	_hit(at, 90.0, &"bal")


func _died(at: Vector3, kind: StringName) -> void:
	_bus(&"mob.died", {"id": 1, "kind": kind, "pos": at, "by": _me, "source": &"bal", "reward": 5})


func _strike(at: Vector3, velocity: Vector3) -> void:
	var balls := ctx.service(&"balls")
	if balls == null:
		return
	var id: int = balls.spawn_ball(at, velocity)
	await get_tree().process_frame
	_bus(&"stroke.struck", {"peer": _me, "ball": id, "kind": &"drijf", "power": 0.9})


func _bus(event: StringName, data: Dictionary) -> void:
	ctx.bus.emit(event, data)


# --- helpers -----------------------------------------------------------------

## Point the local kolver along the road's start and remember a spot in front.
func _look() -> void:
	var kolvers := ctx.service(&"kolvers")
	var brain := StillBrain.new()
	brain.yaw = deg_to_rad(float(str(ctx.args.get("effecten-yaw", 120.0))))
	kolvers.set_local_brain(brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	await _ticks(30)
	var aim: Dictionary = kolvers.local_aim()
	var dir: Vector3 = aim["dir"]
	_ahead = Vector3(dir.x, 0.0, dir.z).normalized()
	_right = _ahead.cross(Vector3.UP)
	var feet: Vector3 = kolvers.position_of(_me)
	_front = Vector3(feet.x, 0.0, feet.z) + _ahead * float(str(ctx.args.get("effecten-distance", 8.0))) + _right * 2.5


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _finish(problem: String) -> void:
	print("EFFECTEN PASS" if problem == "" else "EFFECTEN FAIL: " + problem)
	if _effecten != null and not ctx.headless:
		await _hush(_effecten)
	get_tree().quit(0 if problem == "" else 1)


## Quitting while a sound plays leaks its playback (the audio server frees
## stopped ones on its next mix), so stop them and let one mix pass.
func _hush(effecten: Node) -> void:
	for child in effecten.get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D:
			child.stop()
	await get_tree().process_frame
	OS.delay_msec(100)  # the mix runs on the wall clock, a test does not
	await get_tree().process_frame
