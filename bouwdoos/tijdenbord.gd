@tool
class_name Tijdenbord
extends Model
## The board with the best times up the house. Its front faces +Z. It knows no
## module: whoever runs the race finds it with arena.markers("tijdenbord") and
## calls show_times(). In the editor it shows a sample.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"tijdenbord"
const PIXEL := 0.0025

@export var title := "De klim naar de klok":
	set(value):
		title = value
		_place()
## What it says while nobody has a time.
@export var empty_text := "Nog niemand boven."
## The top middle of the text, in the board's own space.
@export var text_offset := Vector3(0.0, 2.66, 0.1):
	set(value):
		text_offset = value
		_place()
@export_range(0.5, 20.0, 0.05) var text_width := 2.6:
	set(value):
		text_width = value
		_place()
@export_range(8, 256) var title_size := 72:
	set(value):
		title_size = value
		_place()
@export_range(8, 256) var text_size := 46:
	set(value):
		text_size = value
		_place()

var _title: Label3D
var _names: Label3D
var _times: Label3D


func _init() -> void:
	if model == null:
		model = load("res://modellen/kroniek.glb")


func _enter_tree() -> void:
	add_to_group(GROUP)


## `lines`: [[who, time], ...], the best first.
func show_times(lines: Array) -> void:
	if _names == null:
		return
	var names: PackedStringArray = []
	var times: PackedStringArray = []
	for line: Array in lines:
		names.append(str(line[0]))
		times.append(str(line[1]))
	_names.text = "\n".join(names) if not names.is_empty() else empty_text
	_times.text = "\n".join(times)


func shown() -> String:
	return "%s|%s" % [_names.text, _times.text] if _names != null else ""


func _rebuild() -> void:
	super()
	if not is_inside_tree():
		return
	_title = _make_label(HORIZONTAL_ALIGNMENT_CENTER)
	_names = _make_label(HORIZONTAL_ALIGNMENT_LEFT)
	_times = _make_label(HORIZONTAL_ALIGNMENT_RIGHT)
	_place()
	show_times([["Puntmuts, oudste", "0:19,4"], ["Kaasbol, foet", "1:07,0"]] if Engine.is_editor_hint() else [])


func _make_label(side: HorizontalAlignment) -> Label3D:
	var label := Label3D.new()
	label.pixel_size = PIXEL
	label.horizontal_alignment = side
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.set_meta(Kit.MARK, true)
	add_child(label, false, Node.INTERNAL_MODE_BACK)
	return label


func _place() -> void:
	if _title == null:
		return
	for label: Label3D in [_title, _names, _times]:
		label.font_size = text_size
		Opschrift.dress(label, Opschrift.INK)
		label.width = text_width / PIXEL
		label.position = text_offset + Vector3.DOWN * title_size * PIXEL * 1.5
	# Unwrapped text runs from its label's place to one side of it.
	_names.position.x -= text_width * 0.5
	_times.position.x += text_width * 0.5
	_title.font = Opschrift.THEME.get_font(&"font", Opschrift.HEADING)
	_title.font_size = title_size
	_title.text = title
	_title.position = text_offset
