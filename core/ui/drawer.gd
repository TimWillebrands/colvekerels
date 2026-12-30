extends RefCounted
## Draws what a core makes with the toolkit in slarp/ui/ (Sheet, in slarp/ui/sheet.slarp),
## and tells that core how wide the letters are, for the core decides where they stand.
##
##   var drawing := preload("res://core/ui/drawer.gd").new(self, core)
##   func _draw() -> void: drawing.draw(core.rows(), core.words())
##   func _exit_tree() -> void: drawing.free_layers()
##
## The core has `row_names`, `colour_names` and `letters` (see slarp/ui/gallery.slarp).

const Colours = preload("res://core/ui/colours.gd")
const GLASS = preload("res://core/ui/glass.gdshader")
## In the order of the core: text, bold.
const LETTERS: Array[FontFile] = [preload("res://sfeer/papier/letters/Graat-Regular.ttf"), preload("res://sfeer/papier/letters/Graat-Bold.ttf")]
const MEASURED := 256   # the size that letters are measured at
## The codes that the core keeps a width for (Letters.place-of): letters, shapes, our own signs.
const CODES: Array[Vector2i] = [Vector2i(32, 0x2200), Vector2i(0x2500, 0x2800), Vector2i(0xE000, 0xE200)]

## Gives a small picture: picture(which: String) -> Texture2D, or null while there is none.
## `which` is what the core gave to `picture!`.
var picture := Callable()

var _on: CanvasItem
var _wide := 0                         # how many numbers a row has
var _colours: Array[Color] = []
var _fonts: Array[Font] = []
var _layers: Array[RID] = []           # canvas items: one for each piece between two clips
var _used := 0
var _boxes: Dictionary[PackedFloat64Array, StyleBoxFlat] = {}   # by their colours, corners and shadow
var _scales: ImageTexture              # what repeats in the water
var _glass := ShaderMaterial.new()
var _inside := Rect2()                 # what the clip leaves now
var _cut := false                      # is there a clip


func _init(on: CanvasItem, core: RefCounted) -> void:
	_on = on
	_wide = Kern.names(core.row_names()).size()
	_glass.shader = GLASS
	var palette: Dictionary = (Colours as Script).get_script_constant_map()
	for colour in Kern.names(core.colour_names()):
		_colours.append(palette[colour])
	for i in LETTERS.size():
		_measure(i, core)


## When the node leaves the tree.
func free_layers() -> void:
	for layer in _layers:
		RenderingServer.free_rid(layer)
	_layers.clear()


## The letters lie where the core counts on them: no hinting, no pairs that
## shift together, no two letters in one.
func _measure(which: int, core: RefCounted) -> void:
	var file: FontFile = LETTERS[which].duplicate()
	file.hinting = TextServer.HINTING_NONE
	file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER
	file.fallbacks = [ThemeDB.fallback_font]   # for a script that ours does not have
	var font := FontVariation.new()
	font.base_font = file
	var server := TextServerManager.get_primary_interface()
	font.set_cache_capacity(1024, 16)   # more lines than a screen has: else each is laid out again every time
	font.opentype_features = {server.name_to_tag("kern"): 0, server.name_to_tag("liga"): 0, server.name_to_tag("clig"): 0,
		server.name_to_tag("dlig"): 0, server.name_to_tag("calt"): 0}
	_fonts.append(font)
	var row := PackedFloat64Array()
	for piece in CODES:
		for code in range(piece.x, piece.y):
			if font.has_char(code):
				row.append(code)
				row.append(font.get_string_size(char(code), HORIZONTAL_ALIGNMENT_LEFT, -1, MEASURED).x / MEASURED)
	if not core.letters(which, row):
		push_error("[drawer] the core does not take the widths of letter %d" % which)


## Where the pointer is, in the pixels of the node: glass lights up there. It needs no
## drawing for that.
func light(at: Vector2) -> void:
	_glass.set_shader_parameter("pointer", at)


## In `_draw` of the node: `rows` and `words` as the core gives them.
func draw(rows: PackedFloat64Array, words: PackedByteArray) -> void:
	_used = 0
	_cut = false
	var on := _layer()
	for at in range(0, rows.size(), _wide):
		var box := Rect2(rows[at + 1], rows[at + 2], rows[at + 3], rows[at + 4])
		var colour := _colours[int(rows[at + 5])]
		colour.a = rows[at + 9]
		var size := rows[at + 8]
		match int(rows[at]):
			0:   # FILL
				if rows[at + 10] > 0.0:
					_box(colour, colour, 0.0, rows[at + 10], rows[at + 11]).draw(on, box)
				else:
					RenderingServer.canvas_item_add_rect(on, box, colour)
			1:   # BOX
				_box(colour, _colours[int(rows[at + 6])], size, rows[at + 10], rows[at + 11]).draw(on, box)
			2:   # LINE
				RenderingServer.canvas_item_add_line(on, box.position, box.position + box.size, colour, size, true)
			3:   # TEXT
				var text := words.slice(int(rows[at + 10]), int(rows[at + 11])).get_string_from_utf8()
				_fonts[int(rows[at + 7])].draw_string(on, box.position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size), colour,
					TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_LTR, TextServer.ORIENTATION_HORIZONTAL, 1.0)
			4:   # CLIP
				_inside = Rect2(box.position, box.size.max(Vector2(0.01, 0.01)))
				_cut = true
				on = _layer(_inside, true)
			5:   # UNCLIP
				_cut = false
				on = _layer()
			6:   # HOLE: a border outside the box, so that its inner corners are those of the box
				_box(Color(colour, 0.0), colour, size, rows[at + 10] + size, 0.0).draw(on, box.grow(size))
			7:   # DOT
				RenderingServer.canvas_item_add_circle(on, box.get_center(), box.size.x * 0.5, colour, true)
			8:   # WAVES
				if _scales == null:
					_scales = _water()
				RenderingServer.canvas_item_add_texture_rect(on, box, _scales.get_rid(), true, colour)
			9:   # PICTURE
				var which := words.slice(int(rows[at + 10]), int(rows[at + 11])).get_string_from_utf8()
				var texture: Texture2D = picture.call(which) if picture.is_valid() else null
				if texture != null:
					RenderingServer.canvas_item_add_texture_rect(on, box, texture.get_rid())
				else:
					var font := _fonts[int(rows[at + 7])]
					var code := int(rows[at + 6])
					var wide := font.get_char_size(code, int(size)).x
					font.draw_char(on, box.get_center() + Vector2(-0.5 * wide, 0.35 * size), code, int(size), colour)
			10:   # GLASS, and the DROP that may stand right after it
				_pane(rows, at, box, colour)
				on = _layer(_inside, true) if _cut else _layer()
	for i in range(_used, _layers.size()):
		RenderingServer.canvas_item_clear(_layers[i])


