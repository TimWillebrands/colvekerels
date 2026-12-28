@tool
class_name Veldtocht
extends Resource
## A campaign: a hub and the chapters that are played from it. Make one in
## veldtochten/, edit it in the inspector, and give it to the veldtocht module
## of the hub's ruleset and of every chapter's ruleset.

const MATCH_SCRIPT := "res://core/match.gd"
const MODULE_SCENE := "res://modules/veldtocht/veldtocht.tscn"

## A short name nobody sees; the save file is called after it.
@export var id := ""
@export var title := ""
## What is told in the hub, before the first chapter. A few sentences.
@export_multiline var prologue := ""
## The ruleset scene (rulesets/*.tscn) everyone comes back to.
@export_file_path("*.tscn") var hub := ""
@export_group("The map table")
## The map the journey is drawn on.
@export var map: Texture2D
## The hub on that map: its name, and where it is (0..1, as `map_at` of a chapter).
@export var hub_name := ""
@export var hub_at := Vector2.ZERO
@export_group("")
## The chapters, in the order the story tells them.
@export var chapters: Array[Hoofdstuk] = []
## On: whoever wins a chapter goes straight on to the next, and what players
## and team have learned goes along (a run). Off: everyone goes back to the hub
## after each chapter.
@export var in_one_go := true
## The difficulties to choose from. The one named by `peil_at_start` counts
## until somebody chooses. None: everything is ordinary.
@export var peilen: Array[Peil] = []
@export var peil_at_start := ""


## The chapter with this id, or null.
func chapter(chapter_id: String) -> Hoofdstuk:
	for entry in chapters:
		if entry != null and entry.id == chapter_id:
			return entry
	return null


## Which one it is in the order of the story, from 0; -1 for none.
func index_of(chapter_id: String) -> int:
	for index in chapters.size():
		if chapters[index] != null and chapters[index].id == chapter_id:
			return index
	return -1


## The difficulty with this id, or null.
func peil(peil_id: String) -> Peil:
	for entry in peilen:
		if entry != null and entry.id == peil_id:
			return entry
	return null


## The chapter that is played in this ruleset scene, or null.
func chapter_in(ruleset: String) -> Hoofdstuk:
	for entry in chapters:
		if entry != null and entry.ruleset != "" and entry.ruleset == ruleset:
			return entry
	return null


## Why this chapter cannot be played, for whoever makes the campaign, or ""
## when it can. A chapter that only waits for another one has no fault.
func fault_of(chapter_id: String) -> String:
	var entry := chapter(chapter_id)
	if entry == null:
		return "there is no chapter '%s' in the campaign '%s'" % [chapter_id, id]
	var named := chapters.filter(func(other: Hoofdstuk) -> bool: return other != null and other.id == chapter_id)
	if named.size() > 1:
		return "%d chapters are called '%s'" % [named.size(), chapter_id]
	for needed in entry.requires:
		if chapter(needed) == null:
			return "it requires a chapter '%s', which does not exist" % needed
	if _waits_for(chapter_id, chapter_id, {}):
		return "it requires itself, by way of %s" % ", ".join(entry.requires)
	var fault := _ruleset_fault(entry.ruleset)
	if fault != "":
		return fault
	fault = _ruleset_fault(hub)
	return "nobody would come back from it: the hub: " + fault if fault != "" else ""


func _ruleset_fault(path: String) -> String:
	if path == "":
		return "it has no ruleset"
	if not ResourceLoader.exists(path, "PackedScene"):
		return "its ruleset %s is missing" % path
	if not _uses(path, MATCH_SCRIPT):
		return "%s is no ruleset" % path
	if not _uses(path, MODULE_SCENE):
		return "%s has no veldtocht module, so nobody would come back from it" % path
	return ""


## Whether a ruleset scene, or the ruleset it inherits from, names `wanted`.
## Reads only the list of files a scene needs, so no level is loaded for it.
func _uses(path: String, wanted: String) -> bool:
	var files := _files_of(path)
	if files.has(wanted):
		return true
	for file in files:
		if file.ends_with(".tscn") and _files_of(file).has(MATCH_SCRIPT):
			return _uses(file, wanted)
	return false


func _files_of(path: String) -> PackedStringArray:
	var files: PackedStringArray = []
	for entry in ResourceLoader.get_dependencies(path):
		# "uid://...::type::path", or just the path.
		files.append(entry.get_slice("::", entry.get_slice_count("::") - 1))
	return files


## Whether `from` can only open after `target` is won.
func _waits_for(from: String, target: String, seen: Dictionary) -> bool:
	if seen.has(from):
		return false
	seen[from] = true
	var entry := chapter(from)
	if entry == null:
		return false
	for needed in entry.requires:
		if needed == target or _waits_for(needed, target, seen):
			return true
	return false
