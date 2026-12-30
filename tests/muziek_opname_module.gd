extends "res://core/module.gd"
## Records the music to a .wav without a game around it, so it can be
## listened to and measured. It steers the music module by hand through a
## plan (how far, how hard, for how many bars) and writes what came out of
## the music's audio bus.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn --muziek-zonder-beeld \
##     --with=muziek:res://modules/muziek/muziek.tscn \
##     --with=opname:res://tests/muziek_opname_module.gd \
##     --muziek-opname=/tmp/zomeravond.wav --muziek=zomeravond
##
##   --muziek-opname=FILE   where the .wav goes; FILE.json beside it lists
##                          every bar with its second in the recording
##   --muziek=ID            the track (see modules/muziek/muziek.gd)
##   --muziek-plan=P        steps "progress:pressure:bars" with commas between,
##                          for example 0.1:0.1:8,0.5:0.9:16,0.9:0.2:8.
##                          Default: each act calm, half and hard. A fourth
##                          number is the rest (1 the lull between two waves):
##                          0.1:0.1:8:1.
##   --muziek-slot=verloren end with the ending for a lost match (default won)
##   --muziek-getij=W:F:E   instead of a plan, a match told over the bus as
##                          the wave module tells it: a wait, then W waves
##                          with a flood of F seconds each and an ebb of E
##                          seconds between them, with its clock. So the lull,
##                          the run-up and the wave that falls on its bar are
##                          in the recording; FILE.json lists the phases too.
##   --muziek-geesten=A,B,C spirits out in each flood of that match (default
##                          3 in the first, 22 in the last); from 12 up one
##                          gets through halfway
##   --muziek-speelhand=A   how human the players are, 0 (every note as it is
##                          written) to 2, over what the track says (default 1)
##   --muziek-na=S          seconds to record after the ending (default 4);
##                          the music plays on after a match, so make it long
##                          to hear that
##
## It takes as long as the music does. Prints MUZIEK-OPNAME PASS or
## MUZIEK-OPNAME FAIL: why, and exits 0 or 1.

const DEFAULT_PLAN := "0.1:0.05:8,0.15:0.5:8,0.2:0.95:8,0.45:0.05:8,0.5:0.5:8,0.55:0.95:8,0.8:0.05:8,0.85:0.5:8,0.9:0.95:8"

var _music: Object
var _record: AudioEffectRecord
var _bus := -1
var _started := 0
var _bars: Array = []
var _events: Array = []
var _step_bars := 0


func _module_setup() -> void:
	ctx.service(&"music").set(&"recorded", true)


func _module_start() -> void:
	_music = ctx.service(&"music")
	var path := str(ctx.args.get("muziek-opname", ""))
	if path == "":
		_finish("pass --muziek-opname=FILE.wav")
		return
	if _music == null or not bool(_music.call(&"available")):
		_finish("no music to record; pass --muziek-zonder-beeld on a headless peer and add the muziek module")
		return
	var plan: Array = []
	for text: String in str(ctx.args.get("muziek-plan", DEFAULT_PLAN)).split(",", false):
		var numbers := text.split_floats(":")
		if numbers.size() != 3 and numbers.size() != 4:
			_finish("a step of the plan is progress:pressure:bars or progress:pressure:bars:rest, not '%s'" % text)
			return
		plan.append(numbers)
	var tide := str(ctx.args.get("muziek-getij", "")).split_floats(":")
	if ctx.args.has("muziek-getij") and (tide.size() != 3 or tide[0] < 1.0):
		_finish("--muziek-getij is waves:flood seconds:ebb seconds, not '%s'" % ctx.args["muziek-getij"])
		return
	_music.call(&"stop")
	_music.set(&"human", float(ctx.args.get("muziek-speelhand", 1.0)))
	_bus = AudioServer.get_bus_index((_music as Node).get(&"bus"))
	if _bus == -1:
		_finish("the music has no audio bus")
		return
	_record = AudioEffectRecord.new()
	_record.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(_bus, _record)
	_music.connect(&"bar_started", _on_bar)
	var by_hand := tide.is_empty()
	_music.call(&"set_manual", by_hand)
	if by_hand:
		_music.call(&"set_progress", float(plan[0][0]))
		_music.call(&"set_pressure", float(plan[0][1]))
		_music.call(&"set_rest", float(plan[0][3]) if plan[0].size() > 3 else 0.0)
	else:
		ctx.bus.emit(&"match.reset", {})
	# The engine's player comes into the tree a frame later; let it settle.
	for i in 20:
		await get_tree().process_frame
	_record.set_recording_active(true)
	_started = Time.get_ticks_usec()
	_music.call(&"play", StringName(str(ctx.args.get("muziek", ""))))
	var won := str(ctx.args.get("muziek-slot", "gewonnen")) != "verloren"
	if by_hand:
		for step: PackedFloat64Array in plan:
			_music.call(&"set_progress", step[0])
			_music.call(&"set_pressure", step[1])
			_music.call(&"set_rest", step[3] if step.size() > 3 else 0.0)
			_step_bars = 0
			while _step_bars < int(step[2]):
				await get_tree().process_frame
				if not bool(_music.call(&"state")["playing"]):
					_finish("the music stopped in the middle of the plan")
					return
		_music.call(&"finish", won)
	else:
		await _tell_match(int(tide[0]), tide[1], tide[2], won)
	var limit := Time.get_ticks_msec() + 60000
	while bool(_music.call(&"state")["playing"]) and not bool(_music.call(&"state").get("lingering", false)) \
			and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	# The last chord dies away in the hall; or the music plays on after the match.
	await _wait(float(ctx.args.get("muziek-na", 4.0)))
	_record.set_recording_active(false)
	var wall := _now()
	var wav := _record.get_recording()
	if wav == null or wav.save_to_wav(path) != OK:
		_finish("could not write %s" % path)
		return
	var file := FileAccess.open(path + ".json", FileAccess.WRITE)
	if file != null:
		# `wall` beside `seconds` tells how far the clock of the sound ran
		# from the clock on the wall: without a sound card it runs slow.
		file.store_string(JSON.stringify({"bars": _bars, "events": _events, "seconds": wav.get_length(), "wall": wall}, "\t"))
	print("[opname] %s: %.1f s, %d bars" % [path, wav.get_length(), _bars.size()])
	_finish("" if _bars.size() > 4 else "only %d bars were played" % _bars.size())


