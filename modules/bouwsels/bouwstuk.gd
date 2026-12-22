extends StaticBody3D
## The root of a piece scene: what this kind of piece is and what it costs.
## A scene per kind (vlonder.tscn, ...) holds, as direct children:
##   the model, an instance of modellen/NAME.glb (looks only; legs that sink
##     into the bog have no collision),
##   CollisionShape3D nodes: what kolvers and balls stand on and bump into,
##   sockets: Marker3D nodes with aansluiting.gd, where other pieces join
##     (a placed piece offers them; the ghost drops them).
## One unit is one metre, Y up, the front faces +Z, the origin is the middle of
## the footprint on the ground.
##
## The bouwsels module instantiates the scene for a placed piece, for the
## ghost shown while placing, and once as a template to read it from.
##
## A piece with `points` 2 is placed with two clicks: this scene is one end
## (such as a pole) and the game copies its model and shapes to the other end,
## then draws a rope between the two `line_point`s.

const Layers = preload("res://core/layers.gd")
const Aansluiting = preload("res://modules/bouwsels/aansluiting.gd")

@export_group("Kind")
## What code and other players' games call this kind. Keep it short and stable.
@export var id := "bouwstuk"
## The name the player reads.
@export var label := "Bouwstuk"
## One or two plain sentences for the build bar.
@export_multiline var description := ""
## The group of the build menu this kind is listed under, such as "basis",
## "glijbanen" or "navigatie".
@export var category: StringName = &"basis"
## Duiten, before the builder's discount (bouwsel.korting).
@export var cost := 5
## A picture for the build bar, 256 x 256. May be missing; the bar shows text then.
@export_file("*.png") var icon := ""
## On: can be built from the first minute. Off: the team must unlock it
## (service "progress"; without that service every kind is unlocked).
@export var unlocked_from_start := true
## 1: one click places it. 2: the first click sets one end, the second the other.
@export_range(1, 2) var points := 1
## On open ground the wheel turns the piece this many degrees a notch, either
## way. 90 keeps it to quarter turns, like R.
@export_range(1.0, 90.0, 1.0) var turn_step := 90.0

@export_group("Two points")
## Where the rope leaves an end, from that end's origin.
@export var line_point := Vector3(0.0, 3.8, 0.0)
## The shortest rope between the two ends, in metres.
@export_range(0.5, 100.0, 0.5) var min_length := 4.0
## The longest rope between the two ends, in metres.
@export_range(1.0, 200.0, 1.0) var max_length := 40.0
## How far the middle of the rope hangs below the straight line, per metre of
## rope. Looks only: a ride follows the straight line.
@export_range(0.0, 0.2, 0.005) var rope_sag := 0.02
## The rope's thickness, in metres.
@export_range(0.005, 0.3, 0.005) var rope_thickness := 0.05
@export var rope_color := Color("5a4632")

@export_group("Stretching")
## A piece placed between two things that almost fit (a row of decks built
## toward a tower that stands off the grid) stretches a little to join both:
## once one socket is joined, the socket opposite it may reach a free socket
## near where it lands. These are how far, in metres. All zero: this kind
## does not stretch.
## How much shorter the piece may get along the line between the two sockets.
@export_range(0.0, 4.0, 0.05) var stretch_shorter := 0.0
## How much longer the piece may get along the line between the two sockets.
@export_range(0.0, 4.0, 0.05) var stretch_longer := 0.0
## How far its far end may move sideways.
@export_range(0.0, 2.0, 0.05) var stretch_aside := 0.0
## How far its far end may move up or down.
@export_range(0.0, 2.0, 0.05) var stretch_rise := 0.0

var structure_id := -1
var is_ghost := false

var _far: Array[Dictionary] = []  # copies for the second end: {node, rest}
var _rope: MeshInstance3D
var _ghost_material: Material


## The sockets of this kind, in the scene's order, in piece space:
## [{kind, fits, xf, twists, width}].
func sockets() -> Array[Dictionary]:
	return Aansluiting.of(self)


## How far this kind may stretch, for passen.gd: {shorter, longer, aside, rise}.
func stretch_limits() -> Dictionary:
	return {"shorter": stretch_shorter, "longer": stretch_longer, "aside": stretch_aside, "rise": stretch_rise}


## The collision shapes of this kind, in piece space: [{shape, xf}].
func shapes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for child in get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
			out.append({"shape": (child as CollisionShape3D).shape, "xf": (child as CollisionShape3D).transform})
	return out


## The module calls this before adding a placed piece to the tree. `second` is
## the other end, relative to this one, for a piece with two points.
func setup(id_in_set: int, second: Variant) -> void:
	structure_id = id_in_set
	collision_layer = Layers.WORLD
	collision_mask = 0
	set_meta(&"structure_id", id_in_set)
	set_second(second)


## Turns this instance into the see-through preview used while placing.
func make_ghost(material: Material) -> void:
	is_ghost = true
	collision_layer = 0
	collision_mask = 0
	process_mode = Node.PROCESS_MODE_DISABLED
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Aansluiting.strip(self)
	_ghostly(self, material)


## Shows the second end at `relative` (a Transform3D from this end), or hides
## it with null. Copies the model, shapes and sockets the first time, so the
## second end offers the same joins as the first.
func set_second(relative: Variant) -> void:
	if points < 2:
		return
	if relative == null:
		for copy in _far:
			(copy["node"] as Node3D).visible = false
		if _rope != null:
			_rope.visible = false
		return
	if _far.is_empty():
		for child in get_children():
			if not (child is Node3D):
				continue
			var copy := child.duplicate() as Node3D
			copy.name = String(child.name) + "Ver"
			_far.append({"node": copy, "rest": (child as Node3D).transform})
		for entry in _far:
			add_child(entry["node"])
		_rope = MeshInstance3D.new()
		_rope.name = "Touw"
		_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_ghost else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_rope)
	var at: Transform3D = relative
	for entry in _far:
		var node: Node3D = entry["node"]
		node.visible = true
		node.transform = at * (entry["rest"] as Transform3D)
	_rope.visible = true
	_rope.mesh = rope_mesh(line_point, at * line_point)
	if is_ghost:
		_ghostly(_rope, _ghost_material)
	elif _rope.material_override == null:
		_rope.material_override = rope_material()


## The rope's look: its colour, matte.
func rope_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = rope_color
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _ghostly(node: Node, material: Material) -> void:
	_ghost_material = material
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is Area3D:
		(node as Area3D).monitoring = false
		(node as Area3D).monitorable = false
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		geometry.material_override = material
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_ghostly(child, material)


## A thin tube from a to b that hangs a little in the middle, in the rope's
## thickness. Also the strap from a zipline rider's hands to the rope.
func rope_mesh(a: Vector3, b: Vector3) -> ArrayMesh:
	const SEGMENTS := 24
	const SIDES := 6
	var sag := a.distance_to(b) * rope_sag
	var along := (b - a).normalized() if a.distance_to(b) > 0.001 else Vector3.FORWARD
	var side := along.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(along).normalized()
	var radius := rope_thickness * 0.5
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for step in SEGMENTS + 1:
		var t := float(step) / SEGMENTS
		var middle := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		for corner in SIDES:
			var angle := TAU * corner / SIDES
			var normal := side * cos(angle) + up * sin(angle)
			vertices.append(middle + normal * radius)
			normals.append(normal)
	for step in SEGMENTS:
		for corner in SIDES:
			var here := step * SIDES + corner
			var next := step * SIDES + (corner + 1) % SIDES
			indices.append_array([here, next, here + SIDES, next, next + SIDES, here + SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
