extends Control
## Banners, the alarm when lives are lost, small toasts, and what the campaign
## tells: its story on a sheet of parchment and the countdown to the next
## journey as a line. Banners queue and show one at a time on a red ribbon; the
## alarm interrupts at once, briefly; toasts stack under the player's board and
## fade by themselves.
##
## The story stays as long as its text takes to read and goes by itself; a wave
## that starts sends it away, and so does a countdown to the next journey. It
## also makes room for play: it lies over the sight, so it goes when the player
## winds up a stroke or opens the build wheel.
## While a screen covers the notes (the book at the start of a match) the time
## to read does not run. Banners wait for it.

const Dienst = preload("res://modules/scherm/dienst.gd")
const Toetsregel = preload("res://sfeer/papier/toetsregel.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

const STAR := "res://sfeer/papier/beelden/ster.png"

## Seconds a banner stays fully visible.
@export var banner_seconds := 2.2
## Seconds the alarm stays.
@export var alarm_seconds := 1.4
@export var toast_seconds := 3.5
## Banners older than this many in the queue are dropped, so they never lag.
@export var max_queued := 3
## A tower that runs empty is told of at most once in so many seconds.
@export_range(0.0, 120.0, 1.0) var hungry_rest_seconds := 14.0

@export_group("Story")
## How fast the story is taken to be read, in letters per second.
@export_range(5.0, 60.0, 1.0) var story_letters_per_second := 17.0
## It stays at least this long, in seconds.
@export_range(1.0, 60.0, 0.5) var story_seconds_least := 5.0
@export_range(0.0, 3.0, 0.05) var story_fade_seconds := 0.5
## The story goes at once when the player winds up a stroke or opens the build wheel.
@export var story_makes_room := true
## The countdown clicks during its last seconds, this many.
@export_range(0, 10) var countdown_clicks := 3
@export var countdown_text := "Naar %s over %d"
@export var countdown_hub_text := "%s over %d"

var ctx: RefCounted
var scherm: Node

var _queue: Array[Dictionary] = []
var _showing := false
var _reading := 0.0  # seconds left to read the story; 0: none is shown
var _clicked := 0    # the second of the countdown that clicked last
var _hungry_rest := 0.0

@onready var _banner: Control = %Banier
@onready var _banner_picture: Plaatje = %BanierPlaatje
@onready var _banner_title: Label = %BanierTitel
@onready var _banner_sub: Toetsregel = %BanierOnder
@onready var _alarm: Control = %Alarm
@onready var _alarm_title: Label = %AlarmTitel
@onready var _alarm_sub: Label = %AlarmOnder
@onready var _glow: Control = %Rood
@onready var _toasts: VBoxContainer = %Berichten
@onready var _story: Control = %Verhaal
@onready var _story_title: Label = %VerhaalTitel
@onready var _story_place: Label = %VerhaalPlaats
@onready var _story_text: Label = %VerhaalTekst
@onready var _countdown: Control = %Aftelling
@onready var _countdown_line: Label = %AftellingTekst
@onready var _countdown_help: Label = %AftellingUitleg


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	_banner.modulate.a = 0.0
	_alarm.modulate.a = 0.0
	_glow.modulate.a = 0.0
	_story.modulate.a = 0.0
	_countdown.visible = false
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"waves.cleared", _on_cleared)
	ctx.bus.on(&"waves.lost", _on_lost)
	ctx.bus.on(&"progress.levelup", _on_levelup)
	ctx.bus.on(&"progress.unlocked", _on_unlocked)
	ctx.bus.on(&"class.changed", _on_class)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.bus.on(&"campaign.story", _on_story)
	ctx.bus.on(&"campaign.denied", _on_denied)
	ctx.bus.on(&"nest.broken", _on_nest)
	ctx.bus.on(&"tower.hungry", _on_hungry)
	ctx.bus.on(&"tower.fed", _on_fed)


## A banner: a title on the ribbon, a line under it, optionally a picture.
func banner(title: String, sub := "", icon: Variant = null, names: Array = []) -> void:
	_queue.append({"title": title, "sub": sub, "icon": icon, "names": names})
	while _queue.size() > max_queued:
		_queue.pop_front()
	if not _showing and _reading <= 0.0:
		_next_banner()


func toast(text: String) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"Paneel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	var label := Label.new()
	label.theme_type_variation = &"Klein"
	label.text = text
	panel.add_child(label)
	_toasts.add_child(panel)
	panel.modulate.a = 0.0
	var tween := panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.2)
	tween.tween_interval(toast_seconds)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)
	while _toasts.get_child_count() > 4:
		_toasts.get_child(0).free()


