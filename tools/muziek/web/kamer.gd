extends SceneTree
# Gather the room's labels and sound settings separately from the portable score.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var data := {"tracks": {}, "instruments": {}, "matches": []}
	for id in args.slice(1):
		var s := load("res://modules/muziek/stukken/%s.tres" % id) as Stuk
		var track := {"title": s.title, "note": s.note, "acts": [], "parts": [], "engine": s.engine}
		for act in s.acts:
			track.acts.append({"name": act.label, "key": act.key, "scale": act.scale})
		for part in s.parts:
			track.parts.append({"label": part.label, "voice": part.instrument, "acts": part.acts})
		for voice in s.instruments:
			var sound := {"label": voice.label, "roots": voice.roots, "mode": voice.sample_mode,
				"bank": voice.bank.get_file().get_basename()}
			for field in ["attack", "decay", "sustain", "release", "gain", "pan", "cutoff",
					"reverb", "delay", "osc_shape", "osc_mix", "tune", "voices"]:
				sound[field] = voice.get(field)
			data.instruments[voice.id] = sound
		data.tracks[id] = track
	for name in ["rustig", "halverwege", "alles_mis"]:
		var m := load("res://modules/muziekkamer/wedstrijden/%s.tres" % name) as Schijnwedstrijd
		var replay := {"name": m.label, "seconds": m.seconds, "waves": m.waves, "start": m.start_share,
			"ebb": m.ebb_share, "won": m.won, "lives": m.lives, "points": []}
		for i in 501:
			replay.points.append([roundi(m.spirits.sample(i / 500.0)), roundi(m.leaks.sample(i / 500.0))])
		data.matches.append(replay)
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if not out or not out.store_string(JSON.stringify(data)):
		quit(1)
		return
	out.close()
	quit()
