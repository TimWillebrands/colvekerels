class_name Baan
extends Node3D
## The root of a level scene. A level is built in the editor from the pieces
## in bouwdoos/ and from anything else Godot offers; the markers in it
## (Startplek, Kegelveld) tell the modules where things go.
##
## Run a level scene on its own (F6) to play it offline.

## The ruleset this level is played with when it is run on its own: a name in
## rulesets/. Empty for the default one.
@export var ruleset := ""


func _ready() -> void:
	if get_tree().current_scene == self:
		var boot: GDScript = load("res://core/boot.gd")
		var forced := {"solo": true, "level": scene_file_path}
		if ruleset != "":
			forced["ruleset"] = ruleset
		boot.launch_from(self, forced)
