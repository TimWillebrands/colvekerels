extends CanvasLayer
## One line for a person, in the editor and in the match that is tried: who came in, who
## started the match, what a key does. It goes away by itself.

const Colours = preload("res://core/ui/colours.gd")
const LETTER := preload("res://sfeer/papier/letters/Graat-Bold.ttf")

var text := ""

var _pane := PanelContainer.new()
var _label := Label.new()
var _left := 0.0


func _init() -> void:
	layer = 60
	var look := StyleBoxFlat.new()
	look.bg_color = Color(Colours.RAISED, 0.92)
	look.set_corner_radius_all(24)
	look.set_content_margin_all(12.0)
	look.content_margin_left = 20.0
	look.content_margin_right = 20.0
	_pane.add_theme_stylebox_override(&"panel", look)
	_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pane.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pane.offset_bottom = -48.0
	_label.add_theme_font_override(&"font", LETTER)
	_label.add_theme_font_size_override(&"font_size", 20)
	_label.add_theme_color_override(&"font_color", Colours.INK)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane.add_child(_label)
	add_child(_pane)
	_pane.visible = false


func say(words: String, seconds := 5.0) -> void:
	text = words
	_label.text = words
	_pane.reset_size()
	_pane.visible = words != ""
	_left = seconds


func _process(delta: float) -> void:
	if text != "":
		_left -= delta
		if _left <= 0.0:
			say("")
