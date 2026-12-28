extends "res://core/module.gd"
## Everything the player sees on screen for a match: the play HUD, the build
## wheel (bouwwiel.gd), the progression book (where a class is chosen too), the
## hat rack (kapstok.gd), the map table (kaart.gd), banners and toasts, and the
## end of the match.
## It provides no gameplay. It only reads other modules' services, listens to
## their bus events and calls their request_* methods, so every one of those
## may be missing; what cannot be shown is hidden.
##
## The layout is in scherm.tscn and the scenes next to it; the look is one
## Theme, sfeer/papier/thema.tres, which the start menu uses too.
##
## The book and the guild table. In a level with a `Gildetafel` (level group
## "gildetafel", covers(point)) the book lies on that table: walking up to it
## opens the book, once per visit, unless a wave runs or the player's hands are
## busy; Tab and C open it there at any time, and anywhere else they only say
## where it lies. In a level without one Tab and C open it everywhere. The book
## that opens at the start to choose a class opens wherever the player stands.
##
## The map table. A `Kaarttafel` in the level (group "kaarttafel",
## covers(point)) opens the map on which a campaign is chosen, in the same way:
## once per visit, and with M while the player stands at it. Without one there
## is no map.
##
## The hat rack opens anywhere, table or not. Once per match, when no screen is
## open, a line on the HUD says which key does it.
##
## Uses services (all optional): "waves", "treasury", "towers", "structures",
## "buildmenu" (the build wheel is drawn from it; without it there is none),
## "classes", "progress", "stroke", "blast", "mobs", "supply", "arts", "campaign",
## "kolvers" (position_of:
## without it nobody can walk up to a table, so there is none; mirror_local and
## set_local_zoom: the hat rack's view), "arena", "hats" (without it, or
## without kinds, there is no hat rack).
## Provides no service and registers no net names.
## Bus: listens to waves.phase, waves.cleared, waves.lost, match.reset,
##   treasury.changed, tower.built, tower.denied, tower.fed, tower.hungry,
##   towers.mode, nest.broken, mob.died, campaign.*,
##   class.changed, progress.levelup, progress.changed, progress.unlocked,
##   buildmenu.opened, buildmenu.closed, hat.changed.
##   Emits "ui.sound" {name}: klik, open, dicht, fout, verre, kanjer (local only).
## Keys: Tab (scherm_boek) the progression book, C (scherm_ambacht) the book
## in choose mode, to change class; K (scherm_kapstok) the hat rack; M
## (scherm_kaart) the map at its table; Esc closes
## what is open. In the open rack Tab walks along the hats instead. None of
## them while the build wheel is open: it holds every key. A screen that needs
## the pointer frees the mouse and captures it again when it closes.

const InputUtil = preload("res://core/input_util.gd")
const Dienst = preload("res://modules/scherm/dienst.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

## Open the book by itself, to choose where to start, while the local player
## has no class.
@export var pick_class_at_start := true
@export_group("Guild table")
## Walking up to a guild table opens the book by itself.
@export var table_opens_book := true
## A visit to the table ends after this many seconds away from it. Coming back
## after that opens the book again; a step back and forth does not.
@export_range(0.0, 10.0, 0.1) var table_visit_ends_seconds := 1.0
## The line for a player who asks for the book away from the table.
@export var table_text := "Open het boek aan de gildetafel."
@export_group("Map table")
@export var map_table_opens_map := true
@export var map_table_text := "De kaart ligt op de kaarttafel."
@export_group("Hat rack")
## The line that tells the player of the hat rack, once per match.
@export var rack_text := "{scherm_kapstok}  ·  Kapstok"
@export_range(1.0, 20.0, 0.5) var rack_text_seconds := 2.5
@export var no_hats_text := "Geen hoeden beschikbaar."

const TABLES := &"gildetafel"
const MAP_TABLES := &"kaarttafel"

var _open: Control = null
## The player is at a guild table, or was less than table_visit_ends_seconds ago.
var _visiting := false
var _away_seconds := 0.0
## The same for the map table.
var _visiting_map := false
var _away_from_map := 0.0
var _asked_for_class := false
var _told_of_rack := false

@onready var _layer: CanvasLayer = $Scherm
@onready var _hud: Control = %Speelbeeld
@onready var _notes: Control = %Meldingen
@onready var _wheel: Control = %Bouwwiel
@onready var _book: Control = %Boek
@onready var _rack: Control = %Kapstok
@onready var _map: Control = %Kaartscherm
@onready var _end: Control = %Einde


func _module_setup() -> void:
	InputUtil.ensure_key(&"scherm_boek", KEY_TAB)
	InputUtil.ensure_key(&"scherm_ambacht", KEY_C)
	InputUtil.ensure_key(&"scherm_kapstok", KEY_K)
	InputUtil.ensure_key(&"scherm_kaart", KEY_M)
	InputUtil.ensure_pad(&"scherm_boek", JOY_BUTTON_START)
	InputUtil.ensure_pad(&"scherm_ambacht", JOY_BUTTON_DPAD_UP)
	InputUtil.ensure_pad(&"scherm_kapstok", JOY_BUTTON_BACK)
	if ctx.headless:
		_layer.visible = false
		_layer.process_mode = Node.PROCESS_MODE_DISABLED
		set_process(false)
		set_process_input(false)
		return
	for screen: Control in [_hud, _notes, _wheel, _book, _rack, _map, _end]:
		screen.call(&"setup", ctx, self)
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"match.reset", _on_reset)