## One pane of glass, or two drops that melt together.
func _pane(rows: PackedFloat64Array, at: int, box: Rect2, tint: Color) -> void:
	var pane := _layer()
	var whole := box
	var other := Rect2()
	var next := at + _wide
	var reach := 0.0
	if next < rows.size() and int(rows[next]) == 11:
		other = Rect2(rows[next + 1], rows[next + 2], rows[next + 3], rows[next + 4])
		reach = rows[next + 8]
		whole = whole.merge(other)
	var there := rows[at + 6] / 100.0
	var shadow := rows[at + 11]
	whole = whole.grow(shadow * 1.4 + 2.0)
	RenderingServer.canvas_item_set_material(pane, _glass.get_rid())
	if rows[at + 7] > 0.0:
		RenderingServer.canvas_item_set_copy_to_backbuffer(pane, true, whole)
	RenderingServer.canvas_item_add_rect(pane, whole, Color.WHITE)
	var edge := rows[at + 8]
	# A small thing that you hold is clear, and all else is frosted.
	var clear := tint.a < 0.2
	RenderingServer.canvas_item_set_instance_shader_parameter(pane, "box", Vector4(box.position.x, box.position.y, box.size.x, box.size.y))
	RenderingServer.canvas_item_set_instance_shader_parameter(pane, "other", Vector4(other.position.x, other.position.y, other.size.x, other.size.y))
	RenderingServer.canvas_item_set_instance_shader_parameter(pane, "form", Vector4(rows[at + 10], rows[next + 10] if reach > 0.0 else 0.0, reach, edge))
	RenderingServer.canvas_item_set_instance_shader_parameter(pane, "tint", tint)
	RenderingServer.canvas_item_set_instance_shader_parameter(pane, "look", Vector4(0.0 if clear else 1.0, edge * (1.6 if clear else 2.0), shadow, there))


## An empty canvas item on top of the last one, which draws only inside `inside`
## when `cut`.
func _layer(inside := Rect2(), cut := false) -> RID:
	if _used == _layers.size():
		var made := RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(made, _on.get_canvas_item())
		_layers.append(made)
	var layer := _layers[_used]
	RenderingServer.canvas_item_clear(layer)
	RenderingServer.canvas_item_set_material(layer, RID())
	RenderingServer.canvas_item_set_copy_to_backbuffer(layer, false, Rect2())
	RenderingServer.canvas_item_set_draw_index(layer, _used)
	RenderingServer.canvas_item_set_custom_rect(layer, cut, inside)
	RenderingServer.canvas_item_set_clip(layer, cut)
	_used += 1
	return layer


func _box(colour: Color, border: Color, thick: float, corner: float, shadow: float) -> StyleBoxFlat:
	var key := PackedFloat64Array([colour.to_rgba32(), border.to_rgba32(), thick, corner, shadow])
	if _boxes.has(key):
		return _boxes[key]
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.draw_center = colour.a > 0.0
	box.border_color = border
	box.set_border_width_all(int(thick))
	box.set_corner_radius_all(int(corner))
	box.corner_detail = 8
	box.shadow_color = Color(Colours.DEEP, 0.55)
	box.shadow_size = int(shadow)
	box.shadow_offset = Vector2(0.0, shadow * 0.3)
	_boxes[key] = box
	return box


## Scales like those on the back of a carp, as in Pond (slarpos/apps/pond/water.slarp):
## rows of three arcs, each row over the one above it and half a scale further.
func _water() -> ImageTexture:
	const R := 26
	var image := Image.create_empty(2 * R, R, false, Image.FORMAT_RGBA8)
	for y in R:
		for x in 2 * R:
			# The lowest row that covers this place is the one that shows.
			for row in range(3, -2, -1):
				var up := y + 0.5 - row * R * 0.5
				var across := fposmod(x + 0.5 + (0.0 if row % 2 == 0 else float(R)) + R, 2.0 * R) - R
				var far := Vector2(across, up).length()
				if up <= 0.0 and far <= R:
					var line := 0.0
					for arc: float in [R - 0.5, R * 2.0 / 3.0, R / 3.0]:
						line = maxf(line, clampf(1.1 - absf(far - arc), 0.0, 1.0))
					image.set_pixel(x, y, Color(1.0, 1.0, 1.0, line))
					break
	return ImageTexture.create_from_image(image)
