extends Node2D
## The music sheet: what is in the middle of the workshop when the open file is a track
## (docs/werkplaats.md, "The music sheet"). SlarpWorkshopSheet (slarp/werkplaats/muziek/)
## decides what is on it and what a press or a key does; this passes the input on, draws the
## list that comes back, carries the changes to the session (service "workshop"), and plays.
##
## What somebody else changes comes in with `follow`. Playing, the loop, the three numbers,
## mute and solo are for this person, and not in the document.

signal chosen_changed(ids: Array)
## Something that cannot be, in words for the person.
signal refused(why: String)
## Somebody pointed at bars for a new note: [first, last] from 1, and the ids of the parts.
## The phrase that they are in is what is chosen by then.
signal area_wanted(bars: Array, parts: Array)
## The right button: what is chosen there, and where in the window.
signal menu_wanted(ids: Array, at: Vector2)

const Colours = preload("res://core/ui/colours.gd")
const Drawer = preload("res://core/ui/drawer.gd")
const Track = preload("res://modules/werkplaats/muziekblad_stuk.gd")
const Spel = preload("res://modules/werkplaats/muziekblad_spel.gd")

## What the panels leave free, in pixels of the window; the water of the sheet lies under them too.
var middle := Rect2()

var core: RefCounted
var spel: Spel
var _ctx: RefCounted
var _workshop: Object
var _path := ""
var _thing := {}                      # the track, as the document last said it
var _track: Track                     # the same for the conductor, made when it is needed
var _drawing: Drawer
var _line := ColorRect.new()          # what runs along while it plays
var _keys: Dictionary[int, int] = {}
var _now := 0.0
var _size := Rect2()
var _mine := false                    # the last press was on the sheet, so the keys are for it


func _init(ctx: RefCounted, workshop: Object) -> void:
	_ctx = ctx
	_workshop = workshop
	visible = false
	z_index = -1                      # the panels lie over it, also when it comes first with the input
	core = Kern.make(&"SlarpWorkshopSheet")
	if core == null:
		return
	var codes := {"LEFT": [KEY_LEFT], "RIGHT": [KEY_RIGHT], "HOME": [KEY_HOME], "END": [KEY_END], "ENTER": [KEY_ENTER, KEY_KP_ENTER],
		"ESCAPE": [KEY_ESCAPE], "BACKSPACE": [KEY_BACKSPACE], "DELETE": [KEY_DELETE], "SPACE": [KEY_SPACE], "TAB": [KEY_TAB],
		"A": [KEY_A], "C": [KEY_C], "V": [KEY_V], "X": [KEY_X]}
	var names := Kern.names(core.key_names())
	for i in names.size():
		for code: int in codes[names[i]]:
			_keys[code] = i
	_drawing = Drawer.new(self, core)
	spel = Spel.new()
	add_child(spel)
	_line.color = Colours.GOLD
	_line.visible = false
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.z_index = 1
	add_child(_line)


func _exit_tree() -> void:
	if _drawing != null:
		_drawing.free_layers()


## False when this file is no track.
func open(path: String) -> bool:
	if core == null:
		return false
	if path != _path:
		_quiet()
	_path = path
	if not _look():
		return false
	visible = true
	get_parent().move_child(self, -1)
	return true


func close() -> void:
	_quiet()
	_path = ""
	_thing = {}
	_track = null
	visible = false


## The document has changed.
func follow() -> void:
	if visible and not _look():
		_quiet()


## The panels chose these things. It does not say so back.
func choose(ids: Array) -> void:
	if visible and not ids.is_empty():
		core.choose(int(ids[-1]))


func set_middle(to: Rect2) -> void:
	middle = to


func _quiet() -> void:
	if spel != null:
		spel.stop()
		core.sounding(-1, -1, 0, 0)
	_line.visible = false


## Asks for the track and its notes. True when it is one; the answer may come later on a peer.
func _look() -> bool:
	var path := _path
	var is_track := [path.begins_with("stukken/")]
	_workshop.ask(JSON.stringify({"do": "look", "at": path}), func(answer: String) -> void:
		if not is_instance_valid(self) or path != _path:
			return
		is_track[0] = core.load(answer.to_utf8_buffer())
		if is_track[0]:
			_thing = JSON.parse_string(answer)["thing"]
			_track = null
			if spel.is_playing():
				_refuse(spel.change(_made()))
		elif visible:
			close())
	if is_track[0]:
		_workshop.ask(JSON.stringify({"do": "notes"}), func(answer: String) -> void:
			if is_instance_valid(self) and path == _path:
				core.notes(answer.to_utf8_buffer()))
	return is_track[0]


func _made() -> Track:
	if _track == null:
		_track = Track.new(_thing)
	return _track


func _refuse(why: String) -> void:
	if why != "":
		refused.emit(why)


func _process(delta: float) -> void:
	if not visible:
		return
	_now += delta
	transform = _stretch().affine_inverse()
	var wide := (get_viewport().get_visible_rect().size * _stretch().get_scale()).round()
	var room := middle if middle.has_area() else Rect2(Vector2.ZERO, wide)
	if Rect2(room.position, room.size + Vector2(0.0, wide.y)) != _size:
		_size = Rect2(room.position, room.size + Vector2(0.0, wide.y))
		core.size(room.position.x, room.position.y, room.size.x, room.size.y, wide.y)
	exchange()
	_run_along()
	if core.tick(_now):
		queue_redraw()


