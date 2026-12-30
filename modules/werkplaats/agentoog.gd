extends RefCounted
## A picture of the open file for an agent, as PNG: the world as it stands there now, from
## a place of its own, without what is drawn over it. The person's own view stays as it is.
##
##   await Agentoog.picture(world, request, id, box) -> {"image": Image, "eye", "look"} or {"why": "..."}
##
## It draws its one frame itself, so it also works when the window lies behind another one,
## where Godot draws nothing by itself.

const World = preload("res://modules/werkplaats/wereld.gd")
const Maten = preload("res://modules/werkplaats/wereld_maten.gd")

const MOST := 1600
const LEAST := 64
const WIDE := 1280
const HIGH := 720
const FOV := 50.0
## What hangs under the person's pointer is no part of the file: it goes to this layer.
const LOOSE_LAYER := 1 << 19
const HOUR := "uur"
const GROUND := "grond"
## Kinds that draw something only for who makes the level: a mark, no part of the world.
const MARKS: PackedStringArray = ["aanleg", "bouwverbod", "geestenbron", "kiempunt"]
const MARK := &"bouwsel"
## These draw a disc for the maker between things that are of the world.
const DISCS: PackedStringArray = ["gildetafel", "kaarttafel"]
## The walls that nobody sees around a level.
const UNSEEN: PackedStringArray = ["lichaam", "vorm"]
## From further off the mist of the hour hides everything, so there the picture has none.
const MIST_TO := 60.0


## `id`: the thing that has to be in it, 0 for the whole file. `box`: a place instead.
static func picture(world: World, request: Dictionary, id: int, box: Variant) -> Dictionary:
	var size := Vector2i(clampi(_whole(request.get("width"), WIDE), LEAST, MOST), clampi(_whole(request.get("height"), HIGH), LEAST, MOST))
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var mist := true
	if request.get("eye") != null or request.get("look") != null:
		if not _is_place(request.get("eye")) or not _is_place(request.get("look")):
			return {"why": "eye and look go together, each [x, y, z] in metres."}
		from = _place(request["eye"])
		to = _place(request["look"])
		if from.distance_to(to) < 0.01:
			return {"why": "eye and look are the same place."}
	else:
		var side := str(request.get("from", "three_quarters"))
		if not ["above", "front", "three_quarters"].has(side):
			return {"why": "from is above, front or three_quarters."}
		var about: AABB = box if box is AABB else _around(world, id)
		var turn := 0.0
		if id != 0:
			turn = (world.follower.builder.node_of(id) as Node3D).global_basis.get_euler().y
		to = about.get_center()
		var away := _away(about, side, turn, size)
		mist = away < MIST_TO
		from = to + _way(side, turn) * away
		var ground: Variant = world.follower.ground_at(from)
		if ground != null:
			from.y = maxf(from.y, float(ground) + 0.5)
	var image: Image = await _shoot(world, from, to, size, mist)
	if image == null or image.is_empty():
		return {"why": "The game made no picture."}
	return {"image": image, "eye": _row(from), "look": _row(to), "mist": mist}


static func _shoot(world: World, from: Vector3, to: Vector3, size: Vector2i, mist: bool) -> Image:
	var window := world.get_viewport()
	var view := SubViewport.new()
	view.size = size
	view.world_3d = window.find_world_3d()
	view.msaa_3d = window.msaa_3d
	view.screen_space_aa = window.screen_space_aa
	view.use_debanding = window.use_debanding
	view.mesh_lod_threshold = window.mesh_lod_threshold
	view.positional_shadow_atlas_size = window.positional_shadow_atlas_size
	view.positional_shadow_atlas_16_bits = window.positional_shadow_atlas_16_bits
	for quarter in 4:
		view.set_positional_shadow_atlas_quadrant_subdiv(quarter, window.get_positional_shadow_atlas_quadrant_subdiv(quarter))
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var eye := Camera3D.new()
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	eye.fov = FOV
	eye.near = 0.05
	eye.far = 1200.0
	eye.cull_mask = 0xFFFFF & ~LOOSE_LAYER
	if not mist and view.world_3d.environment != null:
		eye.environment = view.world_3d.environment.duplicate()
		eye.environment.fog_enabled = false
		eye.environment.volumetric_fog_enabled = false
	view.add_child(eye)
	world.add_child(view)
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD
	eye.look_at_from_position(from, to, up)
	eye.force_update_transform()
	eye.make_current()
	# A viewport of this very frame gives a picture of nothing: what is in it has to have
	# reached the renderer first.
	await world.get_tree().process_frame
	if not is_instance_valid(world) or not world.is_inside_tree():
		return null
	_put_apart(world.get(&"_ghost"))
	for one in world.follower.ids():
		var kind := str(world.follower.builder.thing_of(one)["kind"])
		if MARKS.has(kind) or DISCS.has(kind):
			for child in world.follower.builder.node_of(one).get_children(true):
				if child.has_meta(MARK) and (MARKS.has(kind) or child is MeshInstance3D and (child as MeshInstance3D).mesh is CylinderMesh):
					_put_apart(child)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Nothing of this frame comes on the screen, so the person's view need not be drawn
	# again. (To switch it off as a whole would stop this one too.)
	var theirs := window.get_viewport_rid()
	RenderingServer.viewport_set_disable_3d(theirs, true)
	RenderingServer.force_draw(false)
	RenderingServer.viewport_set_disable_3d(theirs, window.disable_3d)
	var image := view.get_texture().get_image()
	view.queue_free()
	return image


