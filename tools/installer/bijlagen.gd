extends SceneTree
## Makes what goes with the game in the installer, for tools/maak_installer.slarp:
##
##   godot --headless --path . --script res://tools/installer/bijlagen.gd -- DIR
##
## DIR/colvekerels.ico    the icon of the setup program, drawn from icon.svg
## DIR/licenties/*.txt    the licences of what the game is made with
##
## The Godot texts come from the running engine, so they are those of the
## version the game is exported with. Exits 1 when something is missing.

const ICON := "res://icon.svg"
const ICON_SIZES: Array[int] = [16, 24, 32, 48, 64, 128, 256]
## Someone else's work in the game: a file for the player and its source here.
## Add a line when you add a font, a sound or an addon.
const LICENCES := {
	"Slarp.txt": "res://slarp/LICENSE",
	"Jolt.txt": "res://addons/slarp/JOLT.md",
	"GodotSteam.txt": "res://addons/godotsteam/LICENSE.md",
	"SUCC.txt": "res://slarp/kolver/SUCC-LICENSE",
	"barelymusician.txt": "res://addons/barelymusician/LICENSE.md",
	"FluidR3 (instrumenten).txt": "res://modules/muziek/klanken/monsters/FluidR3-COPYING.txt",
	"IM Fell (letter).txt": "res://sfeer/papier/letters/OFL-IMFell.txt",
	"UnifrakturMaguntia (letter).txt": "res://sfeer/papier/letters/OFL-UnifrakturMaguntia.txt",
	"Graat (letter).txt": "res://sfeer/papier/letters/OFL-Graat.txt",
	"Veennoten (muzieknoten).txt": "res://sfeer/papier/letters/OFL-Veennoten.txt",
}

var _failed := false


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("expected one argument: the folder to write in")
		quit(1)
		return
	var folder := args[0]
	DirAccess.make_dir_recursive_absolute(folder.path_join("licenties"))
	_write(folder.path_join("colvekerels.ico"), _icon())
	for file: String in LICENCES:
		var text := FileAccess.get_file_as_string(LICENCES[file])
		if text == "":
			_fail("no licence in %s" % LICENCES[file])
		_write(folder.path_join("licenties").path_join(file), _windows_text(text))
	_write(folder.path_join("licenties/Godot.txt"), _windows_text(_godot_text()))
	quit(1 if _failed else 0)


## The licence of Godot, then who made each part of it and the licences those
## parts are under.
func _godot_text() -> String:
	var out := PackedStringArray(["Colvekerels is made with the Godot Engine, https://godotengine.org",
			"", Engine.get_license_text(), "", "=== Parts of the engine by others ===", ""])
	for component in Engine.get_copyright_info():
		out.append("%s" % component["name"])
		for part: Dictionary in component["parts"]:
			for line: String in part["copyright"]:
				out.append("    (c) %s" % line)
			out.append("    Licence: %s" % part["license"])
		out.append("")
	var licences := Engine.get_license_info()
	for licence: String in licences:
		out.append_array(["=== %s ===" % licence, "", licences[licence], ""])
	return "\n".join(out)


func _windows_text(text: String) -> PackedByteArray:
	return text.replace("\r\n", "\n").replace("\n", "\r\n").to_utf8_buffer()


## An .ico: a table of pictures, the largest as PNG and the others as bitmap,
## which is what every version of Windows and NSIS can read.
func _icon() -> PackedByteArray:
	var svg := FileAccess.get_file_as_string(ICON)
	var original := Image.new()
	if original.load_svg_from_string(svg) != OK:
		_fail("cannot draw %s" % ICON)
		return PackedByteArray()
	var pictures: Array[PackedByteArray] = []
	for size in ICON_SIZES:
		var image := Image.new()
		image.load_svg_from_string(svg, float(size) / original.get_width())
		image.convert(Image.FORMAT_RGBA8)
		if image.get_size() != Vector2i(size, size):
			image.resize(size, size, Image.INTERPOLATE_LANCZOS)
		pictures.append(image.save_png_to_buffer() if size >= 256 else _bitmap(image))
	var out := StreamPeerBuffer.new()
	out.put_u16(0)
	out.put_u16(1)
	out.put_u16(pictures.size())
	var offset := 6 + 16 * pictures.size()
	for i in pictures.size():
		out.put_u8(ICON_SIZES[i] % 256)
		out.put_u8(ICON_SIZES[i] % 256)
		out.put_u16(0)
		out.put_u16(1)
		out.put_u16(32)
		out.put_u32(pictures[i].size())
		out.put_u32(offset)
		offset += pictures[i].size()
	for picture in pictures:
		out.put_data(picture)
	return out.data_array


func _bitmap(image: Image) -> PackedByteArray:
	var side := image.get_width()
	var mask_row := ceili(side / 32.0) * 4
	var out := StreamPeerBuffer.new()
	for number: int in [40, side, side * 2]:
		out.put_u32(number)
	out.put_u16(1)
	out.put_u16(32)
	for number: int in [0, side * side * 4 + mask_row * side, 0, 0, 0, 0]:
		out.put_u32(number)
	for y in range(side - 1, -1, -1):
		for x in side:
			var pixel := image.get_pixel(x, y)
			for part: int in [pixel.b8, pixel.g8, pixel.r8, pixel.a8]:
				out.put_u8(part)
	var mask := PackedByteArray()
	mask.resize(mask_row * side)
	out.put_data(mask)
	return out.data_array


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return
	file.store_buffer(bytes)


func _fail(why: String) -> void:
	_failed = true
	printerr("[bijlagen] ", why)
