extends Control
## The play HUD: lives and purse, the wave (or the nests, in an attack), the
## player's class and level, the crosshair with the wind-up, the blasts and the
## vaulting pole under it, what is in hand (hand.gd), signs over things in the
## world (tekens.gd) and one line for hints.
## It reads services every few frames, so it is right for late joiners and
## after a restart without replaying events; bus events only add the bumps.
##
## The player board shows unspent points and where to spend them.
## While the player's mind is out of their body (kolvers.mind_board) a panel about that
## stands where the hand panel stands, and the club, the blasts and the hints are gone.
## While the build wheel is open the hand panel, the hint line, the crosshair
## and the wave board make room for it.

const Dienst = preload("res://modules/scherm/dienst.gd")
const Toetsregel = preload("res://sfeer/papier/toetsregel.gd")
const Toets = preload("res://sfeer/papier/toets.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")
const Vizier = preload("res://modules/scherm/vizier.gd")
const Knallen = preload("res://modules/scherm/knallen.gd")
const Hand = preload("res://modules/scherm/hand.gd")
const Tekens = preload("res://modules/scherm/tekens.gd")
const Agendablad = preload("res://modules/scherm/agendablad.gd")
const Geestblad = preload("res://modules/scherm/geestblad.gd")

## Seconds between reading the services.
@export var refresh_seconds := 0.1
## How long a refusal or hint stays on the context line.
@export var message_seconds := 2.6
@export var loss_colour := Color(0.62, 0.15, 0.12)
@export var gain_colour := Color(0.24, 0.42, 0.18)
@export_group("Calls")
## What is called out over the crosshair when a ball of the player feeds a
## tower, by the call of the towers' "tower.fed". %d is the metres it flew.
@export var calls: Dictionary[String, String] = {
	"raak": "Raak", "verre": "Verre raak  ·  %d m", "kanjer": "Kanjer!  %d m",
}
@export var call_seconds := 1.3
@export var dazed_text := "Versuft"
## What the line says when the pole is asked for too soon; %s is the seconds.
@export var pole_text := "Polsstok  ·  nog %s s"
@export_group("")

var ctx: RefCounted
var scherm: Node

var _elapsed := 0.0
var _eb_total := 0.0
var _last_lives := -1
var _last_coins := -1
var _last_level := -1
var _message := ""
var _message_urgent := false
var _message_left := 0.0
var _pulse := 0.0

