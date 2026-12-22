extends Control
## The play HUD: cheeses and purse, the wave, the player's class and level, the
## crosshair with the stroke under it, the build bar and one line for hints.
## It reads services every few frames, so it is right for late joiners and
## after a restart without replaying events; bus events only add the bumps.
##
## The build bar shows the build menu's current group: its kinds with the
## number keys that take them, the groups as tabs above them, and the key
## that opens the build wheel. While it is open the bar, the hint line, the
## crosshair and the wave board make room for it.

const Dienst = preload("res://modules/scherm/dienst.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")
const Torenvak = preload("res://modules/scherm/torenvak.gd")
const Vizier = preload("res://modules/scherm/vizier.gd")
const Knallen = preload("res://modules/scherm/knallen.gd")

const TORENVAK := preload("res://modules/scherm/torenvak.tscn")
const GROEPVAK := preload("res://modules/scherm/groepvak.tscn")

## Seconds between reading the services.
@export var refresh_seconds := 0.1
## How long a refusal or hint stays on the context line.
@export var message_seconds := 2.6
@export var loss_colour := Color(0.62, 0.15, 0.12)
@export var gain_colour := Color(0.24, 0.42, 0.18)

var ctx: RefCounted
var scherm: Node

var _elapsed := 0.0
var _eb_total := 0.0
var _last_cheeses := -1
var _last_coins := -1
var _last_level := -1
var _message := ""
var _message_urgent := false
var _message_left := 0.0
var _pulse := 0.0
var _slots: Array[Torenvak] = []
var _tabs: Array[PanelContainer] = []

@onready var _cheese_box: Control = %KaasIcoon
@onready var _cheeses: Label = %Kazen
@onready var _cheese_max: Label = %KaasMax
@onready var _coin_icon: Control = %DuitIcoon
@onready var _coins: Label = %Duiten
@onready var _coin_rain: Control = %Muntregen
@onready var _wave_board: Control = %Golfbord
@onready var _wave: Label = %Golf
@onready var _phase: Label = %Fase
@onready var _clock: ProgressBar = %Klok
@onready var _coming: Label = %Komt
@onready var _ask: Control = %Vraag
@onready var _ask_text: Label = %VraagTekst
@onready var _player_board: Control = %Spelerbord
@onready var _class_picture: Plaatje = %Ambacht
@onready var _class_name: Label = %Ambachtnaam
@onready var _level: Label = %Niveau
@onready var _experience: ProgressBar = %Ervaring
@onready var _points: Control = %Punten
@onready var _points_text: Label = %PuntenTekst
@onready var _crosshair: Vizier = %Vizier
@onready var _stroke_name: Label = %Slagnaam
@onready var _windup: ProgressBar = %Opwind
@onready var _blasts: Knallen = %Knallen
@onready var _aim: Control = %Midden
@onready var _line: Label = %Regel
@onready var _build: Control = %Bouw
@onready var _group_row: HBoxContainer = %Groepen
@onready var _wheel_key: Label = %WielToets
@onready var _build_bar: HBoxContainer = %Bouwbalk


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	ctx.bus.on(&"treasury.changed", _on_coins)
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"waves.cheese", _on_cheese)
	ctx.bus.on(&"tower.denied", _on_denied)
	ctx.bus.on(&"towers.mode", _on_mode)
	ctx.bus.on(&"structure.denied", _on_denied)
	ctx.bus.on(&"structures.mode", _on_mode)
	ctx.bus.on(&"buildmenu.group", _on_mode)
	ctx.bus.on(&"match.reset", _on_reset)
	_class_name.text = ""
	_refresh()


## Puts a line under the crosshair area for a moment. Urgent lines are red.
func say(text: String, urgent := false, seconds := -1.0) -> void:
	_message = text
	_message_urgent = urgent
	_message_left = message_seconds if seconds < 0.0 else seconds
	_update_line()


func _process(delta: float) -> void:
	if ctx == null:
		return
	_frame()
	_pulse += delta
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_message = ""
			_update_line()
	_points.modulate.a = 0.75 + 0.25 * sin(_pulse * 4.0)
	_elapsed += delta
	if _elapsed >= refresh_seconds:
		_elapsed = 0.0
		_refresh()


# --- every frame: the things that move quickly ------------------------------

