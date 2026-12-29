extends Control
## One line of the babble sheet (babbelpapier.gd): a stretch of an utterance as
## a pen writes it down while it is said. From top to bottom:
##
##   the gestures of the orchestra, as red notes; a new mood, in words
##   the melody of the voice: a stroke for each syllable, heavier with stress,
##     that trembles where the voice does; the thin line is the middle of
##     the voice, the ones beside it lie a fifth higher and lower
##   the mouth: a tick for each consonant (its shape is its kind) and a round
##     for each vowel, as open and as wide as the mouth is for it
##   the text, under what is heard of it
##
## Time runs to the right, as far as the letters leave room for it. So the
## same text in two moods can be compared: longer is slower.

const Harmonie = preload("res://modules/muziek/harmonie.gd")

## Kinds of gesture, as SlarpBabble numbers them.
enum Gebaar { OPENS, STATES, ASKS, EXCLAIMS, TRAILS, PAUSES, LAUGHS, SIGHS }
## Kinds of consonant, as SlarpBabble numbers them.
enum Medeklinker { NONE, HARD, SOFT, HISS, GUTTURAL, NASAL, LIQUID, BREATH }

## The notes of a gesture: steps of half a line up from the middle, one after
## the other; a list in the list is a chord.
const MOTIFS := {
	Gebaar.OPENS: [-2, 1], Gebaar.STATES: [[-2, 0, 2]], Gebaar.ASKS: [-1, 0, 3], Gebaar.EXCLAIMS: [[-3, 0, 3]],
	Gebaar.TRAILS: [2, 0, -2], Gebaar.PAUSES: [0], Gebaar.LAUGHS: [3, 1, 3, 1], Gebaar.SIGHS: [3, -2],
}
const NOTEHEAD := "\uE0A4"

## The sheet this lies on: it has the sizes and the inks.
var sheet: Control
## The note in the middle of the melody (MIDI).
var centre := 60.0
## In the margin of the first line of an utterance.
var heading := ""
var remark := ""
var footing := PackedStringArray()
## Seconds the utterance has been going.
var clock := 0.0
## Letters of the text that were said.
var heard := 0
## The line that is being written: it shows the mouth in the margin.
var writing := false
## How open the mouth is now, 0 to 1.
var mouth := 0.0

var _marks: Array[Dictionary] = []
var _gestures: Array[Dictionary] = []
var _moods: Array[Dictionary] = []
var _breaks_word := false
var _top_until := 0.0   # how far the red notes and words above the melody go
var _wide_mouth := 0.5


# --- writing -----------------------------------------------------------------

func is_blank() -> bool:
	return _marks.is_empty()


## Where the next syllable, which starts at `at` seconds, comes to stand.
func next_x(at: float) -> float:
	if _marks.is_empty():
		return sheet.margin
	var last := _marks[-1]
	var rest: float = maxf(at - float(last["at"]) - float(last["seconds"]), 0.0)
	return float(last["end"]) + minf(rest * float(sheet.second_wide), sheet.longest_rest)


func width_of(text: String) -> float:
	return _font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sheet.text_size).x


func has_room(x: float, wide: float) -> bool:
	return is_blank() or x + wide <= size.x - 10.0


## Adds a syllable: a row of the utterance, its letters, and whether the word
## goes on after it.
func add(row: Dictionary, text: String, word_goes_on: bool) -> void:
	var at := float(row["at"])
	var seconds := maxf(float(row["seconds"]), 0.02)
	var x := next_x(at)
	var own := width_of(text)
	var wide := maxf(seconds * float(sheet.second_wide), own + 1.0)
	# Letters drift apart in a long syllable, up to a point; then a hyphen or
	# a line fills what is left, as under the notes of a song.
	var apart := clampf((wide - own) / maxi(text.length(), 1), 0.0, sheet.letters_apart)
	var letters := PackedFloat32Array()
	var pen := x
	for i in text.length():
		letters.append(pen)
		pen += width_of(text[i]) + apart
	var mark := row.duplicate()
	mark.merge({"x": x, "end": x + wide, "seconds": seconds, "text": text, "letters": letters,
			"letters_end": pen, "goes_on": word_goes_on}, true)
	_marks.append(mark)


## What is written here.
func text() -> String:
	return "".join(_marks.map(func(mark: Dictionary) -> String: return mark["text"]))


## The word goes on in the next line.
func break_word() -> void:
	_breaks_word = true


func add_gesture(row: Dictionary) -> void:
	var mark := row.duplicate()
	mark["x"] = x_at(float(row["at"]))
	mark["x"] = maxf(mark["x"], _top_until)
	_top_until = float(mark["x"]) + (MOTIFS.get(int(row["kind"]), [0]) as Array).size() * float(sheet.gesture_step) + 6.0
	_gestures.append(mark)