func _on_bar(now: Dictionary) -> void:
	_step_bars += 1
	var playing: Array = []
	for part: Dictionary in now["parts"]:
		if part["on"]:
			playing.append(part["label"])
	_bars.append({"second": (Time.get_ticks_usec() - _started) / 1000000.0, "act": now["act"], "phrase": str(now["phrase"]),
		"bar": now["bar"], "tempo": now["tempo"], "chord": now["chord"], "force": now["force"], "madness": now["madness"],
		"pressure": now["pressure"], "progress": now["progress"], "ending": now["ending"], "parts": playing,
		"rest": now["rest"], "resting": now["resting"], "run_up": now["run_up"], "lingering": now["lingering"],
		"to_flood": now["to_flood"], "clock_rate": now["clock_rate"]})


## Tells a match over the bus the way modules/golven and modules/geesten do:
## a wait, then floods with spirits in them and ebbs with their clock between.
func _tell_match(waves: int, flood: float, ebb: float, won: bool) -> void:
	var spirits := str(ctx.args.get("muziek-geesten", "")).split_floats(",", false)
	var id := 0
	_tell(&"wacht", 1, waves, 0.0)
	await _wait(minf(ebb, 12.0))
	for wave in range(1, waves + 1):
		_tell(&"vloed", wave, waves, 0.0)
		var out := roundi(spirits[mini(wave - 1, spirits.size() - 1)]) if not spirits.is_empty() \
				else roundi(lerpf(3.0, 22.0, float(wave - 1) / maxf(waves - 1, 1.0)))
		var ids: Array[int] = []
		for i in out:
			id += 1
			ids.append(id)
			ctx.bus.emit(&"mob.spawned", {"id": id, "kind": &"kaasdief", "pos": Vector3.ZERO})
			await _wait(flood * 0.3 / out)
		await _wait(flood * 0.2)
		var leaked := out >= 12
		if leaked:
			ctx.bus.emit(&"mob.leaked", {"id": ids.pop_back(), "kind": &"kaasdief", "pos": Vector3.ZERO, "steals": 1})
			ctx.bus.emit(&"waves.lost", {"left": 20 - wave, "max": 20, "lost": 1, "pos": Vector3.ZERO})
			_events.append({"second": _now(), "event": "lek"})
		await _wait(flood * 0.2)
		for gone: int in ids:
			ctx.bus.emit(&"mob.died", {"id": gone, "kind": &"kaasdief", "pos": Vector3.ZERO, "by": 0, "source": &"", "reward": 0})
			await _wait(flood * 0.3 / out)
		var last := wave == waves
		if not last or won:
			ctx.bus.emit(&"waves.cleared", {"wave": wave, "of": waves, "flawless": not leaked})
			_events.append({"second": _now(), "event": "golf_klaar", "flawless": not leaked})
		if last:
			_tell(&"gewonnen" if won else &"verloren", wave, waves, 0.0)
		else:
			_tell(&"eb", wave + 1, waves, ebb)
			# Halfway the ebb somebody builds a tower and picks up amber.
			await _wait(ebb * 0.5)
			ctx.bus.emit(&"tower.built", {"id": wave, "kind": &"", "pos": Vector3.ZERO, "by": 1})
			_events.append({"second": _now(), "event": "toren"})
			await _wait(1.5)
			ctx.bus.emit(&"treasury.picked", {"pos": Vector3.ZERO, "amount": 1, "peer": 1})
			# The clock of the music runs on its own; wait out the same ebb.
			var until := float(_events.filter(func(event: Dictionary) -> bool: return event["event"] == "eb").back()["second"]) + ebb
			await _wait(maxf(until - _now(), 0.0))


func _tell(phase: StringName, wave: int, of: int, seconds: float) -> void:
	ctx.bus.emit(&"waves.phase", {"phase": phase, "wave": wave, "of": of, "seconds": seconds})
	_events.append({"second": _now(), "event": str(phase), "wave": wave})


func _now() -> float:
	return (Time.get_ticks_usec() - _started) / 1000000.0


## Seconds on the wall clock: the frames of a test run faster than that.
func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _finish(problem: String) -> void:
	if _record != null and _bus != -1:
		for i in AudioServer.get_bus_effect_count(_bus):
			if AudioServer.get_bus_effect(_bus, i) == _record:
				AudioServer.remove_bus_effect(_bus, i)
				break
	print("MUZIEK-OPNAME PASS" if problem == "" else "MUZIEK-OPNAME FAIL: " + problem)
	get_tree().quit(0 if problem == "" else 1)
