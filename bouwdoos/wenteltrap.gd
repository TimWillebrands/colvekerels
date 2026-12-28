@tool
class_name Wenteltrap
extends StaticBody3D
## A spiral stair around a post. Its origin is the foot of the post. The first
## step lies toward +Z; it climbs `height` metres in `turns` turns, against the
## clock seen from above, or with it when `turns` is negative. The steps are
## looks: it collides as one smooth winding slope, fair to run and hop on. At
## the post it is steepest; keep it below 45 degrees there, or kolvers stick:
## `post` at least 0.16 times the metres it climbs per turn.

const Kit = preload("res://bouwdoos/kit.gd")
const Metsel = preload("res://bouwdoos/metsel.gd")

@export_range(1.0, 12.0, 0.1) var radius := 3.0:
	set(value):
		radius = value
		_rebuild()
@export_range(0.1, 6.0, 0.05) var post := 0.45:
	set(value):
		post = value
		_rebuild()
@export_range(0.5, 60.0, 0.1) var height := 8.0:
	set(value):
		height = value
		_rebuild()
@export_range(-10.0, 10.0, 0.05) var turns := 1.0:
	set(value):
		turns = value
		_rebuild()
## Metres the post stands out above the last step.
@export_range(0.0, 10.0, 0.1) var post_over := 1.0:
	set(value):
		post_over = value
		_rebuild()
@export_enum("planken", "natuursteen", "baksteen", "plavuizen") var tread := "natuursteen":
	set(value):
		tread = value
		_rebuild()


func _ready() -> void:
	_rebuild()


func _at(share: float, out: float, up: float) -> Vector3:
	var angle := share * turns * TAU
	return Vector3(sin(angle) * out, up, cos(angle) * out)


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	var steps := maxi(roundi(height / 0.22), 4)
	var faces := PackedVector3Array()
	# In narrow rings: one face from the post to the rim would be as steep all
	# over as it is at the post.
	var rings := maxi(ceili((radius - post) / 0.45), 1)
	for step in steps:
		var a := float(step) / steps
		var b := float(step + 1) / steps
		for ring in rings:
			var near := lerpf(post, radius, float(ring) / rings)
			var far := lerpf(post, radius, float(ring + 1) / rings)
			for flat: float in [0.0, -0.3]:
				var one := _at(a, near, a * height + flat)
				var two := _at(a, far, a * height + flat)
				var three := _at(b, far, b * height + flat)
				var four := _at(b, near, b * height + flat)
				faces.append_array([one, two, three, one, three, four])
	var slope := ConcavePolygonShape3D.new()
	slope.backface_collision = true
	slope.set_faces(faces)
	_solid(slope, Vector3.ZERO)
	var stem := CylinderShape3D.new()
	stem.radius = post
	stem.height = height + post_over
	_solid(stem, Vector3.UP * stem.height * 0.5)
	if not Metsel.seen():
		return
	var work := Metsel.new(global_transform)
	work.warp = 0.03
	var up := height / steps
	for step in steps:
		var a := float(step) / steps
		var b := float(step + 1) / steps
		var y := up * (step + 0.5)
		_wedge(work, a, b, y, 1.0)
		_wedge(work, a, b, y - 0.34, -1.0)
		_upright(work, _at(a, post, y - 0.34), _at(a, radius, y - 0.34), 0.34)
		_upright(work, _at(a, radius, y - 0.34), _at(b, radius, y - 0.34), 0.34)
	for side in 8:
		var one := Vector3(sin(side * TAU / 8.0), 0.0, cos(side * TAU / 8.0)) * post
		var two := Vector3(sin((side + 1) * TAU / 8.0), 0.0, cos((side + 1) * TAU / 8.0)) * post
		_upright(work, one, two, height + post_over)
	var cap := PackedVector2Array()
	for side in 8:
		cap.append(Vector2(cos(side * TAU / 8.0), sin(side * TAU / 8.0)) * post)
	work.panel(cap, [], Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.UP * (height + post_over + 0.01)), tread)
	work.show_in(self, Kit.MARK)


## The top or the underside of one step, as a flat shape.
func _wedge(work: Metsel, a: float, b: float, y: float, side: float) -> void:
	var plane := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0 * side), Vector3.UP * y)
	var shape := PackedVector2Array()
	for point: Vector3 in [_at(a, post, 0.0), _at(a, radius, 0.0), _at(b, radius, 0.0), _at(b, post, 0.0)]:
		shape.append(Vector2(point.x, -point.z * side))
	if Geometry2D.is_polygon_clockwise(shape):
		shape.reverse()
	work.panel(shape, [], plane, tread)


## A standing face from one point to another.
func _upright(work: Metsel, from: Vector3, to: Vector3, high: float) -> void:
	var right := (to - from).normalized()
	var out := right.cross(Vector3.UP)
	# Away from the post, or against the climb.
	work.panel(Metsel.rect(0.0, 0.0, from.distance_to(to), high), [], Transform3D(Basis(right, Vector3.UP, out), from), "natuursteen")


func _solid(shape: Shape3D, at: Vector3) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	collider.set_meta(Kit.MARK, true)
	add_child(collider, false, Node.INTERNAL_MODE_BACK)
