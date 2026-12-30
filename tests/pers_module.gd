extends "res://core/module.gd"
## Tries the pressed instruments of the music (modules/muziek/klanken/monsters):
## every bank unpacks to what klanken.json and its instrument say, a bank that
## is broken or not there gives a warning and silence, a .wav of your own still
## plays, the orchestra unpacks no bank twice and holds those for its guests. The arithmetic of a sample
## itself is tried in slarp/pers/pers_test.slarp.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn --with=test:res://tests/pers_module.gd
##
## Prints how long the instruments of every track take, then PERS PASS or
## PERS FAIL: why, and exits 0 or 1.

const Orkest = preload("res://modules/muziek/orkest.gd")
const KLANKEN := "res://modules/muziek/klanken/"
const MONSTERS := KLANKEN + "monsters/"
const STUKKEN := "res://modules/muziek/stukken/"
## Milliseconds a track may take, on a machine that has nothing else to do; the
## tests run side by side, so this only catches what is far too slow.
const FAR_TOO_SLOW := 1500.0

var _wrong: Array[String] = []


func _module_start() -> void:
	_try_banks()
	if Orkest.available():
		_try_slices()
		_try_tracks()
	else:
		_wrong.append("the sound engine is not there")
	for line in _wrong:
		printerr("[pers] ", line)
	print("PERS PASS" if _wrong.is_empty() else "PERS FAIL: %s" % _wrong[0])
	if _wrong.is_empty():
		ctx.leave()
	else:
		get_tree().quit(1)


func _hold(good: bool, what: String) -> void:
	if not good:
		_wrong.append(what)


func _try_banks() -> void:
	var list: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MONSTERS + "klanken.json"))
	var used: Dictionary[String, bool] = {}
	for file in ResourceLoader.list_directory(KLANKEN):
		if not file.ends_with(".tres"):
			continue
		var klank := load(KLANKEN + file) as Klank
		if klank == null or klank.bank == "":
			continue
		used[klank.bank.get_file()] = true
		var streams := Orkest.unpack(klank.bank)
		_hold(streams.size() == klank.roots.size() and not streams.is_empty(),
			"%s has %d roots and a bank of %d samples" % [file, klank.roots.size(), streams.size()])
		for stream in streams:
			_hold(stream.format == AudioStreamWAV.FORMAT_16_BITS and not stream.stereo and stream.mix_rate >= 8000
				and stream.data.size() >= 256 and _loudest(stream.data) > 1000, "%s has a sample without sound" % file)
	for id: String in list:
		_hold(used.has(list[id]["bank"]), "no instrument plays %s" % list[id]["bank"])
	print("[pers] %d banks unpacked" % used.size())


func _loudest(sound: PackedByteArray) -> int:
	var most := 0
	for i in range(0, sound.size() - 1, 2):
		most = maxi(most, absi(sound.decode_s16(i)))
	return most


func _try_slices() -> void:
	var orkest := Orkest.new()
	add_child(orkest)
	var good := FileAccess.get_file_as_bytes(MONSTERS + "tik.klk")
	var broken := {
		"cut_short": good.slice(0, good.size() / 2),
		"empty": PackedByteArray(),
		"no_bank": "RIFF, or anything else that is not a bank at all".to_utf8_buffer(),
	}
	var flipped := good.duplicate()
	flipped[flipped.size() / 2] ^= 255
	broken["one_byte_wrong"] = flipped
	for what: String in broken:
		var path := "user://pers-toets-%s.klk" % what
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(broken[what])
		file.close()
		_hold(_silent(orkest, path), "a bank that is %s gives a slice" % what)
		DirAccess.remove_absolute(path)
	_hold(_silent(orkest, "user://nowhere.klk"), "a bank that is not there gives a slice")

	var klank := Klank.new()
	klank.id = &"toets"
	klank.bank = MONSTERS + "tik.klk"
	klank.roots = [60]
	var first := orkest._slices(klank)
	_hold(first.size() == 1, "tik.klk gives %d slices" % first.size())
	_hold(first[0].get(&"stream") == orkest._slices(klank)[0].get(&"stream"), "a bank is unpacked twice")
	var own := AudioStreamWAV.new()
	own.format = AudioStreamWAV.FORMAT_16_BITS
	own.mix_rate = 44100
	own.data = PackedByteArray([0, 0, 255, 63, 0, 0, 1, 192])
	klank.samples = [own]
	var mine := orkest._slices(klank)
	_hold(mine.size() == 1 and mine[0].get(&"stream") == own, "a .wav of your own does not play instead of the bank")
	klank.bank = ""
	_hold(orkest._slices(klank).size() == 1, "a .wav of your own does not play without a bank")
	orkest.free()


func _silent(orkest: Orkest, path: String) -> bool:
	var klank := Klank.new()
	klank.id = StringName(path.get_file())
	klank.bank = path
	klank.roots = [60]
	return orkest._slices(klank).is_empty()


func _try_tracks() -> void:
	var orkest := Orkest.new()
	add_child(orkest)
	_hold(orkest.open(&"Master", -80.0, 0.1), "the sound engine does not open")
	for file in ResourceLoader.list_directory(STUKKEN):
		var stuk := load(STUKKEN + file) as Stuk
		orkest.set_instruments([])
		_hold(orkest._unpacked.is_empty(), "the banks of the track before stay")
		var began := Time.get_ticks_usec()
		orkest.set_instruments(stuk.instruments)
		var took := (Time.get_ticks_usec() - began) / 1000.0
		var bytes := 0
		for streams: Array in orkest._unpacked.values():
			for stream: AudioStreamWAV in streams:
				bytes += stream.data.size()
		began = Time.get_ticks_usec()
		orkest.set_instruments(stuk.instruments)
		print("[pers] %s: %.0f ms for %d banks, %.1f MB; again %.0f ms" % [file.get_basename(), took,
			orkest._unpacked.size(), bytes / 1e6, (Time.get_ticks_usec() - began) / 1000.0])
		_hold(took < FAR_TOO_SLOW, "the instruments of %s take %.0f ms" % [file, took])
		for klank: Klank in stuk.instruments:
			_hold(klank.bank == "" or not orkest._unpacked[klank.bank].is_empty(), "%s of %s is silent" % [klank.id, file])
	# What is kept for guests outlives a track, and nothing outlives close().
	var cello := load(KLANKEN + "cello.tres") as Klank
	orkest.set_instruments([])
	orkest.keep([cello, cello, null])
	_hold(not orkest._slices(cello).is_empty(), "a bank that is still being unpacked is silent")
	orkest.set_instruments([load(KLANKEN + "tik.tres")])
	_hold(orkest._unpacked.size() == 2 and orkest._unpacked.has(cello.bank), "a track takes the banks of keep() away")
	orkest.keep([load(KLANKEN + "luit.tres")])
	orkest.close()
	_hold(orkest._unpacked.is_empty() and orkest._at_work.is_empty(), "the banks outlive the orchestra")
	orkest.free()