## The mood that begins with the next syllable.
func add_mood(text: String, at: float) -> void:
	var x := maxf(next_x(at), _top_until)
	var italic := get_theme_font(&"font", &"Cursief")
	_top_until = x + italic.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sheet.remark_size).x + 10.0
	_moods.append({"text": text, "x": x})


## Where a moment stands on this line.
func x_at(at: float) -> float:
	var x: float = sheet.margin
	for mark in _marks:
		if at < float(mark["at"]):
			break
		x = lerpf(mark["x"], mark["end"], clampf((at - float(mark["at"])) / float(mark["seconds"]), 0.0, 1.0))
		if at > float(mark["at"]) + float(mark["seconds"]):
			x += minf((at - float(mark["at"]) - float(mark["seconds"])) * float(sheet.second_wide), sheet.longest_rest)
	return minf(x, size.x - 10.0)


## The tip of the pen.
func nib() -> Vector2:
	if _marks.is_empty():
		return Vector2(sheet.margin, _y(centre))
	var last := _marks[-1]
	var t := clampf((clock - float(last["at"])) / float(last["seconds"]), 0.0, 1.0)
	return _point(last, t) if t < 1.0 else Vector2(x_at(clock), _point(last, 1.0).y)


func _process(delta: float) -> void:
	if not _marks.is_empty():
		_wide_mouth = lerpf(_wide_mouth, _glide(_marks[-1], "front", _part_of(_marks[-1])), 1.0 - exp(-14.0 * delta))


# --- where things stand ------------------------------------------------------

func _font() -> Font:
	return get_theme_font(&"font", &"Label")


func _part_of(mark: Dictionary) -> float:
	return clampf((clock - float(mark["at"])) / float(mark["seconds"]), 0.0, 1.0)


func _glide(mark: Dictionary, what: String, t: float) -> float:
	return lerpf(float(mark.get(what, 0.5)), float(mark.get("to_" + what, mark.get(what, 0.5))), smoothstep(0.35, 1.0, t))


## The height of a pitch: even near the centre, ever flatter far from it, so
## a shriek stays on its own line.
func _y(pitch: float) -> float:
	var away := (pitch - centre) / float(sheet.reach)
	away = away / pow(1.0 + pow(absf(away), 3.0), 1.0 / 3.0)
	return sheet.gestures_high + sheet.melody_high * 0.5 * (1.0 - away)


func _point(mark: Dictionary, t: float) -> Vector2:
	var from := float(mark["from"])
	var middle := float(mark["middle"])
	var to := float(mark["to"])
	var pitch := lerpf(from, middle, smoothstep(0.0, 0.5, t)) if t < 0.5 else lerpf(middle, to, smoothstep(0.5, 1.0, t))
	var trembles: float = float(mark.get("shake", 0.0)) * sheet.shake_high
	return Vector2(lerpf(mark["x"], mark["end"], t),
			_y(pitch) + sin(t * float(mark["seconds"]) * TAU * sheet.shake_speed) * trembles)


# --- drawing -----------------------------------------------------------------

