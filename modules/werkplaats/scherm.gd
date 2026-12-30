extends Node2D
## The screen of the workshop: the panels, the time line and the notes, around a
## world that stays free. SlarpWorkshopScreen (slarp/werkplaats/scherm/) decides
## what is on it and what a key or a press does; this passes the input on, draws
## the list that comes back, and carries requests and answers.
##
##   var screen := preload("res://modules/werkplaats/scherm.gd").new()
##   screen.ask = func(number: int, request: String) -> void:
##       workshop.ask(request, func(answer: String) -> void: screen.answer(number, answer), who)
##   screen.wish = func(what: Dictionary) -> void: ...   # {"wish": "try"}, {"wish": "choose", "ids": [12]}
##   add_child(screen)
##   screen.offer({"model": [...], "geest": [...]})      # what can be chosen, per sort of thing
##   screen.open("veldtochten/wiron/stroe")
##
## It works in the pixels of the window, whatever the stretch of the project. It is a
## tool and no page of the game, so it does not look like the paper theme: it is made with
## the toolkit of docs/ui.md, glass over the world, and core/ui/drawer.gd draws it.

const Drawer = preload("res://core/ui/drawer.gd")

## What carries a request away: ask(number, request). Its answer comes back
## through `answer` with the same number, at once or later.
var ask := Callable()
## What the screen wants of the shell that is no request: wish(dictionary).
var wish := Callable()
## The clipboard, so that a test can have one of its own.
var copy := func(words: String) -> void: DisplayServer.clipboard_set(words)
var paste := func() -> String: return DisplayServer.clipboard_get()
## Is a point of a line chosen in the world? Then Delete is for that point.
var point_chosen := func() -> bool: return false
## Off: no input is taken and nothing moves. For a scene that hides the workshop.
var awake := true

var core: RefCounted
var _drawing: Drawer
var _asked: Dictionary[String, Array] = {}   # what a picture is of, by the words of its row: [kind, keys]
var _keys: Dictionary[int, int] = {}   # a key of Godot: its number in the core
var _size := Vector2.ZERO
var _now := 0.0
var _looking := false                  # the right button is down in the world: its keys walk there


func _init() -> void:
	core = Kern.make(&"SlarpWorkshopScreen")
	if core == null:
		return
	var codes := {"LEFT": [KEY_LEFT], "RIGHT": [KEY_RIGHT], "UP": [KEY_UP], "DOWN": [KEY_DOWN], "HOME": [KEY_HOME], "END": [KEY_END],
		"TAB": [KEY_TAB, KEY_BACKTAB], "ENTER": [KEY_ENTER, KEY_KP_ENTER], "ESCAPE": [KEY_ESCAPE], "BACKSPACE": [KEY_BACKSPACE],
		"DELETE": [KEY_DELETE], "PAGE_UP": [KEY_PAGEUP], "PAGE_DOWN": [KEY_PAGEDOWN], "SPACE": [KEY_SPACE],
		"A": [KEY_A], "C": [KEY_C], "V": [KEY_V], "X": [KEY_X], "Z": [KEY_Z], "F": [KEY_F],
		"B": [KEY_B], "J": [KEY_J], "R": [KEY_R], "D": [KEY_D], "G": [KEY_G], "L": [KEY_L]}
	var keys := Kern.names(core.key_names())
	for i in keys.size():
		for code: int in codes[keys[i]]:
			_keys[code] = i
	_drawing = Drawer.new(self, core)
	core.mac(OS.has_feature("macos"))


func _exit_tree() -> void:
	if _drawing != null:
		_drawing.free_layers()


## What can be chosen for a number that names something, per sort.
func offer(names: Dictionary) -> void:
	core.offer(JSON.stringify(names).to_utf8_buffer())


func open(path: String) -> void:
	core.open(path.to_utf8_buffer())


func answer(number: int, text: String) -> bool:
	return core.answer(number, text.to_utf8_buffer())


## An answer to `since` that nobody asked for: what somebody else changed.
func news(text: String) -> bool:
	return core.news(text.to_utf8_buffer())


## Who is here: [{"name": "Tim", "colour": "one", "tag": "You", "peer": 1, "out": false}, ...];
## with `out` this person can put them out. `agents`: 1 when agents may come in, 0 when they
## may not, -1 when that is not for this person to say. `lacks`: why there is no agent to ask, or "".
func people(who: Array, invites := false, agents := -1, lacks := "") -> void:
	core.people(JSON.stringify({"people": who, "invites": invites, "agents": agents, "lacks": lacks}).to_utf8_buffer())


## The conversation with the agent, as SlarpWorkshopTalk gives it.
func talk(rows: PackedByteArray) -> void:
	core.talk(rows)


## These things are chosen in the middle, the last one last; [] for none.
func choose(ids: Array) -> void:
	core.choose(PackedFloat64Array(ids))


