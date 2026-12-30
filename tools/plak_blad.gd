extends SceneTree
## Puts pictures together on one sheet, row by row, so that they can be judged
## beside each other. Needs no window:
##
##   godot --headless --path . --script res://tools/plak_blad.gd -- --out=/tmp/sheet.jpg \
##     [--columns=2] [--size=800x450] [--ground=000000] PICTURE ...
##
## --size is what a picture has to fit in; without it every picture keeps its own
## size. --out ends in .jpg or .png. Paths are whole paths or res://.

const EDGE := 3


func _initialize() -> void:
	var out := ""
	var columns := 2
	var limit := Vector2i.ZERO
	var ground := Color.BLACK
	var pictures: Array[Image] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--columns="):
			columns = maxi(1, int(arg.trim_prefix("--columns=")))
		elif arg.begins_with("--size="):
			var sides := arg.trim_prefix("--size=").split("x")
			limit = Vector2i(int(sides[0]), int(sides[-1]))
		elif arg.begins_with("--ground="):
			ground = Color.html(arg.trim_prefix("--ground="))
		else:
			var picture := Image.load_from_file(arg)
			if picture == null:
				_stop("cannot read " + arg)
				return
			pictures.append(picture)
	if out == "" or pictures.is_empty():
		_stop("needs --out=FILE and at least one picture")
		return

	var cell := Vector2i.ZERO
	for picture in pictures:
		picture.convert(Image.FORMAT_RGBA8)
		if limit != Vector2i.ZERO:
			var fit := minf(float(limit.x) / picture.get_width(), float(limit.y) / picture.get_height())
			picture.resize(roundi(picture.get_width() * fit), roundi(picture.get_height() * fit), Image.INTERPOLATE_LANCZOS)
		cell = cell.max(picture.get_size())
	cell += Vector2i.ONE * EDGE * 2
	columns = mini(columns, pictures.size())
	var rows := ceili(float(pictures.size()) / columns)
	var sheet := Image.create_empty(cell.x * columns, cell.y * rows, false, Image.FORMAT_RGBA8)
	sheet.fill(ground)
	for index in pictures.size():
		var picture := pictures[index]
		var corner := cell * Vector2i(index % columns, index / columns) + (cell - picture.get_size()) / 2
		sheet.blend_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), corner)
	sheet.convert(Image.FORMAT_RGB8)
	var saved := sheet.save_jpg(out, 0.92) if out.get_extension() == "jpg" else sheet.save_png(out)
	if saved != OK:
		_stop("cannot write %s: %s" % [out, error_string(saved)])
		return
	quit()


func _stop(why: String) -> void:
	printerr("[blad] " + why)
	quit(1)
