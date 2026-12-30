extends "res://core/module.gd"
## Pictures of the world of the workshop from a real window, and how long a frame takes
## while a hill is dragged. Run by tests/werkbank_foto.slarp.

const World = preload("res://modules/werkplaats/wereld.gd")
const Kit = preload("res://bouwdoos/kit.gd")

const Blikken = preload("res://modules/werkplaats/wereld_samen.gd")


## Somebody else, who is not really there.
class Two:
	func people() -> Array:
		return [{"peer": 1, "name": "foto"}, {"peer": 99, "name": "Vriend"}]


const FILE := "veldtochten/wiron/stroe"
const PREFAB := "kist/toetserf"

var _workshop: Object
var _world: World
var _out := ""


func _module_start() -> void:
	Kit.workshop = true
	_out = str(ctx.args["foto-map"])
	_workshop = ctx.service(&"workshop")
	_run()


func _run() -> void:
	while not _workshop.is_open():
		await get_tree().process_frame
	_ask({"do": "change", "ops": [{"op": "file", "path": PREFAB, "text": """(prefab toetserf [high 1.2]
  (boerderij_lang  at [0 0 0])
  (boerderij_schuur  at [14 0 5]  yaw 90)
  (model  model den  at [-9 0 6])
  (blok "Muur"  at [2 0.6 11]  size [12 high 0.5]))
"""}]})
	var together := Blikken.new(ctx, Two.new())
	together._looks = {99: [FILE, Vector3(-36.0, 9.0, -14.0), Vector3(-0.8, -0.5, 0.1).normalized(), [_id(FILE + ":place/Land/Middendonk")]]}
	_world = World.new(ctx, _workshop, together)
	add_child(_world)
	ctx.bus.on(&"workshop.changed", func(_data: Dictionary) -> void: _world.follow())
	_world.refused.connect(func(why: String) -> void: print("[foto] refused: ", why))
	var began := Time.get_ticks_usec()
	_world.open(FILE)
	print("[foto] build %.0f ms" % ((Time.get_ticks_usec() - began) / 1000.0))
	await get_tree().process_frame
	await get_tree().process_frame
	print("[foto] open, with the second frame: %.0f ms" % ((Time.get_ticks_usec() - began) / 1000.0))
	await _wait(60)
	await _shoot("0_stroe")
	# A hill with its handles.
	var hill := _id(FILE + ":place/Land/Westdonk")
	_world.choose([hill])
	_world.eye.look(Vector3(-46.0, 17.0, 14.0), Vector3(-46.0, 1.0, -8.0))
	await _wait(30)
	await _shoot("1_heuvel")
	print("[foto] a frame at rest: %s" % await _frames(func(_step: int) -> void: pass))
	var heart: Vector3 = _world._sizes.heart(hill)
	var from := _world.eye.unproject_position(heart)
	await _move(from)
	await _button(from, true)
	print("[foto] a frame while dragging: %s" % await _frames(func(step: int) -> void: _hover(from + Vector2(step * 1.5, step * 0.7))))
	await _shoot("2_heuvel_slepen")
	var began_drop := Time.get_ticks_usec()
	await _button(from + Vector2(180, 84), false)
	await get_tree().process_frame
	print("[foto] letting go, with the ground: %.0f ms" % ((Time.get_ticks_usec() - began_drop) / 1000.0))
	await _wait(20)
	_ask({"do": "undo"})
	_world.set_mode(World.Mode.TURN)
	_world.choose([_first_model()])
	_world.frame()
	await _wait(20)
	await _shoot("3_draaien")
	_world.set_mode(World.Mode.SCALE)
	await _wait(4)
	await _shoot("3_schalen")
	_world.set_mode(World.Mode.MOVE)
	# A line and its points.
	_world.choose([_id(FILE + ":place/Wegen/WegZuid")])
	_world.eye.look(Vector3(12.0, 42.0, 78.0), Vector3(12.0, 0.0, 36.0))
	await _wait(30)
	await _shoot("4_lijn")
	# A stroke, and the note it becomes.
	_world.choose([])
	_world.eye.look(Vector3(-20.0, 16.0, 24.0), Vector3(-20.0, 0.0, 2.0))
	_world.brush()
	_world.radius = 2.0
	var way: Array[Vector3] = [Vector3(-32, 1.5, 6), Vector3(-27, 1.5, 2), Vector3(-22, 1.5, 5), Vector3(-17, 1.5, 1), Vector3(-10, 1.5, 4)]
	_world.painted.connect(func(rows: Array) -> void: _ask({"do": "note", "at": FILE + ":place/Land/Middendonk", "text": "Te steil", "strokes": rows}), CONNECT_ONE_SHOT)
	await _move(_world.eye.unproject_position(way[0]))
	await _button(_world.eye.unproject_position(way[0]), true)
	for index in way.size() - 1:
		for step in 10:
			await _move(_world.eye.unproject_position(way[index].lerp(way[index + 1], (step + 1) / 10.0)))
	await _shoot("5_streek")
	await _button(_world.eye.unproject_position(way[-1]), false)
	_world.hand()
	_world.follow()
	await _wait(10)
	await _shoot("6_streek_met_nummer")
	# Something new under the pointer.
	_world.place("huis_klein")
	await _move(_world.eye.unproject_position(Vector3(-17.0, 1.5, 4.0)))
	await _wait(10)
	await _shoot("7_plaatsen")
	_world.hand()
	# A prefab on its own.
	_world.open(PREFAB)
	await _wait(60)
	_world.choose([_id(PREFAB + ":Muur")])
	await _wait(10)
	await _shoot("8_prefab")
	get_tree().quit(0)


func _first_model() -> int:
	for id in _world.follower.ids():
		if _world.follower.builder.thing_of(id)["kind"] == "model" and str(_world.follower.builder.thing_of(id)["keys"].get("model", "")).contains("boerderij_lang"):
			return id
	return 0


## The middle and the slowest of 120 frames, in ms.
func _frames(each: Callable) -> String:
	var all: Array[float] = []
	for step in 120:
		var began := Time.get_ticks_usec()
		each.call(step)
		await get_tree().process_frame
		all.append((Time.get_ticks_usec() - began) / 1000.0)
	all.sort()
	return "%.1f ms, slowest %.1f; of it process %.2f" % [all[60], all[-1], Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0]


func _shoot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(what + ".png"))


func _wait(frames: int) -> void:
	for _frame in frames:
		await get_tree().process_frame


func _ask(request: Dictionary) -> Dictionary:
	var got: Array = []
	_workshop.ask(JSON.stringify(request), func(text: String) -> void: got.append(JSON.parse_string(text)))
	if not got.is_empty() and not got[0].get("ok", false):
		print("[foto] %s: %s" % [request, got[0].get("why", "")])
	return got[0] if not got.is_empty() else {}


func _id(at: String) -> int:
	return int(_ask({"do": "look", "at": at, "deep": 0}).get("thing", {}).get("id", 0))


func _hover(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	get_viewport().push_input(event, true)


func _move(at: Vector2) -> void:
	_hover(at)
	await get_tree().process_frame


func _button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	get_viewport().push_input(event, true)
	await get_tree().process_frame
