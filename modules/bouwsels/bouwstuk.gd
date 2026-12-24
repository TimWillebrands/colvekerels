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
##
## A kind with Stretching limits may be placed a little longer, shorter,
## shifted or sloped to close a gap that almost fits (`rek`, passen.gd): the
## module calls stretch() on the placed piece and on the ghost. Its model is
## then cut to measure (maatwerk.gd), not pulled: planks keep their width and
## their paint, posts their thickness.
##
## A kind that is `drawn` (the glijbaan) is made to measure by the player's
## hand, with the same `rek`: the first click sets where it begins, the second
## where it ends, anywhere within its Stretching limits. Its price goes with
## its length (`cost_by_length`).

const Layers = preload("res://core/layers.gd")
const Aansluiting = preload("res://modules/bouwsels/aansluiting.gd")
const Passen = preload("res://modules/bouwsels/passen.gd")
const Maatwerk = preload("res://modules/bouwsels/maatwerk.gd")

@export_group("Kind")
## What code and other players' games call this kind. Keep it short and stable.
@export var id := "bouwstuk"
## The name the player reads.
@export var label := "Bouwstuk"
## One or two plain sentences for the build wheel and the hand panel.
@export_multiline var description := ""
## The group of the build menu this kind is listed under, such as "basis",
## "glijbanen" or "navigatie".
@export var category: StringName = &"basis"
## Duiten, before the builder's discount (bouwsel.korting).
@export var cost := 5
## A picture for the build wheel and the hand panel, 256 x 256. May be missing;
## they show text then.
@export_file("*.png") var icon := ""
## On: can be built from the first minute. Off: the team must unlock it
## (service "progress"; without that service every kind is unlocked).
@export var unlocked_from_start := true
## 1: one click places it. 2: the first click sets one end, the second the other.
@export_range(1, 2) var points := 1
## On open ground the wheel turns the piece this many degrees a notch, either
## way. 90 keeps it to quarter turns, like R.
@export_range(1.0, 90.0, 1.0) var turn_step := 90.0

@export_group("Joining")
## On open ground, an end of the piece this close to a free end that faces it
## joins it, in metres. For a long piece: you aim at the ground under its
## middle, far from its ends. 0: only what you aim at is joined.
@export_range(0.0, 5.0, 0.05) var pull := 0.0
## How far the two ends may face off for that, in degrees.
@export_range(0.0, 80.0, 1.0) var pull_angle := 45.0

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
@export_range(0.0, 16.0, 0.05) var stretch_shorter := 0.0
## How much longer the piece may get along the line between the two sockets.
@export_range(0.0, 16.0, 0.05) var stretch_longer := 0.0
## How far its far end may move sideways.
@export_range(0.0, 8.0, 0.05) var stretch_aside := 0.0
## How far its far end may move up or down.
@export_range(0.0, 8.0, 0.05) var stretch_rise := 0.0
## The steepest the line between the two sockets may run, in degrees: a short
## piece does not take all of `stretch_rise`. 0: as steep as that lets it.
@export_range(0.0, 60.0, 1.0) var stretch_slope := 0.0
## A stretched piece is cut to measure. A part of its model that runs along
## at least this share of the line between the two sockets (the planks, a
## beam under them) is sawn shorter, or goes on with the same planks again:
## its paint keeps its scale. A shorter part (a post, a beam across) keeps
## its size and moves along. A part is what hangs together in the model:
## boards that share a corner.
@export_range(0.05, 1.0, 0.05) var stretch_cut_share := 0.5

