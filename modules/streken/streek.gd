extends Node
## One trick of a kind of spirit: a child of the streken module. When it goes off
## and what it does is a rule in the core, a file in slarp/streken/. The script
## of a trick holds the numbers of that rule as exports, tells them to the core,
## and lets every peer hear and see the trick.
##
## A new trick: write its rule beside slarp/streken/sprong.slarp, name it in
## `tricks` in streken.slarp, and give a script that extends this one the exports
## that the rule names, rule(), told() and hear(). Then add a child to
## streken.tscn.

const Streken = preload("res://modules/streken/streken.gd")

## What a GeestSoort calls this trick in its `trick`.
@export var id: StringName = &""

var streken: Streken
var _rule := 0                      # its rule in the core, from 1
var _names: PackedStringArray = []  # the numbers that rule asks for


## The name of its rule in the core.
func rule() -> String:
	push_error("[streken] %s names no rule of the core" % name)
	return ""


## Host, before the first tick and now and then: tells the core the numbers of
## trick `index`.
func tell_numbers(core: RefCounted, index: int) -> void:
	if _rule == 0:
		_rule = Kern.names(core.trick_names()).find(rule()) + 1
		_names = Kern.names(core.number_names(_rule))
	var row := PackedFloat64Array()
	for key in _names:
		row.append(number(key))
	core.set_trick(index, _rule, row)


## The number for the core of the export with this name.
func number(key: String) -> float:
	return float(get(key))


## Host: what every peer gets to hear with this word of the core, besides the
## spirit's id, kind and place: its own names for a place and two numbers.
func told(_what: StringName, _place: Vector3, _a: float, _b: float) -> Dictionary:
	return {}


## Every peer: what the host told.
func hear(_what: StringName, _data: Dictionary) -> void:
	pass


## Every peer that shows a picture, every frame: the living spirits that have
## this trick.
func draw(_spirits: Array[int], _delta: float) -> void:
	pass


## Every peer: a new match.
func forget_all() -> void:
	pass


func emit(event: StringName, data: Dictionary) -> void:
	streken.ctx.bus.emit(event, data)
