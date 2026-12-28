extends HFlowContainer
## A line of words with the signs of keys in it (toets.gd). In `text` an
## action between braces becomes the sign of its key or button:
##
##   {scherm_boek} Gildeboek  ·  {ui_cancel} Sluiten
##
## It wraps like a label where it is too narrow. Without a sign in it, it
## looks as a Label does.

const Pad = preload("res://core/pad.gd")
const Toets = preload("res://sfeer/papier/toets.gd")

@export_multiline var text := "":
	set(value):
		if text != value:
			text = value
			_make()
## The line for a player with a controller, where that needs other words.
@export_multiline var pad_text := "":
	set(value):
		if pad_text != value:
			pad_text = value
			_make()
## The look of the words, a variation of Label in the theme.
@export var words: StringName = &"Zweef":
	set(value):
		if words != value:
			words = value
			_make()
## The size of the words; 0 is the theme's.
@export var words_size := 0:
	set(value):
		if words_size != value:
			words_size = value
			_make()
@export_range(12.0, 80.0, 1.0) var sign_height := 28.0

var _seen := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make()


func _process(_delta: float) -> void:
	if _seen != Pad.changes:
		_make()


## The line in letters only, each sign by its name.
func plain() -> String:
	var out := ""
	for piece in _pieces(_now()):
		out += Toets.word_of(StringName(piece[1])) if piece[0] else str(piece[1])
	return out


func _now() -> String:
	return pad_text if Pad.active and pad_text != "" else text


## [[is a sign, text or action], ...]
static func _pieces(line: String) -> Array:
	var out := []
	for part in line.split("{"):
		var end := part.find("}")
		if end >= 0:
			out.append([true, part.left(end)])
			part = part.substr(end + 1)
		if part != "":
			out.append([false, part])
	return out


func _make() -> void:
	if not is_node_ready():
		return
	_seen = Pad.changes
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for line_word in _now().replace("\n", " ").split(" ", false):
		var pieces := _pieces(line_word)
		if pieces.size() == 1:
			add_child(_part(pieces[0]))
			continue
		# A sign with a comma after it stays in one piece.
		var together := HBoxContainer.new()
		together.mouse_filter = Control.MOUSE_FILTER_IGNORE
		together.add_theme_constant_override(&"separation", 1)
		for piece: Array in pieces:
			together.add_child(_part(piece))
		add_child(together)
	var measure := Label.new()
	measure.theme_type_variation = words
	add_child(measure, false, Node.INTERNAL_MODE_BACK)
	var points := words_size if words_size > 0 else measure.get_theme_font_size(&"font_size")
	var space := measure.get_theme_font(&"font").get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	remove_child(measure)
	measure.free()
	add_theme_constant_override(&"h_separation", roundi(space))
	add_theme_constant_override(&"v_separation", 0)


func _part(piece: Array) -> Control:
	var part: Control
	if piece[0]:
		part = Toets.new()
		part.theme_type_variation = &"Toets"
		part.set(&"sign_height", sign_height)
		part.set(&"action", StringName(piece[1]))
	else:
		var label := Label.new()
		# The dot between two hints has air around it.
		label.text = " · " if piece[1] == "·" else str(piece[1])
		label.theme_type_variation = words
		if words_size > 0:
			label.add_theme_font_size_override(&"font_size", words_size)
		part = label
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	part.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return part
