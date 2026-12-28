@tool
extends RefCounted
## Lays masonry, planks and slates as one mesh: panels of 1 x 1 m tiles out of
## the paint board modellen/korps_verf.glb, so a wall of any size keeps the
## game's paint and texels (docs/design.md, "Models"). `Muur`, `Steektrap` and
## `Wenteltrap` are made with it.
##
##   var work := Metsel.new(global_transform)
##   work.panel(outline, holes, plane, "baksteen")
##   mesh_instance.mesh = work.mesh()
##
## A panel is a flat shape in its own plane: x and y in metres, +Z the way it
## faces. Panels of all pieces are bent by the same slow wave through the
## world (`warp` metres at most), so nothing is quite straight and what met
## still meets. Collisions stay straight.

const BOARD := "res://modellen/korps_verf.glb"
## Metres over which the damp at a foot fades, as in sfeer/model_materiaal.gd.
const FOOT := 1.8
## Where each paint is on the board: the tiles that take turns.
const PAINTS := {
	"baksteen": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	"natuursteen": [Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)],
	"pleister": [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(0, 1), Vector2i(0, 3),
			Vector2i(1, 3), Vector2i(2, 3), Vector2i(0, 1), Vector2i(3, 3), Vector2i(2, 3), Vector2i(1, 1)],
	"planken": [Vector2i(2, 1), Vector2i(3, 1)],
	"balk": [Vector2i(4, 1)],
	"leien": [Vector2i(5, 1), Vector2i(6, 1)],
	"plavuizen": [Vector2i(0, 2), Vector2i(1, 2)],
	"kasseien": [Vector2i(2, 2), Vector2i(3, 2)],
	"lood": [Vector2i(4, 2)],
	"stro": [Vector2i(5, 2)],
}
const PAINT_HINT := "baksteen,natuursteen,pleister,planken,balk,leien,plavuizen,kasseien,lood,stro"

static var _material: Material

## How far, in metres, the wave bends a panel at most.
var warp := 0.06
## Height in the world where the damp begins; NAN for a piece that is dry.
var damp_from := NAN

var _space := Transform3D.IDENTITY
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _uvs := PackedVector2Array()
var _extra := PackedVector2Array()
var _rects := PackedFloat32Array()
var _panels := 0


## `space`: where the piece stands in the world.
func _init(space: Transform3D) -> void:
	_space = space


## Nothing is drawn on a headless peer, so nothing needs to be laid.
static func seen() -> bool:
	return Engine.is_editor_hint() or DisplayServer.get_name() != "headless"


static func rect(x: float, y: float, wide: float, high: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + wide, y), Vector2(x + wide, y + high), Vector2(x, y + high)])


## A pointed arch standing in this rectangle.
static func pointed(area: Rect2, bends := 4) -> PackedVector2Array:
	var made := PackedVector2Array([area.position, area.position + Vector2(area.size.x, 0.0)])
	var spring := area.position.y + area.size.y - minf(area.size.x * 0.95, area.size.y * 0.6)
	var rise := area.end.y - spring
	var right := PackedVector2Array()
	for step in bends + 1:
		var t := float(step) / bends
		# A quarter of a flat ellipse: steep at the spring, leaning in to the top.
		right.append(Vector2(area.size.x * 0.5 * (1.0 - pow(t, 1.7)), spring + rise * t))
	var middle := area.position.x + area.size.x * 0.5
	for point in right:
		made.append(Vector2(middle + point.x, point.y))
	for step in range(bends - 1, -1, -1):
		made.append(Vector2(middle - right[step].x, right[step].y))
	return made


## A flat shape with holes in it. `shift` moves the tiles along it.
func panel(outline: PackedVector2Array, holes: Array, plane: Transform3D, paint: String, shift := Vector2.ZERO) -> void:
	var tiles: Array = PAINTS.get(paint, PAINTS["baksteen"])
	var low := outline[0]
	var high := outline[0]
	for point in outline:
		low = low.min(point)
		high = high.max(point)
	var square := outline.size() == 4 and _is_square(outline, low, high)
	_panels += 1
	var tone := float(hash(Vector3i(_panels, roundi(plane.origin.x * 8.0), roundi(plane.origin.z * 8.0))) % 1024) / 1023.0
	var from := Vector2i((low + shift + Vector2(0.001, 0.001)).floor())
	var to := Vector2i((high + shift - Vector2(0.001, 0.001)).ceil())
	for y in range(from.y, to.y):
		for x in range(from.x, to.x):
			var corner := Vector2(x, y) - shift
			var a := corner.max(low)
			var b := (corner + Vector2.ONE).min(high)
			var cell := rect(a.x, a.y, b.x - a.x, b.y - a.y)
			var parts: Array = [cell] if square else Geometry2D.intersect_polygons(cell, outline)
			for hole: PackedVector2Array in holes:
				if not _touches(hole, a, b):
					continue
				var left_over: Array = []
				for part: PackedVector2Array in parts:
					for piece: PackedVector2Array in Geometry2D.clip_polygons(part, hole):
						if not Geometry2D.is_polygon_clockwise(piece):
							left_over.append(piece)
				parts = left_over
			var tile: Vector2i = tiles[absi(hash(Vector3i(x, y, _panels))) % tiles.size()]
			for part: PackedVector2Array in parts:
				_lay(part, corner, tile, plane, tone)


