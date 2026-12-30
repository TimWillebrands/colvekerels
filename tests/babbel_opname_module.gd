extends "res://core/module.gd"
## Records talk to a .wav, with or without music, so it can be listened to and
## measured. Beside it comes a .json with every syllable of every line.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn --muziek-zonder-beeld \
##     --with=muziek:res://modules/muziek/muziek.tscn \
##     --with=opname:res://tests/babbel_opname_module.gd \
##     --babbel-opname=/tmp/vat.wav --babbel-lijst=/tmp/vat.json
##
##   --babbel-opname=FILE   where the .wav goes, and FILE.json
##   --babbel-lijst=FILE    what is said: a JSON list of {"text", "stem",
##                          "mood", "seed", "pause" (seconds after the line
##                          before it, 0.5; below zero they overlap), "x",
##                          "z" (metres right of and before the listener)}.
##                          Without it, or with one of these words, a list
##                          of its own: stemmen (every voice, one sentence) or
##                          gemoederen (one voice, --babbel-stem=ID, every mood)
##   --babbel-muziek=ID     the track under it; without it there is none
##   --babbel-aanloop=S     seconds of that music before the first line (4)
##   --babbel-druk=P        the pressure in that track, 0..1 (0.2); above a
##                          half it plays the flood and not the lull
##   --babbel-mond=dicht    nobody and no gesture sounds, but the music gives
##                          way as if: to measure the one against the other
##   --babbel-zonder=W      without gebaren, medeklinkers or stemmen, or more
##                          than one of them (a comma)
##   --babbel-luid=L        the loudness of talk, to set one voice by another
##
## A `second` in the .json is where a line begins in the recording, by the clock
## of the sound, which is not quite that of the wall; it may be a block of
## samples beside it. Prints BABBEL-OPNAME PASS or BABBEL-OPNAME FAIL: why.

const SENTENCE := "Daar staat mijn vat, zie je dat? Wie heeft het bier gestolen! Goed, dan zwijg ik."

var _music: Object
var _record: AudioEffectRecord
var _bus := -1
var _began := 0
var _sound_began := 0.0


func _module_setup() -> void:
	ctx.service(&"music").set(&"recorded", true)


