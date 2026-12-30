extends SceneTree
## The copy of wereld/ that an installed game gives to who opens the editor, and what an update of the
## game does to it: modules/werkplaats/wereldboek.gd. Prints WERELD_EIGEN PASS or FAIL.
##
##   godot --headless --path . --script res://tests/wereld_eigen.gd

const Wereldboek = preload("res://modules/werkplaats/wereldboek.gd")

var _place := ""
var _wrong := 0


func _initialize() -> void:
	var made := DirAccess.create_temp("wereld_eigen")
	_place = made.get_current_dir()
	for name: String in ["same", "mine", "gone", "dropped", "dropped_mine"]:
		_write("game/hier/" + name, "old " + name)
	_hand_out()
	_check("all of it is there", Wereldboek.files_in(_place.path_join("own")).size() == 5 and _read("own/hier/same") == "old same")
	_write("own/hier/mine", "of me")
	_write("own/hier/dropped_mine", "of me")
	_write("own/hier/new", "of me too")
	_remove("own/hier/gone")
	_hand_out()
	_check("the same game changes nothing", _read("own/hier/mine") == "of me" and _read("own/hier/gone") == "")

	# An update of the game.
	for name: String in ["same", "mine", "gone", "new", "other"]:
		_write("game/hier/" + name, "new " + name)
	_remove("game/hier/dropped")
	_remove("game/hier/dropped_mine")
	for _time in 2:
		_hand_out()
		_check("what I left alone is new", _read("own/hier/same") == "new same" and _read("own/hier/other") == "new other")
		_check("what I changed is mine", _read("own/hier/mine") == "of me" and _read("own/hier/dropped_mine") == "of me")
		_check("what I made is mine, also when the game brings one with that name", _read("own/hier/new") == "of me too")
		_check("what I took away stays away", _read("own/hier/gone") == "")
		_check("what the game does not have any more goes", _read("own/hier/dropped") == "")
	_write("game/hier/mine", "newer mine")
	_hand_out()
	_check("and it stays mine with the next one", _read("own/hier/mine") == "of me")

	# In the project the document is that of the project.
	_check("no copy in the project", Wereldboek.folder(true) == "res://wereld")
	print("WERELD_EIGEN %s" % ("PASS" if _wrong == 0 else "FAIL (%d)" % _wrong))
	quit(1 if _wrong else 0)


func _hand_out() -> void:
	Wereldboek.hand_out(_place.path_join("game"), _place.path_join("own"))


func _write(path: String, text: String) -> void:
	var file := _place.path_join(path + ".slarp")
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	FileAccess.open(file, FileAccess.WRITE).store_string(text)


func _read(path: String) -> String:
	var file := _place.path_join(path + ".slarp")
	return FileAccess.get_file_as_string(file) if FileAccess.file_exists(file) else ""


func _remove(path: String) -> void:
	DirAccess.remove_absolute(_place.path_join(path + ".slarp"))


func _check(what: String, good: bool) -> void:
	if not good:
		_wrong += 1
	print("%s  %s" % ["ok   " if good else "WRONG", what])
