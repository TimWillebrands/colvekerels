@tool
class_name Muur
extends StaticBody3D
## A slab of building of any size: a wall, a gable, a floor, a side of a roof.
## Its origin is the middle of its foot; it stands along X, is `size.z` thick
## and faces +Z. Laid down (turned -90 degrees about X) it is a floor whose top
## is the front; leaned over it is a roof.
##
## Holes: `doors` are square, `arches` are pointed, `windows` are pointed and
## have bars and an unseen pane, so nobody falls out. Each is a rectangle in
## metres, x from the middle of the slab and y from its foot, at least 1 m
## wide. A hole must lie in the square part, under the gable.
##
## It is painted from modellen/korps_verf.glb by metsel.gd and bent a little
## (`warp`). It collides as plain boxes, so it is smooth to run, hop and surf
## on.

const Kit = preload("res://bouwdoos/kit.gd")
const Metsel = preload("res://bouwdoos/metsel.gd")

@export var size := Vector3(4.0, 4.0, 1.0):
	set(value):
		size = value.max(Vector3(0.1, 0.05, 0.05))
		_rebuild()
## Metres the slab rises to a point above `size.y`: a gable, or a side of a spire.
@export_range(0.0, 40.0, 0.1) var gable := 0.0:
	set(value):
		gable = value
		_rebuild()
@export_group("Holes")
@export var doors: Array[Rect2] = []:
	set(value):
		doors = value
		_rebuild()
@export var arches: Array[Rect2] = []:
	set(value):
		arches = value
		_rebuild()
@export var windows: Array[Rect2] = []:
	set(value):
		windows = value
		_rebuild()
@export_group("Paint")
@export_enum("baksteen", "natuursteen", "pleister", "planken", "balk", "leien", "plavuizen", "kasseien", "lood", "stro") var front := "baksteen":
	set(value):
		front = value
		_rebuild()
@export_enum("baksteen", "natuursteen", "pleister", "planken", "balk", "leien", "plavuizen", "kasseien", "lood", "stro") var back := "baksteen":
	set(value):
		back = value
		_rebuild()
## The narrow sides, and the insides of the holes.
@export_enum("baksteen", "natuursteen", "pleister", "planken", "balk", "leien", "plavuizen", "kasseien", "lood", "stro") var edge := "natuursteen":
	set(value):
		edge = value
		_rebuild()
## How far, in metres, it is out of true. Looks only.
@export_range(0.0, 0.3, 0.01) var warp := 0.06:
	set(value):
		warp = value
		_rebuild()
## Damp creeps up from its foot: for what stands on the ground.
@export var damp := false:
	set(value):
		damp = value
		_rebuild()
@export_group("")
@export var solid := true:
	set(value):
		solid = value
		_rebuild()
## Hides what is behind it from the renderer. For whole walls only.
@export var occludes := true:
	set(value):
		occludes = value
		_rebuild()

var _queued := false


func _ready() -> void:
	_lay()


func _rebuild() -> void:
	if not is_inside_tree() or _queued:
		return
	_queued = true
	_lay.call_deferred()


func _lay() -> void:
	_queued = false
	Kit.clear(self)
	if solid:
		_collide()
	if Metsel.seen():
		_paint()
		_occlude()


## What a hole looks like from the front, x from the left end of the slab.
func _holes() -> Array:
	var made: Array = []
	for hole in doors:
		made.append(Metsel.rect(hole.position.x + size.x * 0.5, hole.position.y, hole.size.x, hole.size.y))
	for hole in arches + windows:
		made.append(Metsel.pointed(Rect2(hole.position + Vector2(size.x * 0.5, 0.0), hole.size)))
	return made


func _outline() -> PackedVector2Array:
	var made := Metsel.rect(0.0, 0.0, size.x, size.y)
	if gable > 0.0:
		made = PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size.x, size.y),
				Vector2(size.x * 0.5, size.y + gable), Vector2(0.0, size.y)])
	return made


func _paint() -> void:
	var work := Metsel.new(global_transform)
	work.warp = warp
	if damp:
		work.damp_from = global_position.y
	var half := size.z * 0.5
	var outline := _outline()
	var holes := _holes()
	var left := -size.x * 0.5
	work.panel(outline, holes, Transform3D(Basis.IDENTITY, Vector3(left, 0.0, half)), front)
	# The back is seen from behind: its x runs the other way.
	var turned: Array = []
	for hole: PackedVector2Array in holes:
		turned.append(_mirrored(hole))
	work.panel(_mirrored(outline), turned, Transform3D(Basis(Vector3.UP, PI), Vector3(-left, 0.0, -half)), back)
	_rim(work, outline, 1.0)
	for hole: PackedVector2Array in holes:
		_rim(work, hole, -1.0)
	for window in windows:
		_bars(work, window)
	work.show_in(self, Kit.MARK)


func _mirrored(shape: PackedVector2Array) -> PackedVector2Array:
	var made := PackedVector2Array()
	for at in range(shape.size() - 1, -1, -1):
		made.append(Vector2(size.x - shape[at].x, shape[at].y))
	return made


