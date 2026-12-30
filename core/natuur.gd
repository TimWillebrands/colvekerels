extends Node
## The physics of a match: the core's (slarp/natuur/), as `ctx.physics`. core/match.gd
## makes it before anything else enters the tree.
##
## Whatever StaticBody3D on layer WORLD is in the tree of the match is solid here,
## by itself: this follows its CollisionShape3Ds as they come and go. When one is
## switched on or off it has to go out and come back: Kit.switch() does that. When a
## body has moved, say so with moved().
##
## What falls and rolls is a mover: mover() makes one of a RigidBody3D, whose scene
## says what it is like. core/net/synced_bodies.gd does that for the modules. On the
## host time goes by at the end of every physics tick, after all modules; then
## `ticked` tells what happened to the balls (slarp/ballen/) and `movers` holds
## WIDTH numbers for each mover. A client has only what is solid.
##
## Who walks (core/loper.gd) goes through all this by itself. After add_walker()
## a question about layer KOLVER finds it too, where it is at that moment.

const Layers = preload("res://core/layers.gd")
const Loper = preload("res://core/loper.gd")

const BOX := 0
const SPHERE := 1
const CAPSULE := 2
const CYLINDER := 3
const HULL := 4
const MESH := 5
const HEIGHTS := 6

## In `movers`: its number, place (3), turn (4), velocity (3), spin (3), and 1 when
## it is awake.
const WIDTH := 15

signal ticked(events: PackedFloat64Array)

## The core's physics and balls.
var core := Kern.make(&"SlarpPhysics")
var movers := PackedFloat64Array()
## Whether this peer lets time go by. core/match.gd sets it.
var is_host := false

var _bodies: Dictionary[int, Node3D] = {}
var _numbers: Dictionary[StaticBody3D, int] = {}
var _changed: Dictionary[int, bool] = {}   # instance ids of bodies to tell again
var _walkers: Dictionary[Loper, int] = {}


func _init() -> void:
	name = "Natuur"
	process_physics_priority = 1000
	if not core.open(_library() + PackedByteArray([0]), _setting("gravity", 9.8),
			_setting("linear_damp", 0.1), _setting("angular_damp", 0.1)):
		push_error("[natuur] Jolt does not load; tools/bouw_jolt.slarp makes it")


func _enter_tree() -> void:
	get_tree().node_added.connect(_came)
	get_tree().node_removed.connect(_went)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_came)
	get_tree().node_removed.disconnect(_went)


func _physics_process(delta: float) -> void:
	_settle()
	if is_host:
		var events: PackedFloat64Array = core.tick(delta)
		movers = core.movers()
		ticked.emit(events)


## This node was moved, turned or scaled: what is solid in it goes along. A level stands
## still in a match, so only the workshop needs it.
func moved(node: Node) -> void:
	if node is StaticBody3D:
		_changed[node.get_instance_id()] = true
	for child in node.get_children(true):
		moved(child)


## Something that falls and rolls, where this body is now: its number.
func mover(body: RigidBody3D) -> int:
	_tell_shapes(body)
	var told := _place(body.global_transform).merged(_surface(body.physics_material_override))
	told.merge({"mass": body.mass, "linear_damp": body.linear_damp, "angular_damp": body.angular_damp,
			"swift": body.continuous_cd})
	return core.mover(Kern.row(told, core.free_names()))


func remove_mover(number: int) -> void:
	core.remove(number)


## The core, once it knows all that is solid now.
func solid() -> RefCounted:
	_settle()
	return core


func add_walker(walker: Loper) -> void:
	_walkers[walker] = -1


func remove_walker(walker: Loper) -> void:
	core.remove(_walkers[walker])
	_bodies.erase(_walkers[walker])
	_walkers.erase(walker)


## What each way from one point to another meets first. `ways` holds six numbers
## for each, and the answer seven: the number of the body or -1, the place, and
## which way its side faces. body_of() finds the node.
func rays(ways: PackedFloat64Array, layers: int = Layers.WORLD) -> PackedFloat64Array:
	return solid().rays(ways, layers)


