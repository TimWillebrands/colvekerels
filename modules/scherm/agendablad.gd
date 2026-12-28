extends Control
## The sheet with the point of the agenda (service "agenda"): its title, the
## line from the minutes, what to do with which keys, and how far the team is.
## A point that is done is struck through with the notulist's closing words;
## then the next one is laid on top. Without an agenda it is not there.
##
## speelbeeld.gd owns it and calls setup().

const Dienst = preload("res://modules/scherm/dienst.gd")
const Toetsregel = preload("res://sfeer/papier/toetsregel.gd")
const Pad = preload("res://core/pad.gd")
const Toets = preload("res://sfeer/papier/toets.gd")

## Seconds the closing words stay.
@export_range(0.5, 8.0, 0.1) var closing_seconds := 2.6
@export var heading := "Agenda  ·  punt %d van %d"
@export var closed_ink := Color(0.62, 0.15, 0.12)

var ctx: RefCounted
var scherm: Node

var _closing_left := 0.0

@onready var _sheet: PanelContainer = %Vel
@onready var _heading: Label = %Hoofd
@onready var _title: Label = %Titel
@onready var _story: Label = %Verhaal
@onready var _keys: HBoxContainer = %Toetsen
@onready var _key: PanelContainer = %Toets
@onready var _how: Toetsregel = %Doen
@onready var _have: Label = %Stand
@onready var _skip: Control = %Overslaan
@onready var _strike: Control = %Streep


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	ctx.bus.on(&"agenda.changed", func(_data: Dictionary) -> void: _refresh())
	ctx.bus.on(&"agenda.point", _on_point)
	_refresh()


func _ready() -> void:
	_key.visible = false
	_strike.visible = false
	_strike.draw.connect(func() -> void:
		var middle := _strike.size.y * 0.54
		_strike.draw_line(Vector2(0, middle + 3), Vector2(_strike.size.x, middle - 3), closed_ink, 4.0, true))
	visible = false


func _process(delta: float) -> void:
	# Skipping a point has no button on a controller.
	_skip.visible = not Pad.active
	if _closing_left > 0.0:
		_closing_left -= delta
		if _closing_left <= 0.0:
			_refresh()


func _on_point(data: Dictionary) -> void:
	if bool(data.get("passed", false)):
		return
	_closing_left = closing_seconds
	visible = true
	_heading.text = heading % [int(data["number"]), int(data["of"])]
	_title.text = str(data["title"])
	_story.text = str(data["closing"])
	_story.add_theme_color_override(&"font_color", closed_ink)
	_strike.visible = true
	for part: Control in [_keys, _how, _have]:
		part.visible = false
	_settle()
	if scherm != null and scherm.has_method("sound"):
		scherm.call(&"sound", "agenda")


func _refresh() -> void:
	if _closing_left > 0.0:
		return
	var point: Dictionary = Dienst.ask(ctx, &"agenda", &"now", [], {})
	var before := _title.text
	visible = not point.is_empty()
	if not visible:
		return
	_strike.visible = false
	_story.remove_theme_color_override(&"font_color")
	_heading.text = heading % [int(point["number"]), int(point["of"])]
	_title.text = str(point["title"])
	_story.text = str(point["story"])
	_how.text = str(point["how"])
	_how.visible = _how.text != ""
	_have.visible = int(point["count"]) > 1
	_have.text = "%d van %d" % [int(point["have"]), int(point["count"])]
	for child in _keys.get_children():
		if child != _key:
			_keys.remove_child(child)
			child.queue_free()
	for key: String in point["keys"]:
		var cap := _key.duplicate() as PanelContainer
		cap.visible = true
		if Toets.SIGNS.has(StringName(key)) or InputMap.has_action(key):
			cap.set(&"action", StringName(key))
		else:
			cap.call_deferred(&"show_key", key)
		_keys.add_child(cap)
	_keys.visible = not (point["keys"] as Array).is_empty()
	_settle()
	if before != _title.text:
		# The sheet is laid down.
		_sheet.pivot_offset = Vector2(0, 0)
		_sheet.modulate.a = 0.0
		_sheet.position.x = -36.0
		var lay := create_tween().set_parallel()
		lay.tween_property(_sheet, "modulate:a", 1.0, 0.25)
		lay.tween_property(_sheet, "position:x", 0.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## The sheet is as high as its words.
func _settle() -> void:
	_sheet.size = Vector2(size.x, 0.0)
	_sheet.reset_size()
	_sheet.size.x = size.x