func _draw() -> void:
	var mouth_y: float = sheet.gestures_high + sheet.melody_high + sheet.mouth_high * 0.5
	var text_y: float = sheet.gestures_high + sheet.melody_high + sheet.mouth_high + _font().get_ascent(sheet.text_size)
	_draw_rules()
	_draw_margin()
	if writing and not _marks.is_empty():
		var tip := nib()
		var halo: float = sheet.glow_radius
		draw_texture_rect(sheet.halo, Rect2(tip - Vector2.ONE * halo, Vector2.ONE * halo * 2.0), false, sheet.glow)
	for i in _marks.size():
		var mark := _marks[i]
		var said := _part_of(mark)
		if i > 0:
			_draw_link(_marks[i - 1], mark)
		_draw_stroke(mark, said)
		_draw_sounds(mark, said, mouth_y)
		_draw_letters(mark, said, text_y, i == _marks.size() - 1)
	for gesture in _gestures:
		_draw_gesture(gesture)
	var italic := get_theme_font(&"font", &"Cursief")
	for mood in _moods:
		draw_string(italic, Vector2(mood["x"], 17.0), mood["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, sheet.remark_size, sheet.accent)


func _draw_rules() -> void:
	for step: Array in [[0.0, 0.5], [7.0, 0.2], [-7.0, 0.2]]:
		var y := _y(centre + float(step[0]))
		draw_line(Vector2(sheet.margin - 14.0, y), Vector2(size.x - 6.0, y), Color(sheet.second_ink, step[1]), 1.1, true)


func _draw_margin() -> void:
	var italic := get_theme_font(&"font", &"Cursief")
	var wide: float = sheet.margin - 30.0
	if heading != "":
		draw_string(get_theme_font(&"font", &"Kop"), Vector2(4.0, 24.0), heading, HORIZONTAL_ALIGNMENT_LEFT, wide, 23, sheet.ink)
		draw_string(italic, Vector2(4.0, 47.0), remark, HORIZONTAL_ALIGNMENT_LEFT, wide, 18, sheet.accent)
		for i in footing.size():
			draw_string(italic, Vector2(4.0, 68.0 + i * 20.0), footing[i], HORIZONTAL_ALIGNMENT_LEFT, wide, 17, sheet.second_ink)
	draw_string(italic, Vector2(sheet.margin - 40.0, _y(centre) + 5.0), Harmonie.note_name(roundi(centre)),
			HORIZONTAL_ALIGNMENT_RIGHT, 22.0, 15, sheet.second_ink)
	if writing:
		_draw_mouth(Vector2(52.0, sheet.gestures_high + sheet.melody_high + 10.0))


## A pen that is pressed harder where the voice is: thin where a syllable
## begins, broad in its heart, and as heavy as its stress.
func _draw_stroke(mark: Dictionary, said: float) -> void:
	var heavy: float = sheet.strokes[clampi(int(mark["stress"]), 0, sheet.strokes.size() - 1)] * lerpf(0.65, 1.15, float(mark["loud"]))
	var steps := clampi(ceili((float(mark["end"]) - float(mark["x"])) / 2.5), 6, 60)
	var over := PackedVector2Array()
	var under := PackedVector2Array()
	for i in steps + 1:
		var t := minf(float(i) / steps, said)
		var here := _point(mark, t)
		var on := _point(mark, minf(t + 0.02, 1.0)) - _point(mark, maxf(t - 0.02, 0.0))
		var side := on.normalized().orthogonal()
		var half := heavy * 0.5 * (0.15 + 0.85 * pow(sin(PI * lerpf(0.03, 0.97, t)), 0.75))
		over.append(here + side * half)
		under.append(here - side * half)
		if t >= said:
			break
	if over.size() < 2:
		return
	for i in over.size() - 1:
		if over[i].distance_squared_to(over[i + 1]) > 0.01:
			draw_primitive([over[i], over[i + 1], under[i + 1], under[i]], [sheet.ink, sheet.ink, sheet.ink, sheet.ink], [])
	draw_polyline(over, sheet.ink, 1.0, true)
	draw_polyline(under, sheet.ink, 1.0, true)


## The pen hardly leaves the paper within a word.
func _draw_link(before: Dictionary, mark: Dictionary) -> void:
	if before["goes_on"]:
		draw_line(_point(before, 1.0), _point(mark, 0.0), Color(sheet.second_ink, 0.6), 1.0, true)


func _draw_sounds(mark: Dictionary, said: float, y: float) -> void:
	if said <= 0.0:
		return
	var from: float = mark["x"]
	var wide: float = float(mark["end"]) - from
	var coda := int(mark["coda"])
	_draw_consonant(int(mark["onset"]), Vector2(from + 3.0, y))
	var room := wide - (9.0 if int(mark["onset"]) > 0 else 0.0) - (9.0 if coda > 0 else 0.0)
	var middle := Vector2(from + (9.0 if int(mark["onset"]) > 0 else 0.0) + room * 0.5, y)
	var round_as := Vector2(clampf(lerpf(3.0, 7.5, float(mark["front"])), 2.0, maxf(room * 0.5 - 1.0, 2.0)),
			lerpf(1.2, sheet.mouth_high * 0.36, float(mark["open"])))
	var ring := PackedVector2Array()
	for i in 17:
		ring.append(middle + Vector2.from_angle(TAU * i / 16.0) * round_as)
	draw_polyline(ring, Color(sheet.second_ink, 0.9), 1.3, true)
	if said > 0.8:
		_draw_consonant(coda, Vector2(mark["end"] - 4.0, y))


func _draw_consonant(kind: int, at: Vector2) -> void:
	var high: float = sheet.mouth_high * 0.38
	var tint: Color = sheet.ink
	match kind:
		Medeklinker.HARD:
			draw_line(at + Vector2(0, -high), at + Vector2(0, high), tint, 2.6, true)
		Medeklinker.SOFT:
			draw_line(at + Vector2(0, -high * 0.6), at + Vector2(0, high * 0.6), tint, 1.6, true)
		Medeklinker.HISS:
			for i in 3:
				draw_line(at + Vector2(i * 2.6 - 3.6, high * 0.7), at + Vector2(i * 2.6 - 1.2, -high * 0.7), tint, 1.0, true)
		Medeklinker.GUTTURAL:
			draw_polyline([at + Vector2(-2.5, -high), at + Vector2(2.5, -high * 0.35), at + Vector2(-2.5, high * 0.35),
					at + Vector2(2.5, high)], tint, 1.5, true)
		Medeklinker.NASAL:
			draw_arc(at + Vector2(0, high * 0.4), 3.4, PI, TAU, 10, tint, 1.5, true)
		Medeklinker.LIQUID:
			draw_line(at + Vector2(-2.0, high * 0.8), at + Vector2(2.0, -high * 0.8), tint, 1.3, true)
		Medeklinker.BREATH:
			for i in 3:
				draw_circle(at + Vector2(0, (i - 1) * high * 0.7), 1.0, tint, true, -1.0, true)


func _draw_letters(mark: Dictionary, said: float, y: float, last: bool) -> void:
	var text: String = mark["text"]
	var letters: PackedFloat32Array = mark["letters"]
	var first := int(mark["first"])
	for i in text.length():
		var dark := heard > first + i or not writing or said >= 1.0
		draw_string(_font(), Vector2(letters[i], y), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, sheet.text_size,
				sheet.ink if dark else Color(sheet.ink, sheet.sketched))
	var left: float = float(mark["end"]) - float(mark["letters_end"])
	var thin := Color(sheet.second_ink, 0.8)
	if last and _breaks_word:
		draw_string(_font(), Vector2(mark["letters_end"], y), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, sheet.text_size, thin)
	elif mark["goes_on"] and left > 9.0:
		var middle: float = (float(mark["end"]) + float(mark["letters_end"])) * 0.5
		draw_line(Vector2(middle - 3.0, y - 6.0), Vector2(middle + 3.0, y - 6.0), thin, 1.4, true)
	elif left > 24.0 and said >= 1.0:
		draw_line(Vector2(float(mark["letters_end"]) + 2.0, y), Vector2(float(mark["end"]) - 9.0, y), thin, 1.2, true)


## A few red notes: what the orchestra has to say about it.
func _draw_gesture(gesture: Dictionary) -> void:
	var notes: Array = MOTIFS.get(int(gesture["kind"]), [0])
	var font := get_theme_font(&"font", &"Noten")
	var points := roundi(sheet.gesture_size * lerpf(0.8, 1.15, float(gesture["weight"])))
	var head := font.get_string_size(NOTEHEAD, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var middle: float = sheet.gestures_high - 14.0
	# A step is half the space between two lines, which is a quarter of the size.
	var step_high := points / 8.0
	for i in notes.size():
		var chord: Array = notes[i] if notes[i] is Array else [notes[i]]
		var x: float = float(gesture["x"]) + i * float(sheet.gesture_step)
		for step: int in chord:
			draw_string(font, Vector2(x, middle - step * step_high), NOTEHEAD, HORIZONTAL_ALIGNMENT_LEFT, -1, points, sheet.accent)
		var top: float = middle - float(chord.max()) * step_high - points * 0.7
		draw_line(Vector2(x + head - 0.7, middle - float(chord.min()) * step_high), Vector2(x + head - 0.7, top), sheet.accent, 1.3, true)


## Two lips, as open as the voice and as wide as its vowel.
func _draw_mouth(at: Vector2) -> void:
	var wide: float = sheet.lips * lerpf(0.62, 1.0, _wide_mouth)
	var open: float = sheet.lips * 0.62 * mouth
	var outer_over := PackedVector2Array()
	var outer_under := PackedVector2Array()
	var inner := PackedVector2Array()
	var inner_under := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		var x := lerpf(-wide, wide, t)
		var bow := sin(PI * t)
		# The upper lip dips in the middle.
		var dip := 1.0 - 0.32 * exp(-pow((t - 0.5) * 9.0, 2.0))
		outer_over.append(at + Vector2(x, -open * 0.5 * bow - 7.5 * bow * dip))
		outer_under.append(at + Vector2(x, open * 0.5 * bow + 9.0 * pow(bow, 0.8)))
		var t_in := lerpf(0.09, 0.91, t)
		var in_x := lerpf(-wide, wide, t_in)
		inner.append(at + Vector2(in_x, -open * 0.5 * bow))
		inner_under.append(at + Vector2(in_x, open * 0.5 * bow))
	if open > 1.5:
		var hole := inner.duplicate()
		var back := inner_under.duplicate()
		back.reverse()
		hole.append_array(back.slice(1, 24))
		draw_colored_polygon(hole, sheet.ink)
	draw_polyline(outer_over, sheet.ink, 2.2, true)
	draw_polyline(outer_under, sheet.ink, 2.2, true)
	draw_polyline(inner, sheet.ink, 1.4, true)
	draw_polyline(inner_under, sheet.ink, 1.4, true)