@export_group("Drawing out")
## On: the player draws this kind out. The first click sets where it begins:
## on a free socket, or on the ground. The second sets where it ends: on a
## free socket by where they aim, or as far toward that spot as the
## Stretching limits above let it. The kind needs two sockets that face
## opposite ways. Off: one click places it as the scene made it.
@export var drawn := false
## How far a drawn piece that begins on a socket may head off from straight
## on, in degrees. Both its ends then lie flush: against the socket it begins
## on, and its far face is turned twice as far, so the next piece carries on
## along the bend and a line of them curves; where two such pieces meet, the
## line kinks by what both head off. 0: from a socket it only goes straight
## on. A kind that bends leans to reach a socket and does not shift:
## `stretch_aside` then does not count.
@export_range(0.0, 30.0, 0.25) var draw_bend := 0.0
## A drawn piece heads off in steps of this many degrees.
@export_range(0.25, 30.0, 0.25) var draw_bend_step := 3.75
## The length of a drawn piece goes in steps of this many metres, unless its
## far end joins a socket.
@export_range(0.05, 4.0, 0.05) var draw_step := 0.5
## While drawing, the wheel moves the far end up or down this many metres a
## notch, within `stretch_rise` and `stretch_slope`, never lower than standing
## on the ground.
@export_range(0.05, 4.0, 0.05) var lift_step := 0.5
## How much of `cost` goes with the length of the line between the two
## sockets. 1: a piece twice as long as the scene made it costs twice as
## much, one half as long half. 0: every length costs the same.
@export_range(0.0, 1.0, 0.05) var cost_by_length := 0.0

var structure_id := -1
var is_ghost := false

var _far: Array[Dictionary] = []  # copies for the second end: {node, rest}
var _rope: MeshInstance3D
var _ghost_material: Material
## Each child as the scene made it, before stretch() changed it: node -> {xf, shape}.
var _rest: Dictionary = {}
## The mesh of each MeshInstance3D of the model, before stretch() cut it.
var _rest_meshes: Dictionary = {}
## The sockets as the scene placed them, read once: a ghost drops its sockets
## but still stretches by them.
var _own_sockets: Array[Dictionary] = []
var _own_sockets_read := false


## The sockets of this kind, in the scene's order, in piece space:
## [{kind, fits, xf, twists, width}]. With a `rek` (passen.gd) each socket
## stands where the stretched piece has it: moved, still facing the same way.
func sockets(rek: Variant = null) -> Array[Dictionary]:
	if not _own_sockets_read:
		_own_sockets = Aansluiting.of(self)
		_own_sockets_read = true
	if rek == null:
		return _own_sockets.duplicate(true)
	var shape := warp(rek)
	var out: Array[Dictionary] = []
	for socket in _own_sockets:
		var moved := socket.duplicate(true)
		moved["xf"] = Passen.warped_socket(shape, socket["xf"])
		out.append(moved)
	return out


## How far this kind may stretch, for passen.gd: {shorter, longer, aside, rise, slope, bend}.
func stretch_limits() -> Dictionary:
	return {
		"shorter": stretch_shorter, "longer": stretch_longer, "aside": stretch_aside, "rise": stretch_rise, "slope": stretch_slope,
		"bend": draw_bend if drawn else 0.0,
	}


## How long the line between the two sockets of a `rek` is, in metres; 0
## without one.
func length(rek: Variant) -> float:
	if rek == null:
		return 0.0
	var own := sockets()
	return ((own[rek["b"]]["xf"] as Transform3D).origin + (rek["d"] as Vector3) - (own[rek["a"]]["xf"] as Transform3D).origin).length()


## What this kind costs stretched by `rek`, before any discount: `cost`, of
## which the share `cost_by_length` goes with its length.
func price(rek: Variant = null) -> float:
	if rek == null or cost_by_length <= 0.0:
		return cost
	var own := sockets()
	var made := (own[rek["b"]]["xf"] as Transform3D).origin.distance_to((own[rek["a"]]["xf"] as Transform3D).origin)
	return cost * (1.0 + cost_by_length * (length(rek) / maxf(made, 0.001) - 1.0))


## The collision shapes of this kind, in piece space: [{shape, xf}]. With a
## `rek` each is a convex shape of its stretched corners, at the origin:
## physics takes no skewed or scaled body, so the shape itself is bent.
func shapes(rek: Variant = null) -> Array[Dictionary]:
	var shape := warp(rek) if rek != null else {}
	var out: Array[Dictionary] = []
	for child in get_children():
		if not (child is CollisionShape3D):
			continue
		var rest: Dictionary = _rest_of(child)
		if rest["shape"] == null:
			continue
		if rek == null:
			out.append({"shape": rest["shape"], "xf": rest["xf"]})
			continue
		var points := PackedVector3Array()
		var mesh := (rest["shape"] as Shape3D).get_debug_mesh()
		for surface in mesh.get_surface_count():
			for vertex: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				points.append(Passen.warped(shape, (rest["xf"] as Transform3D) * vertex))
		var bent := ConvexPolygonShape3D.new()
		bent.points = points
		out.append({"shape": bent, "xf": Transform3D.IDENTITY})
	return out


