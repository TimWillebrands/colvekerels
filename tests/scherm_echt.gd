extends "res://core/module.gd"
## The screens with the real game: presses the keys a player would and takes a
## screenshot after each, to see that scherm reads the real modules right.
##
##   xvfb-run -a godot --path . --resolution 1920x1080 -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##       --level=res://tests/kaasmarkt_baan.tscn --with=ambachten:... (every module) \
##       --with=scherm:res://modules/scherm/scherm.tscn --with=echt:res://tests/scherm_echt.gd
##
##   --echt-map=DIR   where the PNGs go (default /tmp/tg/scherm/echt)
##
## Prints SCHERM ECHT PASS, or FAIL with what was missing.

class StillBrain extends RefCounted:
	var yaw := deg_to_rad(150.0)
	var pitch := deg_to_rad(-12.0)

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


var _folder := ""
var _failed := false


func _module_start() -> void:
	if ctx.headless:
		print("SCHERM ECHT PASS (headless: nothing to look at)")
		get_tree().quit(0)
		return
	_folder = str(ctx.args.get("echt-map", "/tmp/tg/scherm/echt"))
	DirAccess.make_dir_recursive_absolute(_folder)
	var kolvers: Object = ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.set_local_brain(StillBrain.new())
	_run()


func _run() -> void:
	await _wait(2.5)
	_expect("the book opens by itself, to choose a start", _modal() == "Boek" and _choosing())
	await _shot("01_keuze")
	var progress: Object = ctx.service(&"progress")
	var starts: Array = progress.web_nodes(ctx.net.local_id()).filter(
			func(n: Dictionary) -> bool: return n["start_for"] == "bouwkundige") if progress != null else []
	if not starts.is_empty():
		_click(_find(&"Web"), str(starts[0]["id"]))
	await _wait(0.8)
	var classes: Object = ctx.service(&"classes")
	_expect("clicking a start chose its class", classes != null and str(classes.class_of(ctx.net.local_id())) == "bouwkundige")
	_expect("and closed the book", _modal() == "")
	var stroke: Object = ctx.service(&"stroke")
	_expect("the hand panel shows the real stroke", stroke != null and _in_hand() == str(stroke.current_label()))
	await _shot("02_wacht")
	# Under xvfb the mouse cannot be captured, so gameplay keys are ignored;
	# ask the services directly.
	var towers: Object = ctx.service(&"towers")
	if towers != null:
		towers.select("pijltoren")
	await _wait(0.5)
	_expect("and the real tower that is taken up", _in_hand() == "Pijltoren")
	await _shot("03_bouw")
	if towers != null:
		towers.select("")
	var waves: Object = ctx.service(&"waves")
	if waves != null:
		waves.request_next()
	await _wait(6.0)
	await _shot("04_vloed")
	_press(KEY_TAB)
	await _wait(0.6)
	_expect("book opens", _modal() == "Boek")
	await _shot("05_boek")
	await _grow_and_buy()
	_press(KEY_TAB)
	await _wait(0.4)
	await _hat_rack()
	print("SCHERM ECHT FAIL" if _failed else "SCHERM ECHT PASS")
	get_tree().quit(1 if _failed else 0)


## The hat rack with the real hats: the doll, grown by now, faces the player
## and changes hat and face.
func _hat_rack() -> void:
	var hats: Object = ctx.service(&"hats")
	if hats == null:
		print("[echt] no hats module: the hat rack is not tried")
		return
	var me := ctx.net.local_id()
	_press(KEY_K)
	await _wait(1.0)
	_expect("K opens the hat rack", _modal() == "Kapstok")
	await _shot("09_kapstok")
	_press(KEY_4)
	await _wait(0.6)
	_expect("4 puts the fourth hat on", hats.hat_of(me) == str(hats.kinds()[3]["id"]))
	await _shot("10_kapstok_hoed")
	var face: int = hats.face_of(me)
	(_find(&"AnderGezicht") as Button).pressed.emit()
	await _wait(0.6)
	_expect("another face", hats.face_of(me) != face)
	await _shot("11_kapstok_gezicht")
	_press(KEY_K)
	await _wait(0.8)
	_expect("K closes it", _modal() == "")
	await _shot("12_kapstok_dicht")


## Earns levels and team points the way the game would (bus events on the
## host), takes nodes and buys one for the guild by clicking them in the
## book, and photographs the book and a node's text.
func _grow_and_buy() -> void:
	var progress: Object = ctx.service(&"progress")
	var me := ctx.net.local_id()
	if progress == null:
		return
	ctx.bus.emit(&"mob.hit", {"id": 1, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 1800.0, "by": me, "source": &"bal", "left": 0.0})
	ctx.bus.emit(&"waves.cleared", {"wave": 1, "of": 6, "flawless": true})
	await _wait(0.8)
	var web: Control = _find(&"Web")
	var tree: Control = _find(&"Boom")
	for round in 3:
		var open: Array = progress.web_nodes(me).filter(func(n: Dictionary) -> bool: return n["available"])
		if open.is_empty():
			break
		_click(web, str(open[0]["id"]))
		await _wait(0.4)
	var held: Array = progress.web_nodes(me).filter(func(n: Dictionary) -> bool: return n["taken"])
	_expect("clicking the web took nodes", held.size() >= 3)
	_click(tree, "windmolen")
	await _wait(0.4)
	_expect("clicking the tree bought the windmolen", progress.unlocked("windmolen"))
	await _wait(2.0)
	await _shot("06_boek_gegroeid")
	var groot: Array = progress.web_nodes(me).filter(func(n: Dictionary) -> bool: return n["size"] == "groot")
	_hover(tree, "")
	_hover(web, str(groot[0]["id"]))
	await _wait(0.3)
	await _shot("07_boek_uitleg")
	for step in 6:
		_wheel(web, str(held[0]["id"]))
	await _wait(0.3)
	await _shot("08_boek_dichtbij")


## The name on the hand panel, "" while there is none.
func _in_hand() -> String:
	var hand := _find(&"Hand")
	return (hand.get_node(^"%Naam") as Label).text if hand != null and hand.is_visible_in_tree() else ""


func _find(node_name: StringName) -> Control:
	return get_parent().get_node(^"scherm").find_child(String(node_name), true, false) as Control


## The map reports local coordinates. Input.parse_input_event takes window pixels.
func _window_position(map: Control, id: String) -> Vector2:
	var local: Vector2 = map.call(&"screen_position", id)
	return get_viewport().get_final_transform() * map.get_global_transform_with_canvas() * local


func _click(map: Control, id: String) -> void:
	var at: Vector2 = _window_position(map, id)
	_hover(map, id)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)


func _hover(map: Control, id: String) -> void:
	var at: Vector2 = _window_position(map, id) if id != "" else Vector2(5, 5)
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	Input.parse_input_event(event)


func _wheel(map: Control, id: String) -> void:
	var at: Vector2 = _window_position(map, id)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)


func _choosing() -> bool:
	var book := _find(&"Boek")
	return book != null and book.visible and book.call(&"is_choosing")


func _modal() -> String:
	var scherm: Node = get_parent().get_node_or_null(^"scherm")
	if scherm == null:
		return "?"
	var open: Variant = scherm.get(&"_open")
	return (open as Node).name if open is Node else ""


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(state: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [_folder, state]
	get_viewport().get_texture().get_image().save_png(path)
	print("[echt] %s" % path)


func _expect(what: String, good: bool) -> void:
	print("[echt] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed = true
