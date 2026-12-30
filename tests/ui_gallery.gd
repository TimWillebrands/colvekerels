extends Node2D
## The gallery of the toolkit (slarp/ui/gallery.slarp) over a real level, to try how it
## feels: godot --path . tests/ui_gallery.tscn
## With `-- --photo=DIR` it goes through a few steps by itself and saves a picture of each,
## with `-- --film=DIR` it saves every frame of them, and with `-- --cost` it measures what
## the glass costs.

const Drawer = preload("res://core/ui/drawer.gd")
const KEYS := {"LEFT-KEY": KEY_LEFT, "RIGHT-KEY": KEY_RIGHT, "UP": KEY_UP, "DOWN": KEY_DOWN, "HOME": KEY_HOME, "END": KEY_END, "TAB": KEY_TAB,
	"ENTER": KEY_ENTER, "ESCAPE": KEY_ESCAPE, "BACKSPACE": KEY_BACKSPACE, "DELETE": KEY_DELETE, "PAGE_UP": KEY_PAGEUP, "PAGE_DOWN": KEY_PAGEDOWN,
	"SPACE": KEY_SPACE, "A": KEY_A, "C": KEY_C, "V": KEY_V, "X": KEY_X}

var core: RefCounted
var _drawing: Drawer
var _keys := {}
var _now := 0.0
var _size := Vector2.ZERO
var _spent: Array[int] = []
var _hand := Vector2(-1.0, -1.0)       # the pointer of a film


func _ready() -> void:
	core = Kern.make(&"SlarpUiGallery")
	var names := Kern.names(core.key_names())
	for i in names.size():
		_keys[KEYS[names[i]]] = i
	_keys[KEY_BACKTAB] = _keys[KEY_TAB]
	_drawing = Drawer.new(self, core)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--photo="):
			_photos(argument.trim_prefix("--photo="))
		elif argument.begins_with("--film="):
			_film(argument.trim_prefix("--film="))
		elif argument == "--cost":
			_cost()


func _exit_tree() -> void:
	_drawing.free_layers()


func _process(delta: float) -> void:
	_now += delta
	transform = get_viewport().get_final_transform().affine_inverse()
	var wide := (get_viewport().get_visible_rect().size * get_viewport().get_final_transform().get_scale()).round()
	if wide != _size:
		_size = wide
		core.size(wide.x, wide.y)
	var began := Time.get_ticks_usec()
	if core.tick(_now):
		queue_redraw()
		_spent.append(Time.get_ticks_usec() - began)
	match core.clipboard():
		1: DisplayServer.clipboard_set(core.copied().get_string_from_utf8())
		2: core.type(DisplayServer.clipboard_get().to_utf8_buffer())


func _draw() -> void:
	_drawing.draw(core.rows(), core.words())
	if _hand.x > 0.0:
		draw_circle(_hand, 6.0, Color(1.0, 1.0, 1.0, 0.85))


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var at: Vector2 = (make_input_local(event) as InputEventMouse).position
		_drawing.light(at)
		if event is InputEventMouseMotion:
			core.point(at.x, at.y)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				core.press(at.x, at.y, 1 if event.shift_pressed else 0)
			else:
				core.release(at.x, at.y)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			core.wheel(at.x, at.y, (-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0) * maxf(event.factor, 0.1))
	elif event is InputEventPanGesture:
		var pan := make_input_local(event) as InputEventPanGesture
		core.wheel(pan.position.x, pan.position.y, pan.delta.y)
	elif event is InputEventKey and event.pressed:
		var mods := (1 if event.shift_pressed else 0) + (2 if event.is_command_or_control_pressed() else 0) + (4 if event.alt_pressed else 0)
		if not (_keys.has(event.keycode) and core.key(_keys[event.keycode], mods)) and event.unicode >= 32:
			core.type(char(event.unicode).to_utf8_buffer())


