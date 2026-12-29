extends ScrollContainer
## The babble sheet: what the voices say, written down while they say it. Each
## utterance begins a new line (babbelregel.gd) and goes on over as many as it
## needs; what was said before stays above it, to compare with. The paper
## moves up with the pen, until somebody scrolls it.
##
## Tell it begin() with a Praat of the service "music" (its `say`): it
## listens to the signals of that one, and its clock is the clock of the pen.

const Palet = preload("res://sfeer/palet.gd")
const Regel = preload("res://modules/muziekkamer/babbelregel.gd")
const Veer = preload("res://modules/muziekkamer/veer.gd")

## How long an utterance took, under its name.
@export var seconds_text := "%.1f s"

## Lines that are kept; the oldest go first.
@export_range(4, 200) var most_lines := 40

@export_group("Sizes")
## The margin with the voice and its mouth.
@export_range(80.0, 400.0, 1.0, "suffix:px") var margin := 196.0
## How far the pen goes in a second, unless the letters need more.
@export_range(40.0, 600.0, 1.0, "suffix:px") var second_wide := 190.0
@export_range(0.0, 300.0, 1.0, "suffix:px") var longest_rest := 84.0
## Semitones from the middle where the melody begins to bend back to its line.
@export_range(3.0, 36.0, 0.5) var reach := 11.0
@export_range(20.0, 120.0, 1.0, "suffix:px") var gestures_high := 46.0
@export_range(30.0, 300.0, 1.0, "suffix:px") var melody_high := 92.0
@export_range(8.0, 60.0, 1.0, "suffix:px") var mouth_high := 22.0
@export_range(10, 48) var text_size := 24
@export_range(10, 48) var remark_size := 18
## How far letters may drift apart in a long syllable.
@export_range(0.0, 20.0, 0.5, "suffix:px") var letters_apart := 2.5
## How broad the pen is by stress: dull, plain, stressed, shouted.
@export var strokes: PackedFloat32Array = [2.0, 3.6, 6.2, 8.6]
@export_range(0.0, 20.0, 0.5, "suffix:px") var shake_high := 4.0
@export_range(1.0, 20.0, 0.5, "suffix:Hz") var shake_speed := 7.0
@export_range(8, 60) var gesture_size := 27
@export_range(4.0, 40.0, 0.5, "suffix:px") var gesture_step := 13.0
## Half the width of the mouth in the margin.
@export_range(8.0, 60.0, 1.0, "suffix:px") var lips := 34.0
@export_range(4.0, 80.0, 1.0, "suffix:px") var glow_radius := 30.0

@export_group("Ink")
@export var ink := Palet.INKT
@export var second_ink := Palet.SEPIA
## The orchestra, and the moods.
@export var accent := Palet.LAKROOD
@export var glow := Color(Palet.BARNSTEEN, 0.75)
@export var halo: Texture2D
## How dark a letter is before it is said.
@export_range(0.0, 1.0, 0.01) var sketched := 0.3

var _praat: Praat
var _line: Regel
var _first: Regel         # the first line of the utterance: its margin tells who and how
var _heading := ""
var _footing := ""
var _mood: StringName = &""
var _mood_names: Dictionary = {}
var _centres: Dictionary = {}   # voice -> the note its melody is written round: the middle of the first thing it said
var _quill := Vector2.ZERO
var _follow := true
var _scrolled := 0.0

@onready var _lines: VBoxContainer = %Geschreven
@onready var _empty: Control = %Uitleg
@onready var _pen: Control = %Veer


func _ready() -> void:
	_pen.draw.connect(func() -> void: Veer.draw(_pen, _quill, ink, second_ink))
	_pen.hide()


## Writes down what `praat` says. `footing` stands under its name; the names of
## the moods go by their ids.
func begin(praat: Praat, voice: String, footing: String, mood_names: Dictionary) -> void:
	finish()
	_praat = praat
	_heading = voice
	_footing = footing
	_mood_names = mood_names
	_mood = &""
	_line = null
	_first = null
	_follow = true
	_scrolled = scroll_vertical
	_empty.hide()
	if not _centres.has(voice) and not praat.rows.is_empty():
		var sum := 0.0
		for row in praat.rows:
			sum += float(row["middle"])
		_centres[voice] = roundf(sum / praat.rows.size())
	praat.syllable.connect(_on_syllable)
	praat.gesture.connect(_on_gesture)