@onready var _lives_box: TextureRect = %LevensIcoon
@onready var _lives: Label = %Levens
@onready var _lives_most: Label = %LevensMax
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
@onready var _points_cap: Toets = %PuntenKap
@onready var _points_text: Label = %PuntenTekst
@onready var _crosshair: Vizier = %Vizier
@onready var _windup: ProgressBar = %Opwind
@onready var _blasts: Knallen = %Knallen
@onready var _aim: Control = %Midden
@onready var _line: Toetsregel = %Regel
@onready var _hand: Hand = %Hand
@onready var _mind: Geestblad = %Geestblad
@onready var _tekens: Tekens = %Tekens
@onready var _agenda: Agendablad = %Agendablad
@onready var _calls: Control = %Roep


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	_hand.ctx = context
	_tekens.ctx = context
	_agenda.setup(context, owner_module)
	ctx.bus.on(&"treasury.changed", _on_coins)
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"waves.lost", _on_lost)
	ctx.bus.on(&"tower.denied", _on_denied)
	ctx.bus.on(&"towers.mode", _on_mode)
	ctx.bus.on(&"structure.denied", _on_denied)
	ctx.bus.on(&"structures.mode", _on_mode)
	ctx.bus.on(&"tower.fed", _on_fed)
	ctx.bus.on(&"arts.denied", _on_no_pole)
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
	var wheel_open := bool(Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false))
	var board: Dictionary = Dienst.ask(ctx, &"kolvers", &"mind_board", [], {})
	var away := not board.is_empty()
	_mind.show_board(board)
	_aim.visible = not wheel_open
	_line.visible = not wheel_open and not away
	_hand.modulate.a = 0.0 if wheel_open or away else 1.0
	_wave_board.modulate.a = 0.0 if wheel_open else 1.0
	var charge := float(Dienst.ask(ctx, &"stroke", &"charge", [], 0.0))
	_windup.value = charge
	_windup.modulate.a = 1.0 if charge > 0.01 else 0.0
	_hand.frame()
	_crosshair.spread = 0.0 if _hand.building != "" else charge
	_crosshair.rest = _hand.rest
	_windup.get_parent().visible = _hand.building == "" and not away and Dienst.has(ctx, &"stroke")
	if away:
		_crosshair.spread = 0.0
		_crosshair.rest = 0.0
	# A click on a resting club: the panel and the ring say why nothing came.
	if _hand.rest > 0.0 and not away and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and InputMap.has_action(&"slag_strike") and Input.is_action_just_pressed(&"slag_strike"):
		_hand.nudge()
	if Dienst.has(ctx, &"blast", &"charges"):
		_blasts.visible = true
		_blasts.maximum = int(Dienst.ask(ctx, &"blast", &"max_charges_of_local", [], 3))
		_blasts.charges = float(Dienst.ask(ctx, &"blast", &"charges", [], 0.0))
	else:
		_blasts.visible = false
	var arts: Dictionary = Dienst.ask(ctx, &"arts", &"state", [], {})
	var pole_total := float(arts.get("pole_total", 0.0))
	_blasts.pole = -1.0 if arts.is_empty() else (1.0 if pole_total <= 0.0 \
			else 1.0 - clampf(float(arts.get("pole_left", 0.0)) / pole_total, 0.0, 1.0))
	if _blasts.pole >= 0.0 and not _blasts.visible:
		_blasts.visible = true
		_blasts.maximum = 0
	if str(Dienst.ask(ctx, &"waves", &"phase", [], &"")) == "eb":
		var left := float(Dienst.ask(ctx, &"waves", &"seconds_left", [], 0.0))
		_eb_total = maxf(_eb_total, left)
		_clock.value = left / maxf(_eb_total, 0.01)


# --- a few times a second: everything else -----------------------------------

func _refresh() -> void:
	_refresh_purse()
	_refresh_wave()
	_refresh_player()
	_hand.refresh()
	_update_line()


func _refresh_purse() -> void:
	var has_waves := Dienst.has(ctx, &"waves", &"lives")
	var has_purse := Dienst.has(ctx, &"treasury", &"coins")
	_lives_box.visible = has_waves
	_lives.visible = has_waves
	_lives_most.visible = has_waves
	_coin_icon.visible = has_purse
	_coins.visible = has_purse
	_lives.get_parent().get_parent().visible = has_waves or has_purse
	if has_waves:
		_show_lives_icon()
		var lives := int(Dienst.ask(ctx, &"waves", &"lives", [], 0))
		var most := int(Dienst.ask(ctx, &"waves", &"lives_max", [], lives))
		if _last_lives >= 0 and lives < _last_lives:
			_bump(_lives, loss_colour)
		_last_lives = lives
		_lives.text = str(lives)
		_lives_most.text = "/ %d" % most
		if lives <= maxi(1, floori(most / 4.0)):
			_lives.add_theme_color_override(&"font_color", loss_colour)
		else:
			_lives.remove_theme_color_override(&"font_color")
	if has_purse:
		var coins := int(Dienst.ask(ctx, &"treasury", &"coins", [], 0))
		if _last_coins >= 0 and coins != _last_coins:
			_bump(_coins, gain_colour if coins > _last_coins else loss_colour)
		_last_coins = coins
		_coins.text = str(coins)


## What is kept in this level has its own picture.
func _show_lives_icon() -> void:
	var words: Dictionary = Dienst.ask(ctx, &"waves", &"lives_words", [], {})
	var path := str(words.get("icon", ""))
	if path != "" and path != _lives_box.texture.resource_path and ResourceLoader.exists(path):
		_lives_box.texture = load(path)
	_lives_box.tooltip_text = str(words.get("many", ""))


