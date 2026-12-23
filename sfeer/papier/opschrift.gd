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
## (`outline_percent` in the theme).
static func dress(label: Label3D, style := TEXT) -> void:
	label.font = THEME.get_font(&"font", style)
	label.modulate = THEME.get_color(&"font_color", style)
	label.outline_modulate = THEME.get_color(&"font_outline_color", style)
	label.outline_size = roundi(label.font_size * THEME.get_constant(&"outline_percent", style) / 100.0)
	# Cut out, so the letters stand at their own depth: the lens then blurs
	# them as far as they are, not as far as the sky behind them.
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
