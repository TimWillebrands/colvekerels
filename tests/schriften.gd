extends SceneTree
## Loads every script of the project, those of the tools, the shots and the
## driver too: most tests load only the few they play with, and a script nobody
## loads can be broken for weeks.
##
##   godot --headless --path . --script res://tests/schriften.gd
##
## Exit: 0 all of them load, 1 some do not (their names are in the output).

## The driver lives where Godot does not look.
const FOLDERS := ["res://", "res://.claude/skills/verify-torengolf"]
## Not ours, and made for the editor.
const SKIP := ["res://addons", "res://build"]


func _initialize() -> void:
	var paths: Array[String] = []
	for folder: String in FOLDERS:
		_collect(folder, paths)
	var broken: Array[String] = []
	for path in paths:
		var script := load(path) as GDScript
		if script == null or not (script.can_instantiate() or script.is_abstract()):
			broken.append(path)
	print("[schriften] %d scripts, %d broken %s" % [paths.size(), broken.size(), broken])
	quit(0 if broken.is_empty() and not paths.is_empty() else 1)


func _collect(folder: String, into: Array[String]) -> void:
	if folder in SKIP:
		return
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			into.append(folder.path_join(file))
	for inner in DirAccess.get_directories_at(folder):
		_collect(folder.path_join(inner), into)