func _next_banner() -> void:
	if _queue.is_empty():
		_showing = false
		return
	_showing = true
	var next: Dictionary = _queue.pop_front()
	_banner_title.text = str(next["title"])
	_banner_sub.text = str(next["sub"])
	_banner_sub.visible = _banner_sub.text != ""
	var texture := Plaatje.find(next["icon"], next["names"])
	_banner_picture.visible = texture != null
	if texture != null:
		_banner_picture.show_for(texture, [], "", Color.WHITE)
	_banner.pivot_offset = Vector2(_banner.size.x * 0.5, 0.0)
	_banner.scale = Vector2(0.85, 0.85)
	var tween := _banner.create_tween()
	tween.set_parallel()
	tween.tween_property(_banner, "modulate:a", 1.0, 0.18)
	tween.tween_property(_banner, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(banner_seconds)
	tween.chain().tween_property(_banner, "modulate:a", 0.0, 0.35)
	tween.chain().tween_callback(_next_banner)


# --- the campaign --------------------------------------------------------------

func _on_story(data: Dictionary) -> void:
	var kind := str(data.get("kind", ""))
	if kind in ["won", "lost"]:
		return  # the end screen tells that
	# In the hub the chronicle, or the map table, already carries the prologue.
	if kind == "prologue" and not (Dienst.ask(ctx, &"arena", &"markers", [&"kroniek"], []).is_empty() \
			and Dienst.ask(ctx, &"arena", &"markers", [&"kaarttafel"], []).is_empty()):
		return
	var text := str(data.get("text", ""))
	_story_title.text = str(data.get("title", ""))
	_story_place.text = str(data.get("place", ""))
	_story_place.visible = _story_place.text != ""
	_story_text.text = text
	_reading = maxf(text.length() / story_letters_per_second, story_seconds_least)
	_story.create_tween().tween_property(_story, "modulate:a", 1.0, story_fade_seconds)
	scherm.call(&"sound", "open")


func _end_story() -> void:
	if _reading <= 0.0 and _story.modulate.a <= 0.0:
		return
	_reading = 0.0
	_story.create_tween().tween_property(_story, "modulate:a", 0.0, story_fade_seconds)
	if not _showing:
		_next_banner()


func _on_denied(data: Dictionary) -> void:
	toast(str(data.get("line", "")))
	scherm.call(&"sound", "fout")


func _process(delta: float) -> void:
	if ctx == null:
		return
	if _reading > 0.0 and is_visible_in_tree():
		_reading -= delta
		if _reading <= 0.0 or (story_makes_room and _at_play()):
			_end_story()
	_hungry_rest = maxf(_hungry_rest - delta, 0.0)
	_show_countdown()


## The player is striking or choosing what to build: the middle of the screen is theirs.
func _at_play() -> bool:
	return float(Dienst.ask(ctx, &"stroke", &"charge", [], 0.0)) > 0.0 \
			or bool(Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false))


## The service is read every frame: it holds the seconds.
func _show_countdown() -> void:
	var going: Dictionary = Dienst.ask(ctx, &"campaign", &"countdown", [], {})
	if not going.is_empty() and not _countdown.visible:
		_end_story()
	_countdown.visible = not going.is_empty()
	_countdown.modulate.a = 1.0 - _story.modulate.a  # they share a place on the screen
	if going.is_empty():
		_clicked = 0
		return
	var left := ceili(float(going.get("seconds", 0.0)))
	var title := str(going.get("title", ""))
	_countdown_line.text = (countdown_hub_text if str(going.get("to", "")) == "" else countdown_text) % [title, left]
	_countdown_help.visible = str(going.get("why", "")) == "gate"
	if left != _clicked and left > 0 and left <= countdown_clicks:
		scherm.call(&"sound", "klik")
	_clicked = left


# --- bus ---------------------------------------------------------------------

func _on_phase(data: Dictionary) -> void:
	var phase := str(data.get("phase", ""))
	if phase == "gewonnen" or phase == "verloren":
		# The end screen speaks now; let the ribbon and the alarm go.
		_queue.clear()
		for shown: Control in [_banner, _alarm]:
			shown.create_tween().tween_property(shown, "modulate:a", 0.0, 0.2)
		return
	if phase != "vloed":
		return
	_end_story()
	if _is_attack():
		return  # a nest that falls says it; see _on_nest
	var wave := int(data.get("wave", 0))
	var count := int(data.get("of", 0))
	var title := "Golf %d van %d" % [wave, count] if count > 0 else "Golf %d" % wave
	var label := str(Dienst.ask(ctx, &"waves", &"wave_label", [], ""))
	banner(title, label)


func _is_attack() -> bool:
	return str(Dienst.ask(ctx, &"waves", &"kind", [], "")) == "bestorming"


func _on_nest(data: Dictionary) -> void:
	if bool(data.get("heart", false)):
		return  # the end screen says it
	var left := int(data.get("left", 0))
	var sub := "Nog %s" % Dienst.count(left - 1, "nest", "nesten") if left > 1 else "Het hart ligt open"
	banner("%s geslecht" % str(data.get("label", "Nest")), "%s  ·  Gildepunt verdiend" % sub)


