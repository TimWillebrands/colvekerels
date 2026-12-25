extends Control
## The music as a score that is written while it sounds: staves on paper that
## glide by, the bar that begins sketched in thin ink, and a quill that writes
## it out as it is heard. For who reads music it has clefs, signatures, beams,
## dynamics and the harmony in numerals; for who does not, a trail for how long
## a note is, a glow for what sounds, the quill on the melody and the names of
## who plays. The madder the music, the worse the hand.
##
## Feed it begin_bar() at every bar line and `heard` every frame (see score()
## and heard() of modules/muziek/muziek.gd). A bar engraves itself: maatblad.gd.

const Harmonie = preload("res://modules/muziek/harmonie.gd")
const Maatblad = preload("res://modules/muziekkamer/maatblad.gd")
const Noteer = preload("res://modules/muziekkamer/noteer.gd")
const Palet = preload("res://sfeer/palet.gd")

const CLEFS := ["\uE050", "\uE05C", "\uE062", "\uE069"]
const CLEF_STEPS := [2, 4, 6, 4]
## Steps a signature stands lower than in a treble clef.
const CLEF_DOWN := [0, 1, 2, 0]
## Pixels over which the bars fade under the margin.
const FADE := 70.0
const ROMAN := ["", "I", "II", "III", "IV", "V", "VI"]

## The page was clicked.
signal pressed

## From top to bottom. An instrument on none of them goes by its pitch.
@export var staves: Array[Notenbalk] = []

@export_group("Sizes")
## Between two lines of a staff; everything else follows from it.
@export_range(4.0, 20.0, 0.5, "suffix:px") var line_gap := 9.5
@export_range(20.0, 300.0, 1.0, "suffix:px") var beat_wide := 92.0
## The margin with the clefs and the names.
@export_range(80.0, 500.0, 1.0, "suffix:px") var margin := 236.0
## Where the quill stands, of the width of the page.
@export_range(0.3, 0.95, 0.01) var nib_at := 0.74
@export_range(0.0, 200.0, 1.0, "suffix:px") var room_above := 64.0
@export_range(0.0, 200.0, 1.0, "suffix:px") var room_below := 44.0

@export_group("Ink")
@export var ink := Palet.INKT
@export var second_ink := Palet.SEPIA
## Headings, and the notes that answer the game.
@export var accent := Palet.LAKROOD
@export var line_ink := Color(Palet.SEPIA, 0.95)
@export var glow := Palet.BARNSTEEN
## How dark the trail behind a note is.
@export_range(0.0, 1.0, 0.01) var trail := 0.16
@export_range(0.0, 1.0, 0.01) var glow_strength := 0.75
@export_range(2.0, 40.0, 0.5, "suffix:px") var glow_radius := 19.0

@export_group("Madness")
## How far an unsteady hand strays when the music is at its maddest.
@export_range(0.0, 8.0, 0.1, "suffix:px") var unsteady := 2.6
## From this madness up the ink blots.
@export_range(0.0, 1.0, 0.01) var blots_from := 0.3
@export_range(0, 60) var most_blots := 14

@export_group("Words")
@export var silent_text := "Het is stil. Klik op het blad om te spelen."
@export var lull_text := "eb"
@export var flood_text := "vloed"
@export var run_up_text := "opmaat"
@export var ending_text := "Slot"
@export var after_text := "na de wedstrijd"

## Bars that were heard since the start; below zero when nothing plays.
var heard := -1.0
## The names of the instruments, by id.
var names: Dictionary = {}
## The pitch class of the key of the newest bar.
var key_pc := 0

var _bars: Array[Maatblad] = []
var _fifths := 0
var _camera := 0.0       # what stands at the left edge of the page
var _place := -1.0       # `heard`, without the little jumps of the sound card
var _speed := 0.5        # bars a second
var _loudness := -1
var _tempo := 0
var _quill := Vector2.ZERO
var _staff_by_id: Dictionary = {}
var _halo: GradientTexture2D

@onready var _page: Control = %Blad
@onready var _light: Control = %Gloed
@onready var _pen: Control = %Veer


func _ready() -> void:
	for s in staves.size():
		for id: String in staves[s].instruments:
			_staff_by_id[StringName(id)] = s
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	_halo = GradientTexture2D.new()
	_halo.gradient = gradient
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1.0, 0.5)
	_light.draw.connect(_draw_light)
	_pen.draw.connect(_draw_pen)
	resized.connect(_lay_out)


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()


