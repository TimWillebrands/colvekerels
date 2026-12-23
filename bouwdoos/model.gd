@tool
class_name Model
extends StaticBody3D
## A model made in Crocotile: pick a .glb from modellen/. Its collision is
## made from its triangles, in the pose it has at rest.

const Kit = preload("res://bouwdoos/kit.gd")

@export var model: PackedScene:
	set(value):
		model = value
		_rebuild()
## Off: balls and kolvers pass through it.
@export var solid := true:
	set(value):
		solid = value
		_rebuild()
## How far its paint may differ from the next copy of the same model, and
## drift across its own faces (sfeer/model.gdshader, `variation`).
@export_range(0.0, 0.3, 0.01) var variation := 0.08:
	set(value):
		variation = value
		_paint()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	if model == null:
		return
	var visual := model.instantiate()
	visual.set_meta(Kit.MARK, true)
	add_child(visual, false, Node.INTERNAL_MODE_BACK)
	_paint()
	if not solid:
		return
	var faces := PackedVector3Array()
	_collect(visual, Transform3D.IDENTITY, faces)
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.set_meta(Kit.MARK, true)
	add_child(collider, false, Node.INTERNAL_MODE_BACK)


func _paint() -> void:
	for child in get_children(true):
		if not child.has_meta(Kit.MARK):
			continue
		for part in child.find_children("*", "GeometryInstance3D", true, false) + [child]:
			if part is GeometryInstance3D:
				(part as GeometryInstance3D).set_instance_shader_parameter(&"variation", variation)


## Adds the triangles of every mesh under `node`, in this piece's own space.
func _collect(node: Node, parent_space: Transform3D, faces: PackedVector3Array) -> void:
	var space := parent_space
	if node is Node3D:
		space = parent_space * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		faces.append_array(space * (node as MeshInstance3D).mesh.get_faces())
	for child in node.get_children():
		_collect(child, space, faces)
