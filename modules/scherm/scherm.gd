extends "res://core/module.gd"
## Everything the player sees on screen for a match: the play HUD, the build
## wheel (bouwwiel.gd), the progression book (where a class is chosen too), banners and
## toasts, and the end of the match.
## It provides no gameplay. It only reads other modules' services, listens to
## their bus events and calls their request_* methods, so every one of those
## may be missing; what cannot be shown is hidden.
##
## The layout is in scherm.tscn and the scenes next to it; the look is one
## Theme, thema.tres (fonts in letters/, textures in beelden/).
##
## Uses services (all optional): "waves", "treasury", "towers", "structures",
## "buildmenu" (the build bar and the build wheel are drawn from it; without it
## there is neither), "classes", "progress", "stroke", "blast", "mobs",
## "kolvers".
## Provides no service and registers no net names.
## Bus: listens to waves.phase, waves.cleared, waves.cheese, match.reset,
##   treasury.changed, tower.built, tower.denied, towers.mode, mob.died,
##   class.changed, progress.levelup, progress.changed, progress.unlocked,
##   buildmenu.opened, buildmenu.closed, buildmenu.group.
##   Emits "ui.sound" {name}: klik, open, dicht, fout (local only).
## Keys: Tab (scherm_boek) the progression book, C (scherm_ambacht) the book
## in choose mode, to change class; Esc closes it. None of them while the
## build wheel is open: it holds every key. A screen that needs the
## pointer frees the mouse and captures it again when it closes.

const InputUtil = preload("res://core/input_util.gd")
const Dienst = preload("res://modules/scherm/dienst.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

## Open the book by itself, to choose where to start, while the local player
## has no class.
@export var pick_class_at_start := true

var _open: Control = null
var _asked_for_class := false

@onready var _layer: CanvasLayer = $Scherm
@onready var _hud: Control = %Speelbeeld
@onready var _notes: Control = %Meldingen
@onready var _wheel: Control = %Bouwwiel
@onready var _book: Control = %Boek
@onready var _end: Control = %Einde


func _module_setup() -> void:
	InputUtil.ensure_key(&"scherm_boek", KEY_TAB)
	InputUtil.ensure_key(&"scherm_ambacht", KEY_C)
	if ctx.headless:
		_layer.visible = false
		_layer.process_mode = Node.PROCESS_MODE_DISABLED
		set_process(false)
		set_process_input(false)
		return
	for screen: Control in [_hud, _notes, _wheel, _book, _end]:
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


## A line on the HUD for a moment; urgent ones are red.
func say(text: String, urgent := false) -> void:
	_hud.call(&"say", text, urgent)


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
	elif _open != _end:
		open_screen(_book)


## C: the book in choose mode, to take another class's start. Again closes it.
func toggle_choice() -> void:
	if _open == _book and _book.call(&"is_choosing"):
		close_screen()
		return
	if _open == _end:
		return
	if not _can_choose():
		say("Er zijn geen ambachten in dit spel.", true)
		sound("fout")
		return
	if not bool(Dienst.ask(ctx, &"classes", &"can_change", [], true)):
		say("Van ambacht wissel je alleen tussen de golven.", true)
		sound("fout")
		return
	_book.call(&"choose")
	open_screen(_book)


# --- input and the start -----------------------------------------------------

func _input(event: InputEvent) -> void:
	if ctx == null or not (event is InputEventKey) or event.is_echo():
		return
	# The open build wheel holds every key; it reads them after this.
	if Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false):
		return
	if event.is_action_pressed(&"scherm_boek"):
		toggle_book()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"scherm_ambacht"):
		toggle_choice()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel") and _open != null and _open != _end:
		close_screen()
		get_viewport().set_input_as_handled()
	elif _open != null and _open.has_method(&"key_pressed") and event.is_pressed():
		if _open.call(&"key_pressed", event):
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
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
