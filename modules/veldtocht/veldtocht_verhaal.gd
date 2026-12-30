@tool
class_name Veldtocht
extends Resource
## A campaign: a hub and the chapters that are played from it. Make one in
## veldtochten/, edit it in the inspector, and give it to the veldtocht module
## of the hub's ruleset and of every chapter's ruleset.

const MATCH_SCRIPT := "res://core/match.gd"
## A match from the document: its modules stand in the file of wereld/ that it names.
const DOCUMENT_SCRIPT := "res://modules/werkplaats/uit_wereld.gd"
const MODULE_SCENE := "res://modules/veldtocht/veldtocht.tscn"
const Woorden = preload("res://core/woorden.gd")

## Why a chapter cannot be played, in the order of slarp/veldtocht/.
enum Fault { NONE, UNKNOWN, TWICE, ASTRAY, CIRCLE, NO_RULESET }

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


## Tells the core which chapters there are and what they wait for. `names` gives
## the ids their numbers.
func tell(core: RefCounted, names: Woorden) -> void:
	var rows := PackedFloat64Array()
	var needs := PackedFloat64Array()
	for place in chapters.size():
		var entry := chapters[place]
		if entry == null:
			rows.append_array([-1, 0])
			continue
		rows.append_array([names.number(entry.id), 1 if _files_fault(entry) == "" else 0])
		for needed in entry.requires:
			needs.append_array([place, names.number(needed)])
	core.set_chapters(rows, needs)


## Why this chapter cannot be played, for whoever makes the campaign, or ""
## when it can. A chapter that only waits for another one has no fault.
func fault_of(chapter_id: String) -> String:
	var core := Kern.make(&"SlarpCampaign")
	var names := Woorden.new()
	tell(core, names)
	return fault_in(core, names, chapter_id)


## The same, from a core that knows the chapters already.
func fault_in(core: RefCounted, names: Woorden, chapter_id: String) -> String:
	var found: PackedFloat64Array = core.fault_of(names.known(chapter_id))
	var entry := chapter(chapter_id)
	match int(found[0]) as Fault:
		Fault.UNKNOWN:
			return "there is no chapter '%s' in the campaign '%s'" % [chapter_id, id]
		Fault.TWICE:
			return "%d chapters are called '%s'" % [int(found[1]), chapter_id]
		Fault.ASTRAY:
			return "it requires a chapter '%s', which does not exist" % names.text(int(found[1]))
		Fault.CIRCLE:
			return "it requires itself, by way of %s" % ", ".join(entry.requires)
		Fault.NO_RULESET:
			return _files_fault(entry)
	return ""


func _files_fault(entry: Hoofdstuk) -> String:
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
	if _files_of(path).has(DOCUMENT_SCRIPT):
		return _document_fault(path)
	if not _uses(path, MATCH_SCRIPT):
		return "%s is no ruleset" % path
	if not _uses(path, MODULE_SCENE):
		return "%s has no veldtocht module, so nobody would come back from it" % path
	return ""


func _document_fault(path: String) -> String:
	var state := (load(path) as PackedScene).get_state()
	for index in state.get_node_property_count(0):
		if state.get_node_property_name(0, index) != &"file":
			continue
		var file := "res://wereld/%s.slarp" % state.get_node_property_value(0, index)
		if not FileAccess.file_exists(file):
			return "%s, of %s, is missing" % [file, path]
		return "" if FileAccess.get_file_as_string(file).contains("(veldtocht") else "%s has no veldtocht module, so nobody would come back from it" % file
	return "%s names no file" % path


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
