extends RefCounted
## Text in the world in the paper look: gives a Label3D the font, the colour
## and the outline of a style in thema.tres. Change the look there; the styles
## are the type variations whose names start with Opschrift.
##
##   const Opschrift = preload("res://sfeer/papier/opschrift.gd")
##   label.font_size = 48
##   Opschrift.dress(label, Opschrift.HEADING)

const THEME: Theme = preload("res://sfeer/papier/thema.tres")

## Parchment letters with an ink outline, for what hangs in the air.
const TEXT := &"Opschrift"
## The same in small caps: a title, a name.
const HEADING := &"OpschriftKop"
## Ink without an outline, for what is written on paper.
const INK := &"OpschriftInkt"


## Set the label's font_size first: the outline is a share of it
## (`outline_percent` in the theme). Set no_depth_test first too, on a label
## that shows through what stands before it (a ghost's reason, a number over a
## hit).
static func dress(label: Label3D, style := TEXT) -> void:
	label.font = THEME.get_font(&"font", style)
	label.modulate = THEME.get_color(&"font_color", style)
	label.outline_modulate = THEME.get_color(&"font_outline_color", style)
	label.outline_size = roundi(label.font_size * THEME.get_constant(&"outline_percent", style) / 100.0)
	# Cut out, so the letters stand at their own depth, in front of their
	# outline. A label that shows through everything has no depth to go by:
	# its letters lie over their outline by render_priority, which the engine
	# follows for blended text only. Cut out, the outline is drawn over them.
	label.alpha_cut = Label3D.ALPHA_CUT_DISABLED if label.no_depth_test else Label3D.ALPHA_CUT_DISCARD


## A new label under `parent` for what is placed or looked at: always as large, always
## turned to the camera, and seen through what stands before it. Set its global_position.
static func floating(parent: Node) -> Label3D:
	var label := Label3D.new()
	label.top_level = true
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 36
	dress(label)
	label.render_priority = 2
	label.outline_render_priority = 1
	parent.add_child(label)
	return label
