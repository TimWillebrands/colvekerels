@tool
extends EditorScenePostImport
## Dresses every imported Crocotile model in the look of the game:
## sfeer/model_materiaal.gd says how. project.godot names this script under
## [importer_defaults], so every new .glb gets it.

const Materiaal := preload("res://sfeer/model_materiaal.gd")


func _post_import(scene: Node) -> Object:
	Materiaal.dress(scene, get_source_file().get_file().get_basename())
	return scene
