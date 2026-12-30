extends Veld
## The ground of a level while somebody works on it. It is what bouwdoos/veld.gd makes,
## but nobody waits for it: the sums are done beside the game, only what became other is
## put in place, and that a piece at a time. Until then the old ground stays, whole.
##
## wereld_volger.gd puts this in the place of every `Veld`. A match never sees it.
##
##   made         the ground is as the level says again
##   is_busy()    it is not yet
##   is_misting() its mist is not yet

const Beurt = preload("res://modules/werkplaats/wereld_beurt.gd")

signal made

## Points of the ground along a side of one solid piece. A square of heights is a tenth of
## the work of the triangles that another shape would be for the physics.
const SIDE := 50

var _spare := Kern.make(&"SlarpLand")  # the next ground is made in here
var _stale := false
var _busy := false
var _task := -1
var _shown := {}                       # piece of the mesh -> [its bytes, its node]
var _solids := {}                      # piece of the ground -> [its heights, its body]
var _shape := []                       # the rules and the look the pieces were made by
var _heights := PackedFloat32Array()   # a value for each point of the ground

var _mist_stale := false
var _mist_busy := false
var _mist_task := -1
var _covers := {}                      # firm piece -> [what it was, 1 for each place it covers]
var _firmness := PackedInt32Array()    # how many firm pieces cover each place
var _mask: Image
var _map: Image


func is_busy() -> bool:
	return _busy


func is_misting() -> bool:
	return _mist_busy


func _exit_tree() -> void:
	super()
	for task: int in [_task, _mist_task]:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
	_task = -1
	_mist_task = -1


## At once: only for the first time.
func _rebuild() -> void:
	if not is_inside_tree():
		return
	var told := _tell()
	var ground := _work(_land, told, {}, {})
	_begin(told)
	for piece: int in ground["pieces"]:
		_show_piece(piece, ground["pieces"][piece])
	for piece: int in ground["solids"]:
		_show_solid(piece, ground["solids"][piece], told)
	_heights = ground["heights"]
	_tell_roads(told)
	rebuilt.emit()
	_build_mist()


func _queue_rebuild() -> void:
	if not is_inside_tree():
		return
	_stale = true
	if not _busy:
		_make_anew()


func _make_anew() -> void:
	_busy = true
	# What changes in the same frame goes in as one.
	await get_tree().process_frame
	while _stale and is_inside_tree():
		_stale = false
		var told := _tell()
		if told["shape"] != _shape:
			_shown_before_is_nothing()
		var got: Array = []
		var core := _spare
		var pieces := _bytes_of(_shown)
		var solids := _bytes_of(_solids)
		_task = WorkerThreadPool.add_task(func() -> void: got.append(_work(core, told, pieces, solids)), true)
		while _task >= 0 and not WorkerThreadPool.is_task_completed(_task):
			await get_tree().process_frame
		if _task < 0:
			break       # it left the tree
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _stale:
			continue    # it is old already
		await Beurt.room(get_tree())
		if not is_inside_tree():
			break
		var began := Time.get_ticks_usec()
		_spare = _land
		_land = core
		if told["shape"] != _shape:
			_begin(told)
		_heights = got[0]["heights"]
		_tell_roads(told)
		for kind: String in ["pieces", "solids"]:
			for piece: int in got[0][kind]:
				if kind == "pieces":
					_show_piece(piece, got[0][kind][piece])
				else:
					_show_solid(piece, got[0][kind][piece], told)
				Beurt.took(began)
				await Beurt.room(get_tree())
				if not is_inside_tree():
					_busy = false
					return
				began = Time.get_ticks_usec()
		_build_mist()
		made.emit()
	_busy = false


# --- what the level says ---------------------------------------------------