## What the way from one point to another meets first: {position, normal, collider},
## or {} when nothing. For many at once, rays() is quicker.
func ray(from: Vector3, to: Vector3) -> Dictionary:
	var row := rays(PackedFloat64Array([from.x, from.y, from.z, to.x, to.y, to.z]))
	if row[0] < 0.0:
		return {}
	return {
		"position": Vector3(row[1], row[2], row[3]), "normal": Vector3(row[4], row[5], row[6]),
		"collider": body_of(int(row[0])),
	}


## What share of `motion` a ball of this radius can go from here before it meets
## something solid.
func sweep(radius: float, from: Vector3, motion: Vector3) -> float:
	return solid().sweep(radius, from, motion, Layers.WORLD)


## Everything of these layers, WORLD and KOLVER, that this shape would be in if it
## stood there.
func overlaps(shape: Shape3D, at: Transform3D, layers: int = Layers.WORLD) -> Array[Node3D]:
	_settle()
	if layers & Layers.KOLVER:
		_place_walkers()
	var found: Array[Node3D] = []
	_tell(shape, Transform3D.IDENTITY, at.basis.get_scale())
	for number in core.overlaps(Kern.row(_place(at).merged(_surface(null)), core.stand_names()), layers):
		var body := body_of(int(number))
		if not found.has(body):
			found.append(body)
	return found


## Where something of this radius would go that leaves here with this velocity, as
## it would move: until it touches something solid, has come `far` metres or flown
## for `seconds`. {points: PackedVector3Array, landing: Vector3 or null, normal}.
func flight(from: Vector3, velocity: Vector3, radius: float, damp: float, far: float, seconds: float) -> Dictionary:
	var row: PackedFloat64Array = solid().flight(from, velocity, radius, damp, far, seconds, 1.0 / Engine.physics_ticks_per_second)
	var points := PackedVector3Array()
	for k in range(7, row.size(), 3):
		points.append(Vector3(row[k], row[k + 1], row[k + 2]))
	return {
		"points": points, "landing": Vector3(row[1], row[2], row[3]) if row[0] >= 0.0 else null,
		"normal": Vector3(row[4], row[5], row[6]),
	}


func body_of(number: int) -> Node3D:
	return _bodies.get(number)


func _place_walkers() -> void:
	for walker in _walkers:
		core.remove(_walkers[walker])
		_bodies.erase(_walkers[walker])
		var legs := CylinderShape3D.new()
		legs.radius = walker.body_width * 0.5
		legs.height = walker.body_height
		_tell(legs, Transform3D.IDENTITY, Vector3.ONE)
		var number := int(core.body(1, Kern.row(_place(walker.global_transform.translated(Vector3.UP * walker.body_height * 0.5))
				.merged(_surface(null)), core.stand_names())))
		_walkers[walker] = number
		_bodies[number] = walker


# --- what is solid ---------------------------------------------------------

func _came(node: Node) -> void:
	if node is CollisionShape3D and node.get_parent() is StaticBody3D:
		_changed[node.get_parent().get_instance_id()] = true


func _went(node: Node) -> void:
	_came(node)
	if node is StaticBody3D:
		_remove(node as StaticBody3D)


## Tells the core of the bodies that changed. Not at once: a body gets its place
## and its shapes after it enters the tree.
func _settle() -> void:
	if _changed.is_empty():
		return
	for id in _changed:
		var body := instance_from_id(id) as StaticBody3D
		if body == null:
			continue
		_remove(body)
		if body.is_inside_tree() and body.collision_layer & Layers.WORLD and body.get_world_3d() == get_viewport().find_world_3d():
			_add(body)
	_changed.clear()


func _add(body: StaticBody3D) -> void:
	if _tell_shapes(body) == 0:
		return
	var told := _place(body.global_transform).merged(_surface(body.physics_material_override))
	var number := int(core.body(0, Kern.row(told, core.stand_names())))
	if number >= 0:
		_bodies[number] = body
		_numbers[body] = number


