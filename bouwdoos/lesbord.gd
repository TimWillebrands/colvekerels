@tool
class_name Lesbord
extends Model
## A small sign that teaches one thing: a word in small caps and a line or two
## in ink on a sheet. Its front faces +Z. Kolvers and balls go through it.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")
const PIXEL := 0.002

@export var title := "":
	set(value):
		title = value
		_write()
@export_multiline var text := "":
	set(value):
		text = value
		_write()
@export_range(8, 256) var title_size := 76:
	set(value):
		title_size = value
		_write()
@export_range(8, 256) var text_size := 50:
	set(value):
		text_size = value
		_write()

var _title: Label3D
var _text: Label3D


func _init() -> void:
	solid = false
	if model == null:
		model = load("res://modellen/korps_bordje.glb")


func _rebuild() -> void:
	super()
	if not is_inside_tree():
		return
	_title = _make_label()
	_text = _make_label()
	_write()


func _make_label() -> Label3D:
	var label := Label3D.new()
	label.pixel_size = PIXEL
	label.width = 1.56 / PIXEL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# The sheet leans back and hangs a little crooked: korps_bordje.
	label.rotation_degrees = Vector3(-6.0, 0.0, -1.5)
	label.set_meta(Kit.MARK, true)
	add_child(label, false, Node.INTERNAL_MODE_BACK)
	return label


func _write() -> void:
	if _title == null:
		return
	for label: Label3D in [_title, _text]:
		Opschrift.dress(label, Opschrift.INK)
	_title.font = Opschrift.THEME.get_font(&"font", Opschrift.HEADING)
	_title.font_size = title_size
	_text.font_size = text_size
	_title.text = title
	_text.text = text
	_title.position = Vector3(0.0, 1.95, 0.055)
	_text.position = Vector3(0.0, 1.95 - title_size * PIXEL * 1.15, 0.085)
