extends "res://core/module.gd"
## Records the music to a .wav without a game around it, so it can be
## listened to and measured. It steers the music module by hand through a
## plan (how far, how hard, for how many bars) and writes what came out of
## the music's audio bus.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##     --level=res://tests/kaasmarkt_baan.tscn --muziek-zonder-beeld \
##     --with=muziek:res://modules/muziek/muziek.tscn \
##     --with=opname:res://tests/muziek_opname_module.gd \
##     --muziek-opname=/tmp/zomeravond.wav --muziek=zomeravond
##
##   --muziek-opname=FILE   where the .wav goes; FILE.json beside it lists
##                          every bar with its second in the recording
##   --muziek=ID            the track (see modules/muziek/muziek.gd)
##   --muziek-plan=P        steps "progress:pressure:bars" with commas between,
##                          for example 0.1:0.1:8,0.5:0.9:16,0.9:0.2:8.
##                          Default: each act calm, half and hard.
##   --muziek-slot=verloren end with the ending for a lost match (default won)
##
## It takes as long as the music does. Prints MUZIEK-OPNAME PASS or
## MUZIEK-OPNAME FAIL: why, and exits 0 or 1.

const DEFAULT_PLAN := "0.1:0.05:8,0.15:0.5:8,0.2:0.95:8,0.45:0.05:8,0.5:0.5:8,0.55:0.95:8,0.8:0.05:8,0.85:0.5:8,0.9:0.95:8"

var _music: Object
var _record: AudioEffectRecord
var _bus := -1
var _started := 0
var _bars: Array = []
var _step_bars := 0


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
		if numbers.size() != 3:
			_finish("a step of the plan is progress:pressure:bars, not '%s'" % text)
			return
		plan.append(numbers)
	_music.call(&"stop")
	_bus = AudioServer.get_bus_index((_music as Node).get(&"bus"))
	if _bus == -1:
		_finish("the music has no audio bus")
		return
	_record = AudioEffectRecord.new()
	_record.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(_bus, _record)
	_music.connect(&"bar_started", _on_bar)
	_music.call(&"set_manual", true)
	_music.call(&"set_progress", float(plan[0][0]))
	_music.call(&"set_pressure", float(plan[0][1]))
	# The engine's player comes into the tree a frame later; let it settle.
	for i in 20:
		await get_tree().process_frame
	_record.set_recording_active(true)
	_started = Time.get_ticks_usec()
	_music.call(&"play", StringName(str(ctx.args.get("muziek", ""))))
	for step: PackedFloat64Array in plan:
		_music.call(&"set_progress", step[0])
		_music.call(&"set_pressure", step[1])
		_step_bars = 0
		while _step_bars < int(step[2]):
			await get_tree().process_frame
			if not bool(_music.call(&"state")["playing"]):
				_finish("the music stopped in the middle of the plan")
				return
	_music.call(&"finish", str(ctx.args.get("muziek-slot", "gewonnen")) != "verloren")
	var limit := Time.get_ticks_msec() + 60000
	while bool(_music.call(&"state")["playing"]) and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	# The last chord dies away in the hall.
	await _wait(4.0)
	_record.set_recording_active(false)
	var wav := _record.get_recording()
	if wav == null or wav.save_to_wav(path) != OK:
		_finish("could not write %s" % path)
		return
	var file := FileAccess.open(path + ".json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"bars": _bars, "seconds": wav.get_length()}, "\t"))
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
		"pressure": now["pressure"], "progress": now["progress"], "ending": now["ending"], "parts": playing})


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