func _remove(body: StaticBody3D) -> void:
	if _numbers.has(body):
		core.remove(_numbers[body])
		_bodies.erase(_numbers[body])
		_numbers.erase(body)


## Tells the shapes of a body, for the next that the core makes: how many.
func _tell_shapes(body: CollisionObject3D) -> int:
	var scale := body.global_basis.get_scale()
	var told := 0
	for part: int in body.get_shape_owners():
		if body.is_shape_owner_disabled(part):
			continue
		for index in body.shape_owner_get_shape_count(part):
			told += int(_tell(body.shape_owner_get_shape(part, index), body.shape_owner_get_transform(part), scale))
	return told


## `at` is its place in the body, and `scale` that of the body.
func _tell(shape: Shape3D, at: Transform3D, scale: Vector3) -> bool:
	var size := at.basis.get_scale() * scale
	var told := _place(Transform3D(at.basis, at.origin * scale))
	told.merge({"sx": size.x, "sy": size.y, "sz": size.z, "a": 0.0, "b": 0.0, "c": 0.0})
	var points := PackedByteArray()
	var kind := -1
	if shape is BoxShape3D:
		kind = BOX
		var half := (shape as BoxShape3D).size * 0.5
		told.merge({"a": half.x, "b": half.y, "c": half.z}, true)
	elif shape is SphereShape3D:
		kind = SPHERE
		told["a"] = (shape as SphereShape3D).radius
	elif shape is CapsuleShape3D:
		kind = CAPSULE
		var capsule := shape as CapsuleShape3D
		told.merge({"a": capsule.radius, "b": capsule.height * 0.5 - capsule.radius}, true)
	elif shape is CylinderShape3D:
		kind = CYLINDER
		told.merge({"a": (shape as CylinderShape3D).radius, "b": (shape as CylinderShape3D).height * 0.5}, true)
	elif shape is ConvexPolygonShape3D:
		kind = HULL
		points = (shape as ConvexPolygonShape3D).points.to_byte_array()
	elif shape is ConcavePolygonShape3D:
		kind = MESH
		told["a"] = (shape as ConcavePolygonShape3D).backface_collision
		points = (shape as ConcavePolygonShape3D).get_faces().to_byte_array()
	elif shape is HeightMapShape3D:
		kind = HEIGHTS
		var map := shape as HeightMapShape3D
		told.merge({"a": map.map_width, "b": map.map_depth}, true)
		points = map.map_data.to_byte_array()
	if kind >= 0 and core.shape(kind, Kern.row(told, core.shape_names()), points):
		return true
	push_warning("[natuur] the core cannot take this shape: %s" % shape)
	return false


static func _place(at: Transform3D) -> Dictionary:
	var turn := at.basis.get_rotation_quaternion()
	return {"x": at.origin.x, "y": at.origin.y, "z": at.origin.z, "qx": turn.x, "qy": turn.y, "qz": turn.z, "qw": turn.w}


static func _surface(material: PhysicsMaterial) -> Dictionary:
	return {"friction": material.friction, "bounce": material.bounce} if material != null else {"friction": 1.0, "bounce": 0.0}


static func _setting(called: String, otherwise: float) -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_" + called, otherwise))


## Where the library is: with the game, or in the project while it is made.
static func _library() -> PackedByteArray:
	var name: String = {"macOS": "macos/libjoltc.dylib", "Windows": "windows/joltc.dll"}.get(OS.get_name(),
			"linux/libjoltc.arm64.so" if Engine.get_architecture_name() == "arm64" else "linux/libjoltc.so")
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://addons/slarp/bin/" + name).to_utf8_buffer()
	var folder := OS.get_executable_path().get_base_dir()
	if OS.get_name() == "macOS": # the program is in Contents/MacOS of the app
		folder = folder.get_base_dir().path_join("Frameworks")
	return folder.path_join(name.get_file()).to_utf8_buffer()