func _module_start() -> void:
	_music = ctx.service(&"music")
	var path := str(ctx.args.get("babbel-opname", ""))
	if path == "" or _music == null or not _music.available():
		_finish("pass --babbel-opname=FILE.wav and --muziek-zonder-beeld, with the module muziek")
		return
	var lines := _lines()
	if lines.is_empty():
		_finish("nothing to say in --babbel-lijst")
		return
	_music.stop()
	var babbel: Node = _music.get_node(^"Babbel")
	babbel.loudness = float(ctx.args.get("babbel-luid", babbel.loudness))
	if str(ctx.args.get("babbel-mond", "")) == "dicht":
		babbel.loudness = 0.0
		babbel.stand_out_db = -200.0
		babbel.gesture_loudness = 0.0
	var without := str(ctx.args.get("babbel-zonder", "")).split(",")
	if without.has("medeklinkers"):
		for stem: Stem in babbel.stems:
			stem.consonants = 0.0
	if without.has("stemmen"):
		for stem: Stem in babbel.stems:
			stem.gain = 0.0
			stem.consonants = 0.0
	if without.has("gebaren"):
		babbel.gesture_weight = 1.0
		babbel.gesture_loudness = 0.0
	_bus = AudioServer.get_bus_index(_music.bus)
	_record = AudioEffectRecord.new()
	AudioServer.add_bus_effect(_bus, _record)
	for i in 20:
		await get_tree().process_frame
	_record.set_recording_active(true)
	_began = Time.get_ticks_usec()
	_sound_began = _sounded()
	var track := str(ctx.args.get("babbel-muziek", ""))
	if track != "":
		var pressure := float(ctx.args.get("babbel-druk", 0.2))
		_music.set_manual(true)
		_music.set_progress(pressure)
		_music.set_pressure(pressure)
		_music.set_rest(0.0 if pressure > 0.5 else 1.0)
		_music.play(StringName(track))
		await _until(float(ctx.args.get("babbel-aanloop", 4.0)))
	else:
		await _until(0.3)
	var told: Array = []
	var last: Praat = null
	for line: Dictionary in lines:
		var pause := float(line.get("pause", 0.5))
		if last != null:
			while last.is_playing() and (pause >= 0.0 or last.at < last.seconds + pause):
				await get_tree().process_frame
			await _until(_now() + maxf(pause, 0.0))
		var options := {"mood": StringName(str(line.get("mood", "")))}
		if line.has("seed"):
			options["seed"] = int(line["seed"])
		if line.has("x") or line.has("z"):
			options["from"] = _spot(float(line.get("x", 0.0)), float(line.get("z", 3.0)))
		last = _music.say(str(line["text"]), StringName(str(line.get("stem", ""))), options)
		told.append({"stem": str(last.stem()), "asked": line, "text": last.text, "seconds": last.seconds,
				"second": _sounded() - _sound_began + float(_music.lookahead), "rows": last.rows, "gestures": last.gestures,
				"moods": last.moods.map(func(id: StringName) -> String: return str(id)),
				"music_db": babbel._music_db + _music.volume_db, "harmony": _heard_harmony(babbel)})
	while last.is_playing():
		await get_tree().process_frame
	await _until(_now() + (3.0 if track != "" else 1.2))
	_record.set_recording_active(false)
	var wav := _record.get_recording()
	if wav == null or wav.save_to_wav(path) != OK:
		_finish("could not write %s" % path)
		return
	var file := FileAccess.open(path + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"track": track, "seconds": wav.get_length(), "wall": _now(), "lines": told}, "\t"))
	file.close()
	print("[opname] %s: %.1f s, %d lines" % [path, wav.get_length(), told.size()])
	_finish("")


func _lines() -> Array:
	var asked := str(ctx.args.get("babbel-lijst", "stemmen"))
	var out: Array = []
	if asked == "stemmen":
		for stem: Dictionary in _music.stems():
			out.append({"text": SENTENCE, "stem": stem["id"], "mood": "gewoon"})
	elif asked == "gemoederen":
		for mood: Dictionary in _music.moods():
			out.append({"text": SENTENCE, "stem": ctx.args.get("babbel-stem", "vat"), "mood": mood["id"], "pause": 1.0})
	else:
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(asked))
		if read is Array:
			out = read
	return out


## The key and the chord as the voice was given them, as pitch classes.
func _heard_harmony(babbel: Node) -> Dictionary:
	var now: Dictionary = babbel._harmony()
	return {"tones": babbel._tones(now), "beat": now["beat"], "to_beat": now["to_beat"]}


## Somewhere round the camera, which a headless match may lack.
func _spot(x: float, z: float) -> Node3D:
	if get_viewport().get_camera_3d() == null:
		var camera := Camera3D.new()
		add_child(camera)
		camera.make_current()
	var spot := Node3D.new()
	add_child(spot)
	spot.global_transform = get_viewport().get_camera_3d().global_transform * Transform3D(Basis.IDENTITY, Vector3(x, 0.0, -z))
	return spot


## Seconds of sound the engine has written so far.
func _sounded() -> float:
	return Engine.get_singleton(&"BarelyEngine").call(&"get_timestamp")


func _now() -> float:
	return (Time.get_ticks_usec() - _began) / 1000000.0


## Seconds on the wall: the sound runs on that, however fast the frames go.
func _until(second: float) -> void:
	while _now() < second:
		await get_tree().process_frame


func _finish(problem: String) -> void:
	if _record != null and _bus != -1:
		for i in AudioServer.get_bus_effect_count(_bus):
			if AudioServer.get_bus_effect(_bus, i) == _record:
				AudioServer.remove_bus_effect(_bus, i)
				break
	print("BABBEL-OPNAME PASS" if problem == "" else "BABBEL-OPNAME FAIL: " + problem)
	get_tree().quit(0 if problem == "" else 1)
