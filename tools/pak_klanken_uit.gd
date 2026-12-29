extends SceneTree
## Unpacks the instruments of the music (modules/muziek/klanken/monsters/*.klk)
## to .wav files, for a tool that wants those or to listen to one:
##
##   godot --headless --path . -s tools/pak_klanken_uit.gd -- DIR
##   godot --headless --path . -s tools/pak_klanken_uit.gd -- DIR luit harp   # only these
##
## Writes DIR/ID_NNN.wav, NNN the MIDI note, and prints how long the unpacking
## took. Exits 1 when a bank is missing or broken.

const Orkest = preload("res://modules/muziek/orkest.gd")
const DIR := "res://modules/muziek/klanken/monsters/"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("expected a folder to write in")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	var list: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "klanken.json"))
	var written := 0
	var spent := 0
	for id: String in list:
		if args.size() > 1 and not args.slice(1).has(id):
			continue
		var began := Time.get_ticks_usec()
		var streams := Orkest.unpack(DIR + str(list[id]["bank"]))
		spent += Time.get_ticks_usec() - began
		var samples: Array = list[id]["monsters"]
		if streams.size() != samples.size():
			printerr("%s gives %d samples, not %d" % [list[id]["bank"], streams.size(), samples.size()])
			quit(1)
			return
		for i in streams.size():
			streams[i].save_to_wav(args[0].path_join("%s_%03d.wav" % [id, int(samples[i]["midi"])]))
			written += 1
	print("%d samples, unpacked in %.0f ms" % [written, spent / 1000.0])
	quit(0)
