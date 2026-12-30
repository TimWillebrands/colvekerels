extends Node
## Small pictures of models, prefabs and kinds with a shape, for the list from which
## somebody adds a thing. They are made one at a time, in a small world of their own with
## plain light and nothing behind them, a little in each frame (wereld_beurt.gd). A picture
## is kept in user:// until its source is other. When nobody asks, nothing runs.
##
##   var texture := pictures.picture("model", {"model": "den"})
##   if texture == null:                   # not there yet, or there is nothing to see
##       pictures.ready_to_show.connect(...)

## A picture that was asked for is there. `key` is the model, else the kind.
signal ready_to_show(key: String)

const Volger = preload("res://modules/werkplaats/wereld_volger.gd")
const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Soorten = preload("res://modules/werkplaats/bouwer_soorten.gd")
const Beurt = preload("res://modules/werkplaats/wereld_beurt.gd")
const Maten = preload("res://modules/werkplaats/wereld_maten.gd")

const KEPT := "user://werkplaats/plaatjes/"
const PIXELS := 160
## Of these groups there is something to see that stands by itself.
const SHOWN: PackedStringArray = ["bouw", "ding", "licht"]
const SIDE := Vector3(0.62, 0.48, 1.0)
const FOV := 24.0
const LINE := [[-6.0, 0.0, 0.0], [6.0, 0.0, 0.0]]
## What the look of every picture hangs on, beside its source: another one of these, other
## pictures.
const LOOK := ["res://modules/werkplaats/wereld_plaatje.gd", "res://sfeer/model.gdshader", "res://sfeer/model_materiaal.gd"]

var _follower: Volger
var _have: Dictionary[String, Texture2D] = {}     # what was asked -> its picture, null when there is nothing to see
var _wanted: Array[Array] = []                    # [what was asked, key, kind, keys]
var _at_it := false
var _view: SubViewport
var _camera: Camera3D
var _builder: Bouwer
var _built_of := []


func _init(follower: Volger) -> void:
	_follower = follower
	_follower.prefabs_changed.connect(_forget_prefabs)


## The picture of this kind with these keys, or null: then it is made, and `ready_to_show`
## says when.
func picture(kind: String, keys := {}) -> Texture2D:
	var asked := JSON.stringify([kind, keys], "", true)
	if _have.has(asked):
		return _have[asked]
	if not _wanted.any(func(one: Array) -> bool: return one[0] == asked):
		_wanted.append([asked, str(keys.get("model", kind)), kind, keys.duplicate(true)])
		if not _at_it and is_inside_tree():
			_make_all()
	return null


## A prefab may hold another one, so those of all prefabs are looked at again when they are
## asked for. What did not change is in user:// still.
func _forget_prefabs() -> void:
	for asked: String in _have.keys():
		if _follower.file_of(JSON.parse_string(asked)[0]) != "":
			_have.erase(asked)


func _ready() -> void:
	if not _wanted.is_empty():
		_make_all()


func _make_all() -> void:
	_at_it = true
	while not _wanted.is_empty():
		var one := _wanted[0]
		var texture: Texture2D = await _make(one[2], one[3])
		if not is_inside_tree():
			return
		_wanted.pop_front()
		_have[one[0]] = texture
		if texture != null:
			ready_to_show.emit(one[1])
	_at_it = false
	if _view != null:
		_view.queue_free()
		_view = null


func _make(kind: String, keys: Dictionary) -> Texture2D:
	await Beurt.room(get_tree())
	var began := Time.get_ticks_usec()
	var all := _follower.kinds()
	if _built_of != all or _builder == null:
		_built_of = all
		_builder = Bouwer.new(all)
	var known := _builder.kinds
	if not known.has(kind) and _follower.file_of(kind) == "" or known.has(kind) and not SHOWN.has(str(known.of(kind)["keys"].get("group", ""))):
		return null
	if known.has(kind) and bool(known.of(kind)["keys"].get("line", false)) and not keys.has("way"):
		keys["way"] = LINE      # a ship or a pier is as long as its line
	var thing := _follower.loose(kind, keys)
	_let_through(thing)
	var sources: Array[String] = []
	_sources(thing, sources)
	var told := JSON.stringify(_plain(thing), "", true)
	Beurt.took(began)
	var got: Array = [null, ""]
	await _in_thread(func() -> void:
		var said := told
		for file: String in sources + LOOK:
			said += file + FileAccess.get_md5(file)
		got[1] = KEPT + said.md5_text() + ".png"
		if FileAccess.file_exists(got[1]):
			got[0] = Image.load_from_file(got[1]))
	if got[0] == null:
		# Read beside the game, so that the frame in which they are needed finds them there.
		for file in sources:
			ResourceLoader.load_threaded_request(file)
		for file in sources:
			while ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await get_tree().process_frame
		var held := sources.map(func(file: String) -> Resource: return ResourceLoader.load_threaded_get(file))
		if not is_inside_tree():
			return null
		got[0] = await _take(thing)
		held.clear()
		if got[0] == null or not is_inside_tree():
			return null
		await _in_thread(func() -> void:
			DirAccess.make_dir_recursive_absolute(KEPT)
			(got[0] as Image).save_png(got[1]))
	return ImageTexture.create_from_image(got[0])