func _frame() -> void:
	var building := str(Dienst.ask(ctx, &"towers", &"selected", [], "")) != "" \
			or str(Dienst.ask(ctx, &"structures", &"selected", [], "")) != ""
	var wheel_open := bool(Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false))
	_aim.visible = not wheel_open
	_line.visible = not wheel_open
	_build.modulate.a = 0.0 if wheel_open else 1.0
	_wave_board.modulate.a = 0.0 if wheel_open else 1.0
	var charge := float(Dienst.ask(ctx, &"stroke", &"charge", [], 0.0))
	_windup.value = charge
	_windup.modulate.a = 1.0 if charge > 0.01 else 0.0
	_crosshair.spread = 0.0 if building else charge
	_stroke_name.get_parent().visible = not building and Dienst.has(ctx, &"stroke")
	if Dienst.has(ctx, &"blast", &"charges"):
		_blasts.visible = true
		_blasts.maximum = int(Dienst.ask(ctx, &"blast", &"max_charges_of_local", [], 3))
		_blasts.charges = float(Dienst.ask(ctx, &"blast", &"charges", [], 0.0))
	else:
		_blasts.visible = false
	if str(Dienst.ask(ctx, &"waves", &"phase", [], &"")) == "eb":
		var left := float(Dienst.ask(ctx, &"waves", &"seconds_left", [], 0.0))
		_eb_total = maxf(_eb_total, left)
		_clock.value = left / maxf(_eb_total, 0.01)


# --- a few times a second: everything else -----------------------------------

func _refresh() -> void:
	_refresh_purse()
	_refresh_wave()
	_refresh_player()
	_refresh_build_bar()
	_refresh_stroke()
	_update_line()


func _refresh_purse() -> void:
	var has_waves := Dienst.has(ctx, &"waves", &"cheeses")
	var has_purse := Dienst.has(ctx, &"treasury", &"coins")
	_cheese_box.visible = has_waves
	_cheeses.visible = has_waves
	_cheese_max.visible = has_waves
	_coin_icon.visible = has_purse
	_coins.visible = has_purse
	_cheeses.get_parent().get_parent().visible = has_waves or has_purse
	if has_waves:
		var cheeses := int(Dienst.ask(ctx, &"waves", &"cheeses", [], 0))
		var most := int(Dienst.ask(ctx, &"waves", &"cheeses_max", [], cheeses))
		if _last_cheeses >= 0 and cheeses < _last_cheeses:
			_bump(_cheeses, loss_colour)
		_last_cheeses = cheeses
		_cheeses.text = str(cheeses)
		_cheese_max.text = "/ %d" % most
		if cheeses <= maxi(1, floori(most / 4.0)):
			_cheeses.add_theme_color_override(&"font_color", loss_colour)
		else:
			_cheeses.remove_theme_color_override(&"font_color")
	if has_purse:
		var coins := int(Dienst.ask(ctx, &"treasury", &"coins", [], 0))
		if _last_coins >= 0 and coins != _last_coins:
			_bump(_coins, gain_colour if coins > _last_coins else loss_colour)
		_last_coins = coins
		_coins.text = str(coins)


func _refresh_wave() -> void:
	if not Dienst.has(ctx, &"waves", &"phase"):
		_wave_board.visible = false
		return
	var phase := str(Dienst.ask(ctx, &"waves", &"phase", [], &""))
	var wave := int(Dienst.ask(ctx, &"waves", &"wave", [], 1))
	var count := int(Dienst.ask(ctx, &"waves", &"wave_count", [], 0))
	_wave_board.visible = phase != "gewonnen" and phase != "verloren"
	_wave.text = "Golf %d van %d" % [wave, count] if count > 0 else "Golf %d" % wave
	_clock.visible = phase == "eb"
	_ask.visible = phase == "wacht" or phase == "eb"
	_coming.visible = phase == "wacht" or phase == "eb"
	match phase:
		"wacht":
			_phase.text = "De markt is nog rustig"
			_ask_text.text = "Laat de eerste golf komen" if wave <= 1 else "Laat golf %d komen" % wave
		"eb":
			var left := int(ceilf(float(Dienst.ask(ctx, &"waves", &"seconds_left", [], 0.0))))
			_phase.text = "Eb · de vloed komt over %d s" % left
			_ask_text.text = "Roep de vloed nu, voor een premie"
		"vloed":
			var alive: Variant = Dienst.ask(ctx, &"mobs", &"alive_count")
			if alive == null:
				_phase.text = "Vloed!"
			else:
				_phase.text = "Vloed! · %s op de weg" % Dienst.count(int(alive), "geest", "geesten")
		_:
			_phase.text = ""
	if _coming.visible:
		_coming.text = _preview_text()
		_coming.visible = _coming.text != ""


func _preview_text() -> String:
	var preview: Variant = Dienst.ask(ctx, &"waves", &"preview", [], [])
	if not (preview is Array) or (preview as Array).is_empty():
		return ""
	var parts: Array[String] = []
	for entry: Variant in preview:
		if not (entry is Dictionary):
			continue
		var kind := str(entry.get("kind", ""))
		var info: Variant = Dienst.ask(ctx, &"mobs", &"info", [kind], {})
		var label := str((info as Dictionary).get("label", kind)) if info is Dictionary else kind
		if label == "":
			label = kind
		parts.append("%d × %s" % [int(entry.get("count", 0)), label.to_lower()])
	return "Hierna: " + ", ".join(parts)