## All that the ground follows from, as numbers.
func _tell() -> Dictionary:
	var pads := _level_paths(PAD_GROUP)
	var slooten := _level_paths(SLOOT_GROUP)
	var land := _level_nodes(LAND_GROUP)
	_watch(pads + slooten + _level_paths(DECK_GROUP), _level_nodes(FIRM_GROUP), land)
	var hilly := not land.is_empty() or sand > 0.0
	var grid := Vector2i(int(round(size.x / cell)) + 1, int(round(size.y / cell)) + 1)
	var rules := Kern.row({
		"cell": cell, "sand": sand, "wear_width": wear_width, "dam_under_roads": dam_under_roads, "solid": solid,
		"left": -size.x * 0.5, "back": -size.y * 0.5,
		"x": global_position.x, "y": global_position.y, "z": global_position.z,
		"hole_x": hole.x, "hole_z": hole.y, "block": BLOCK if hilly else 0.0,
	}, _land.rule_names())
	pads = pads.filter(_is_drawn)
	# Without hills one height a metre is enough, as in a match.
	var step := cell if hilly else 1.0
	return {
		"grid": grid, "rules": rules, "hilly": hilly, "solid": solid, "step": step,
		"points": grid if hilly else size + Vector2i.ONE,
		"shape": [grid, cell, hilly, solid, hole, collision_layer],
		"pads": pads,
		"lays": land.filter(func(shape: Landvorm) -> bool: return shape.is_visible_in_tree()).map(func(shape: Landvorm) -> Array: return shape.numbers()),
		"roads": pads.map(func(pad: Pad) -> Array:
			return [Kern.row(pad, _land.road_names()), pad.curve.get_baked_length(), _line_of(pad), _decks_along(pad)]),
		"waters": slooten.filter(_is_drawn).map(func(sloot: Path3D) -> Array:
			return [Kern.row(sloot, _land.water_names()), sloot.curve.get_baked_length(), _line_of(sloot)]),
	}


## The core has the line of a road in points a cell apart, and that follows from `cell`: so
## it may not wait for lay_out().
func _line_of(path: Path3D) -> PackedByteArray:
	var each := ceili(2.0 / cell)
	var points := PackedVector3Array()
	points.resize(ceili(path.curve.get_baked_length()) * each + 1)
	for index in points.size():
		points[index] = path.curve.sample_baked(index / float(each), true)
	return (global_transform.affine_inverse() * path.global_transform * points).to_byte_array()


## Makes the ground in this core, and gives what became other. It runs beside the game, so
## it knows no node. `pieces` and `solids` are the bytes of what is shown now.
static func _work(core: RefCounted, told: Dictionary, pieces: Dictionary, solids: Dictionary) -> Dictionary:
	var grid: Vector2i = told["grid"]
	core.lay_out(grid.x, grid.y, told["rules"])
	for row: Array in told["lays"]:
		core.callv(&"lay", row)
	for row: Array in told["roads"]:
		core.callv(&"add_road", row)
	for row: Array in told["waters"]:
		core.callv(&"add_water", row)
	core.settle()
	var other := {"pieces": {}, "solids": {}, "heights": PackedFloat32Array()}
	for piece: int in core.blocks():
		var rows := [core.vertices(piece), core.normals(piece), core.colours(piece)]
		if pieces.get(piece) == rows:
			continue
		var triangles: PackedInt32Array = core.triangles(piece).to_int32_array()
		if triangles.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = (rows[0] as PackedByteArray).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = (rows[1] as PackedByteArray).to_vector3_array()
		arrays[Mesh.ARRAY_COLOR] = (rows[2] as PackedByteArray).to_color_array()
		arrays[Mesh.ARRAY_INDEX] = triangles
		other["pieces"][piece] = [rows, arrays]
	other["heights"] = core.height_map(grid.x, grid.y, float(told["rules"][0])).to_float32_array()
	if not told["solid"]:
		return other
	var points: Vector2i = told["points"]
	var heights: PackedFloat32Array = core.height_map(points.x, points.y, told["step"]).to_float32_array()
	var wide := _solids_along(points.x)
	for piece in wide * _solids_along(points.y):
		var from := Vector2i(piece % wide, piece / wide) * (SIDE - 1)
		var part := PackedFloat32Array()
		for z in SIDE:
			if from.y + z >= points.y:
				break
			var row := (from.y + z) * points.x + from.x
			part.append_array(heights.slice(row, row + mini(SIDE, points.x - from.x)))
			while part.size() < (z + 1) * SIDE:
				part.append(NAN)       # there is no ground: a hole
		while part.size() < SIDE * SIDE:
			part.append(NAN)
		if solids.get(piece) != part.to_byte_array():
			other["solids"][piece] = part
	return other


static func _solids_along(points: int) -> int:
	return maxi(ceili((points - 1) / float(SIDE - 1)), 1)


static func _bytes_of(shown: Dictionary) -> Dictionary:
	var bytes := {}
	for piece: int in shown:
		bytes[piece] = shown[piece][0]
	return bytes


# --- what is there ---------------------------------------------------------

func _shown_before_is_nothing() -> void:
	for piece: int in _shown:
		_shown[piece][0] = []
	for piece: int in _solids:
		_solids[piece][0] = PackedByteArray()