func _on_hungry(data: Dictionary) -> void:
	if _hungry_rest > 0.0 or not Dienst.has(ctx, &"supply"):
		return
	_hungry_rest = hungry_rest_seconds
	var info: Dictionary = Dienst.ask(ctx, &"towers", &"info", [int(data.get("id", -1))], {})
	var stof := str(data.get("stof", ""))
	for entry: Dictionary in Dienst.ask(ctx, &"supply", &"stoffen", [], []):
		if str(entry.get("id", "")) == stof:
			stof = str(entry.get("label", stof))
	toast("%s zonder %s" % [str(info.get("label", "Toren")), stof.to_lower()])


## Somebody else's masterly shot.
func _on_fed(data: Dictionary) -> void:
	var peer := int(data.get("by", 0))
	if str(data.get("call", "")) == "kanjer" and peer > 0 and peer != Dienst.local_id(ctx):
		toast("Kolver %d  ·  Kanjer van %d m" % [peer, roundi(float(data.get("metres", 0.0)))])


func _on_cleared(data: Dictionary) -> void:
	if _is_attack():
		return
	var wave := int(data.get("wave", 0))
	var count := int(data.get("of", 0))
	if count > 0 and wave >= count:
		return  # the end screen says it
	var sub := "Niets verloren  ·  Gildepunt verdiend" if bool(data.get("flawless", false)) \
			else "Gildepunt verdiend"
	banner("Golf %d afgeslagen" % wave, sub)


func _on_lost(data: Dictionary) -> void:
	var lost := int(data.get("lost", 0))
	if lost <= 0:
		return
	var left := int(data.get("left", 0))
	var words: Dictionary = Dienst.ask(ctx, &"waves", &"lives_words", [], {})
	_alarm_title.text = "%s verloren!" % Dienst.count(lost, str(words.get("one", "leven")), str(words.get("many", "levens")))
	_alarm_sub.text = "%d van %d over" % [left, int(data.get("max", left))]
	_alarm.pivot_offset = _alarm.size * 0.5
	_alarm.scale = Vector2.ONE * 1.25
	var tween := _alarm.create_tween()
	tween.set_parallel()
	tween.tween_property(_alarm, "modulate:a", 1.0, 0.08)
	tween.tween_property(_alarm, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(alarm_seconds)
	tween.chain().tween_property(_alarm, "modulate:a", 0.0, 0.3)
	var glow := _glow.create_tween()
	glow.tween_property(_glow, "modulate:a", 1.0, 0.08)
	glow.tween_property(_glow, "modulate:a", 0.0, 0.7)


func _on_levelup(data: Dictionary) -> void:
	var peer := int(data.get("peer", 0))
	var level := int(data.get("level", 0))
	if peer == Dienst.local_id(ctx):
		var where := "Gildetafel" if scherm != null and scherm.call(&"has_table") else "Gildeboek {scherm_boek}"
		banner("Niveau %d" % level, "+1 punt  ·  %s" % where, STAR)
	else:
		toast("Kolver %d is nu niveau %d" % [peer, level])


func _on_unlocked(data: Dictionary) -> void:
	var tower := str(data.get("unlocks", ""))
	var node := str(data.get("node", ""))
	if tower != "":
		var label := tower.capitalize()
		var icon: Variant = null
		# A tower or a building piece.
		for service_name: StringName in [&"towers", &"structures"]:
			var kinds: Variant = Dienst.ask(ctx, service_name, &"kinds", [], [])
			if not (kinds is Array):
				continue
			for entry: Variant in kinds:
				if entry is Dictionary and str(entry.get("id", "")) == tower:
					label = str(entry.get("label", label))
					icon = entry.get("icon")
		var key := str(Dienst.ask(ctx, &"buildmenu", &"wheel_key", [], ""))
		banner("%s vrijgespeeld" % label, "Bouwwiel {bouwmenu_wiel}" if key != "" else "", icon, [tower])
	else:
		var label := node.capitalize()
		var nodes: Variant = Dienst.ask(ctx, &"progress", &"team_nodes", [], [])
		if nodes is Array:
			for entry: Variant in nodes:
				if entry is Dictionary and str(entry.get("id", "")) == node:
					label = str(entry.get("label", label))
		toast("Het gilde leerde: %s" % label)


func _on_class(data: Dictionary) -> void:
	var kind := str(data.get("kind", ""))
	var peer := int(data.get("peer", 0))
	if kind == "" or peer == Dienst.local_id(ctx):
		return  # the player board already shows the local class
	var info: Dictionary = scherm.call(&"find_class", kind)
	toast("Kolver %d  ·  %s" % [peer, info.get("label", kind.capitalize())])


func _on_reset(_data: Dictionary) -> void:
	_hungry_rest = 0.0
	_queue.clear()