func _refresh_player() -> void:
	var me := Dienst.local_id(ctx)
	var has_classes := Dienst.has(ctx, &"classes", &"class_of")
	var has_progress := Dienst.has(ctx, &"progress", &"level")
	_player_board.visible = has_classes or has_progress
	if not _player_board.visible:
		return
	var kind := str(Dienst.ask(ctx, &"classes", &"class_of", [me], ""))
	var info := find_class(kind)
	var label := str(info.get("label", kind.capitalize())) if kind != "" else "Zonder ambacht"
	if _class_name.text != label:
		_class_name.text = label
		_class_picture.show_for(info.get("icon"), ["kolver_" + kind] if kind != "" else [], label if kind != "" else "?",
				Dienst.colour(info.get("color"), Color(0.6, 0.55, 0.48)))
	_level.visible = has_progress
	_experience.visible = has_progress
	var level := int(Dienst.ask(ctx, &"progress", &"level", [me], 1))
	_level.text = "niveau %d" % level
	if _last_level >= 0 and level > _last_level:
		_bump(_level, gain_colour)
	_last_level = level
	_experience.value = clampf(float(Dienst.ask(ctx, &"progress", &"level_progress", [me], 0.0)), 0.0, 1.0)
	var points := int(Dienst.ask(ctx, &"progress", &"points", [me], 0))
	var team := int(Dienst.ask(ctx, &"progress", &"team_points", [], 0))
	if has_classes and kind == "":
		_points.visible = true
		(_points.get_child(0).get_child(0) as Label).text = "C"
		_points_text.text = "kies een ambacht"
	elif points > 0 or team > 0:
		_points.visible = true
		(_points.get_child(0).get_child(0) as Label).text = "Tab"
		if points > 0:
			_points_text.text = "%s te besteden" % Dienst.count(points, "punt", "punten")
		else:
			_points_text.text = "het gilde heeft %s" % Dienst.count(team, "punt", "punten")
	else:
		_points.visible = false


## The entry of classes.kinds() with this id, or {}.
func find_class(kind: String) -> Dictionary:
	if kind == "":
		return {}
	var kinds: Variant = Dienst.ask(ctx, &"classes", &"kinds", [], [])
	if kinds is Array:
		for entry: Variant in kinds:
			if entry is Dictionary and str(entry.get("id", "")) == kind:
				return entry
	return {}


## What the "buildmenu" service says of itself, or {} without one.
func _build_state() -> Dictionary:
	var state: Variant = Dienst.ask(ctx, &"buildmenu", &"state", [], {})
	return state if state is Dictionary else {}


## The build menu's groups as tabs, and under them the kinds of the current
## group, each with the number key that takes it.
func _refresh_build_bar() -> void:
	var found: Variant = Dienst.ask(ctx, &"buildmenu", &"groups", [], [])
	var groups: Array = found if found is Array else []
	var state := _build_state()
	_build.visible = not groups.is_empty()
	_wheel_key.text = str(Dienst.ask(ctx, &"buildmenu", &"wheel_key", [], ""))
	while _tabs.size() < groups.size():
		var tab: PanelContainer = GROEPVAK.instantiate()
		_group_row.add_child(tab)
		_tabs.append(tab)
	while _tabs.size() > groups.size():
		_tabs.pop_back().queue_free()
	var kinds: Array = []
	for index in groups.size():
		var group: Dictionary = groups[index] if groups[index] is Dictionary else {}
		var current := str(group.get("id", "")) == str(state.get("group", ""))
		_tabs[index].theme_type_variation = &"VakGekozen" if current else &"Vak"
		(_tabs[index].get_node(^"Naam") as Label).text = str(group.get("label", ""))
		if current:
			kinds = group.get("kinds", [])
	while _slots.size() < kinds.size():
		var slot: Torenvak = TORENVAK.instantiate()
		slot.size_flags_vertical = Control.SIZE_SHRINK_END
		_build_bar.add_child(slot)
		_slots.append(slot)
	while _slots.size() > kinds.size():
		_slots.pop_back().queue_free()
	var coins := int(Dienst.ask(ctx, &"treasury", &"coins", [], 1 << 30))
	var chosen := str(state.get("selected", ""))
	for index in _slots.size():
		var info: Dictionary = kinds[index] if kinds[index] is Dictionary else {}
		var id := str(info.get("id", ""))
		_slots[index].show_kind(info, str(info.get("key", "")), coins, id != "" and id == chosen)


func _refresh_stroke() -> void:
	var label: Variant = Dienst.ask(ctx, &"stroke", &"current_label")
	if label == null:
		label = str(Dienst.ask(ctx, &"stroke", &"current_kind", [], "")).capitalize()
	_stroke_name.text = str(label)


