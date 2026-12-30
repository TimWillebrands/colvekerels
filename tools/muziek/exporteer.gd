extends SceneTree
## Compile a Stuk to portable pages. Only this offline tool needs Godot.
const Dirigent = preload("res://modules/muziek/dirigent.gd")
const Patroon = preload("res://modules/muziek/patroon.gd")
const Harmonie = preload("res://modules/muziek/harmonie.gd")
const TICKS := Dirigent.TICKS
const Speelplan = preload("res://modules/muziek/speelplan.gd")

var d := Dirigent.new()
var score := {"version": 1, "voices": [], "acts": [], "phrases": [], "layers": [],
	"bindings": [], "pages": [], "names": [], "stings": [], "controls": []}
var error := ""
var patterns := {}
var sting_pages := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("Expected track id and destination.json")
		quit(2)
		return
	var piece := load("res://modules/muziek/stukken/%s.tres" % args[0]) as Stuk
	if piece == null or not compile_score(piece):
		printerr("Cannot export ", args[0], " ", error)
		quit(1)
		return
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	if out == null or not out.store_string(JSON.stringify(score, "", false, true)):
		printerr("Cannot write ", args[1])
		quit(1)
		return
	out.close()
	print(piece.id, " ", score.pages.size(), " phrases, ", score.layers.size(), " parts")
	quit()


func compile_score(piece: Stuk) -> bool:
	error = "\n".join(Dirigent.problems(piece))
	if not error.is_empty():
		return false
	d._stuk = piece
	score.id = piece.id
	score.seed = piece.seed
	score.human = piece.human
	score.breath = piece.breath
	for voice in piece.instruments:
		score.voices.append(voice.id)
		d._voice_ids.append(voice.id)
	var plan := Speelplan.new(piece)
	if not plan.error.is_empty():
		error = plan.error
		return false
	score.acts = plan.acts
	score.layers = plan.layers
	score.phrases = plan.phrases
	score.bindings = plan.bindings
	for control in piece.controls:
		score.controls.append({"instrument": control.instrument, "parameter": control.parameter,
			"acts": control.acts, "tide": control.tide, "axis": control.axis, "from": control.from,
			"to": control.to, "low": control.low, "high": control.high, "curve": control.curve})
	for id in plan.zinnen.size():
		d._act = plan.owners[id]
		var a := piece.acts[d._act]
		d._key = Harmonie.key(a.key)
		d._scale = Harmonie.scale(a.scale)
		d._bar_ticks = a.beats * TICKS
		var parts := []
		for pair in plan.bindings:
			if pair[0] == id:
				parts.append(pair[1])
		_phrase(plan.zinnen[id], parts)
	return error.is_empty()


func _phrase(z: Zin, parts: Array) -> void:
	score.names.append(z.id)
	var pages := []
	for bar in z.bars:
		var variants := []
		for turn in maxi(1, _events(z.chords, bar).size()):
			d._chords = Patroon.events(z.chords, bar, turn)
			var rows := []
			for index: int in parts:
				var p := d._stuk.parts[index]
				if p.line != &"" and z.lines.has(p.line):
					_write(rows, index, p, z.lines[p.line], bar, 0.0, 2.0)
				else:
					for j in p.patterns.size():
						var lo := 0.0 if j == 0 else p.thresholds[j - 1]
						var hi := 2.0 if j == p.thresholds.size() else p.thresholds[j]
						_write(rows, index, p, p.patterns[j], bar, lo, hi)
			variants.append({"notes": rows, "chords": _chords()})
		pages.append(variants)
	score.pages.append(pages)


func _events(text: String, bar: int) -> Array:
	if not patterns.has(text):
		patterns[text] = {}
	var cache: Dictionary = patterns[text]
	if not cache.has(bar):
		var all := Patroon.bars(text)
		if all.is_empty():
			return []
		var node: Array = all[bar % all.size()]
		var turns := []
		var period := Patroon.period_of(node)
		if period == 0:
			error = "Cannot export a random group or a cycle longer than 64 turns in " + text
			return []
		for turn in period:
			var events := []
			Patroon._walk(node, 0.0, 1.0, turn + floori(float(bar) / all.size()), null, events, true)
			events.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			turns.append(events)
		cache[bar] = turns
	return cache[bar]


func _write(rows: Array, index: int, p: Resource, text: String, bar: int, low: float, high: float,
		offset := 0.0) -> void:
	var turns := _events(text, bar)
	for turn in turns.size():
		for step in d.steps(p, index, turns[turn], offset):
			if p is Steek:
				if step.chance < 1.0:
					error = "Probability on a stinger is unsupported"
				rows.append([step.voice, step.midi, step.tick, step.duration, step.accent * p.velocity, turns.size(), turn])
			else:
				rows.append(step.row(low, high, turns.size(), turn))


func _chords() -> Array:
	var result := []
	var beats := d._stuk.acts[d._act].beats
	for beat in beats:
		var offset := float(beat) / beats
		var key := [d._act, d._chords, beat]
		if not sting_pages.has(key):
			var page := {}
			for sting in d._stuk.stingers:
				if not page.has(sting.id):
					page[sting.id] = []
				_write(page[sting.id], -1, sting, sting.pattern, 0, 0.0, 2.0, offset)
			sting_pages[key] = score.stings.size()
			score.stings.append(page)
		result.append(sting_pages[key])
	return result
