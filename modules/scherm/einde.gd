extends Control
## The end of the match: won or lost, a few numbers gathered from bus events
## during the match, and a button to play again. The numbers count from when
## this peer joined.

const Dienst = preload("res://modules/scherm/dienst.gd")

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


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	_again.pressed.connect(_on_again)
	ctx.bus.on(&"mob.died", _on_died)
	ctx.bus.on(&"tower.built", func(_data: Dictionary) -> void: _towers += 1)
	ctx.bus.on(&"treasury.changed", _on_coins)
	ctx.bus.on(&"waves.cleared", func(_data: Dictionary) -> void: _cleared += 1)
	ctx.bus.on(&"match.reset", _on_reset)


func open_screen() -> void:
	var won := str(Dienst.ask(ctx, &"waves", &"phase", [], &"")) == "gewonnen"
	var cheeses := int(Dienst.ask(ctx, &"waves", &"cheeses", [], 0))
	var most := int(Dienst.ask(ctx, &"waves", &"cheeses_max", [], 0))
	var count := int(Dienst.ask(ctx, &"waves", &"wave_count", [], 0))
	_title.text = "De kaas is gered!" if won else "De markt is leeg!"
	if won:
		_sub.text = "Geen kaas verloren. Men spreekt er nog jaren over." if cheeses >= most \
				else "De geesten druipen af. Wat over is, wordt vanavond gegeten."
	else:
		_sub.text = "De geesten zijn er met alle kaas vandoor. Morgen is er weer markt."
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
	visible = true
	modulate.a = 0.0
	_sheet.pivot_offset = _sheet.size * 0.5
	_sheet.scale = Vector2.ONE * 0.9
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, 0.4).set_delay(0.6)
	tween.tween_property(_sheet, "scale", Vector2.ONE, 0.5).set_delay(0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_screen() -> void:
	visible = false


func _on_again() -> void:
	Dienst.ask(ctx, &"waves", &"request_restart")
	scherm.call(&"sound", "klik")
	_again.disabled = true
	_again.text = "De markt gaat weer open..."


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
