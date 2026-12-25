extends Control
## One bar of the score, engraved from the notes the conductor wrote. It draws
## once and is then only moved. partituur.gd owns it and lends it its sizes,
## staves and ink.

const Noteer = preload("res://modules/muziekkamer/noteer.gd")

const HEADS := ["\uE0A2", "\uE0A3", "\uE0A4"]
const CROSS := "\uE0A9"
const DOT := "\uE1E7"
const FLAGS := [["\uE240", "\uE242"], ["\uE241", "\uE243"]]   # [stem up, stem down][flags - 1]
const SIGNS := {-1: "\uE260", 0: "\uE261", 1: "\uE262"}
const REST := "\uE4E3"
const QUARTER := "\uECA5"
const DIGIT := 0xE080
const OTTAVA := {1: "\uE511", 2: "\uE514", -1: "\uE51C", -2: "\uE51D"}
const LOUDNESS := ["\uE52A", "\uE52B", "\uE520", "\uE52C", "\uE52D", "\uE522", "\uE52F", "\uE530"]
## The step of the bottom line, by Notenbalk.Sleutel.
const BOTTOM := [30, 24, 18, 0]

## The partituur this bar is a page of; untyped, for each knows the other.
var sheet: Control
var state: Dictionary
var notes: Array
var index := 0
var fifths := 0
## The room before the first note: a new signature or measure stands in it.
var lead := 0.0
var body := 0.0
var new_signature := false
var new_measure := false
## Written over the bar when they are not empty.
var heading := ""
var remark := ""
var tempo := 0
var loudness := -1
## Of the hairpin of a run-up, how open it is on either side, 0..1.
var opening := Vector2.ZERO
var heavy_line := false
var last_line := false

## For the glow and the quill: {at, end, pos, staff, velocity}.
var marks: Array[Dictionary] = []

var _engraved := 0


func _process(_delta: float) -> void:
	if notes.size() != _engraved:
		queue_redraw()   # a stinger came


func x_of(at: float) -> float:
	return lead + at * body


func wide() -> float:
	return lead + body


func _draw() -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = index * 7919 + 17
	var madness := float(state["madness"])
	_engraved = notes.size()
	marks.clear()
	var places: Dictionary = sheet.staves_of(notes)
	for s in sheet.staves.size():
		var own: Array = notes.filter(func(note: Array) -> bool: return places[note[2]] == s)
		_lines(s, madness, not own.is_empty())
		_staff(s, own, madness, chance)
	_signs()
	_words()
	if madness > sheet.blots_from:
		_blots((madness - sheet.blots_from) / maxf(1.0 - sheet.blots_from, 0.01), chance)


# --- the paper under the notes -----------------------------------------------

func _y(staff: int, step: float) -> float:
	return sheet.top_of(staff) + (8.0 - step) * sheet.line_gap * 0.5


## The five lines, drawn by a hand that grows less steady.
func _lines(staff: int, madness: float, sounds: bool) -> void:
	var ink := Color(sheet.line_ink, sheet.line_ink.a * (1.0 if sounds else 0.6))
	var chance := RandomNumberGenerator.new()
	chance.seed = index * 31 + staff
	var points := 13
	for line in 5:
		var path := PackedVector2Array()
		for i in points:
			var along := float(i) / (points - 1)
			# Still at both ends, so it meets the next bar.
			var off: float = chance.randf_range(-1.0, 1.0) * madness * sheet.unsteady * sin(along * PI)
			path.append(Vector2(along * wide(), _y(staff, line * 2) + off))
		draw_polyline(path, ink, 1.2, true)
	var low := _y(staff, 0)
	var high := _y(staff, 8)
	if heavy_line:
		draw_line(Vector2(1.5, low), Vector2(1.5, high), sheet.ink, 4.0)
		draw_line(Vector2(7, low), Vector2(7, high), sheet.ink, 1.3, true)
	else:
		draw_line(Vector2(0, low), Vector2(0, high), ink, 1.3, true)
	if last_line:
		draw_line(Vector2(wide() - 8, low), Vector2(wide() - 8, high), sheet.ink, 1.3, true)
		draw_line(Vector2(wide() - 2.5, low), Vector2(wide() - 2.5, high), sheet.ink, 4.0)
	if not sounds:
		_glyph(REST, Vector2(lead + body * 0.5 - sheet.line_gap * 0.5, _y(staff, 6)), Color(sheet.ink, 0.4))