## A bar has begun: the state of the music and its notes. The list may grow
## while the bar plays.
func begin_bar(state: Dictionary, notes: Array) -> void:
	var index := int(state["bar_count"]) - 1
	var before: Maatblad = _bars[-1] if not _bars.is_empty() else null
	if before != null and before.index != index - 1:
		clear()
		before = null
	var bar := Maatblad.new()
	bar.sheet = self
	bar.state = state
	bar.notes = notes
	bar.index = index
	key_pc = Harmonie.key(state["key"])
	bar.fifths = Noteer.signature(state["key"], state["scale"])
	bar.new_signature = before != null and before.fifths != bar.fifths
	bar.new_measure = before == null or before.state["beats"] != state["beats"]
	_say(bar, before)
	bar.lead = 16.0 + (8.0 if bar.heavy_line else 0.0)
	if bar.new_signature:
		bar.lead += absi(bar.fifths) * line_gap + 8.0
	if bar.new_measure:
		bar.lead += line_gap * 2.4
	bar.body = float(state["beats"]) * beat_wide
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.use_parent_material = true
	bar.position.x = before.position.x + before.wide() if before != null else 0.0
	bar.size = Vector2(bar.wide(), size.y)
	_bars.append(bar)
	_page.add_child(bar)
	if before == null:
		_place = index
		_camera = bar.position.x + bar.x_of(0.0) - size.x * nib_at
	while _bars.size() > 2 and _bars[0].position.x + _bars[0].wide() < _camera - 200.0:
		_bars.pop_front().queue_free()


func clear() -> void:
	for bar in _bars:
		bar.queue_free()
	_bars.clear()
	_place = -1.0
	_loudness = -1
	_tempo = 0


## The words over a bar and the lines around it: only what is new.
func _say(bar: Maatblad, before: Maatblad) -> void:
	var now := bar.state
	var was := before.state if before != null else {}
	var act_began: bool = was.is_empty() or was["act"] != now["act"] or was["lingering"] != now["lingering"]
	if now["ending"]:
		if was.is_empty() or not was["ending"]:
			bar.heading = ending_text
			bar.heavy_line = true
		bar.last_line = now["bar"] == now["bars"]
	elif act_began:
		bar.heading = "%s. %s" % [ROMAN[clampi(int(now["act"]), 0, 6)], now["act_label"]]
		if now["lingering"]:
			bar.remark = after_text
		bar.heavy_line = before != null
	if not now["ending"] and not now["lingering"]:
		if now["run_up"]:
			if was.is_empty() or not was["run_up"]:
				bar.remark = run_up_text
			var left := maxi(int(now["to_flood"]), 0)
			bar.opening = Vector2(1.0 / (left + 2.0), 1.0 / (left + 1.0)) * 1.1
		elif now["resting"]:
			if was.is_empty() or not was["resting"]:
				bar.remark = lull_text
		elif not was.is_empty() and (was["resting"] or was["run_up"]):
			bar.remark = flood_text
			bar.heavy_line = true
	var loud := float(now["force"]) * 7.0 * (0.45 if now["resting"] else 1.0)
	if _loudness == -1 or absf(loud - _loudness) > 0.65:
		_loudness = clampi(roundi(loud), 0, 7)
		bar.loudness = _loudness
	var tempo := roundi(float(now["tempo"]))
	if _tempo == 0 or absi(tempo - _tempo) >= 5 or (act_began and tempo != _tempo):
		_tempo = tempo
		bar.tempo = tempo


# --- where things stand ------------------------------------------------------

## The y of the top line of a staff.
func top_of(staff: int) -> float:
	var each := (size.y - room_above - room_below) / maxi(staves.size(), 1)
	return room_above + each * (staff + 0.5) - line_gap * 2.0


func staff_of(instrument: StringName) -> int:
	return _staff_by_id.get(instrument, 0)


## On which staff each instrument in these notes is written, by its id.
func staves_of(notes: Array) -> Dictionary:
	var sums := {}
	for note: Array in notes:
		var sum: Vector2 = sums.get(note[2], Vector2.ZERO)
		sums[note[2]] = sum + Vector2(float(note[3]), 1.0)
	var found := {}
	for id: StringName in sums:
		var home := staff_of(id)
		found[id] = home
		var mean: float = sums[id].x / sums[id].y + 12.0 * maxi(int(staves[home].written_up.get(String(id), 0)), 0)
		if mean < staves[home].sinks_under:
			for s in staves.size():
				if staves[s].clef == Notenbalk.Sleutel.BAS:
					found[id] = s
					break
	return found


func drum_step(staff: int, instrument: StringName) -> int:
	var at := staves[staff].instruments.find(String(instrument))
	return staves[staff].places[at] if at >= 0 and at < staves[staff].places.size() else 4


func music_font() -> Font:
	return get_theme_font(&"font", &"Noten")