## Takes the picture of a thing, or null when there is nothing to see.
func _take(thing: Dictionary) -> Image:
	if _view == null:
		_open_view()
	await Beurt.room(get_tree())
	var began := Time.get_ticks_usec()
	var root := _builder.build(thing) as Node3D
	Beurt.took(began)
	if root == null:
		return null
	# A piece makes what you see of it when it comes into the world: one at a time.
	var parts: Array[Node] = root.get_children()
	for part in parts:
		root.remove_child(part)
		part.owner = null
	_view.add_child(root)
	for part in parts:
		await Beurt.room(get_tree())
		began = Time.get_ticks_usec()
		root.add_child(part)
		Beurt.took(began)
	for frame in 3:      # some make themselves a frame later
		await get_tree().process_frame
	began = Time.get_ticks_usec()
	_quiet(root)
	var box := root.global_transform * Maten.bounds(root)
	var image: Image = null
	if box.size.length() > 0.01:
		_aim(box)
		Beurt.took(began)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		image = await _read()
	_builder.remove(int(thing["id"]))
	return image


func _open_view() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i.ONE * PIXELS
	_view.own_world_3d = true
	# Each thing is seen from its own place, at once.
	_view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color.WHITE
	air.ambient_light_energy = 0.9
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.environment = air
	_view.add_child(_camera)
	for row: Array in [[Vector3(-42.0, -28.0, 0.0), 1.9], [Vector3(-12.0, 75.0, 0.0), 0.7]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = row[0]
		lamp.light_energy = row[1]
		_view.add_child(lamp)
	add_child(_view)
	_camera.make_current()


## From the front and a little above, so near that it just fits.
func _aim(box: AABB) -> void:
	_camera.look_at_from_position(box.get_center() + SIDE, box.get_center())
	var back := _camera.global_basis.inverse()
	var wide := tan(deg_to_rad(FOV) * 0.5) * 0.94
	var away := 0.0
	for corner in 8:
		var at := back * (box.get_endpoint(corner) - box.get_center())
		away = maxf(away, at.z + maxf(absf(at.x), absf(at.y)) / wide)
	_camera.position = box.get_center() + _camera.global_basis.z * away
	_camera.near = maxf(away - box.size.length(), away * 0.02)
	_camera.far = away + box.size.length() * 2.0


## Reads the picture back a frame or two later: to wait for it would hold up the game.
func _read() -> Image:
	var texture := RenderingServer.texture_get_rd_texture(_view.get_texture().get_rid())
	var device := RenderingServer.get_rendering_device()
	if device == null or not texture.is_valid():
		return _view.get_texture().get_image()
	var got: Array = []
	if device.texture_get_data_async(texture, 0, func(data: PackedByteArray) -> void: got.append(data)) != OK:
		return _view.get_texture().get_image()
	while got.is_empty():
		await get_tree().process_frame
	return Image.create_from_data(PIXELS, PIXELS, false, Image.FORMAT_RGBA8, got[0])


## No sound, no fire that lights the rest, and nothing that moves.
static func _quiet(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is AudioStreamPlayer3D:
		(node as AudioStreamPlayer3D).stop()
	for child in node.get_children(true):
		_quiet(child)


func _in_thread(work: Callable) -> void:
	var task := WorkerThreadPool.add_task(work)
	while not WorkerThreadPool.is_task_completed(task):
		await Engine.get_main_loop().process_frame
	WorkerThreadPool.wait_for_task_completion(task)


## The files that this and what is in it are made of.
func _sources(thing: Dictionary, found: Array[String]) -> void:
	var files: Array = []
	if _builder.kinds.has(thing["kind"]):
		files.append(str(_builder.kinds.of(thing["kind"])["keys"].get("shell", "")))
	if thing["keys"].has("model"):
		files.append(Soorten.path_of("model", str(thing["keys"]["model"])))
	for file: String in files:
		if file != "" and not found.has(file):
			found.append(file)
			# A scene of the game shows the models that it holds.
			if file.ends_with(".tscn"):
				for needs in ResourceLoader.get_dependencies(file):
					var needed := needs.get_slice("::", 2) if needs.contains("::") else needs
					if needed.ends_with(".glb") and not found.has(needed):
						found.append(needed)
	for part: Dictionary in thing["parts"]:
		_sources(part, found)


## Nothing bumps into a picture, and what is solid of a model is most of the work.
static func _let_through(thing: Dictionary) -> void:
	if thing["kind"] == "model":
		thing["keys"]["solid"] = false
	thing["parts"].map(_let_through)


## The thing without its ids, which are other each time.
static func _plain(thing: Dictionary) -> Array:
	return [thing["kind"], thing["keys"], (thing["parts"] as Array).map(_plain)]