## Nothing more comes of what was being said: the ink dries.
func finish() -> void:
	if _praat != null:
		_praat.syllable.disconnect(_on_syllable)
		_praat.gesture.disconnect(_on_gesture)
		if _line != null:
			_line.clock = _praat.at
			_line.heard = _praat.heard()
			_line.writing = false
			_line.queue_redraw()
			_line = null
			if is_instance_valid(_first):
				_first.footing.append(seconds_text % minf(_praat.at, _praat.seconds))
				_first.queue_redraw()
		_praat = null
	_pen.hide()


## The lines on the sheet.
func line_count() -> int:
	return _lines.get_child_count()


func _on_syllable(row: Dictionary) -> void:
	var text: String = _praat.text
	var first := int(row["first"])
	var last := int(row["last"])
	var at := float(row["at"])
	var letters := text.substr(first, last - first).replace("\n", " ").replace("\t", " ")
	var goes_on := last < text.length() and not _is_gap(text[last - 1]) and not _is_gap(text[last])
	if _line == null:
		_new_line()
	else:
		# A word that does not fit goes to the next line whole, if it fits there.
		var begins := first == 0 or _is_gap(text[first - 1])
		var x := _line.next_x(at)
		var needs := maxf(_line.width_of(letters.strip_edges()), float(row["seconds"]) * second_wide)
		if begins:
			needs = maxf(needs, minf(_line.width_of(_word_at(text, first)) * 1.3, size.x * 0.4))
		if not _line.has_room(x, needs):
			if not begins:
				_line.break_word()
			_new_line()
	var mood: StringName = _praat.mood()
	if mood != _mood:
		if _mood == &"":
			_first.remark = str(_mood_names.get(mood, mood))
		else:
			_line.add_mood(str(_mood_names.get(mood, mood)), at)
		_mood = mood
	_line.add(row, letters, goes_on)


func _on_gesture(row: Dictionary) -> void:
	if _line == null:
		_new_line()
	_line.add_gesture(row)


func _is_gap(letter: String) -> bool:
	return letter == " " or letter == "\n" or letter == "\t"


func _word_at(text: String, from: int) -> String:
	var end := from
	while end < text.length() and not _is_gap(text[end]):
		end += 1
	return text.substr(from, end - from)


func _new_line() -> void:
	var line := Regel.new()
	line.sheet = self
	line.centre = float(_centres.get(_heading, 60.0))
	line.custom_minimum_size.y = gestures_high + melody_high + mouth_high + text_size * 1.5
	line.size = Vector2(_lines.size.x, line.custom_minimum_size.y)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.use_parent_material = true
	line.writing = true
	line.clock = _praat.at
	if _line == null:
		line.heading = _heading
		if _footing != "":
			line.footing.append(_footing)
		_first = line
	else:
		# Full: nothing on it is still to come.
		_line.clock = INF
		_line.writing = false
		_line.queue_redraw()
	_line = line
	_lines.add_child(line)
	while _lines.get_child_count() > most_lines:
		var oldest := _lines.get_child(0)
		_lines.remove_child(oldest)
		oldest.queue_free()


func _process(delta: float) -> void:
	_scroll(delta)
	if _praat == null or _line == null:
		return
	_line.clock = _praat.at
	_line.heard = _praat.heard()
	_line.mouth = _praat.mouth()
	_line.queue_redraw()
	_pen.visible = not _line.is_blank()
	var tip := _line.nib() + _line.global_position - _pen.global_position
	_quill = tip if absf(tip.x - _quill.x) > 200.0 else Vector2(tip.x, lerpf(_quill.y, tip.y, 1.0 - exp(-26.0 * delta)))
	_pen.queue_redraw()


## Brings the newest line in sight, also when it is said already, unless a hand
## moved the paper.
func _scroll(delta: float) -> void:
	if absf(scroll_vertical - _scrolled) > 2.0:
		_follow = false
	if not _follow or line_count() == 0:
		return
	var newest := _lines.get_child(-1) as Regel
	var bottom := newest.position.y + newest.size.y - size.y
	if bottom > _scrolled:
		_scrolled = minf(lerpf(_scrolled, bottom, 1.0 - exp(-7.0 * delta)) + 0.5, bottom)
		scroll_vertical = roundi(_scrolled)
		_scrolled = maxf(_scrolled, scroll_vertical)


## With the keys or a controller: up and down move the paper as long as there
## is more of it, and else go on to the next control.
func _gui_input(event: InputEvent) -> void:
	for way: Array in [[&"ui_down", 90], [&"ui_up", -90], [&"ui_page_down", 400], [&"ui_page_up", -400]]:
		if event.is_action_pressed(way[0], true):
			var before := scroll_vertical
			scroll_vertical += int(way[1])
			if scroll_vertical != before:
				accept_event()