## The handles of the world are now for moving (0), turning (1) or the size (2).
func mode(which: int) -> void:
	core.mode(which)


## The menu of the right button for these things, at this place in the viewport.
func menu(ids: Array, at: Vector2) -> void:
	var here := get_global_transform_with_canvas().affine_inverse() * at
	core.menu(PackedFloat64Array(ids), here.x, here.y)


## What makes the small pictures in the list of Add: picture(kind, keys) -> Texture2D or null.
func pictures(from: Callable) -> void:
	_drawing.picture = func(which: String) -> Texture2D:
		if not _asked.has(which):
			var cut := which.find("\n")
			var keys: Variant = JSON.parse_string(which.substr(cut + 1))
			_asked[which] = [which.left(cut), keys if keys is Dictionary else {}]
		return from.callv(_asked[which])


## Says this for a while; `bad` when something went wrong.
func say(words: String, bad := false) -> void:
	core.say(words.to_utf8_buffer(), bad)


## Begins a note about what somebody pointed at in the middle: {"strokes": [[x, y, z, r], ...]}
## of the world, or {"bars": [from, to], "parts": [...]} of the sheet.
func about(what: Dictionary) -> void:
	core.about(JSON.stringify(what).to_utf8_buffer())


func _process(delta: float) -> void:
	if core == null or not awake:
		return
	_now += delta
	transform = _stretch().affine_inverse()
	var wide := (get_viewport().get_visible_rect().size * _stretch().get_scale()).round()
	if wide != _size:
		_size = wide
		core.size(wide.x, wide.y)
	exchange()
	if core.tick(_now):
		queue_redraw()


## Carries away what the screen wants to ask, and does what it wishes.
func exchange() -> void:
	while true:
		var number: int = core.next_ask()
		if number == 0:
			break
		var request: String = core.letter().get_string_from_utf8()
		if ask.is_valid():
			ask.call(number, request)
	while core.next_wish():
		var what: Dictionary = JSON.parse_string(core.letter().get_string_from_utf8())
		match what["wish"]:
			"copy":
				copy.call(what["text"])
			"paste":
				core.type(str(paste.call()).to_utf8_buffer())
			_:
				if wish.is_valid():
					wish.call(what)


func _stretch() -> Transform2D:
	return get_viewport().get_screen_transform() if get_viewport() is SubViewport else get_viewport().get_final_transform()


func _input(event: InputEvent) -> void:
	if core == null or not awake:
		return
	var taken := false
	if event is InputEventMouse:
		var at: Vector2 = (make_input_local(event) as InputEventMouse).position
		if event is InputEventMouseMotion:
			core.point(at.x, at.y)
			_drawing.light(at)
			taken = core.on_panel()
		elif event is InputEventMouseButton:
			var button := event as InputEventMouseButton
			var far := button.factor if button.factor > 0.0 else 1.0
			match button.button_index:
				MOUSE_BUTTON_LEFT:
					if button.pressed:
						taken = core.press(at.x, at.y, _mods(button))
					else:
						core.release(at.x, at.y)
				MOUSE_BUTTON_RIGHT:
					if button.pressed:
						taken = core.press_right(at.x, at.y)
						_looking = not taken
					else:
						_looking = false
				MOUSE_BUTTON_WHEEL_UP:
					taken = button.pressed and core.wheel(at.x, at.y, -far)
				MOUSE_BUTTON_WHEEL_DOWN:
					taken = button.pressed and core.wheel(at.x, at.y, far)
	elif event is InputEventPanGesture:
		var pan := make_input_local(event) as InputEventPanGesture
		taken = core.wheel(pan.position.x, pan.position.y, pan.delta.y)
	elif event is InputEventKey and event.pressed:
		taken = _key(event)
	if taken:
		get_viewport().set_input_as_handled()


func _key(event: InputEventKey) -> bool:
	var mods := _mods(event)
	if not core.typing():
		if _looking and mods & 2 == 0:
			return false
		if event.keycode in [KEY_DELETE, KEY_BACKSPACE] and point_chosen.call():
			return false
	if _keys.has(event.keycode) and core.key(_keys[event.keycode], mods):
		exchange()   # what was pasted is there before the next key
		return true
	if event.unicode < 32 or event.unicode == 127 or event.is_command_or_control_pressed():
		return false
	return core.type(char(event.unicode).to_utf8_buffer())


func _mods(event: InputEventWithModifiers) -> int:
	var mac := OS.has_feature("macos")
	return (1 if event.shift_pressed else 0) + (2 if event.is_command_or_control_pressed() else 0) \
		+ (4 if (event.alt_pressed if mac else event.ctrl_pressed) else 0)


func _draw() -> void:
	_drawing.draw(core.rows(), core.words())