func _refresh_wave() -> void:
	if not Dienst.has(ctx, &"waves", &"phase"):
		_wave_board.visible = false
		return
	var phase := str(Dienst.ask(ctx, &"waves", &"phase", [], &""))
	var wave := int(Dienst.ask(ctx, &"waves", &"wave", [], 1))
	var count := int(Dienst.ask(ctx, &"waves", &"wave_count", [], 0))
	_wave_board.visible = phase != "gewonnen" and phase != "verloren"
	_clock.visible = phase == "eb"
	_ask.visible = phase == "wacht" or phase == "eb"
	_coming.visible = phase == "wacht" or phase == "eb"
	var attack := str(Dienst.ask(ctx, &"waves", &"kind", [], "")) == "bestorming"
	if attack:
		_wave.text = _nests_text()
	else:
		_wave.text = "Golf %d van %d" % [wave, count] if count > 0 else "Golf %d" % wave
	var left := ceili(float(Dienst.ask(ctx, &"waves", &"seconds_left", [], 0.0)))
	match phase:
		"wacht":
			_phase.text = ""
			_ask_text.text = "Begin de aanval" if attack else "Start golf"
		"eb":
			_phase.text = ("Nieuwe uitval over %d s" if attack else "Vloed over %d s") % left
			_ask_text.text = "Nu doorgaan voor premie" if attack else "Nu starten voor premie"
		"vloed":
			var alive: Variant = Dienst.ask(ctx, &"mobs", &"alive_count")
			var name_of := "Uitval" if attack else "Vloed"
			if alive == null:
				_phase.text = name_of + "!"
			else:
				_phase.text = "%s  ·  %s" % [name_of, Dienst.count(int(alive), "geest", "geesten")]
		_:
			_phase.text = ""
	_phase.visible = _phase.text != ""
	if _coming.visible:
		_coming.text = _preview_text()
		_coming.visible = _coming.text != ""


## An attack: what still stands. The heart opens when it is alone.
func _nests_text() -> String:
	var standing := 0
	var heart := ""
	for nest: Dictionary in Dienst.ask(ctx, &"waves", &"targets", [], []):
		if bool(nest.get("down", false)):
			continue
		if bool(nest.get("heart", false)):
			heart = str(nest.get("label", ""))
		else:
			standing += 1
	if standing > 0:
		return "Nog %s" % Dienst.count(standing, "nest", "nesten")
	return heart if heart != "" else "Alles is geslecht"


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
	return ", ".join(parts)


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
	# Away from the guild table no key opens the book: name the table instead.
	var walk := _has_table() and not bool(scherm.call(&"at_table"))
	var waiting := _points_waiting()
	_points_cap.visible = not walk
	if has_classes and kind == "":
		_points.visible = true
		_points_cap.action = &"scherm_ambacht"
		_points_text.text = "Kies een ambacht aan de gildetafel" if walk else "Ambacht kiezen"
	else:
		_points.visible = waiting != ""
		_points_cap.action = &"scherm_boek"
		_points_text.text = "%s  ·  gildetafel" % waiting if walk else waiting


## The points nobody has spent yet, the player's and the guild's: "2 punten en
## 1 gildepunt", or "" when there are none.
func _points_waiting() -> String:
	var parts: Array[String] = []
	var own := int(Dienst.ask(ctx, &"progress", &"points", [Dienst.local_id(ctx)], 0))
	var team := int(Dienst.ask(ctx, &"progress", &"team_points", [], 0))
	if own > 0:
		parts.append(Dienst.count(own, "punt", "punten"))
	if team > 0:
		parts.append(Dienst.count(team, "gildepunt", "gildepunten"))
	return " en ".join(parts)


func _has_table() -> bool:
	return scherm != null and bool(scherm.call(&"has_table"))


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


# --- the context line --------------------------------------------------------

func _update_line() -> void:
	var text := _message
	var urgent := _message_urgent and _message != ""
	if text == "":
		text = _standing_hint()
	_line.text = text
	_line.words = &"ZweefGevaar" if urgent else &"Zweef"
	_line.words_size = 26 if urgent else 0


