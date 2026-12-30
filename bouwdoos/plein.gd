@tool
class_name Plein
extends Node3D
## A cobbled square or yard: a rectangle of cobbles, size x by z, with a
## ragged edge. Its origin is its middle. Only paint: the ground carries the
## feet. It lies a hair above a `Straat`, so it wins where they meet.
##
## In group "vaste_grond": while `firm`, a boggy `Veld` under it is firm
## ground. A module asks covers(point, margin). It sends ground_changed when
## the ground it covers changes, so the `Veld` lays its mist again.
##
## In group "aanleg": while `build_from_edges`, a row of spots runs just inside
## each edge where a build piece may stand, facing out, so players can build
## out of the square. A module asks sockets(), as for an `Aanleg`. The editor
## shows the spots as yellow dots.

const Kit = preload("res://bouwdoos/kit.gd")
const SHADER := preload("res://bouwdoos/keien.gdshader")
const FIRM_GROUP := &"vaste_grond"

## The square moved, changed size or turned firm or not.
signal ground_changed

## On: the ground under the square is firm, even on a boggy `Veld`.
@export var firm := true:
	set(value):
		firm = value
		ground_changed.emit()
## On: pieces may stand on a row of spots along each edge, the first piece of
## a way out of the square.
@export var build_from_edges := true:
	set(value):
		build_from_edges = value
		_rebuild()
## Metres between the spots along an edge: the width of a deck.
@export_range(0.5, 20.0, 0.25) var spot_spacing := 2.0:
	set(value):
		spot_spacing = value
		_rebuild()
## How far in from the edge the spots lie. Half a deck puts the deck's outer
## edge on the square's edge, where the ground under the square is still firm.
@export_range(0.0, 10.0, 0.05) var spot_inset := 1.0:
	set(value):
		spot_inset = value
		_rebuild()
@export var size := Vector2(16, 12):
	set(value):
		size = Vector2(maxf(value.x, 0.5), maxf(value.y, 0.5))
		_rebuild()
## The ragged part of the edge, in metres.
@export_range(0.0, 3.0, 0.05) var margin := 0.6:
	set(value):
		margin = value
		_rebuild()
@export_range(0.0, 0.3, 0.005) var lift := 0.045:
	set(value):
		lift = value
		_rebuild()
@export var cobble := Vector2(0.375, 0.375):
	set(value):
		cobble = value
		_rebuild()
@export var stone := Color("948d80"):
	set(value):
		stone = value
		_rebuild()
@export var stone_shade := Color("6f6c64"):
	set(value):
		stone_shade = value
		_rebuild()
@export var stone_light := Color("b0a796"):
	set(value):
		stone_light = value
		_rebuild()
## The tone of the few warm stones among the others.
@export var stone_warm := Color("9e856b"):
	set(value):
		stone_warm = value
		_rebuild()
## The earth between the stones.
@export var joint := Color("4a3e33"):
	set(value):
		joint = value
		_rebuild()
## How round the stones stand up, for the light to rake over: 0 is flat.
@export_range(0.0, 1.5, 0.05) var dome := 0.6:
	set(value):
		dome = value
		_rebuild()
## How many stones are worn and damp and take a sheen: 0 none, 1 all.
@export_range(0.0, 1.0, 0.05) var damp := 0.45:
	set(value):
		damp = value
		_rebuild()
## How much of the paving lies under rain water, where lamps lie mirrored:
## 0 dry, 1 a sheet.
@export_range(0.0, 1.0, 0.05) var puddles := 0.35:
	set(value):
		puddles = value
		_rebuild()
## Moss in the joints: its colour, and how many joints have it.
@export var moss := Color("29401c"):
	set(value):
		moss = value
		_rebuild()
@export_range(0.0, 1.0, 0.05) var moss_amount := 0.45:
	set(value):
		moss_amount = value
		_rebuild()

var _visual: MeshInstance3D
var _material: ShaderMaterial
var _spots: Node3D


func _enter_tree() -> void:
	add_to_group(FIRM_GROUP)
	add_to_group(Aanleg.GROUP)


func _ready() -> void:
	set_notify_transform(Kit.is_edited())
	_rebuild()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		ground_changed.emit()


## True when the square is firm and the point lies on it, seen from above,
## or within `slack` metres of its edge.
func covers(point: Vector3, slack: float = 0.0) -> bool:
	if not firm:
		return false
	var local := global_transform.affine_inverse() * point
	return absf(local.x) <= size.x * 0.5 + slack and absf(local.z) <= size.y * 0.5 + slack


## The spots along the four edges, in the world (see `Aanleg`). The rows along
## x stop short of the corners, which the rows along z already fill.
func sockets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not build_from_edges:
		return out
	var hx := size.x * 0.5 - spot_inset
	var hz := size.y * 0.5 - spot_inset
	var short := maxf(size.x - 4.0 * spot_inset, spot_spacing)
	for edge: Array in [[Vector3(-hx, 0, 0), -PI / 2.0, size.y], [Vector3(hx, 0, 0), PI / 2.0, size.y],
			[Vector3(0, 0, -hz), PI, short], [Vector3(0, 0, hz), 0.0, short]]:
		var at := global_transform * Transform3D(Basis(Vector3.UP, edge[1]), edge[0])
		out.append_array(Aanleg.row(at, edge[2], spot_spacing))
	return out


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _visual == null:
		_visual = MeshInstance3D.new()
		_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_visual, false, Node.INTERNAL_MODE_BACK)
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-hx, lift, -hz), Vector3(hx, lift, -hz), Vector3(-hx, lift, hz), Vector3(hx, lift, hz)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(0, size.y), Vector2(size.x, size.y)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	quad.surface_set_material(0, _material)
	_visual.mesh = quad
	_material.set_shader_parameter(&"width", size.x)
	_material.set_shader_parameter(&"length_", size.y)
	_material.set_shader_parameter(&"margin", margin)
	_material.set_shader_parameter(&"kerb", 0.0)
	_material.set_shader_parameter(&"square_pattern", 1.0)
	_material.set_shader_parameter(&"cobble", cobble)
	_material.set_shader_parameter(&"stone", stone)
	_material.set_shader_parameter(&"stone_shade", stone_shade)
	_material.set_shader_parameter(&"stone_light", stone_light)
	_material.set_shader_parameter(&"stone_warm", stone_warm)
	_material.set_shader_parameter(&"joint", joint)
	_material.set_shader_parameter(&"dome", dome)
	_material.set_shader_parameter(&"damp", damp)
	_material.set_shader_parameter(&"puddles", puddles)
	_material.set_shader_parameter(&"moss", moss)
	_material.set_shader_parameter(&"moss_amount", moss_amount)
	if Kit.is_edited():
		if _spots != null:
			_spots.queue_free()
		_spots = Aanleg.preview(sockets(), global_transform)
		add_child(_spots, false, Node.INTERNAL_MODE_BACK)
	ground_changed.emit()