## A change of key or measure, at the head of the bar.
func _signs() -> void:
	var x := 14.0 if heavy_line else 9.0
	if new_signature:
		for s in sheet.staves.size():
			sheet.draw_signature(self, s, fifths, x, sheet.ink)
		x += absi(fifths) * sheet.line_gap + 5.0
	if new_measure:
		for s in sheet.staves.size():
			_glyph(String.chr(DIGIT + int(state["beats"])), Vector2(x, _y(s, 6)), sheet.ink)
			_glyph(String.chr(DIGIT + 4), Vector2(x, _y(s, 2)), sheet.ink)


func _words() -> void:
	var gap: float = sheet.line_gap
	var over: float = sheet.top_of(0) - gap * 4.6
	var x := lead
	if heading != "":
		_text(&"Kop", heading, Vector2(x, over), 24, sheet.accent)
		x += _wide(&"Kop", heading, 24) + 18.0
	if remark != "":
		_text(&"Cursief", remark, Vector2(x, over), 21, sheet.second_ink)
		x += _wide(&"Cursief", remark, 21) + 18.0
	if tempo > 0:
		_glyph(QUARTER, Vector2(x, over), sheet.ink, 0.75)
		_text(&"Kop", "= %d" % tempo, Vector2(x + gap * 1.3, over), 18, sheet.ink)
	var under: float = sheet.top_of(0) + gap * 7.4
	if loudness >= 0:
		_glyph(LOUDNESS[loudness], Vector2(lead, under), sheet.ink, 1.05)
	if opening != Vector2.ZERO:
		var from := lead + (gap * 4.0 if loudness >= 0 else 0.0)
		for side: float in [-1.0, 1.0]:
			draw_line(Vector2(from, under - gap * 0.5 + side * opening.x * gap), Vector2(wide(), under - gap * 0.5 + side * opening.y * gap), sheet.ink, 1.5, true)
	# The harmony, as it is analysed: a numeral under the bass.
	var foot: float = sheet.top_of(sheet.staves.size() - 1) + gap * 9.6
	var numeral := str(state["chord"])
	x = lead - 4.0
	if numeral.begins_with("b") or numeral.begins_with("#"):
		_glyph(SIGNS[-1 if numeral[0] == "b" else 1], Vector2(x, foot - 7.0), sheet.second_ink, 0.7)
		x += gap * 0.9
		numeral = numeral.substr(1)
	_text(&"Cursief", numeral, Vector2(x, foot), 25, sheet.second_ink)


# --- the notes ---------------------------------------------------------------

func _staff(staff: int, own: Array, madness: float, chance: RandomNumberGenerator) -> void:
	var drums: bool = sheet.staves[staff].clef == Notenbalk.Sleutel.SLAGWERK
	var by_player := {}
	for note: Array in own:
		# Drums are written for one player: the hands up, the feet down.
		var player: Variant = note[2]
		if drums:
			player = "hands" if sheet.drum_step(staff, note[2]) > 3 else "feet"
		if not by_player.has(player):
			by_player[player] = []
		(by_player[player] as Array).append(note)
	var voices: Array = []
	var by_rhythm := {}
	for player: Variant in by_player:
		var voice := _voice(staff, by_player[player], drums)
		# Who strike together (a guitar left and one right) share their stems.
		var rhythm := str([voice["off"], voice["chords"].map(func(chord: Dictionary) -> int: return roundi(chord["at"] * 960.0))])
		if by_rhythm.has(rhythm):
			_join(by_rhythm[rhythm], voice)
		else:
			by_rhythm[rhythm] = voice
			voices.append(voice)
	voices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["mean"] > b["mean"])
	var seen := {}   # step -> the sign it has had in this bar
	for v in voices.size():
		var voice: Dictionary = voices[v]
		# One voice turns its stems to the middle; of more, the highest goes up.
		var up: bool = float(voice["mean"]) > 3.0 if drums else (v == 0 if voices.size() > 1 else float(voice["mean"]) < 4.0)
		_write_voice(staff, voice, up, seen, madness, chance)


