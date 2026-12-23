@tool
class_name Kroniek
extends Model
## A board with the story so far: a title and a text on a sheet of parchment.
## Its front faces +Z. It knows no module: whoever runs the campaign finds it
## with arena.markers("kroniek") and calls show_story(). In the editor it shows
## a sample, so its place and size can be judged.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"kroniek"
const PIXEL := 0.0025

## The top middle of the text, from the board, in the board's own space.
@export var text_offset := Vector3(0.0, 2.66, 0.1):
	set(value):
		text_offset = value
		_place()
## The width of the text, in metres.
@export_range(0.5, 20.0, 0.05) var text_width := 2.6:
	set(value):
		text_width = value
		_place()
@export_range(8, 256) var title_size := 72:
	set(value):
		title_size = value
		_place()
@export_range(8, 256) var text_size := 38:
	set(value):
		text_size = value
		_place()
## Another font for the title. Empty: the small caps of the paper look.
@export var title_font: Font:
	set(value):
		title_font = value
		_place()
## Another font for the text. Empty: that of the paper look.
@export var font: Font:
	set(value):
		font = value
		_place()
@export var ink := Color("2b2118"):
	set(value):
		ink = value
		_place()

var _title: Label3D
var _text: Label3D


func _init() -> void:
	if model == null:
		model = load("res://modellen/kroniek.glb")


func _enter_tree() -> void:
	add_to_group(GROUP)


func show_story(title: String, text: String) -> void:
	if _title != null:
		_title.text = title
		_text.text = text


func _rebuild() -> void:
	super()
	if not is_inside_tree():
		return
	_title = _make_label()
	_text = _make_label()
	_place()
	if Engine.is_editor_hint():
		show_story("De kroniek", "Hier staat straks het verhaal van de veldtocht, met wat er al gewonnen is. " \
				+ "Een paar zinnen, op ooghoogte, voor wie even stilstaat.\n\nHet eerste hoofdstuk: gewonnen\nHet tweede hoofdstuk: open")


func _make_label() -> Label3D:
	var label := Label3D.new()
	label.pixel_size = PIXEL
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_meta(Kit.MARK, true)
	add_child(label, false, Node.INTERNAL_MODE_BACK)
	return label


func _place() -> void:
	if _title == null:
		return
	for label: Label3D in [_title, _text]:
		Opschrift.dress(label, Opschrift.INK)
		label.modulate = ink
		label.width = text_width / PIXEL
		label.position = text_offset
	_title.font = title_font if title_font != null else Opschrift.THEME.get_font(&"font", Opschrift.HEADING)
	if font != null:
		_text.font = font
	_title.font_size = title_size
	_text.font_size = text_size
	_text.position.y -= title_size * PIXEL * 1.35
