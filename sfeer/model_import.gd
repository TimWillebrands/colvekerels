@tool
extends EditorScenePostImport
## Gives every surface of an imported Crocotile model the shared model
## material (sfeer/model.gdshader) with the model's own atlas. project.godot
## names it under [importer_defaults], so every new .glb gets it.

const SHADER := preload("res://sfeer/model.gdshader")


func _post_import(scene: Node) -> Object:
	var made := {}  # imported material -> its ShaderMaterial
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var source := mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null:
				continue
			if not made.has(source):
				made[source] = _model_material(source)
			mesh.surface_set_material(surface, made[source])
	return scene


func _model_material(source: BaseMaterial3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = source.resource_name
	material.shader = SHADER
	material.set_shader_parameter("albedo_texture", source.albedo_texture)
	material.set_shader_parameter("albedo_color", source.albedo_color)
	material.set_shader_parameter("alpha_scissor", source.alpha_scissor_threshold)
	return material
