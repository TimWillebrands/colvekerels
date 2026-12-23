@tool
class_name Hoofdstuk
extends Resource
## One chapter of a campaign: what is told about it, and the ruleset it is
## played in. Edit it in the campaign's file in veldtochten/.

## A short name nobody sees, unique in the campaign. A gate in a level
## (Tochtpoort) names the chapter by it, and so do `requires` and the save file.
@export var id := ""
@export var title := ""
## Where it plays, shown under the title.
@export var place := ""
## The ruleset scene (rulesets/*.tscn) that is the chapter: its level, its
## waves, its modules. It needs the veldtocht module among them, or nobody
## would come back. While the scene is missing the chapter's gate stays shut.
@export_file_path("*.tscn") var ruleset := ""
## Chapters that must be won before this one opens, by their id.
@export var requires: PackedStringArray = []

@export_group("Story")
## Read on arriving. A few sentences.
@export_multiline var intro := ""
## Read when the chapter is won.
@export_multiline var won_text := ""
## Read when it is lost.
@export_multiline var lost_text := ""
