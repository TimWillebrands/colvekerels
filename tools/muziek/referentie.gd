extends SceneTree
## Capture the game before the audio backend schedules a note.
const Test = preload("res://tests/muziek_module.gd")
const Patroon = preload("res://modules/muziek/patroon.gd")


class Capture extends "res://modules/muziek/dirigent.gd":
	var scheduled := []

	func _schedule(instrument: StringName, midi: int, on: float, ticks: float, velocity: float, pitch: float) -> void:
		if midi >= 0 and midi <= 127 and velocity > 0.0:
			scheduled.append([instrument, midi, on - _bar_tick, maxi(roundi(ticks), 1), velocity, pitch])


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1] not in ["live", "straight"]:
		printerr("Expected an output directory and live or straight")
		quit(2)
		return
	for id in ["gildehof", "zomeravond", "windeken", "dwaallicht", "springtij"]:
		var piece := load("res://modules/muziek/stukken/%s.tres" % id) as Stuk
		if args[1] == "straight":
			_straight(piece)
		var rows := _run(piece)
		var out := FileAccess.open(args[0].path_join(id + "." + args[1] + ".json"), FileAccess.WRITE)
		if out == null or rows.size() < 120 or not out.store_string(JSON.stringify(rows, "", false, true)):
			quit(1)
			return
		out.close()
		print(id, " ", rows.size(), " reference bars")
	quit()


func _straight(piece: Stuk) -> void:
	piece.human = 0.0
	for p in piece.parts:
		for text in p.patterns:
			for node: Array in Patroon.bars(text):
				_always(node)


func _run(piece: Stuk) -> Array:
	var d := Capture.new()
	var o := Test.NepOrkest.new()
	d.start(piece, o)
	var rows := []
	for i in 145:
		d.progress = minf(i / 120.0, 1.0)
		d.pressure = (i / 9 % 5) * 0.25
		d.rest = 1.0 if i % 24 < 6 else 0.0
		if i == 132:
			d.finish(true)
		d.scheduled = []
		o.advance(1)
		if not d.is_playing():
			break
		var sheet := d.sheet()
		var row := {"cue": {"progress": d.progress, "pressure": d.pressure, "rest": d.rest},
			"finish": i == 132, "act": sheet.act, "phrase": sheet.phrase, "index": sheet.bar,
			"parts": sheet.parts, "axes": sheet.axes, "tempo": sheet.tempo, "notes": d.scheduled}
		rows.append(row)
		var beat := 1 + i % (piece.acts[sheet.act].beats - 1)
		var sting := piece.stingers[i % piece.stingers.size()].id
		d.scheduled = []
		o.advance(beat * d.TICKS - 1)
		d.sting(sting)
		o.advance(1)
		row.sting = sting
		row.beat = beat
		row.answer = d.scheduled
		o.advance(d._bar_ticks - beat * d.TICKS - 1)
	d.stop()
	o.free()
	return rows


func _always(node: Array) -> void:
	if node[0] == "word":
		return
	for item: Variant in node[1]:
		if node[0] == "stack":
			_always(item)
		else:
			item.chance = 1.0
			_always(item.node)