## Draws the sharps or flats of a key on a staff of `on`.
func draw_signature(on: CanvasItem, staff: int, fifths: int, x: float, colour: Color) -> void:
	var clef := staves[staff].clef
	if clef == Notenbalk.Sleutel.SLAGWERK:
		return
	for i in absi(fifths):
		var step: int = (Noteer.SHARP_STEPS if fifths > 0 else Noteer.FLAT_STEPS)[i] - CLEF_DOWN[clef]
		on.draw_string(music_font(), Vector2(x + i * line_gap, top_of(staff) + (8 - step) * line_gap * 0.5),
				Maatblad.SIGNS[1 if fifths > 0 else -1], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(line_gap * 4.0), colour)


func _lay_out() -> void:
	for bar in _bars:
		bar.size.y = size.y
		bar.queue_redraw()
	queue_redraw()


## The bar at a place, or null.
func _bar_at(place: float) -> Maatblad:
	for bar in _bars:
		if bar.index == int(floor(place)):
			return bar
	return null


# --- every frame -------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_place = heard
		return
	_follow(delta)
	var bar := _bar_at(_place)
	var nib := 100000.0
	if bar != null and heard >= 0.0:
		var at := _place - bar.index
		var x := bar.position.x + bar.x_of(at)
		var wanted := x - size.x * nib_at
		if absf(wanted - _camera) > size.x:
			_camera = wanted
		_camera += _speed * bar.wide() * delta
		_camera = lerpf(_camera, wanted, 1.0 - exp(-4.0 * delta))
		nib = x - _camera
		if bar.fifths != _fifths:
			_fifths = bar.fifths
		_move_quill(bar, at, nib, delta)
	_page.position.x = -_camera
	var ink_material := _page.material as ShaderMaterial
	ink_material.set_shader_parameter(&"nib", global_position.x + nib)
	ink_material.set_shader_parameter(&"fade", FADE)
	ink_material.set_shader_parameter(&"left", global_position.x + margin - 20.0)
	queue_redraw()
	_light.queue_redraw()
	_pen.visible = heard >= 0.0 and bar != null
	_pen.queue_redraw()


## The sound card tells the time in steps; the page glides.
func _follow(delta: float) -> void:
	if heard < 0.0:
		return
	var bar := _bar_at(heard)
	if bar != null:
		_speed = float(bar.state["tempo"]) / 60.0 / float(bar.state["beats"])
	if absf(heard - _place) > 0.5 or _place < 0.0:
		_place = heard
		return
	_place += _speed * delta
	_place = maxf(lerpf(_place, heard, 1.0 - exp(-8.0 * delta)), 0.0)


## The tip goes to the note of the highest staff that sounds.
func _move_quill(bar: Maatblad, at: float, x: float, delta: float) -> void:
	var best: Dictionary = {}
	for mark in bar.marks:
		if mark["at"] <= at + 0.02 and mark["end"] >= at and not mark["drums"]:
			if best.is_empty() or mark["staff"] < best["staff"] or (mark["staff"] == best["staff"] and mark["at"] > best["at"]):
				best = mark
	var y: float = best["pos"].y if not best.is_empty() else _quill.y
	if _quill == Vector2.ZERO:
		_quill.y = top_of(0)
	_quill = Vector2(x, lerpf(_quill.y, y, 1.0 - exp(-22.0 * delta)))


# --- drawing -----------------------------------------------------------------

