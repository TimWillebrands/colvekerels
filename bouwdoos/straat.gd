@tool
class_name Straat
extends Node3D
## Cobbles along a road: put it under a `Pad` (or any Path3D) and it lays a
## cobbled strip as wide as the road, with kerbstones and a ragged edge. It
## follows when the road is redrawn. Only paint: the ground carries the feet.
##
## In group "vaste_grond": while `firm`, a boggy `Veld` under the cobbles is
## firm ground. A module asks covers(point, margin). It sends ground_changed
## when the ground it covers changes, so the `Veld` lays its mist again.

const SHADER := preload("res://bouwdoos/keien.gdshader")
const FIRM_GROUP := &"vaste_grond"

## The cobbles turned firm or not, or their width changed.
signal ground_changed

## On: the ground under the cobbles is firm, even on a boggy `Veld`. Off, the
## road is as boggy as the field beside it.
@export var firm := false:
	set(value):
		firm = value
		ground_changed.emit()

## Cobbles beyond the road's width on each side, in metres. The outer part is
## the ragged edge.
@export_range(0.0, 3.0, 0.05) var extra := 0.35:
	set(value):
		extra = value
		_queue_rebuild()
## How high the cobbles lie above the road's line, against flickering.
@export_range(0.0, 0.3, 0.005) var lift := 0.03:
	set(value):
		lift = value
		_queue_rebuild()
## Width of the kerbstones along each edge; 0 for none.
@export_range(0.0, 1.0, 0.05) var kerb := 0.25:
	set(value):
		kerb = value
		_apply()
## Size of one cobble: across the road and along it.
@export var cobble := Vector2(0.375, 0.3125):
	set(value):
		cobble = value
		_apply()
@export var stone := Color("8d8a80"):
	set(value):
		stone = value
		_apply()
@export var stone_shade := Color("6f6c64"):
	set(value):
		stone_shade = value
		_apply()
@export var stone_light := Color("a9a69b"):
	set(value):
		stone_light = value
		_apply()
## The tone of the few warm stones among the others.
@export var stone_warm := Color("9e856b"):
	set(value):
		stone_warm = value
		_apply()
## The earth between the stones.
@export var joint := Color("4a3e33"):
	set(value):
		joint = value
		_apply()
## How round the stones stand up, for the light to rake over: 0 is flat.
@export_range(0.0, 1.5, 0.05) var dome := 0.6:
	set(value):
		dome = value
		_apply()
## How many stones are worn and damp and take a sheen: 0 none, 1 all.
@export_range(0.0, 1.0, 0.05) var damp := 0.45:
	set(value):
		damp = value
		_apply()
## How much of the paving lies under rain water, where lamps lie mirrored:
## 0 dry, 1 a sheet.
@export_range(0.0, 1.0, 0.05) var puddles := 0.35:
	set(value):
		puddles = value
		_apply()
## Moss in the joints: its colour, and how many joints have it.
@export var moss := Color("29401c"):
	set(value):
		moss = value
		_apply()
@export_range(0.0, 1.0, 0.05) var moss_amount := 0.45:
	set(value):
		moss_amount = value
		_apply()

## Rebuilds the cobbles, should they miss a change to the road.
@export_tool_button("Opnieuw leggen") var rebuild_button := _rebuild

var _material: ShaderMaterial
var _pending := false
var _path: Path3D
var _visual: MeshInstance3D


func _ready() -> void:
	_rebuild()


## True when the cobbles are firm and the point lies on them, seen from
## above, or within `slack` metres of their edge. Asks the road under it.
func covers(point: Vector3, slack: float = 0.0) -> bool:
	if not firm or _path == null:
		return false
	if _path.has_method(&"covers"):
		return bool(_path.call(&"covers", point, extra + slack))
	return false


func _enter_tree() -> void:
	add_to_group(FIRM_GROUP)
	_path = get_parent() as Path3D
	if _path != null and not _path.curve_changed.is_connected(_queue_rebuild):
		_path.curve_changed.connect(_queue_rebuild)


func _exit_tree() -> void:
	if _path != null and _path.curve_changed.is_connected(_queue_rebuild):
		_path.curve_changed.disconnect(_queue_rebuild)
	_path = null


func _queue_rebuild() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()


func _road_width() -> float:
	if _path == null:
		return 3.0
	var w: Variant = _path.get(&"width")
	return float(w) if w != null else 3.0


func _rebuild() -> void:
	_pending = false
	if _visual == null:
		_visual = MeshInstance3D.new()
		_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_visual, false, Node.INTERNAL_MODE_BACK)
	if _path == null or _path.curve == null or _path.curve.point_count < 2:
		_visual.mesh = null
		return
	# The strip is built in the parent's space: this node stays at its origin.
	transform = Transform3D.IDENTITY
	var curve := _path.curve
	var length := curve.get_baked_length()
	var half := _road_width() * 0.5 + extra
	var steps := maxi(int(ceil(length / 0.5)), 1)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in steps + 1:
		var d := length * i / steps
		var p := curve.sample_baked(d, true)
		var ahead := curve.sample_baked(minf(d + 0.25, length), true) - curve.sample_baked(maxf(d - 0.25, 0.0), true)
		ahead.y = 0.0
		var side := Vector3.UP.cross(ahead.normalized()).normalized()
		p.y += lift
		vertices.append(p - side * half)
		vertices.append(p + side * half)
		uvs.append(Vector2(0.0, d))
		uvs.append(Vector2(half * 2.0, d))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		if i > 0:
			var a := (i - 1) * 2
			indices.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var strip := ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	strip.surface_set_material(0, _material)
	_visual.mesh = strip
	_apply()
	ground_changed.emit()


func _apply() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"width", _road_width() + extra * 2.0)
	_material.set_shader_parameter(&"margin", extra)
	_material.set_shader_parameter(&"kerb", kerb)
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
	_material.set_shader_parameter(&"square_pattern", 0.0)
	_material.set_shader_parameter(&"length_", 0.0)