func _module_teardown() -> void:
	Plaatje.forget()
	if _open != null and not ctx.headless:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# --- for the screens ---------------------------------------------------------

func sound(sound_name: String) -> void:
	ctx.bus.emit(&"ui.sound", {"name": sound_name})


## A line on the HUD for a moment; urgent ones are red. The open hat rack
## hides the HUD and shows the line itself.
func say(text: String, urgent := false) -> void:
	_hud.call(&"say", text, urgent)
	if _open == _rack:
		_rack.call(&"tell", text, urgent)


## The entry of classes.kinds() with this id, or {}.
func find_class(kind: String) -> Dictionary:
	return _hud.call(&"find_class", kind)


func is_modal_open() -> bool:
	return _open != null


## Opens a screen that needs the pointer. Only one is open at a time.
func open_screen(screen: Control) -> void:
	if _open == screen:
		return
	if _open != null:
		_open.call(&"close_screen")
	_open = screen
	_hud.visible = false
	_notes.visible = false
	screen.call(&"open_screen")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	sound("open")


func close_screen() -> void:
	if _open == null:
		return
	_open.call(&"close_screen")
	_open = null
	_hud.visible = true
	_notes.visible = true
	# Without focus the pointer cannot be grabbed; the next click in the
	# window captures it (kolvers does that).
	if get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	sound("dicht")


func toggle_book() -> void:
	if _open == _book:
		close_screen()
	elif _open != _end and _book_in_reach():
		open_screen(_book)


## This level keeps the book on a guild table.
func has_table() -> bool:
	return not _tables().is_empty() and Dienst.has(ctx, &"kolvers", &"position_of")


## The local player stands at a guild table.
func at_table() -> bool:
	return _stands_at(TABLES)


## The local player stands at a map table, and there is a campaign to show.
func at_map_table() -> bool:
	return bool(_map.call(&"has_campaign")) and _stands_at(MAP_TABLES)


## M: the map, at its table. Again closes it.
func toggle_map() -> void:
	if _open == _map:
		close_screen()
	elif _open == _end or _tables(MAP_TABLES).is_empty():
		return
	elif at_map_table():
		open_screen(_map)
	else:
		say(map_table_text, true)
		sound("fout")


func _stands_at(group: StringName) -> bool:
	var at: Variant = Dienst.ask(ctx, &"kolvers", &"position_of", [Dienst.local_id(ctx)])
	return at is Vector3 and _tables(group).any(func(table: Object) -> bool: return table.call(&"covers", at))


## C: the book in choose mode, to take another class's start. Again closes it.
func toggle_choice() -> void:
	if _open == _book and _book.call(&"is_choosing"):
		close_screen()
		return
	if _open == _end or (_open != _book and not _book_in_reach()):
		return
	if not _can_choose():
		say("Geen ambachten beschikbaar.", true)
		sound("fout")
		return
	if not bool(Dienst.ask(ctx, &"classes", &"can_change", [], true)):
		say("Wisselen kan tussen de golven.", true)
		sound("fout")
		return
	_book.call(&"choose")
	open_screen(_book)


## K: the hat rack, wherever the player stands. Again closes it.
func toggle_rack() -> void:
	if _open == _rack:
		close_screen()
	elif _open == _end:
		return
	elif _rack.call(&"has_hats"):
		open_screen(_rack)
	else:
		say(no_hats_text, true)
		sound("fout")


# --- input and the start -----------------------------------------------------