## The margin: who plays on which staff, the clefs and the key.
func _draw() -> void:
	var bar := _bar_at(_place) if heard >= 0.0 else null
	var playing := {}
	if bar != null:
		var places := staves_of(bar.notes)
		for note: Array in bar.notes:
			var staff: int = places[note[2]]
			if not playing.has(staff):
				playing[staff] = []
			var called := _called(note[2], staff)
			if not playing[staff].has(called):
				playing[staff].append(called)
	var italic := get_theme_font(&"font", &"Cursief")
	var small_caps := get_theme_font(&"font", &"Kop")
	var clef_x := margin - 70.0 - 7.0 * line_gap * 0.5
	var full := margin - 20.0 if not _bars.is_empty() else size.x - 12.0
	for s in staves.size():
		var top := top_of(s)
		var sounds := playing.has(s)
		for line in 5:
			var y := top + line * line_gap
			draw_line(Vector2(clef_x - 10.0, y), Vector2(full, y), line_ink, 1.2, true)
			if not _bars.is_empty():
				# Goes thin where the bars, which fade in there, take over.
				draw_polyline_colors([Vector2(full, y), Vector2(full + FADE, y)], [line_ink, Color(line_ink, 0.0)], 1.2, true)
		draw_string(music_font(), Vector2(clef_x, top + (8 - CLEF_STEPS[staves[s].clef]) * line_gap * 0.5), CLEFS[staves[s].clef],
				HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(line_gap * 4.0), ink)
		draw_signature(self, s, _fifths, clef_x + line_gap * 3.1, ink)
		draw_string(small_caps, Vector2(8, top + line_gap * 0.9), staves[s].label, HORIZONTAL_ALIGNMENT_LEFT, clef_x - 24.0, 19,
				Color(staves[s].ink, 1.0 if sounds else 0.5))
		if sounds:
			draw_multiline_string(italic, Vector2(8, top + line_gap * 3.0), ", ".join(playing[s]), HORIZONTAL_ALIGNMENT_LEFT,
					clef_x - 22.0, 15, 3, second_ink)
	# One line down the front binds the staves together.
	draw_line(Vector2(clef_x - 10.0, top_of(0)), Vector2(clef_x - 10.0, top_of(staves.size() - 1) + line_gap * 4.0), ink, 2.5)
	# What this is and where it has got to, over the margin.
	if bar != null:
		draw_string(small_caps, Vector2(8, 26), str(bar.state["title"]), HORIZONTAL_ALIGNMENT_LEFT, margin + 200.0, 22, ink)
		var act := ending_text if bar.state["ending"] else "%s. %s" % [ROMAN[clampi(int(bar.state["act"]), 0, 6)], bar.state["act_label"]]
		draw_string(italic, Vector2(8, 48), act, HORIZONTAL_ALIGNMENT_LEFT, margin + 200.0, 20, accent)
	if _bars.is_empty():
		draw_string(italic, Vector2(margin + 40.0, top_of(0) - line_gap * 4.0), silent_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, second_ink)


## The short name of an instrument: "Strijkers" for "Strijkers, tremolo", but
## all of it where that would be the name of another staff.
func _called(id: StringName, staff: int) -> String:
	var whole := str(names.get(id, id))
	var short := whole.get_slice(",", 0)
	for s in staves.size():
		if s != staff and staves[s].label == short:
			return whole
	return short


## What sounds, by candle light.
func _draw_light() -> void:
	if heard < 0.0:
		return
	var here := _bar_at(_place)
	if here == null:
		return
	var nib := here.position.x + here.x_of(_place - here.index) - _camera
	_light.draw_texture_rect(_halo, Rect2(nib - 46.0, 0.0, 92.0, size.y), false, Color(glow, 0.20))
	for bar in _bars:
		if bar.index < here.index - 2 or bar.index > here.index:
			continue
		var at := _place - bar.index
		var beats := float(bar.state["beats"])
		for mark in bar.marks:
			var gone: float = (at - mark["at"]) * beats
			if gone < 0.0 or (at > mark["end"] and gone > 0.35):
				continue
			var burns: float = mark["velocity"] * (0.3 + 0.7 * exp(-gone * 2.5)) * glow_strength
			var radius := glow_radius * (0.7 + 0.6 * float(mark["velocity"])) * (1.0 + 0.5 * exp(-gone * 6.0))
			var middle: Vector2 = mark["pos"] + Vector2(bar.position.x - _camera, 0.0)
			if middle.x < margin:
				continue
			_light.draw_texture_rect(_halo, Rect2(middle - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false,
					Color(accent if mark["stinger"] else glow, clampf(burns, 0.0, 1.0)))


## A goose quill, its tip on the melody.
func _draw_pen() -> void:
	var tip := _quill + Vector2(3.0, -2.0)
	var along := Vector2(0.62, -0.78)
	var across := Vector2(-along.y, along.x)
	var spine := func(t: float) -> Vector2: return tip + along * 118.0 * t + across * 13.0 * t * t
	var vane := PackedVector2Array()
	var back := PackedVector2Array()
	for i in 13:
		var t := 0.3 + 0.7 * i / 12.0
		var out := sin((t - 0.3) / 0.7 * PI * 0.92 + 0.12)
		vane.append(spine.call(t) - across * 11.0 * out)
		back.append(spine.call(t) + across * 6.0 * out)
	back.reverse()
	vane.append_array(back)
	_pen.draw_colored_polygon(vane, Palet.PERKAMENT)
	vane.append(vane[0])
	_pen.draw_polyline(vane, second_ink, 1.3, true)
	var shaft := PackedVector2Array()
	for i in 9:
		shaft.append(spine.call(i / 8.0))
	_pen.draw_polyline(shaft, second_ink, 2.2, true)
	for i in 5:
		var t := 0.42 + i * 0.11
		_pen.draw_line(spine.call(t), spine.call(t + 0.09) - across * 8.0, Color(second_ink, 0.45), 1.0, true)
	_pen.draw_circle(tip, 1.8, ink, true, -1.0, true)