## The deformation a `rek` {a, b, d} stands for, in piece space (passen.gd
## stretch()), from where sockets a and b stand in the scene. Not all of it
## for a rek with a `turn`: see warp().
func deformation(rek: Dictionary) -> Transform3D:
	var own := sockets()
	return Passen.stretch((own[rek["a"]]["xf"] as Transform3D).origin, (own[rek["b"]]["xf"] as Transform3D).origin, rek["d"])


## How a `rek` {a, b, d, turn} shapes this kind, for passen.gd warped(): a
## point of the piece goes to Passen.warped(warp(rek), point).
func warp(rek: Dictionary) -> Dictionary:
	var own := sockets()
	return Passen.warp((own[rek["a"]]["xf"] as Transform3D).origin, (own[rek["b"]]["xf"] as Transform3D).origin, rek["d"], float(rek.get("turn", 0.0)))


## Stretches this instance as `rek` says, or gives it back its own shape with
## null; a placed piece and the ghost both use it. Its collision shapes are
## bent (shapes()), its model is cut to measure (maatwerk.gd), and its sockets
## move with it, so the far one lands on the socket it reaches; they keep
## their heading, but for a rek with a `turn`, which turns the far one with
## its face. A child without a mesh that can be cut (a lamp, a marker) takes
## the deformation as its transform. The body itself keeps its plain turn and
## place.
func stretch(rek: Variant) -> void:
	var by := deformation(rek) if rek != null else Transform3D.IDENTITY
	var shape := warp(rek) if rek != null else {}
	var bent := shapes(rek)
	for child in get_children():
		if not (child is Node3D):
			continue
		var rest: Dictionary = _rest_of(child)
		_rest[child] = rest
		if child is CollisionShape3D:
			if rest["shape"] != null:
				var made: Dictionary = bent.pop_front()
				(child as CollisionShape3D).shape = made["shape"]
				(child as CollisionShape3D).transform = made["xf"]
		elif child is Aansluiting:
			(child as Node3D).transform = Passen.warped_socket(shape, rest["xf"]) if rek != null else (rest["xf"] as Transform3D)
		elif _cut(child as Node3D, rest["xf"], rek):
			(child as Node3D).transform = rest["xf"]
		else:
			(child as Node3D).transform = by * (rest["xf"] as Transform3D)


## Gives every mesh under `look`, a child that stands at `rest`, its shape for
## `rek`: cut to measure, or its own with null. False when there is no mesh
## under it or one cannot be cut; they then all keep their own.
func _cut(look: Node3D, rest: Transform3D, rek: Variant) -> bool:
	var instances: Array[MeshInstance3D] = []
	if look is MeshInstance3D:
		instances.append(look as MeshInstance3D)
	for node in look.find_children("*", "MeshInstance3D", true, false):
		instances.append(node as MeshInstance3D)
	var own := sockets()
	var cut := {}  # MeshInstance3D -> Mesh
	for instance in instances:
		if not _rest_meshes.has(instance):
			_rest_meshes[instance] = instance.mesh
		if rek == null:
			cut[instance] = _rest_meshes[instance]
			continue
		# Where the mesh stands in the piece, before any stretch.
		var to_piece := Transform3D.IDENTITY
		var at: Node3D = instance
		while at != look:
			to_piece = at.transform * to_piece
			at = at.get_parent()
		var made := Maatwerk.cut(_rest_meshes[instance] as ArrayMesh, rest * to_piece, (own[rek["a"]]["xf"] as Transform3D).origin,
				(own[rek["b"]]["xf"] as Transform3D).origin, rek["d"], stretch_cut_share, float(rek.get("turn", 0.0)))
		if made == null:
			cut.clear()
			break
		cut[instance] = made
	for instance in instances:
		instance.mesh = cut.get(instance, _rest_meshes[instance])
	return not cut.is_empty()


func _rest_of(child: Node) -> Dictionary:
	if _rest.has(child):
		return _rest[child]
	return {"xf": (child as Node3D).transform, "shape": (child as CollisionShape3D).shape if child is CollisionShape3D else null}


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
	sockets()  # read them before they go: the ghost stretches by them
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
