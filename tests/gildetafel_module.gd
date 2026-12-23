extends "res://core/module.gd"
## Checks the guild table: where the book opens, and where it does not. Uses a
## real level with a real Gildetafel and the real screens (scherm_los.gd); who
## stands where, the phase and the points are stand-ins.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##       --level=res://tests/gildetafel_baan.tscn --with=test:res://tests/gildetafel_module.gd
##
## Prints GILDETAFEL PASS or GILDETAFEL FAIL and exits 0 or 1. That a player
## can walk there is proven by the gildetafel scenario of verify-torengolf.

const Los = preload("res://tests/scherm_los.gd")

class NepKolvers extends RefCounted:
	var at := Vector3.ZERO

	func position_of(_peer: int) -> Variant:
		return at

	func local_kolver() -> Object:
		return self


class NepWaves extends RefCounted:
	var now := &"wacht"
	var number := 1

	func phase() -> StringName:
		return now

	func wave() -> int:
		return number


class NepClasses extends RefCounted:
	var chosen := "mepper"

	func kinds() -> Array[Dictionary]:
		return [{"id": "mepper", "label": "Mepper"}, {"id": "bouwkundige", "label": "Bouwkundige"}]

	func class_of(_peer: int) -> String:
		return chosen

	func can_change() -> bool:
		return true


class NepProgress extends RefCounted:
	var own := 0
	var team := 0

	func level(_peer: int) -> int:
		return 1

	func points(_peer: int) -> int:
		return own

	func team_points() -> int:
		return team

	func web_nodes(_peer: int) -> Array[Dictionary]:
		return [{"id": "klap", "start_for": "mepper", "taken": true, "size": "start"},
				{"id": "tafel", "start_for": "bouwkundige", "pos": Vector2(100, 0), "size": "start"}]


class NepTowers extends RefCounted:
	var chosen := ""

	func selected() -> String:
		return chosen


var _failed := false
var _los: Los
var _kolvers := NepKolvers.new()
var _waves := NepWaves.new()
var _classes := NepClasses.new()
var _progress := NepProgress.new()
var _towers := NepTowers.new()
var _table: Node3D


func _module_start() -> void:
	_run()


func _run() -> void:
	var tables: Array = ctx.service(&"arena").markers(&"gildetafel")
	if tables.size() != 1:
		_expect("the level has one table", false, tables)
		_finish()
		return
	_table = tables[0]
	_piece()
	_kolvers.at = _table.global_position + Vector3(0, 0, 9)
	_los = Los.new(self, ctx, {&"kolvers": _kolvers, &"waves": _waves, &"classes": _classes,
			&"progress": _progress, &"towers": _towers})
	await _at_the_table()
	await _what_the_hud_says()
	await _without_class()
	await _without_table()
	_finish()


## The piece by itself.
func _piece() -> void:
	var middle := _table.global_position
	var reach := float(_table.get(&"reach"))
	_expect("it covers the reader's side", _table.call(&"covers", middle + Vector3(0, 0, reach - 0.1)), reach)
	_expect("and nothing beyond its reach", not _table.call(&"covers", middle + Vector3(0, 0, reach + 0.1)), reach)
	_expect("nor a roof above it", not _table.call(&"covers", middle + Vector3(0, float(_table.get(&"reach_height")) + 0.1, 1.0)), _table.get(&"reach_height"))


func _at_the_table() -> void:
	await _wait(0.3)
	_expect("away from the table nothing opens by itself", _los.modal() == "", _los.modal())
	await _press(KEY_TAB)
	_expect("Tab does not open the book there", _los.modal() == "", _los.modal())
	_expect("and a line says where it lies", _line().contains("gildetafel"), _line())
	await _press(KEY_C)
	_expect("nor does C", _los.modal() == "", _los.modal())

	await _go(true)
	_expect("walking up to the table opens the book", _los.modal() == "Boek", _los.modal())
	await _press(KEY_ESCAPE)
	await _wait(2.0)
	_expect("closed, it stays closed for this visit", _los.modal() == "", _los.modal())
	await _press(KEY_TAB)
	_expect("Tab opens it again", _los.modal() == "Boek", _los.modal())
	await _press(KEY_TAB)
	_expect("and closes it", _los.modal() == "", _los.modal())
	await _press(KEY_C)
	_expect("C opens it to choose a class", _los.modal() == "Boek" and _choosing(), _los.modal())
	await _press(KEY_ESCAPE)

	await _go(false, 0.3)
	await _go(true)
	_expect("a step back and forth is the same visit", _los.modal() == "", _los.modal())
	await _go(false, 1.5)
	await _go(true)
	_expect("walking away and coming back is a new one", _los.modal() == "Boek", _los.modal())
	await _press(KEY_ESCAPE)

	await _go(false, 1.5)
	_waves.now = &"vloed"
	await _go(true)
	_expect("while a wave runs it does not open by itself", _los.modal() == "", _los.modal())
	await _press(KEY_TAB)
	_expect("but Tab opens it", _los.modal() == "Boek", _los.modal())
	await _press(KEY_ESCAPE)
	_waves.now = &"eb"
	await _wait(0.3)
	_expect("nor when that wave ends around a player who stands there", _los.modal() == "", _los.modal())

	await _go(false, 1.5)
	_towers.chosen = "pijltoren"
	await _go(true)
	_expect("nor with a tower in hand", _los.modal() == "", _los.modal())
	_towers.chosen = ""
	await _wait(0.3)
	_expect("or when that tower stands", _los.modal() == "", _los.modal())
	await _go(false, 1.5)