## What the line says when nothing happened: how to get going, or what the
## place the player stands in asks for.
func _standing_hint() -> String:
	if scherm != null and scherm.call(&"is_modal_open"):
		return ""
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not ctx.headless:
		return "{klik}  ·  Verder spelen"
	if float(Dienst.ask(ctx, &"kolvers", &"dazed_left", [Dienst.local_id(ctx)], 0.0)) > 0.0:
		return dazed_text
	var hint := str(Dienst.ask(ctx, &"structures", &"hint", [], ""))
	if hint == "":
		hint = str(Dienst.ask(ctx, &"towers", &"hint", [], ""))
	if hint != "":
		return hint
	if Dienst.ask(ctx, &"kolvers", &"on_bog_local", [], false) == true:
		return _bog_hint()
	if _hand.building == "" and _has_table() and bool(scherm.call(&"at_table")):
		return "{scherm_boek}  ·  Gildeboek"
	if _hand.building == "" and scherm != null and bool(scherm.call(&"at_map_table")):
		return "{scherm_kaart}  ·  Kaart"
	return ""


## What to do in the bog: build the first kind of piece (the deck) across,
## from the build wheel, unless it is in hand already.
func _bog_hint() -> String:
	var kinds: Variant = Dienst.ask(ctx, &"structures", &"kinds", [], [])
	if not (kinds is Array) or (kinds as Array).is_empty():
		return "Je zakt weg in het veen"
	var first: Dictionary = kinds[0]
	var in_hand := _hand.building == str(first.get("id", ""))
	var key := "" if in_hand else str(Dienst.ask(ctx, &"buildmenu", &"wheel_key", [], ""))
	var how := " {bouwmenu_wiel}" if key != "" else ""
	return "Je zakt weg  ·  Leg %ss%s" % [str(first.get("label", "")).to_lower(), how]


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


func _on_lost(_data: Dictionary) -> void:
	_refresh_purse()


func _on_denied(data: Dictionary) -> void:
	var reason := str(data.get("reason", ""))
	say(reason if reason != "" else "Dat kan hier niet.", true)
	if scherm != null:
		scherm.call(&"sound", "fout")
	if _hand.building != "" and _hand.building == str(data.get("kind", "")):
		_hand.nudge()
	_crosshair.warn = true
	get_tree().create_timer(0.4).timeout.connect(func() -> void: _crosshair.warn = false)


## The pole is still on its way back.
func _on_no_pole(data: Dictionary) -> void:
	var left := float(data.get("left", 0.0))
	if left > 0.05:
		say(pole_text % String.num(ceilf(left * 10.0) / 10.0, 1).pad_decimals(1).replace(".", ","), true)


## A ball this player struck went into a tower: called out, louder from afar.
func _on_fed(data: Dictionary) -> void:
	var called := str(data.get("call", ""))
	if int(data.get("by", 0)) != Dienst.local_id(ctx) or not calls.has(called) or float(data.get("metres", 0.0)) <= 0.0:
		return
	var words: String = calls[called]
	var label := Label.new()
	label.theme_type_variation = &"Zweef" if called == "raak" else &"ZweefGroot"
	label.text = words % roundi(float(data["metres"])) if words.contains("%d") else words
	label.add_theme_font_size_override(&"font_size", {"kanjer": 46, "verre": 32}.get(called, 22))
	label.add_theme_color_override(&"font_color", Color(1, 0.88, 0.55))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for old in _calls.get_children():
		old.position.y -= 34.0
	_calls.add_child(label)
	label.reset_size()
	label.position = -label.size * 0.5
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2.ONE * 1.4
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(call_seconds)
	tween.tween_property(label, "modulate:a", 0.0, 0.35)
	tween.tween_callback(label.queue_free)
	if called != "raak" and scherm != null:
		scherm.call(&"sound", called)


func _on_mode(_data: Dictionary) -> void:
	_message = ""
	_message_left = 0.0
	_refresh()


func _on_reset(_data: Dictionary) -> void:
	_last_lives = -1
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