## Adds the chords of a voice to those of another with the same rhythm.
func _join(voice: Dictionary, other: Dictionary) -> void:
	for i in voice["chords"].size():
		var chord: Dictionary = voice["chords"][i]
		var more: Dictionary = other["chords"][i]
		chord["notes"].merge(more["notes"])
		chord["crosses"].merge(more["crosses"])
		chord["end"] = maxf(chord["end"], more["end"])
		chord["loud"] = maxf(chord["loud"], more["loud"])
		chord["stinger"] = chord["stinger"] and more["stinger"]
	voice["mean"] = (voice["mean"] + other["mean"]) * 0.5


## The notes of one instrument in this bar, those struck together as one chord.
func _voice(staff: int, own: Array, drums: bool) -> Dictionary:
	var steps: Array = []
	var spelled: Array = []
	for note: Array in own:
		var place := Vector2i(sheet.drum_step(staff, note[2]), 0) if drums else Noteer.spell(note[3], fifths, sheet.key_pc)
		if not drums:
			place.x += int(sheet.staves[staff].written_up.get(String(note[2]), 0)) * 7 - BOTTOM[sheet.staves[staff].clef]
		spelled.append(place)
		steps.append(place.x)
	var off := 0 if drums else Noteer.octaves_off(steps, -9, 13)
	var chords := {}
	var sum := 0.0
	for i in own.size():
		var note: Array = own[i]
		var step: int = spelled[i].x - off * 7
		sum += step
		var key := roundi(float(note[0]) * 960.0)
		if not chords.has(key):
			chords[key] = {"at": maxf(note[0], 0.0), "end": note[1], "notes": {}, "stinger": note[5], "loud": 0.0, "crosses": {}}
		var chord: Dictionary = chords[key]
		chord["end"] = maxf(chord["end"], note[1])
		chord["loud"] = maxf(chord["loud"], note[4])
		chord["notes"][step] = spelled[i].y
		if drums and sheet.staves[staff].crosses.has(String(note[2])):
			chord["crosses"][step] = true
	var keys := chords.keys()
	keys.sort()
	return {"chords": keys.map(func(key: int) -> Dictionary: return chords[key]),
			"mean": sum / own.size(), "off": off, "drums": drums}