## The line stands where the music is heard.
func _run_along() -> void:
	var at := spel.place()
	if at.is_empty():
		if not spel.is_playing():
			core.sounding(-1, -1, 0, 0)
		_line.visible = false
		return
	core.sounding(at[0], at[1], floori(at[2]), at[3])
	var x: float = core.line_at(at[2])
	_line.visible = x >= 0.0
	_line.position = Vector2(roundf(x), core.line_top())
	_line.size = Vector2(2.0, core.line_bottom() - core.line_top())


## Carries away what the sheet changes, and does what it wishes.
func exchange() -> void:
	while core.next_wish():
		var what: Dictionary = JSON.parse_string(core.letter().get_string_from_utf8())
		match what["wish"]:
			"choose":
				if what.has("new"):
					_tell_new(_whole(what["ids"]))
				else:
					chosen_changed.emit(_whole(what["ids"]))
			"refuse":
				refused.emit(what["why"])
			"numbers":
				spel.numbers(what["progress"], what["pressure"], what["rest"])
			"loop":
				spel.loop(what)
			"silent":
				spel.silent(what["parts"])
			"play":
				var why := spel.play(_made(), [int(what["act"]), int(what["phrase"])], int(what["bar"]))
				_refuse("This track cannot play: %s." % why if why != "" else "")
			"stop":
				_quiet()
			"area":
				area_wanted.emit(_whole(what["bars"]), _whole(what["parts"]))
			"menu":
				menu_wanted.emit(_whole(what["ids"]), Vector2(what["x"], what["y"]))
			"again":
				_look.call_deferred()
			"copy":
				DisplayServer.clipboard_set(what["text"])
			"paste":
				core.type(DisplayServer.clipboard_get().to_utf8_buffer())
	while true:
		var number: int = core.next_ask()
		if number == 0:
			break
		_workshop.ask(core.letter().get_string_from_utf8(), func(answer: String) -> void:
			if is_instance_valid(self):
				core.answer(number, answer.to_utf8_buffer()))


## The panels hear of a new thing after the sheet does, and can only choose what they know.
func _tell_new(ids: Array) -> void:
	for i in 3:
		await get_tree().process_frame
	chosen_changed.emit(ids)


static func _whole(numbers: Array) -> Array:
	return numbers.map(func(n: Variant) -> int: return int(n))


func _stretch() -> Transform2D:
	return get_viewport().get_screen_transform() if get_viewport() is SubViewport else get_viewport().get_final_transform()


## The panels, when they are there: what lies over the sheet is theirs.
func _panels() -> RefCounted:
	var view: Object = _ctx.service(&"workshop_view") if _ctx != null else null
	return view.screen.core if view != null and view.screen != null else null


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var panels := _panels()
	var taken := false
	if event is InputEventMouse or event is InputEventPanGesture:
		var at: Vector2 = make_input_local(event).position
		if event is InputEventMouseMotion:
			core.point(at.x, at.y)   # the panels hear of it too
			_drawing.light(at)
			return
		var over: bool = panels != null and panels.on_panel()
		if event is InputEventPanGesture:
			if not over:
				var pan := event as InputEventPanGesture
				var side := absf(pan.delta.x) > absf(pan.delta.y)
				taken = core.wheel(at.x, at.y, pan.delta.x if side else pan.delta.y, 1 if side else _mods(pan) & 2)
		else:
			taken = _mouse(event as InputEventMouseButton, at, over)
	elif event is InputEventKey and event.pressed:
		taken = _key(event as InputEventKey, panels)
	if taken:
		get_viewport().set_input_as_handled()
		exchange()


func _mouse(button: InputEventMouseButton, at: Vector2, over: bool) -> bool:
	var far := button.factor if button.factor > 0.0 else 1.0
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			if not button.pressed:
				core.release(at.x, at.y)
				exchange()
				return false
			_mine = not over and core.press(at.x, at.y, _mods(button))
			if not _mine and core.typing():
				core.key(_keys[KEY_ENTER], 0)
			exchange()
			return _mine
		MOUSE_BUTTON_RIGHT:
			return button.pressed and not over and core.menu(at.x, at.y)
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			return button.pressed and not over and core.wheel(at.x, at.y, -far if button.button_index == MOUSE_BUTTON_WHEEL_UP else far, _mods(button))
		MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT:
			return button.pressed and not over and core.wheel(at.x, at.y, -far if button.button_index == MOUSE_BUTTON_WHEEL_LEFT else far, 1)
	return false


func _key(event: InputEventKey, panels: RefCounted) -> bool:
	if panels != null and panels.typing():
		return false
	# Space is for the music wherever somebody pressed last; the other keys go where they were.
	if not _mine and not core.typing() and event.keycode != KEY_SPACE:
		return false
	var mods := _mods(event)
	if core.typing() and event.unicode >= 32 and event.unicode != 127 and not event.is_command_or_control_pressed():
		return core.type(char(event.unicode).to_utf8_buffer())
	if event.echo and event.keycode == KEY_SPACE:
		return true
	return _keys.has(event.keycode) and core.key(_keys[event.keycode], mods)


func _mods(event: InputEventWithModifiers) -> int:
	var mac := OS.has_feature("macos")
	return (1 if event.shift_pressed else 0) + (2 if event.is_command_or_control_pressed() else 0) \
		+ (4 if (event.alt_pressed if mac else event.ctrl_pressed) else 0)


func _draw() -> void:
	_drawing.draw(core.rows(), core.words())