## The thickness along a shape's edge, facing out of it (side 1) or into it.
func _rim(work: Metsel, shape: PackedVector2Array, side: float) -> void:
	for at in shape.size():
		var from := shape[at]
		var to := shape[(at + 1) % shape.size()]
		var along := to - from
		if along.length() < 0.02:
			continue
		var right := Vector3(along.x, along.y, 0.0).normalized() * side
		var out := Vector3(along.y, -along.x, 0.0).normalized() * side
		var start := from if side > 0.0 else to
		var plane := Transform3D(Basis(right, out.cross(right), out), Vector3(start.x - size.x * 0.5, start.y, 0.0))
		work.panel(Metsel.rect(0.0, -size.z * 0.5, along.length(), size.z), [], plane, edge)


## Stone bars in a window: uprights and cross bars.
func _bars(work: Metsel, window: Rect2) -> void:
	var lights := maxi(roundi(window.size.x / 0.9), 2)
	for at in range(1, lights):
		var x := window.position.x + window.size.x * at / lights
		var lean := absf(x - window.get_center().x) / window.size.x * 2.0
		_bar(work, Vector3(x, window.position.y, 0.0), window.size.y * (1.0 - lean * 0.45), 0.14, true)
	var rows := floori(window.size.y * 0.62 / 1.6)
	for at in range(1, rows + 1):
		_bar(work, Vector3(window.position.x, window.position.y + at * 1.6, 0.0), window.size.x, 0.09, false)


func _bar(work: Metsel, from: Vector3, length: float, thick: float, upright: bool) -> void:
	var stand := Basis.IDENTITY if upright else Basis(Vector3.BACK, -PI / 2.0)
	for turn in 4:
		var plane := Transform3D(stand * Basis(Vector3.UP, turn * PI / 2.0), from)
		plane.origin += plane.basis.z * thick * 0.5
		work.panel(Metsel.rect(-thick * 0.5, 0.0, thick, length), [], plane, "natuursteen")


## Boxes around the open holes; the corners over an arch are wedges.
func _collide() -> void:
	var open: Array[Rect2] = []
	for hole in doors + arches:
		open.append(Rect2(hole.position + Vector2(size.x * 0.5, 0.0), hole.size))
	var levels: Array[float] = [0.0, size.y]
	for hole in open:
		levels.append(clampf(hole.position.y, 0.0, size.y))
		levels.append(clampf(hole.end.y, 0.0, size.y))
	levels.sort()
	for at in levels.size() - 1:
		var low := levels[at]
		var high := levels[at + 1]
		if high - low < 0.01:
			continue
		var middle := (low + high) * 0.5
		var gaps: Array[Rect2] = open.filter(func(hole: Rect2) -> bool: return hole.position.y < middle and hole.end.y > middle)
		gaps.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
		var x := 0.0
		for gap in gaps:
			_block(x, gap.position.x, low, high)
			x = maxf(x, gap.end.x)
		_block(x, size.x, low, high)
	for arch in arches:
		var shape := Metsel.pointed(arch, 2)
		# Foot left and right, then up the right side to the point and down.
		_wedge([shape[2], shape[3], Vector2(arch.end.x, shape[3].y)])
		_wedge([shape[3], shape[4], Vector2(arch.end.x, arch.end.y), Vector2(arch.end.x, shape[3].y)])
		_wedge([shape[6], shape[5], Vector2(arch.position.x, shape[5].y)])
		_wedge([shape[5], shape[4], Vector2(arch.position.x, arch.end.y), Vector2(arch.position.x, shape[5].y)])
	if gable > 0.0:
		var half := size.x * 0.5
		_wedge([Vector2(-half, size.y), Vector2(half, size.y), Vector2(0.0, size.y + gable)])


func _block(from: float, to: float, low: float, high: float) -> void:
	if to - from > 0.01:
		Kit.solid(self, Vector3((from + to - size.x) * 0.5, (low + high) * 0.5, 0.0), Vector3(to - from, high - low, size.z))


func _wedge(shape: Array) -> void:
	var points := PackedVector3Array()
	for point: Vector2 in shape:
		points.append(Vector3(point.x, point.y, size.z * 0.5))
		points.append(Vector3(point.x, point.y, -size.z * 0.5))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var collider := CollisionShape3D.new()
	collider.shape = hull
	collider.set_meta(Kit.MARK, true)
	add_child(collider, false, Node.INTERNAL_MODE_BACK)


## A box a little inside the slab, for a slab without holes.
func _occlude() -> void:
	if not occludes or not doors.is_empty() or not arches.is_empty() or not windows.is_empty() or size.x < 3.0 or size.y < 3.0:
		return
	var box := BoxOccluder3D.new()
	box.size = Vector3(size.x - 0.4, size.y - 0.4, maxf(size.z - 0.3, 0.05))
	var hides := OccluderInstance3D.new()
	hides.occluder = box
	hides.position = Vector3.UP * size.y * 0.5
	hides.set_meta(Kit.MARK, true)
	add_child(hides, false, Node.INTERNAL_MODE_BACK)