func _write_voice(staff: int, voice: Dictionary, up: bool, seen: Dictionary, madness: float, chance: RandomNumberGenerator) -> void:
	var gap: float = sheet.line_gap
	var beats := float(state["beats"])
	var drums: bool = voice["drums"]
	var colour: Color = sheet.staves[staff].ink
	var head_wide := gap * 1.18
	var side := 1.0 if up else -1.0
	var group: Array = []
	var group_beat := -1
	if int(voice["off"]) != 0:
		_octave_sign(staff, voice, up, colour)
	for chord: Dictionary in voice["chords"]:
		var length := (float(chord["end"]) - float(chord["at"])) * beats
		var shape := Noteer.shape(minf(length, 1.0) if drums else length)
		var ink: Color = sheet.accent if chord["stinger"] else colour
		ink.a *= clampf(0.55 + 0.6 * float(chord["loud"]), 0.6, 1.0)
		var x: float = x_of(chord["at"]) + chance.randf_range(-1.0, 1.0) * madness * sheet.unsteady
		var steps: Array = chord["notes"].keys()
		steps.sort()
		# The length, for who does not read the shape: a wash of ink behind it.
		if not drums:
			for step: int in steps:
				var y := _y(staff, step)
				draw_line(Vector2(x, y), Vector2(maxf(x_of(minf(chord["end"], 1.0)) - 3.0, x + 2.0), y), Color(ink, sheet.trail), gap * 0.62)
		var before := -99
		var shifted := false
		for step: int in steps:
			var y: float = _y(staff, step) + chance.randf_range(-0.6, 0.6) * madness * sheet.unsteady
			_ledgers(staff, step, x, head_wide, ink)
			# Two heads a step apart do not fit on one side of the stem.
			shifted = step - before == 1 and not shifted
			before = step
			var head_x: float = x - head_wide * 0.5 + (head_wide if shifted else 0.0)
			var glyph: String = CROSS if chord["crosses"].has(step) else HEADS[shape["head"]]
			_glyph(glyph, Vector2(head_x, y), ink)
			if shape["dot"]:
				_glyph(DOT, Vector2(head_x + head_wide * 1.25, y - (gap * 0.5 if posmod(step, 2) == 0 else 0.0)), ink)
			if not drums:
				var alter: int = chord["notes"][step]
				var letter := posmod(step + BOTTOM[sheet.staves[staff].clef], 7)
				if int(seen.get(step, Noteer.signed(letter, fifths))) != alter:
					seen[step] = alter
					_glyph(SIGNS[clampi(alter, -1, 1)], Vector2(x - head_wide * 0.5 - gap * 1.15, y), ink)
			marks.append({"at": chord["at"], "end": chord["end"], "pos": Vector2(x, y), "staff": staff,
					"velocity": chord["loud"], "stinger": chord["stinger"], "drums": drums})
		if shape["head"] == 0:
			continue
		var stem := {"x": x + side * (head_wide * 0.5 - 0.7), "near": _y(staff, steps[0] if up else steps[-1]),
				"far": _y(staff, steps[-1] if up else steps[0]), "flags": shape["flags"], "ink": ink, "three": Noteer.in_three(length)}
		var beat := int(floor(float(chord["at"]) * beats + 0.001))
		if beat != group_beat or shape["flags"] == 0:
			_stems(group, side)
			group = []
		group_beat = beat
		group.append(stem)
		if shape["flags"] == 0:
			_stems(group, side)
			group = []
	_stems(group, side)


## 8va and the like, clear of the notes and stems of the whole bar.
func _octave_sign(staff: int, voice: Dictionary, up: bool, ink: Color) -> void:
	var gap: float = sheet.line_gap
	var high: bool = int(voice["off"]) > 0
	var edge := 8 if high else 0
	for chord: Dictionary in voice["chords"]:
		for step: int in chord["notes"]:
			edge = maxi(edge, step) if high else mini(edge, step)
	var clear := gap * (4.6 if up == high else 1.6)
	var y := _y(staff, edge) - clear if high else _y(staff, edge) + clear + gap
	_glyph(OTTAVA[voice["off"]], Vector2(lead - gap, y), ink, 0.7)


func _ledgers(staff: int, step: int, x: float, head_wide: float, ink: Color) -> void:
	var line := -2
	while line >= step:
		draw_line(Vector2(x - head_wide * 0.85, _y(staff, line)), Vector2(x + head_wide * 0.85, _y(staff, line)), ink, 1.3, true)
		line -= 2
	line = 10
	while line <= step:
		draw_line(Vector2(x - head_wide * 0.85, _y(staff, line)), Vector2(x + head_wide * 0.85, _y(staff, line)), ink, 1.3, true)
		line += 2