func empty() -> bool:
	return _points.is_empty()


func mesh() -> ArrayMesh:
	var made := ArrayMesh.new()
	if _points.is_empty():
		return made
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _extra
	arrays[Mesh.ARRAY_CUSTOM0] = _rects
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	made.surface_set_material(0, _paint())
	return made


## Adds the mesh to `piece` as a part that is not saved with the scene.
func show_in(piece: Node3D, mark: StringName) -> void:
	if empty():
		return
	var shown := MeshInstance3D.new()
	shown.mesh = mesh()
	shown.set_meta(mark, true)
	shown.set_instance_shader_parameter(&"variation", 0.09)
	piece.add_child(shown, false, Node.INTERNAL_MODE_BACK)


func _lay(part: PackedVector2Array, corner: Vector2, tile: Vector2i, plane: Transform3D, tone: float) -> void:
	var order := Geometry2D.triangulate_polygon(part)
	var normal := plane.basis.z.normalized()
	for first in range(0, order.size() - 2, 3):
		var three := [part[order[first]], part[order[first + 1]], part[order[first + 2]]]
		# Seen from outside a front face runs clockwise.
		if (three[1] - three[0]).cross(three[2] - three[0]) > 0.0:
			three = [three[0], three[2], three[1]]
		for flat: Vector2 in three:
			var at := plane * Vector3(flat.x, flat.y, 0.0)
			var world := _space * at
			if warp > 0.0:
				at += _space.basis.inverse() * (_wave(world) * warp)
			_points.append(at)
			_normals.append(normal)
			var inside := (flat - corner).clamp(Vector2.ZERO, Vector2.ONE)
			_uvs.append((Vector2(tile) + Vector2(inside.x, 1.0 - inside.y)) / 8.0)
			_extra.append(Vector2(1.0 if is_nan(damp_from) else clampf((world.y - damp_from) / FOOT, 0.0, 1.0), tone))
			_rects.append_array([tile.x / 8.0, tile.y / 8.0, (tile.x + 1) / 8.0, (tile.y + 1) / 8.0])


## The slow wave everything is bent by, each axis -1 to 1.
static func _wave(at: Vector3) -> Vector3:
	return Vector3(
			sin(at.y * 0.61 + at.z * 0.43 + 1.3) * 0.6 + sin(at.y * 1.7 - at.z * 1.1) * 0.4,
			sin(at.x * 0.47 + at.z * 0.39 + 0.4) * 0.6 + sin(at.x * 1.3 + at.z * 1.5) * 0.4,
			sin(at.y * 0.53 + at.x * 0.41 + 2.6) * 0.6 + sin(at.y * 1.5 - at.x * 1.2) * 0.4)


static func _is_square(outline: PackedVector2Array, low: Vector2, high: Vector2) -> bool:
	for point in outline:
		if not (is_equal_approx(point.x, low.x) or is_equal_approx(point.x, high.x)) \
				or not (is_equal_approx(point.y, low.y) or is_equal_approx(point.y, high.y)):
			return false
	return true


static func _touches(hole: PackedVector2Array, a: Vector2, b: Vector2) -> bool:
	var low := hole[0]
	var high := hole[0]
	for point in hole:
		low = low.min(point)
		high = high.max(point)
	return low.x < b.x and high.x > a.x and low.y < b.y and high.y > a.y


static func _paint() -> Material:
	if _material != null:
		return _material
	if ResourceLoader.exists(BOARD):
		var board := (load(BOARD) as PackedScene).instantiate()
		for part in board.find_children("*", "MeshInstance3D", true, false):
			_material = (part as MeshInstance3D).mesh.surface_get_material(0)
			break
		board.free()
	return _material