static func _put_apart(node: Variant) -> void:
	if not node is Node:
		return
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = LOOSE_LAYER
	for child in node.get_children(true):
		_put_apart(child)


# --- where to stand ----------------------------------------------------------

## The box around a thing and all that is in it. For the whole file (0) without the hour
## and the ground and what nobody sees, unless there is nothing else.
static func _around(world: World, id: int) -> AABB:
	var follower := world.follower
	var sizes := Maten.new(follower)
	var points := PackedVector3Array()
	var ground := PackedVector3Array()
	var top := follower.builder.node_of(id if id != 0 else follower.root_id) as Node
	for one in follower.ids():
		var node := follower.builder.node_of(one) as Node3D
		if node == null or not (node == top or top.is_ancestor_of(node)):
			continue
		var kind := str(follower.builder.thing_of(one)["kind"])
		var group := str(follower.builder.kinds.of(kind)["keys"].get("group", "")) if follower.builder.kinds.has(kind) else ""
		if group == HOUR or (kind == "place" or Maten.FOLDERS.has(kind)) and node.get_child_count() > 0:
			continue
		if id == 0 and UNSEEN.has(kind):
			continue
		for line in sizes.outline(one):
			(ground if group == GROUND else points).append_array(line)
		var seen := Maten.bounds(node)
		if group != GROUND and seen.has_volume():
			for corner in 8:
				points.append(node.global_transform * seen.get_endpoint(corner))
	if points.is_empty() or id != 0:
		points.append_array(ground)
	return box_of(points)


static func box_of(points: PackedVector3Array) -> AABB:
	if points.is_empty():
		return AABB(Vector3(-10.0, 0.0, -10.0), Vector3(20.0, 2.0, 20.0))
	var box := AABB(points[0], Vector3.ZERO)
	for at in points:
		box = box.expand(at)
	return box


static func _way(side: String, turn: float) -> Vector3:
	match side:
		"above":
			return Vector3.UP
		"front":
			return Vector3(0.0, 0.12, 1.0).normalized().rotated(Vector3.UP, turn)
	return Vector3(0.62, 0.5, 0.78).normalized().rotated(Vector3.UP, turn)


## How far off all corners of the box are in sight.
static func _away(box: AABB, side: String, turn: float, size: Vector2i) -> float:
	var back := _way(side, turn)
	var right := (Vector3.UP if side != "above" else Vector3.FORWARD).cross(back).normalized()
	var up := back.cross(right)
	var high := tan(deg_to_rad(FOV) * 0.5) * 0.88
	var wide := high * size.x / size.y
	var away := 1.5
	for corner in 8:
		var at := box.get_endpoint(corner) - box.get_center()
		away = maxf(away, at.dot(back) + maxf(absf(at.dot(right)) / wide, absf(at.dot(up)) / high))
	return away


static func _is_place(told: Variant) -> bool:
	return told is Array and told.size() == 3 and told.all(func(one: Variant) -> bool: return (one is float or one is int) and absf(one) < 100000.0)


static func _place(told: Array) -> Vector3:
	return Vector3(told[0], told[1], told[2])


static func _row(at: Vector3) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]


static func _whole(told: Variant, other: int) -> int:
	return int(told) if told is float or told is int else other
