extends SceneTree
## What the game itself makes of the notation, for tests/notatie_bewijs.slarp to compare with:
## patroon.gd on the texts of a file, and the conductor's own notes of all tracks.
##
##   -- TEXTS OUT
const Dirigent = preload("res://modules/muziek/dirigent.gd")
const Patroon = preload("res://modules/muziek/patroon.gd")
const Harmonie = preload("res://modules/muziek/harmonie.gd")
const Speelplan = preload("res://modules/muziek/speelplan.gd")
const ROLES := ["flood", "bridge", "rest", "cadence", "pickup", "won", "lost"]

var out: PackedStringArray = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for text in FileAccess.get_file_as_string(args[0]).split("\n"):
		_text(text)
	for file in DirAccess.get_files_at("res://modules/muziek/stukken"):
		if file.ends_with(".tres"):
			_track(load("res://modules/muziek/stukken/" + file) as Stuk)
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string("\n".join(out))
	file.close()
	quit()


func _say(words: Array) -> void:
	out.append(" ".join(words.map(func(word: Variant) -> String: return "%.16f" % word if word is float else str(word))))


func _text(text: String) -> void:
	_say(["T", Patroon.error_in(text)])
	var count := Patroon.bar_count(text)
	for bar in count + 1:
		for round in 5:
			_say(["B", bar, round, Patroon.period_of(Patroon.bars(text)[bar % count]) if count > 0 else 1])
			for event: Array in Patroon.events(text, bar, round, null, true):
				_say(["e", event[0], event[1], event[3], event[2]])


func _track(stuk: Stuk) -> void:
	var d := Dirigent.new()
	var plan := Speelplan.new(stuk)
	d._stuk = stuk
	for klank in stuk.instruments:
		d._voice_ids.append(klank.id)
	var ending := {}
	for id in plan.zinnen.size():
		var act := stuk.acts[plan.owners[id]]
		var role: String = ROLES[plan.roles[id]]
		if plan.roles[id] == Speelplan.Rol.SLOT and plan.zinnen[id] == stuk.ending_lost:
			role = "lost"
		d._zin = plan.zinnen[id]
		d._act = plan.owners[id]
		d._key = Harmonie.key(act.key)
		d._scale = Harmonie.scale(act.scale)
		d._bar_ticks = act.beats * Dirigent.TICKS
		var bound: Array = plan.bindings.filter(func(pair: Array) -> bool: return pair[0] == id).map(func(pair: Array) -> int: return pair[1])
		for bar in d._zin.bars:
			d._bar = bar
			var rounds := _period(d._zin.chords, bar)
			for index: int in bound:
				var part := stuk.parts[index]
				for text: String in [d._zin.lines[part.line]] if d._zin.lines.has(part.line) else Array(part.patterns):
					rounds = maxi(rounds, _period(text, bar))
			for round in rounds:
				d._round = round
				d._chords = Patroon.events(d._zin.chords, bar, round)
				_say(["P", stuk.id, d._act + 1, role, d._zin.id, bar, round, d._bar_ticks, ",".join(bound.map(str))])
				for index: int in bound:
					var part := stuk.parts[index]
					var stands: Array = [0.0]
					if not d._zin.lines.has(part.line):
						stands.append_array(Array(part.thresholds))
					for value: float in stands:
						d._axes.fill(value)
						_say(["p", index, value])
						for step in d._part_steps(index, part):
							_say(["n", step.midi, step.begin, step.end, step.accent * part.velocity, step.chance, step.tick, step.duration, step.args[12]])
		# A sting lies over the chords of any bar, from any beat.
		if plan.roles[id] == Speelplan.Rol.SPEL:
			d._chords = Patroon.events(d._zin.chords, 0, 0)
			for i in stuk.stingers.size():
				var sting := stuk.stingers[i]
				for beat in act.beats:
					for round in _period(sting.pattern, 0):
						_say(["S", stuk.id, d._act + 1, d._zin.id, i, beat, round])
						for step in d.steps(sting, -1, Patroon.events(sting.pattern, 0, round), float(beat) / act.beats):
							_say(["n", step.midi, step.begin, step.end, step.accent * sting.velocity, step.chance, step.tick, step.duration, 0])


static func _period(text: String, bar: int) -> int:
	var all := Patroon.bars(text)
	return Patroon.period_of(all[bar % all.size()]) if not all.is_empty() else 1