## Another size or another look: all pieces are new.
func _begin(told: Dictionary) -> void:
	for row: Array in _shown.values() + _solids.values():
		remove_child(row[1])
		(row[1] as Node).queue_free()
	_shown.clear()
	_solids.clear()
	_shape = told["shape"]
	_grid = told["grid"]
	_has_land = told["hilly"]
	if _material == null:
		_material = ShaderMaterial.new()
	_material.shader = LAND_SHADER if _has_land else SHADER
	_apply_colours()


func _tell_roads(told: Dictionary) -> void:
	if not solid:
		return
	for index: int in told["pads"].size():
		var pad: Variant = told["pads"][index]
		if is_instance_valid(pad):
			(pad as Pad).lay_on(_land.rise_of(index), 1.0)


func _show_piece(piece: int, given: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, given[1])
	mesh.surface_set_material(0, _material)
	if _shown.has(piece):
		_shown[piece][0] = given[0]
		(_shown[piece][1] as MeshInstance3D).mesh = mesh
		return
	var visual := MeshInstance3D.new()
	if not _has_land:
		visual.layers = GROUND_LAYER
	visual.mesh = mesh
	visual.set_meta(&"bouwsel", true)
	add_child(visual, false, Node.INTERNAL_MODE_BACK)
	_shown[piece] = [given[0], visual]


## A body for each piece: when one is other the physics does not take the rest again.
func _show_solid(piece: int, heights: PackedFloat32Array, told: Dictionary) -> void:
	var step: float = told["step"]
	var shape := HeightMapShape3D.new()
	shape.map_width = SIDE
	shape.map_depth = SIDE
	shape.map_data = heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.scale = Vector3.ONE * step
	if _solids.has(piece):
		var old := (_solids[piece][1] as Node).get_child(0)
		_solids[piece][1].remove_child(old)
		old.queue_free()
		_solids[piece][1].add_child(collider)
		_solids[piece][0] = heights.to_byte_array()
		return
	var wide := _solids_along((told["points"] as Vector2i).x)
	var from := Vector2(piece % wide, piece / wide) * (SIDE - 1) * step
	var body := StaticBody3D.new()
	body.collision_layer = collision_layer
	body.position = Vector3(from.x - size.x * 0.5, 0.0, from.y - size.y * 0.5) + Vector3(1.0, 0.0, 1.0) * (SIDE - 1) * step * 0.5
	body.set_meta(&"bouwsel", true)
	body.add_child(collider)
	add_child(body, false, Node.INTERNAL_MODE_BACK)
	_solids[piece] = [heights.to_byte_array(), body]


# --- the mist --------------------------------------------------------------

## New ground brings new mist by itself, once it is there.
func _queue_mist() -> void:
	if not _busy:
		super()


func _build_mist() -> void:
	_mist_pending = false
	if DisplayServer.get_name() == "headless":
		_bog = null
		return
	_mist_stale = true
	if not _mist_busy:
		_make_mist()


func _make_mist() -> void:
	_mist_busy = true
	while _mist_stale and is_inside_tree():
		_mist_stale = false
		_mask = null
		_map = null
		if boggy and mist:
			if not await _count_firm():
				continue
			var waters: Array[Array] = []
			for water in _level_nodes(WATER_GROUP):
				waters.append([water.global_transform.affine_inverse(), Vector2(water.get(&"size")) * 0.5])
			var places := _places()
			var firmness := _firmness
			var heights := _heights
			var got: Array = []
			_mist_task = WorkerThreadPool.add_task(func() -> void:
				got.append(_mask_of(places, firmness, heights, waters))
				got.append(_map_of(got[0])))
			while _mist_task >= 0 and not WorkerThreadPool.is_task_completed(_mist_task):
				await get_tree().process_frame
			if _mist_task < 0:
				break
			WorkerThreadPool.wait_for_task_completion(_mist_task)
			_mist_task = -1
			_mask = got[0]
			_map = got[1]
		await Beurt.room(get_tree())
		if not is_inside_tree():
			break
		var began := Time.get_ticks_usec()
		super._build_mist()
		Beurt.took(began)
	_mist_busy = false


## Where the map of the bog asks: {across: how many, step: points of the ground between two, space}.
func _places() -> Dictionary:
	var step := maxi(int(round(MIST_PITCH / cell)), 1)
	return {"across": Vector2i((_grid.x - 1) / step + 1, (_grid.y - 1) / step + 1), "step": step, "wide": _grid.x, "cell": cell, "size": Vector2(size),
			"hole": hole, "space": global_transform}