# --- the context line --------------------------------------------------------

func _update_line() -> void:
	var text := _message
	var urgent := _message_urgent and _message != ""
	if text == "":
		text = _standing_hint()
	_line.text = text
	_line.theme_type_variation = &"ZweefGevaar" if urgent else &"Zweef"
	if urgent:
		_line.add_theme_font_size_override(&"font_size", 26)
	else:
		_line.remove_theme_font_size_override(&"font_size")


## What the line says when nothing happened: build help, or how to get going.
func _standing_hint() -> String:
	for service: StringName in [&"towers", &"structures"]:
		var chosen := str(Dienst.ask(ctx, service, &"selected", [], ""))
		if chosen == "":
			continue
		var label := chosen.capitalize()
		var kinds: Variant = Dienst.ask(ctx, service, &"kinds", [], [])
		if kinds is Array:
			for entry: Variant in kinds:
				if entry is Dictionary and str(entry.get("id", "")) == chosen:
					label = str(entry.get("label", label))
		if service == &"structures":
			return "%s bouwen  ·  LMB plaatsen, R draaien, muiswiel: anders passen, RMB terug" % label
		return "%s bouwen  ·  LMB plaatsen, RMB terug" % label
	if scherm != null and scherm.call(&"is_modal_open"):
		return ""
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not ctx.headless:
		return "Klik om verder te spelen"
	var hint := str(Dienst.ask(ctx, &"structures", &"hint", [], ""))
	if hint != "":
		return hint
	if Dienst.ask(ctx, &"kolvers", &"on_bog_local", [], false) == true:
		return _bog_hint()
	return ""


## What to do in the bog: build the first kind of piece (the deck) across,
## with the key that takes it now: its number, or else the build wheel's.
func _bog_hint() -> String:
	var kinds: Variant = Dienst.ask(ctx, &"structures", &"kinds", [], [])
	if not (kinds is Array) or (kinds as Array).is_empty():
		return "Je zakt weg in het veen"
	var first: Dictionary = kinds[0]
	var key := str(Dienst.ask(ctx, &"buildmenu", &"key_of", [str(first.get("id", ""))], ""))
	if key == "":
		key = str(Dienst.ask(ctx, &"buildmenu", &"wheel_key", [], ""))
	var how := " (%s)" % key if key != "" else ""
	return "Je zakt weg in het veen  ·  leg %ss%s om erover te lopen" % [str(first.get("label", "")).to_lower(), how]


# --- bus ---------------------------------------------------------------------

func _on_coins(data: Dictionary) -> void:
	var delta := int(data.get("delta", 0))
	if delta == 0:
		return
	var label := Label.new()
	label.theme_type_variation = &"Zweef"
	label.text = ("+%d" if delta > 0 else "−%d") % absi(delta)
	label.add_theme_color_override(&"font_color", Color(1, 0.88, 0.55) if delta > 0 else Color(1, 0.72, 0.62))
	label.add_theme_font_size_override(&"font_size", 24 if absi(delta) >= 20 else 20)
	_coin_rain.add_child(label)
	label.position = Vector2(randf_range(-10.0, 30.0), 0.0 if delta > 0 else -30.0)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y + (-26.0 if delta > 0 else 26.0), 1.1) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.6)
	tween.chain().tween_callback(label.queue_free)


func _on_phase(data: Dictionary) -> void:
	if str(data.get("phase", "")) == "eb":
		_eb_total = float(data.get("seconds", 0.0))
	_refresh()


func _on_cheese(_data: Dictionary) -> void:
	_refresh_purse()


func _on_denied(data: Dictionary) -> void:
	var reason := str(data.get("reason", ""))
	say(reason if reason != "" else "Dat kan hier niet.", true)
	if scherm != null:
		scherm.call(&"sound", "fout")
	var kind := str(data.get("kind", ""))
	for slot in _slots:
		if slot.kind == kind:
			slot.nudge()
	_crosshair.warn = true
	get_tree().create_timer(0.4).timeout.connect(func() -> void: _crosshair.warn = false)


func _on_mode(_data: Dictionary) -> void:
	_message = ""
	_message_left = 0.0
	_refresh()


func _on_reset(_data: Dictionary) -> void:
	_last_cheeses = -1
	_last_coins = -1
	_last_level = -1
	_eb_total = 0.0


func _bump(label: Label, colour: Color) -> void:
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2.ONE * 1.35
	var ink := Color(0.169, 0.129, 0.094)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(c: Color) -> void: label.add_theme_color_override(&"font_color", c), colour, ink, 0.5)
	tween.chain().tween_callback(label.remove_theme_color_override.bind(&"font_color"))
