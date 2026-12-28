@tool
class_name Bordje
extends Node3D
## A few words in the world, in the ink and letters of the game: the name of a
## place over a signpost, what somebody wrote on a board. Its +Z is the side
## that is read.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")

@export_multiline var text := "Stroe":
	set(value):
		text = value
		_refresh()
@export_range(8, 128, 1) var letters := 48:
	set(value):
		letters = value
		_refresh()
## The size of a letter's pixel, in metres.
@export_range(0.001, 0.05, 0.001) var pixel := 0.006:
	set(value):
		pixel = value
		_refresh()
## On: ink without an outline, for words that stand on wood or paper.
@export var ink := false:
	set(value):
		ink = value
		_refresh()
## On: it turns toward whoever looks.
@export var turns := true:
	set(value):
		turns = value
		_refresh()
## Beyond this many metres it cannot be read and is not shown.
@export_range(2.0, 100.0, 1.0) var seen_from := 22.0:
	set(value):
		seen_from = value
		_refresh()

var _label: Label3D


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return
	if _label == null:
		_label = Label3D.new()
		add_child(_label, false, Node.INTERNAL_MODE_BACK)
	_label.text = text
	_label.font_size = letters
	Opschrift.dress(_label, Opschrift.INK if ink else Opschrift.HEADING)
	_label.pixel_size = pixel
	_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y if turns else BaseMaterial3D.BILLBOARD_DISABLED
	_label.visibility_range_end = seen_from
