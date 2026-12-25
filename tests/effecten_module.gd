extends "res://core/module.gd"
## Tries the effects module with stand-in bus events, so it needs none of the
## modules that really send them. Three ways:
##
##   headless: a storm of every event the effects table knows; passes when
##   nothing breaks and the effects module made no node and no audio bus. Then
##   a second effects module that thinks it has a window, next to the real
##   music: what the music answers must not sound twice.
##     godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##       --level=res://tests/kaasmarkt_baan.tscn \
##       --with=effecten:res://modules/effecten/effecten.tscn \
##       --with=muziek:res://modules/muziek/muziek.tscn --muziek-zonder-beeld \
##       --with=test:res://tests/effecten_module.gd
##
##   --effecten-shots=DIR (in a window, under xvfb-run): plays each effect in
##   front of the kolver's camera and saves DIR/NN_name.png at its best moment.
##
##   --effecten-stress (in a window): idles, then storms for a while; prints
##   frame times of both and how many nodes the effects module holds.
##
## Prints EFFECTEN PASS or EFFECTEN FAIL: why, and exits 0 or 1.

const EFFECTEN := "res://modules/effecten/effecten.tscn"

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
	problems.append_array(await _next_to_the_music())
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
	heard.set(&"ctx", own)
	add_child(heard)
	heard.call(&"_module_setup")
	heard.call(&"_module_start")

	var at := Vector3.UP
	var tower := {"id": 1, "kind": &"pijltoren", "pos": at, "refund": 4, "by": _me}
	var hit := ["mob.hit", {"id": 1, "kind": &"kaasdief", "pos": at, "amount": 30.0, "by": _me, "source": &"bal", "left": 1.0}]
	var answered_in_a_lull := [
		["tower.built", tower], ["tower.sold", tower],
		["treasury.picked", {"pos": at, "amount": 5, "peer": _me}],
		["treasury.picked", {"pos": at, "amount": 5, "peer": 0}],
	]
	var always_answered := [
		["mob.leaked", {"id": 1, "kind": &"kaasdief", "pos": at, "steals": 1}],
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
	var never_answered := [hit, ["tower.ready", tower], ["ui.sound", {"name": &"klik"}],
		["structure.built", {"id": 1, "kind": &"vlonder", "pos": at, "by": _me}]]

	_bus(&"waves.phase", {"phase": &"vloed", "wave": 1, "of": 6, "seconds": 0.0})
	await _ticks(60)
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
	problems.append_array(await _sounds(heard, "without a music module", answered_in_a_lull + never_answered, 1))
	problems.append_array(await _sounds(heard, "without a music module", always_answered + endings, 0))

	await _hush(heard)
	heard.call(&"_module_teardown")
	heard.queue_free()
	return problems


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
	var kaas := _front + Vector3(0, 0, 0)
	var air := _front + Vector3.UP * 1.0
	var plan: Array = [
		["raak", 0.07, func() -> void: _hit(air, 22.0, &"bal")],
		["raak_groot", 0.07, func() -> void: _hit(air, 75.0, &"bal")],
		["voltreffer", 0.08, func() -> void: _direct(air, &"drijf", 52.0)],
		["raak_pijl", 0.06, func() -> void: _hit(air, 8.0, &"toren.pijltoren")],
		["ijsscherven", 0.12, func() -> void: _hit(air, 45.0, &"toren.ijspegeltoren")],
		["vervliegen", 0.35, func() -> void: _died(air, &"kaasdief")],
		["vervliegen_bullebak", 0.45, func() -> void: _died(air + Vector3.UP * 0.6, &"bullebak")],
		["kaasroof", 0.35, func() -> void: _bus(&"mob.leaked", {"id": 7, "kind": &"kaasdief", "pos": kaas, "steals": 1})],
		["windvlagen", 0.15, func() -> void:
			for i in 3:
				_bus(&"mob.pushed", {"id": i, "pos": air + _right * (i - 1) * 1.5, "metres": 5.0})],
		["verschijnen", 0.3, func() -> void: _bus(&"mob.spawned", {"id": 9, "kind": &"kaasdief", "pos": air})],
		["toren_gezet", 0.35, func() -> void: _bus(&"tower.built", {"id": 1, "kind": &"pijltoren", "pos": kaas, "by": _me})],
		["toren_klaar", 0.6, func() -> void: _bus(&"tower.ready", {"id": 1, "kind": &"pijltoren", "pos": kaas, "by": _me})],
		["toren_verkocht", 0.3, func() -> void: _bus(&"tower.sold", {"id": 1, "kind": &"pijltoren", "pos": kaas, "refund": 42, "by": _me})],
		["duit", 0.18, func() -> void:
			_bus(&"treasury.dropped", {"id": 3, "pos": kaas + _right * 1.5 + Vector3.UP * 0.3, "amount": 5})
			_bus(&"treasury.picked", {"pos": kaas + Vector3.UP * 0.3, "amount": 5, "peer": _me})],
		["niveau", 0.45, func() -> void: _bus(&"progress.levelup", {"peer": _me, "level": 3})],
		["ontgrendeld", 0.6, func() -> void: _bus(&"progress.unlocked", {"node": &"molenaars", "unlocks": &"windmolen"})],
		["zwiep", 0.05, func() -> void: _strike(air, Vector3.ZERO)],
		["spoor", 0.35, func() -> void: _strike(_front - _right * 8.0 + Vector3.UP * 1.5, _right * 38.0 + Vector3.UP * 4.0)],
		["knal", 0.15, func() -> void: _bus(&"world.blast", {"pos": kaas, "radius": 5.0, "speed": 15.0, "by": _me})],
		["inslag_zuig", 0.15, func() -> void: _bus(&"mob.impact", {"pos": kaas, "radius": 3.5, "by": _me, "smak": 120.0})],
		["inslag_barst", 0.55, func() -> void: _bus(&"mob.impact", {"pos": kaas, "radius": 3.5, "by": _me, "smak": 120.0})],
		["drukte", 0.2, func() -> void:
			for i in 6:
				var at := air + _right * randf_range(-5, 5) + _ahead * randf_range(-1, 6)
				_hit(at, randf_range(8, 80), &"bal")
			_died(air + _right * 2.5, &"kaasdief")
			_died(air - _right * 2.5 + _ahead * 3.0, &"dwaallicht")],
	]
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
			_died(at, &"kaasdief" if randf() < 0.9 else &"bullebak")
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
			_bus(&"mob.leaked", {"id": 3, "kind": &"kaasdief", "pos": at, "steals": 1})
			_bus(&"waves.cheese", {"left": 10, "max": 20, "lost": 1, "pos": at})
		if randf() < 0.05:
			_bus(&"mob.spawned", {"id": 4, "kind": &"kaasdief", "pos": at})
		if randf() < 0.02:
			_bus(&"ui.sound", {"name": [&"klik", &"open", &"dicht", &"fout"].pick_random()})
		if randf() < 0.01:
			_bus(&"waves.phase", {"phase": &"vloed", "wave": randi_range(1, 6), "of": 6, "seconds": 0.0})


func _hit(at: Vector3, amount: float, source: StringName) -> void:
	_bus(&"mob.hit", {"id": 1, "kind": &"kaasdief", "pos": at, "amount": amount, "by": _me, "source": source, "left": 10.0})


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