## The stems of the notes of one beat, under one beam when there are more.
func _stems(group: Array, side: float) -> void:
	if group.is_empty():
		return
	var gap: float = sheet.line_gap
	var length := gap * 3.4
	var first: Dictionary = group[0]
	var last: Dictionary = group[-1]
	var ink: Color = first["ink"]
	if group.size() == 1:
		var tip: float = first["far"] - side * length
		draw_line(Vector2(first["x"], first["near"]), Vector2(first["x"], tip), ink, 1.4, true)
		if first["flags"] > 0:
			_glyph(FLAGS[0 if side > 0.0 else 1][first["flags"] - 1], Vector2(first["x"] - 0.7, tip), ink)
		return
	var run := maxf(last["x"] - first["x"], 1.0)
	var rise := clampf(last["far"] - first["far"], -gap, gap)
	# The beam lies where the shortest stem still has its length.
	var base := INF
	for stem: Dictionary in group:
		var slant: float = rise * (stem["x"] - first["x"]) / run
		base = minf(base, side * (stem["far"] - slant) - length * 0.85)
	base *= side
	var beam := func(x: float) -> float: return base + rise * (x - first["x"]) / run
	for stem: Dictionary in group:
		draw_line(Vector2(stem["x"], stem["near"]), Vector2(stem["x"], beam.call(stem["x"])), stem["ink"], 1.4, true)
	_beam(first["x"], last["x"], beam, 0.0, side, ink)
	for i in group.size():
		if group[i]["flags"] < 2:
			continue
		if i + 1 < group.size() and group[i + 1]["flags"] >= 2:
			_beam(group[i]["x"], group[i + 1]["x"], beam, 0.75, side, ink)
		elif i == 0 or group[i - 1]["flags"] < 2:
			var stub := gap if i == 0 else -gap
			_beam(minf(group[i]["x"], group[i]["x"] + stub), maxf(group[i]["x"], group[i]["x"] + stub), beam, 0.75, side, ink)
	if first["three"]:
		var middle: float = (first["x"] + last["x"]) * 0.5
		_text(&"Cursief", "3", Vector2(middle - 3.0, beam.call(middle) - side * gap * 0.7 + (0.0 if side > 0.0 else gap * 1.2)), 15, ink)


func _beam(from: float, to: float, line: Callable, down: float, side: float, ink: Color) -> void:
	var gap: float = sheet.line_gap
	var thick := Vector2(0, side * gap * 0.5)
	var a := Vector2(from, line.call(from) + side * down * gap)
	var b := Vector2(to, line.call(to) + side * down * gap)
	draw_colored_polygon(PackedVector2Array([a, b, b + thick, a + thick]), ink)


# --- the ink gets away -------------------------------------------------------

func _blots(much: float, chance: RandomNumberGenerator) -> void:
	for i in int(much * sheet.most_blots * chance.randf_range(0.4, 1.2)):
		var middle: Vector2 = Vector2(chance.randf_range(0.0, wide()), chance.randf_range(sheet.top_of(0) - 20.0, size.y - 20.0))
		var radius := chance.randf_range(1.5, 3.0 + 6.0 * much * chance.randf())
		var ring := PackedVector2Array()
		for corner in 14:
			ring.append(middle + Vector2.from_angle(TAU * corner / 14.0) * radius * chance.randf_range(0.75, 1.2))
		draw_colored_polygon(ring, sheet.ink)
		for drop in chance.randi_range(1, 4):
			draw_circle(middle + Vector2.from_angle(chance.randf() * TAU) * radius * chance.randf_range(1.5, 3.5), chance.randf_range(0.6, 1.8), sheet.ink, true, -1.0, true)
	# A nib that splits: two hairs beside each other.
	if chance.randf() < much * 0.6:
		var from := Vector2(chance.randf_range(0.0, wide() * 0.6), chance.randf_range(sheet.top_of(0), size.y - 60.0))
		var to := from + Vector2(chance.randf_range(30.0, 90.0), chance.randf_range(-24.0, 24.0))
		for beside: float in [0.0, 2.6]:
			draw_line(from + Vector2(0, beside), to + Vector2(0, beside * 0.4), Color(sheet.ink, 0.55), 0.9, true)


# --- helpers -----------------------------------------------------------------

## A sign of the music font: an em is the height of a staff.
func _glyph(sign: String, at: Vector2, colour: Color, scale_by: float = 1.0) -> void:
	draw_string(sheet.music_font(), at, sign, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(sheet.line_gap * 4.0 * scale_by), colour)


func _text(kind: StringName, text: String, at: Vector2, tall: int, colour: Color) -> void:
	draw_string(sheet.get_theme_font(&"font", kind), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, colour)


func _wide(kind: StringName, text: String, tall: int) -> float:
	return sheet.get_theme_font(&"font", kind).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
