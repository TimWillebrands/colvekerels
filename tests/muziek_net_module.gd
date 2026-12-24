extends "res://core/module.gd"
## Every player hears the same music, tried on real peers with the real
## engine: each writes down the bars its conductor began. See
## tests/muziek_net.sh, which compares them. The match of the host goes on
## over its own bus only, so what a guest plays can only come from the host.
##
##   --muziek-net=SECONDS   how long this peer listens, on the wall clock:
##                          the music runs on that, however fast the frames go
##
## Prints one line "MNET bar track act phrase bar round tempo parts" per bar.

var _seconds := 0.0
var _music: Object


func _module_start() -> void:
	_seconds = float(ctx.args.get("muziek-net", 0.0))
	_music = ctx.service(&"music")
	var heard: bool = str(ctx.args.get("muziek", "")) != "uit"
	if _music == null or _music.call(&"available") != heard or not _music.call(&"state")["playing"]:
		print("MUZIEK-NET FAIL: no music, or heard where it should be silent")
		get_tree().quit(1)
		return
	_music.connect(&"bar_started", _on_bar)
	_run()


func _on_bar(now: Dictionary) -> void:
	var playing := PackedStringArray()
	for part: Dictionary in now["parts"]:
		if part["on"]:
			playing.append(str(part["index"]))
	if now["guessed"]:
		print("GUESSED %d" % now["bar_count"])   # the host's bar came too late
		return
	print("MNET %d %s %d %s %d/%d %.4f %s" % [now["bar_count"], now["track"], now["act"], now["phrase"],
			now["bar"], now["bars"], now["tempo"], ",".join(playing)])


func _run() -> void:
	var began := Time.get_ticks_msec()
	var flooded := false
	while Time.get_ticks_msec() - began < _seconds * 1000.0:
		await get_tree().process_frame
		if ctx.net.is_host() and not flooded and Time.get_ticks_msec() - began > _seconds * 150.0:
			flooded = true
			ctx.bus.emit(&"waves.phase", {"phase": &"vloed", "wave": 3, "of": 4, "seconds": 0.0})
			for i in 15:
				ctx.bus.emit(&"mob.spawned", {"id": i, "kind": &"kaasdief", "pos": Vector3.ZERO})
	get_tree().quit(0)
