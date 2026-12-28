class_name Samen
extends Node
## Put one in a level built of `Muur`, `Steektrap` and `Wenteltrap`: when the
## game starts it joins the masonry that stands together into one mesh, so a
## house of hundreds of slabs costs the renderer a few dozen draws. Small
## models are no longer drawn from far away; the smallest throw no shadow. Looks only; collisions stay, and
## nothing happens in the editor. Do not move the slabs after that.

const Kit = preload("res://bouwdoos/kit.gd")
const Metsel = preload("res://bouwdoos/metsel.gd")

## Masonry within a cube of this many metres becomes one mesh. Smaller is more
## draws, but a lamp draws only the cubes its light reaches for its shadows.
@export_range(4.0, 100.0, 1.0, "suffix:m") var cell := 10.0
## A model is drawn up to this many times its own size away. 0: always.
@export_range(0.0, 200.0, 1.0) var models_seen_to := 28.0
## Models larger than this are drawn at any distance.
@export_range(0.5, 50.0, 0.5, "suffix:m") var models_large := 6.0
## Models smaller than this throw no shadow.
@export_range(0.0, 10.0, 0.1, "suffix:m") var shadow_from := 1.6


func _ready() -> void:
	if Metsel.seen() and not Engine.is_editor_hint():
		_join.call_deferred()


func _join() -> void:
	var paint := Metsel._paint()
	var cells := {}  # Vector3i -> Array[MeshInstance3D]
	for part: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
		if part.mesh is ArrayMesh and part.has_meta(Kit.MARK) and part.mesh.surface_get_material(0) == paint and part.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0:
			var middle := part.global_transform * part.mesh.get_aabb().get_center()
			var key := Vector3i((middle / cell).floor())
			if not cells.has(key):
				cells[key] = []
			(cells[key] as Array).append(part)
	for key: Vector3i in cells:
		if (cells[key] as Array).size() > 1:
			_lay(cells[key], (Vector3(key) + Vector3.ONE * 0.5) * cell, paint)
	if models_seen_to > 0.0:
		for piece: Model in get_parent().find_children("*", "Model", true, false):
			_fade(piece)


func _lay(parts: Array, middle: Vector3, paint: Material) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var extra := PackedVector2Array()
	var rects := PackedFloat32Array()
	for part: MeshInstance3D in parts:
		var arrays := part.mesh.surface_get_arrays(0)
		var place := Transform3D(Basis.IDENTITY, -middle) * part.global_transform
		points.append_array(place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		normals.append_array(Transform3D(place.basis.orthonormalized()) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
		extra.append_array(arrays[Mesh.ARRAY_TEX_UV2])
		rects.append_array(arrays[Mesh.ARRAY_CUSTOM0])
		part.queue_free()
	var joined: Array = []
	joined.resize(Mesh.ARRAY_MAX)
	joined[Mesh.ARRAY_VERTEX] = points
	joined[Mesh.ARRAY_NORMAL] = normals
	joined[Mesh.ARRAY_TEX_UV] = uvs
	joined[Mesh.ARRAY_TEX_UV2] = extra
	joined[Mesh.ARRAY_CUSTOM0] = rects
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, joined, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, paint)
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.set_instance_shader_parameter(&"variation", 0.09)
	add_child(shown)
	shown.global_position = middle


func _fade(piece: Node3D) -> void:
	for part: GeometryInstance3D in piece.find_children("*", "GeometryInstance3D", true, false):
		if part is Label3D:
			continue
		var size := (part.global_transform.basis * part.get_aabb().size).abs().length()
		if size < shadow_from:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if size < models_large:
			part.visibility_range_end = size * models_seen_to
			part.visibility_range_end_margin = 2.0