func _photos(folder: String) -> void:
	var k := _size.y / 900.0 if _size.y > 0.0 else 1.0
	var steps := [["rest", func() -> void: pass, 40],
		["tab_moves", func() -> void: _click(Vector2(1500, 85)), 5],
		["notes", func() -> void: _hover(Vector2(1300, 300)), 40],
		["menu_grows", func() -> void: _click(Vector2(150, 33)), 5],
		["menu", func() -> void: _hover(Vector2(160, 150)), 40],
		["slider", func() -> void: _slide(), 25],
		["folded", func() -> void: _fold(), 60]]
	await get_tree().create_timer(4.0).timeout
	for step: Array in steps:
		(step[1] as Callable).call()
		for i: int in step[2]:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, step[0]])
	_spent.sort()
	print("layout: median %d us, highest %d us, scale %.2f" % [_spent[_spent.size() / 2], _spent[-1], k])
	get_tree().quit()


func _hover(at: Vector2) -> void:
	_drawing.light(at)
	core.point(at.x, at.y)


func _click(at: Vector2) -> void:
	_hover(at)
	core.press(at.x, at.y, 0)
	core.release(at.x, at.y)


func _slide() -> void:
	_click(Vector2(800, 400))   # shuts the menu
	_click(Vector2(1340, 85))
	await get_tree().process_frame
	await get_tree().process_frame
	core.press(1440.0, 243.0, 0)
	_hover(Vector2(1462, 243))


func _fold() -> void:
	core.release(1462.0, 243.0)
	_click(Vector2(33, 33))


## Moves the pointer there as a hand does, presses, and waits: each frame is a picture.
func _film(folder: String) -> void:
	await get_tree().create_timer(4.0).timeout
	var at := Vector2(620, 300)
	var number := 0
	# where to, what then (0 nothing, 1 press, 2 let go, 3 a click), and how many frames after it
	for step: Array in [[Vector2(168, 33), 3, 26], [Vector2(190, 110), 0, 10], [Vector2(190, 138), 3, 22], [Vector2(1500, 88), 3, 26], [Vector2(1340, 88), 3, 24],
			[Vector2(1438, 243), 1, 8], [Vector2(1510, 246), 0, 4], [Vector2(1400, 240), 0, 4], [Vector2(1450, 243), 2, 12], [Vector2(1390, 319), 3, 18], [Vector2(1398, 205), 3, 26],
			[Vector2(1420, 300), 3, 24], [Vector2(28, 133), 3, 24], [Vector2(28, 133), 3, 24], [Vector2(770, 867), 3, 20], [Vector2(33, 33), 3, 34], [Vector2(33, 33), 3, 34]]:
		var from := at
		var many := clampi(int(from.distance_to(step[0]) / 60.0), 1, 14)
		for i in many + int(step[2]):
			if i < many:
				at = from.lerp(step[0], smoothstep(0.0, 1.0, (i + 1.0) / many))
				_hover(at)
			elif i == many:
				if step[1] in [1, 3]:
					core.press(at.x, at.y, 0)
				if step[1] in [2, 3]:
					core.release(at.x, at.y)
			_hand = at
			queue_redraw()
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.resize(1120, 630, Image.INTERPOLATE_LANCZOS)
			image.save_jpg("%s/%03d.jpg" % [folder, number], 0.8)
			number += 1
	get_tree().quit()


## How long a frame takes with the screen and without it, in turn. Only true without vsync:
## godot --disable-vsync --path . tests/ui_gallery.tscn -- --cost
func _cost() -> void:
	await get_tree().create_timer(5.0).timeout
	var times := {true: [] as Array[float], false: [] as Array[float]}
	for round_of in 12:
		visible = round_of % 2 == 0
		for i in 10:
			await get_tree().process_frame
		var began := Time.get_ticks_usec()
		for i in 100:
			if visible:
				_hover(Vector2(1300 + i, 250))
			await get_tree().process_frame
		times[visible].append((Time.get_ticks_usec() - began) / 100000.0)
	for shown: bool in times:
		times[shown].sort()
		print("a frame, screen %s: median %.2f ms" % ["on" if shown else "off", times[shown][times[shown].size() / 2]])
	get_tree().quit()