static func _place(places: Dictionary, i: int, j: int, heights: PackedFloat32Array) -> Vector3:
	var step: int = places["step"]
	return Vector3(places["size"].x * -0.5 + i * step * places["cell"], heights[j * step * places["wide"] + i * step] * places["cell"],
			places["size"].y * -0.5 + j * step * places["cell"])


## Counts for each place the firm pieces over it. Only a piece that is new or other is
## asked again. False when the ground changed while it was at it.
func _count_firm() -> bool:
	var places := _places()
	var across: Vector2i = places["across"]
	if _firmness.size() != across.x * across.y:
		_covers.clear()
		_firmness = PackedInt32Array()
		_firmness.resize(across.x * across.y)
	var here := {}
	for piece in _level_nodes(FIRM_GROUP):
		if piece.has_method(&"covers") and piece.get(&"firm") != false:
			here[piece.get_instance_id()] = piece
	for id: int in _covers.keys():
		if not here.has(id):
			_count(id, PackedByteArray(), null)
	for id: int in here:
		await Beurt.room(get_tree())
		_mist_stale = _mist_stale or not is_instance_id_valid(id)
		if _mist_stale or not is_inside_tree():
			return false
		var piece := here[id] as Node
		var asked := Time.get_ticks_usec()
		var said := [places, _said_by(piece)]
		Beurt.took(asked)
		if _covers.has(id) and _covers[id][0] == said:
			continue
		var cover := PackedByteArray()
		cover.resize(across.x * across.y)
		for j in across.y:
			var began := Time.get_ticks_usec()
			for i in across.x:
				if piece.call(&"covers", global_transform * _place(places, i, j, _heights)):
					cover[j * across.x + i] = 1
			Beurt.took(began)
			await Beurt.room(get_tree())
			_mist_stale = _mist_stale or not is_instance_id_valid(id)
			if _mist_stale or not is_inside_tree():
				return false
		_count(id, cover, said)
	return true


func _count(id: int, cover: PackedByteArray, said: Variant) -> void:
	if _covers.has(id):
		var before: PackedByteArray = _covers[id][1]
		for index in before.size():
			_firmness[index] -= before[index]
	for index in cover.size():
		_firmness[index] += cover[index]
	if said == null:
		_covers.erase(id)
	else:
		_covers[id] = [said, cover]


## Everything of a piece that where it lies can follow from: its numbers, its place, and
## the line that it or what it hangs under runs along.
static func _said_by(piece: Node) -> Array:
	var said := []
	for node: Node in [piece, piece.get_parent()]:
		if node == piece or node is Path3D:
			said.append((node as Node3D).global_transform)
			if node is Path3D and (node as Path3D).curve != null:
				said.append((node as Path3D).curve.get_baked_points())
			for property in node.get_property_list():
				if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and int(property["usage"]) & PROPERTY_USAGE_STORAGE and property["type"] != TYPE_OBJECT:
					said.append(node.get(property["name"]))
	return said


static func _mask_of(places: Dictionary, firmness: PackedInt32Array, heights: PackedFloat32Array, waters: Array[Array]) -> Image:
	var across: Vector2i = places["across"]
	var half: Vector2 = places["hole"] * 0.5
	var data := PackedByteArray()
	data.resize(across.x * across.y)
	for j in across.y:
		for i in across.x:
			if firmness[j * across.x + i] > 0:
				continue
			var local := _place(places, i, j, heights)
			if half.x > 0.0 and half.y > 0.0 and absf(local.x) <= half.x and absf(local.z) <= half.y:
				continue
			var at: Vector3 = places["space"] * local
			var under := false
			for water in waters:
				var there: Vector3 = water[0] * at
				under = under or there.y < 0.0 and absf(there.x) <= water[1].x and absf(there.z) <= water[1].y
			if not under:
				data[j * across.x + i] = 255
	return Image.create_from_data(across.x, across.y, false, Image.FORMAT_L8, data)


func _map_of(mask: Image) -> Image:
	return super._bog_map(mask)


## What lay_mist() asks for was made already. A headless peer has none, and asks the ground.
func _bog_mask() -> Image:
	return _mask if DisplayServer.get_name() != "headless" else super()


func _bog_map(mask: Image) -> Image:
	return _map if _map != null else super(mask)
