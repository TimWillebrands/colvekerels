extends Control
## The end of the match: won or lost, a few numbers gathered from bus events
## during the match, and a button to play again. The numbers count from when
## this peer joined.
##
## In a chapter of a campaign (service "campaign") it tells how the chapter
## ended, and while everyone is on the way back to the hub the time until then
## stands where the button was.

const Pad = preload("res://core/pad.gd")
const Dienst = preload("res://modules/scherm/dienst.gd")

@export var back_text := "%s over %d"

var ctx: RefCounted
var scherm: Node

var _felled := 0
var _felled_by_me := 0
var _towers := 0
var _earned := 0
var _cleared := 0

@onready var _sheet: Control = %Vel
@onready var _title: Label = %Titel
@onready var _sub: Label = %Onder
@onready var _numbers: GridContainer = %Getallen
@onready var _again: Button = %Opnieuw
@onready var _back: Label = %Terug


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	_again.pressed.connect(_on_again)
	# The theme gives a button no look of its own for the focus.
	_again.add_theme_stylebox_override(&"focus", _again.get_theme_stylebox(&"hover"))
	ctx.bus.on(&"mob.died", _on_died)
	ctx.bus.on(&"tower.built", func(_data: Dictionary) -> void: _towers += 1)
	ctx.bus.on(&"treasury.changed", _on_coins)
	ctx.bus.on(&"waves.cleared", func(_data: Dictionary) -> void: _cleared += 1)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.bus.on(&"campaign.story", _tell)
	# Whoever travelled with a screen open gets the pointer back on arrival.
	if ctx.session.erase("scherm_open") and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A match that is left with a screen open (this one, or the book) frees the
## pointer. The next match of the session has to know, to take it again.
func _exit_tree() -> void:
	if ctx != null and scherm.call(&"is_modal_open"):
		ctx.session["scherm_open"] = true


func open_screen() -> void:
	var won := str(Dienst.ask(ctx, &"waves", &"phase", [], &"")) == "gewonnen"
	var cheeses := int(Dienst.ask(ctx, &"waves", &"cheeses", [], 0))
	var most := int(Dienst.ask(ctx, &"waves", &"cheeses_max", [], 0))
	var count := int(Dienst.ask(ctx, &"waves", &"wave_count", [], 0))
	_title.text = "De kaas is gered!" if won else "De markt is leeg!"
	_sub.visible = false
	_tell(Dienst.ask(ctx, &"campaign", &"story", [], {}))
	var rows: Array = [
		["Golven afgeslagen", "%d van %d" % [_cleared, count] if count > 0 else str(_cleared)],
		["Geesten geveld", str(_felled)],
		["waarvan door jou", str(_felled_by_me)],
		["Kazen over", "%d van %d" % [cheeses, most]],
		["Torens gebouwd", str(_towers)],
		["Duiten verdiend", str(_earned)],
	]
	for child in _numbers.get_children():
		child.free()
	for row: Array in rows:
		var name_label := Label.new()
		name_label.text = row[0]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value_label := Label.new()
		value_label.text = row[1]
		value_label.theme_type_variation = &"Kop"
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_numbers.add_child(name_label)
		_numbers.add_child(value_label)
	_again.disabled = not Dienst.has(ctx, &"waves", &"request_restart")
	_again.text = "Nog een keer"
	_show_way_back()
	visible = true
	modulate.a = 0.0
	_sheet.pivot_offset = _sheet.size * 0.5
	_sheet.scale = Vector2.ONE * 0.9
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, 0.4).set_delay(0.6)
	tween.tween_property(_sheet, "scale", Vector2.ONE, 0.5).set_delay(0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_screen() -> void:
	visible = false


## Only campaign chapters have a closing line.
func _tell(told: Dictionary) -> void:
	if str(told.get("kind", "")) in ["won", "lost"]:
		_sub.text = str(told.get("text", ""))
		_sub.visible = _sub.text != ""


func _process(_delta: float) -> void:
	if not visible:
		return
	_show_way_back()
	# Only once the sheet is in full sight, so a jump does not press it.
	if Pad.active and modulate.a >= 1.0 and _again.visible and not _again.disabled and not _again.has_focus():
		_again.grab_focus()


func _show_way_back() -> void:
	var going: Dictionary = Dienst.ask(ctx, &"campaign", &"countdown", [], {})
	_again.visible = going.is_empty()
	_back.visible = not going.is_empty()
	if not going.is_empty():
		_back.text = back_text % [str(going.get("title", "")), ceili(float(going.get("seconds", 0.0)))]


func _on_again() -> void:
	Dienst.ask(ctx, &"waves", &"request_restart")
	scherm.call(&"sound", "klik")
	_again.disabled = true
	_again.text = "Opnieuw starten…"


func _on_died(data: Dictionary) -> void:
	_felled += 1
	if int(data.get("by", 0)) == Dienst.local_id(ctx):
		_felled_by_me += 1


func _on_coins(data: Dictionary) -> void:
	_earned += maxi(0, int(data.get("delta", 0)))


func _on_reset(_data: Dictionary) -> void:
	_felled = 0
	_felled_by_me = 0
	_towers = 0
	_earned = 0
	_cleared = 0