func _input(event: InputEvent) -> void:
	if ctx == null or not (event is InputEventKey or event is InputEventJoypadButton) or event.is_echo():
		return
	# The open build wheel holds every key; it reads them after this.
	if Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false):
		return
	if event.is_action_pressed(&"scherm_kapstok"):
		toggle_rack()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"scherm_boek"):
		if _open == _rack and event is InputEventKey:
			return  # Tab moves the focus there
		# On a controller one button opens what lies on the table here.
		if event is InputEventJoypadButton and (_open == _map or (_open == null and at_map_table())):
			toggle_map()
		else:
			toggle_book()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"scherm_ambacht") and not (_open != null and event is InputEventJoypadButton):
		# In an open screen the D-pad moves the focus.
		toggle_choice()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"scherm_kaart"):
		toggle_map()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel") and _open != null and _open != _end:
		close_screen()
		get_viewport().set_input_as_handled()
	elif _open != null and event.is_pressed():
		var reader := &"key_pressed" if event is InputEventKey else &"pad_pressed"
		if _open.has_method(reader) and _open.call(reader, event):
			get_viewport().set_input_as_handled()


## A controller button that the open screen had no use for stops here: the
## game behind it would act on it, or take the pointer.
func _shortcut_input(event: InputEvent) -> void:
	if _open != null and event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_ask_for_class()
	_watch_table(delta)
	_watch_map_table(delta)
	_tell_of_rack()


func _ask_for_class() -> void:
	if _asked_for_class or not pick_class_at_start:
		return
	# Wait until the classes are known and the local kolver stands in the
	# world, so a late joiner sees the book over the game and not over grey.
	if not _can_choose():
		return
	if Dienst.has(ctx, &"kolvers", &"local_kolver") and Dienst.ask(ctx, &"kolvers", &"local_kolver") == null:
		return
	_asked_for_class = true
	var mine := str(Dienst.ask(ctx, &"classes", &"class_of", [Dienst.local_id(ctx)], ""))
	if mine == "" and _open == null and bool(Dienst.ask(ctx, &"classes", &"can_change", [], true)):
		open_screen(_book)


## Once per match: which key opens the hat rack. Waits until the player stands
## in the world and can see the line: an open screen or build wheel hides it.
func _tell_of_rack() -> void:
	if _told_of_rack or _open != null or Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false):
		return
	if Dienst.ask(ctx, &"kolvers", &"local_kolver") == null or not _rack.call(&"has_hats"):
		return
	_told_of_rack = true
	_hud.call(&"say", rack_text, false, rack_text_seconds)


## Opens the book when the player walks up to a guild table: at the first
## moment of a visit, or not at all during that visit.
func _watch_table(delta: float) -> void:
	if not at_table():
		_away_seconds += delta
		if _away_seconds >= table_visit_ends_seconds:
			_visiting = false
		return
	_away_seconds = 0.0
	if _visiting:
		return
	_visiting = true
	var flood := str(Dienst.ask(ctx, &"waves", &"phase", [], "")) == "vloed"
	if table_opens_book and not flood and _open == null and _hands_free() and has_table():
		open_screen(_book)


func _watch_map_table(delta: float) -> void:
	if not at_map_table():
		_away_from_map += delta
		if _away_from_map >= table_visit_ends_seconds:
			_visiting_map = false
		return
	_away_from_map = 0.0
	if _visiting_map:
		return
	_visiting_map = true
	if map_table_opens_map and _open == null and _hands_free():
		open_screen(_map)


## Nothing is taken up, no stroke is being wound up, the build wheel is closed.
func _hands_free() -> bool:
	return str(Dienst.ask(ctx, &"towers", &"selected", [], "")) == "" \
			and str(Dienst.ask(ctx, &"structures", &"selected", [], "")) == "" \
			and float(Dienst.ask(ctx, &"stroke", &"charge", [], 0.0)) <= 0.0 \
			and not Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false)


## Whether the player may open the book here; says where it lies when not.
func _book_in_reach() -> bool:
	if not has_table() or at_table():
		return true
	say(table_text, true)
	sound("fout")
	return false


func _tables(group: StringName = TABLES) -> Array:
	var found: Variant = Dienst.ask(ctx, &"arena", &"markers", [group], [])
	return (found as Array).filter(func(table: Object) -> bool: return table.has_method(&"covers")) if found is Array else []


## A class is chosen by taking its start in the web: that needs both.
func _can_choose() -> bool:
	var kinds: Variant = Dienst.ask(ctx, &"classes", &"kinds", [], [])
	return kinds is Array and not (kinds as Array).is_empty() and Dienst.has(ctx, &"progress", &"web_nodes")


func _on_phase(data: Dictionary) -> void:
	var phase := str(data.get("phase", ""))
	if phase == "gewonnen" or phase == "verloren":
		open_screen(_end)
	elif _open == _end:
		close_screen()
	elif phase == "vloed" and _open == _book and _book.call(&"is_choosing"):
		# Classes are fixed while a wave runs.
		close_screen()


func _on_reset(_data: Dictionary) -> void:
	if _open == _end:
		close_screen()