func _what_the_hud_says() -> void:
	_waves.now = &"wacht"
	_waves.number = 1
	await _wait(0.3)
	_expect("before the first wave the board names the table", _shown("Tafel") and _text("Tafel").contains("gildetafel"), _text("Tafel"))
	_expect("without points the player board says nothing", not _shown("Punten"), _text("PuntenTekst"))
	_progress.own = 1
	_progress.team = 3
	await _wait(0.3)
	_expect("with points it says how many", _text("Tafel").contains("1 punt en 3 gildepunten"), _text("Tafel"))
	_expect("the player board sends you to the table, not to a key", _shown("Punten") and not _shown("PuntenKap")
			and _text("PuntenTekst") == "1 punt en 3 gildepunten: naar de gildetafel", _text("PuntenTekst"))
	await _go(true)
	await _press(KEY_ESCAPE)
	_expect("at the table it names the key", _shown("PuntenKap") and _text("PuntenToets") == "Tab", _text("PuntenTekst"))
	await _go(false, 1.5)
	_waves.number = 2
	await _wait(0.3)
	_expect("after the first wave the wave board no longer names it", not _shown("Tafel"), _text("Tafel"))
	_waves.number = 1


## The book that opens at the start to choose a class opens anywhere.
func _without_class() -> void:
	_classes.chosen = ""
	_los.scherm.set(&"_asked_for_class", false)
	await _wait(0.3)
	_expect("a player without a class gets the book anywhere, as before", _los.modal() == "Boek" and _choosing(), _los.modal())
	await _press(KEY_TAB)
	_expect("Tab closes it there too", _los.modal() == "", _los.modal())
	_expect("a player who closed it is sent to the table", _text("PuntenTekst").contains("gildetafel") and not _shown("PuntenKap"), _text("PuntenTekst"))
	_classes.chosen = "mepper"


## The same level without its table is as it was before there were tables.
func _without_table() -> void:
	_table.remove_from_group(&"gildetafel")
	await _wait(0.3)
	_expect("without a table the wave board does not name one", not _shown("Tafel"), _text("Tafel"))
	_expect("the player board names the key", _shown("PuntenKap") and _text("PuntenToets") == "Tab"
			and _text("PuntenTekst") == "1 punt en 3 gildepunten te besteden", _text("PuntenTekst"))
	await _press(KEY_TAB)
	_expect("and Tab opens the book anywhere", _los.modal() == "Boek", _los.modal())
	await _press(KEY_TAB)
	await _press(KEY_C)
	_expect("and so does C", _los.modal() == "Boek" and _choosing(), _los.modal())
	await _press(KEY_ESCAPE)
	await _go(true)
	_expect("nothing opens by itself", _los.modal() == "", _los.modal())
	_table.add_to_group(&"gildetafel")


# --- helpers -----------------------------------------------------------------

## Stands the player at the table, or well away from it, for `seconds`.
func _go(there: bool, seconds := 0.3) -> void:
	_kolvers.at = _table.global_position + Vector3(0, 0, 1.5 if there else 9.0)
	await _wait(seconds)


func _line() -> String:
	return _text("Regel")


func _text(part: String) -> String:
	return (_los.part(part) as Label).text


func _shown(part: String) -> bool:
	return _los.part(part).is_visible_in_tree()


func _choosing() -> bool:
	return _los.scherm.get_node(^"%Boek").call(&"is_choosing")


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
	await _wait(0.2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[gildetafel] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("GILDETAFEL FAIL" if _failed else "GILDETAFEL PASS")
	get_tree().quit(1 if _failed else 0)
