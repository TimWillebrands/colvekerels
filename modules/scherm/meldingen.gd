extends Control
## Banners, the cheese alarm and small toasts. Banners queue and show one at a
## time on a red ribbon; the cheese alarm interrupts at once, briefly; toasts
## stack under the player's board and fade by themselves.

const Dienst = preload("res://modules/scherm/dienst.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

const STAR := "res://modules/scherm/beelden/ster.png"

## Seconds a banner stays fully visible.
@export var banner_seconds := 2.2
## Seconds the cheese alarm stays.
@export var alarm_seconds := 1.4
@export var toast_seconds := 3.5
## Banners older than this many in the queue are dropped, so they never lag.
@export var max_queued := 3

var ctx: RefCounted
var scherm: Node

var _queue: Array[Dictionary] = []
var _showing := false

@onready var _banner: Control = %Banier
@onready var _banner_picture: Plaatje = %BanierPlaatje
@onready var _banner_title: Label = %BanierTitel
@onready var _banner_sub: Label = %BanierOnder
@onready var _alarm: Control = %Alarm
@onready var _alarm_title: Label = %AlarmTitel
@onready var _alarm_sub: Label = %AlarmOnder
@onready var _glow: Control = %Rood
@onready var _toasts: VBoxContainer = %Berichten


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	_banner.modulate.a = 0.0
	_alarm.modulate.a = 0.0
	_glow.modulate.a = 0.0
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"waves.cleared", _on_cleared)
	ctx.bus.on(&"waves.cheese", _on_cheese)
	ctx.bus.on(&"progress.levelup", _on_levelup)
	ctx.bus.on(&"progress.unlocked", _on_unlocked)
	ctx.bus.on(&"class.changed", _on_class)
	ctx.bus.on(&"match.reset", _on_reset)


## A banner: a title on the ribbon, a line under it, optionally a picture.
func banner(title: String, sub := "", icon: Variant = null, names: Array = []) -> void:
	_queue.append({"title": title, "sub": sub, "icon": icon, "names": names})
	while _queue.size() > max_queued:
		_queue.pop_front()
	if not _showing:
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
	var wave := int(data.get("wave", 0))
	var count := int(data.get("of", 0))
	var title := "Golf %d van %d" % [wave, count] if count > 0 else "Golf %d" % wave
	var label := str(Dienst.ask(ctx, &"waves", &"wave_label", [], ""))
	banner(title, label + "  ·  De vloed komt!" if label != "" else "De vloed komt! Houd ze van de kaas.")


func _on_cleared(data: Dictionary) -> void:
	var wave := int(data.get("wave", 0))
	var count := int(data.get("of", 0))
	if count > 0 and wave >= count:
		return  # the end screen says it
	var sub := "Zonder kaasverlies! Het gilde krijgt er een punt bij." if bool(data.get("flawless", false)) \
			else "Het gilde krijgt een punt. Bouw bij in de eb."
	banner("Golf %d afgeslagen" % wave, sub)


func _on_cheese(data: Dictionary) -> void:
	var lost := int(data.get("lost", 0))
	if lost <= 0:
		return
	var left := int(data.get("left", 0))
	_alarm_title.text = "Kaas gestolen!" if lost == 1 else "%d kazen gestolen!" % lost
	_alarm_sub.text = "Nog %d van de %d over" % [left, int(data.get("max", left))]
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
		banner("Niveau %d" % level, "Een punt erbij. Besteed het in het boek (Tab).", STAR)
	else:
		toast("Kolver %d is nu niveau %d" % [peer, level])


func _on_unlocked(data: Dictionary) -> void:
	var tower := str(data.get("unlocks", ""))
	var node := str(data.get("node", ""))
	if tower != "":
		var label := tower.capitalize()
		var key := ""
		var icon: Variant = null
		# A tower (keys 1 2 3 in order) or a building piece (its own key).
		for service_name: StringName in [&"towers", &"structures"]:
			var kinds: Variant = Dienst.ask(ctx, service_name, &"kinds", [], [])
			if not (kinds is Array):
				continue
			for index in (kinds as Array).size():
				var entry: Variant = kinds[index]
				if entry is Dictionary and str(entry.get("id", "")) == tower:
					label = str(entry.get("label", label))
					icon = entry.get("icon")
					key = str(entry.get("key", index + 1))
		banner("%s vrijgespeeld" % label, "Druk op %s om er een te bouwen." % key if key != "" else "", icon, [tower])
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
	if kind == "":
		return
	var info: Dictionary = scherm.call(&"find_class", kind)
	var label := str(info.get("label", kind.capitalize()))
	if int(data.get("peer", 0)) == Dienst.local_id(ctx):
		toast("Je bent nu %s." % label.to_lower())
	else:
		toast("Kolver %d is %s geworden." % [int(data.get("peer", 0)), label.to_lower()])


func _on_reset(_data: Dictionary) -> void:
	_queue.clear()
