extends Node
## Draws the 3D world with the lantern, our own renderer (slarp/toverlantaarn/),
## instead of Godot. Godot keeps the window, the HUD and everything that is not
## drawn: the lantern's picture lies behind its 2D as one texture, where otherwise
## the lens (`sfeer/lens.tscn`) lies.
##
## `sfeer/beeld/beeld.gd` adds this node when the chosen Beeldstand has `lantern`
## on. `can()` says whether it works on this computer; where it does not, Godot
## goes on drawing.

const Mirror = preload("res://sfeer/toverlantaarn/nabootsing.gd")
const GROUP := &"toverlantaarn"
const GLASS := "res://addons/toverlantaarn/bin/toverlantaarn.glas"

## One for as long as the game runs: it holds the graphics card.
static var _lantern: RefCounted
static var _tried := false

## The share of the window's pixels that is drawn; see Beeldstand.
var sharpness := 1.0
var most_lines := 2160
## Shows one part of the light by itself: the numbers in glas/beeld.comp.
var look := 0
## Milliseconds this frame took here: telling the lantern what changed, and
## waiting for its picture.
var telling := 0.0
var drawing := 0.0

var _mirror: Mirror
var _sheet: TextureRect
var _picture := Texture2DRD.new()
var _shown := RID()
var _size := Vector2i.ZERO
var _time := 0.0


## Opens the lantern the first time. False when this computer cannot use it.
static func can() -> bool:
	if _tried:
		return _lantern != null
	_tried = true
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists(&"SlarpLantern"):
		return false
	var godot := RenderingServer.get_rendering_device()
	if godot == null:
		print("[toverlantaarn] off: Godot does not draw with Vulkan here")
		return false
	var lantern: RefCounted = ClassDB.instantiate(&"SlarpLantern")
	var card := RenderingServer.get_video_adapter_name().to_utf8_buffer()
	card.append(0)
	if not lantern.open(FileAccess.get_file_as_bytes(GLASS), card):
		print("[toverlantaarn] off: ", lantern.why())
		return false
	_lantern = lantern
	return true


func _ready() -> void:
	# After everything that moves.
	process_priority = 10000
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	_mirror = Mirror.new(_lantern)
	_mirror.ask(Mirror.WIPE)
	_mirror.take_all(get_tree().root)
	get_tree().node_added.connect(_mirror.take)
	get_tree().node_removed.connect(_mirror.lose)
	_sheet = TextureRect.new()
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sheet.z_index = RenderingServer.CANVAS_ITEM_Z_MIN
	_sheet.texture = _picture
	add_child(_sheet)
	get_viewport().disable_3d = true


## An emitter begins anew: `GPUParticles3D.restart`, which has no signal.
func burst(emitter: GPUParticles3D) -> void:
	_mirror.burst(emitter)


## Where an emitter lays particles by hand: see `lay` in nabootsing.gd.
func lay(emitter: GPUParticles3D, places: PackedVector3Array) -> void:
	_mirror.lay(emitter, places)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_mirror.take)
	get_tree().node_removed.disconnect(_mirror.lose)
	get_viewport().disable_3d = false
	_let_go()


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_time += delta
	var size: Vector2i = get_tree().root.size.max(Vector2i(16, 16))
	var share := minf(sharpness, most_lines / float(size.y))
	var drawn := Vector2i(Vector2(size) * share)
	if size != _size:
		_let_go()
	var began := Time.get_ticks_usec()
	_mirror.tell()
	var told := Time.get_ticks_usec()
	_mirror.ask(Mirror.DRAW, [drawn.x, drawn.y, size.x, size.y, look], [_mirror.camera_row(camera, _time, delta).to_byte_array()])
	_lantern.finish()
	telling = (told - began) / 1000.0
	drawing = (Time.get_ticks_usec() - told) / 1000.0
	if size != _size:
		_size = size
		_borrow()


## Makes the lantern's picture a texture of Godot. Both have their own device on the
## same card, and this is the one piece of memory they share.
func _borrow() -> void:
	var godot := RenderingServer.get_rendering_device()
	var image: int = _lantern.lend(godot.get_driver_resource(RenderingDevice.DRIVER_RESOURCE_LOGICAL_DEVICE, RID(), 0))
	if image == 0:
		push_error("[toverlantaarn] Godot cannot take the picture on this card")
		return
	_shown = godot.texture_create_from_extension(RenderingDevice.TEXTURE_TYPE_2D, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,
			RenderingDevice.TEXTURE_SAMPLES_1, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT, image, _size.x, _size.y, 1, 1, 1)
	_picture.texture_rd_rid = _shown


func _let_go() -> void:
	_picture.texture_rd_rid = RID()
	if _shown.is_valid():
		RenderingServer.get_rendering_device().free_rid(_shown)
		_shown = RID()


## Milliseconds on the card, by the name of what took them.
func spent() -> Dictionary:
	var out := {}
	var marks: PackedFloat64Array = _lantern.spent()
	for i in range(1, marks.size()):
		var name: String = _lantern.spent_name(i)
		out[name] = out.get(name, 0.0) + marks[i] - marks[i - 1]
	return out
