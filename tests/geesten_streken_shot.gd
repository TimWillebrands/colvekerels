extends "res://core/module.gd"
## Pictures of every kind of spirit and its trick, to check by eye. Needs a
## window (use xvfb-run):
##
##   godot --path . --resolution 1280x720 -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn \
##     --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=streken:res://modules/streken/streken.tscn \
##     --with=shot:res://tests/geesten_streken_shot.gd --streken-shot=/tmp/streken
##
## Saves PREFIX_*.png, and prints what a frame costs with 80 spirits walking.


## A tower to stare at.
class OneTower:
	extends RefCounted
	var pos := Vector3.ZERO

	func ids() -> Array[int]:
		return [1]

	func info(_id: int) -> Dictionary:
		return {"id": 1, "pos": pos, "ready": true}

	func sleep(_id: int, _seconds: float) -> void:
		pass


var _camera: Camera3D
var _prefix := ""
var _mobs: Object
var _pad: Node


func _module_start() -> void:
	_prefix = str(ctx.args.get("streken-shot", ""))
	if _prefix == "" or ctx.headless:
		push_warning("[streken_shot] needs --streken-shot=PREFIX and a window")
		return
	_mobs = ctx.service(&"mobs")
	var arena := ctx.service(&"arena")
	while arena.markers(&"pad").is_empty():
		await get_tree().physics_frame
	_pad = arena.markers(&"pad")[0]
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	_camera.make_current()
	var kolver: Node3D = ctx.service(&"kolvers").local_kolver()
	var sky: Vector3 = _at(0.0, 0.0) + Vector3(0, 60, 0)

	# The line-up, near and at 25 metres.
	kolver.global_position = sky
	var row := ["nekker", "aardman", "weerwolf", "witwief", "mare", "drenkeling", "bullebak", "schipper"]
	var where := 20.0
	for kind: String in row:
		_mobs.stand(kind, 0, where, 0.0)
		where += 2.6 if kind != "bullebak" else 3.6
	await _wait(1.0)
	await _shot(_at(24.0, 7.5) + Vector3.UP * 2.4, _at(24.0, 0.0) + Vector3.UP, "rij_links")
	await _shot(_at(34.0, 9.5) + Vector3.UP * 2.8, _at(34.5, 0.0) + Vector3.UP * 1.6, "rij_rechts")
	await _shot(_at(31.0, 25.0) + Vector3.UP * 3.0, _at(31.0, 0.0) + Vector3.UP * 1.2, "rij_25m")
	_mobs.clear()

	# The leap.
	var ground := _at(20.0, 5.0)
	kolver.global_position = ground
	kolver.set("velocity", Vector3.ZERO)
	var wolf: int = _mobs.spawn("weerwolf", 0, 1.0, 13.0)
	while _mobs.act_of(wolf) != &"loer":
		await get_tree().physics_frame
	await _wait(0.45)
	await _shot(_at(23.0, 9.5) + Vector3.UP * 2.2, _at(18.0, 2.5) + Vector3.UP * 0.9, "huil")
	await _wait(0.38)
	await _shot(_at(23.0, 9.5) + Vector3.UP * 2.2, _at(18.0, 2.5) + Vector3.UP * 0.9, "loer")
	while _mobs.act_of(wolf) != &"sprong":
		await get_tree().physics_frame
	await _wait(0.22)
	await _shot(_at(23.0, 9.5) + Vector3.UP * 2.2, _at(18.0, 2.5) + Vector3.UP * 0.9, "sprong")
	_mobs.clear()
	kolver.global_position = sky

	# The veil and the stare.
	var towers := OneTower.new()
	towers.pos = _at(28.0, -6.0)
	ctx.provide(&"towers", towers)
	_mobs.stand("witwief", 0, 21.0)
	for index in 4:
		_mobs.stand("nekker", 0, 17.5 + 2.2 * index, 1.0 if index % 2 else -1.0)
	var mare: int = _mobs.stand("mare", 0, 30.0)
	while _mobs.act_of(mare) != &"staar":
		await get_tree().physics_frame
	await _wait(1.7)
	await _shot(_at(24.0, 12.0) + Vector3.UP * 4.0, _at(25.0, 0.0) + Vector3.UP * 1.0, "sluier_en_staar")
	_mobs.clear()

	# The thief with its loot, a drenkeling from behind, one on fire.
	var thief: int = _mobs.stand("aardman", 0, 20.0)
	_mobs.carry(thief, "barnsteen")
	_mobs.act(thief, &"draag")
	_mobs.stand("drenkeling", 0, 22.0)
	_mobs.burn(_mobs.stand("nekker", 0, 24.0, 0.0, 50.0), 1.0, 20.0)
	await _wait(0.8)
	await _shot(_at(18.0, 4.5) + Vector3.UP * 1.8, _at(22.0, 0.0) + Vector3.UP * 0.8, "buit")
	_mobs.clear()

	# The nest breaks.
	for index in 3:
		var nest: int = _mobs.stand("nest", 0, 18.0 + 6.0 * index)
		_mobs.damage(nest, 900.0 * [0.0, 0.5, 0.8][index], 1, &"test")
	await _wait(0.8)
	await _shot(_at(33.0, 9.0) + Vector3.UP * 4.0, _at(24.0, 0.0) + Vector3.UP * 0.8, "nest")
	_mobs.clear()

	# The Schipper calls, and swings.
	var skipper: int = _mobs.spawn("schipper", 0, 1.0, 22.0)
	await _wait(0.3)
	_mobs.damage(skipper, 1300.0, 1, &"test")
	while _mobs.act_of(skipper) != &"roep":
		await get_tree().physics_frame
	await _wait(1.1)
	await _shot(_at(31.0, 5.0) + Vector3.UP * 2.0, _at(22.0, 0.0) + Vector3.UP * 2.0, "roep")
	await _wait(1.6)
	kolver.global_position = _at(24.0, 4.5)
	while _mobs.act_of(skipper) != &"zwaai":
		await get_tree().physics_frame
	await _wait(1.0)
	await _shot(_at(33.0, 8.0) + Vector3.UP * 4.0, _at(23.0, 0.0) + Vector3.UP * 1.6, "anker")
	await _wait(0.33)
	await _shot(_at(33.0, 8.0) + Vector3.UP * 4.0, _at(23.0, 0.0) + Vector3.UP * 1.6, "zwaai")
	_mobs.clear()
	kolver.global_position = sky

	# What eighty cost.
	_camera.global_position = _at(20.0, 22.0) + Vector3.UP * 12.0
	_camera.look_at(_at(25.0, 0.0))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for kinds: Array in [["kaasdief"], ["nekker"], ["nekker", "aardman", "weerwolf", "witwief", "mare", "drenkeling"]]:
		for index in 80:
			_mobs.stand(kinds[index % kinds.size()], 0, 8.0 + 0.45 * index, sin(index) * 1.3)
		await _wait(0.5)
		var start := Time.get_ticks_usec()
		for frame in 120:
			await RenderingServer.frame_post_draw
		print("[streken_shot] 80 of %s: %.2f ms a frame" % [kinds, (Time.get_ticks_usec() - start) / 120000.0])
		_mobs.clear()
		await _wait(0.2)
	get_tree().quit(0)


func _at(distance: float, aside: float) -> Vector3:
	return (_pad.point_at(distance) as Vector3) + (_pad.side_at(distance) as Vector3) * aside


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(from: Vector3, at: Vector3, called: String) -> void:
	_camera.global_position = from
	_camera.look_at(at)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var path := "%s_%s.png" % [_prefix, called]
	print("[streken_shot] saved %s: %s" % [path, error_string(get_viewport().get_texture().get_image().save_png(path))])
