extends Node
## Draws the 3D world with the lantern, our own renderer (slarp/toverlantaarn/),
## instead of Godot. Godot keeps the window, the HUD and everything that is not
## drawn: the lantern's picture lies behind its 2D as one texture, where otherwise
## the lens (`sfeer/lens.tscn`) lies.
##
## `sfeer/beeld/beeld.gd` adds this node when the chosen Beeldstand has `lantern`
## on. `can()` says whether it works on this computer; where it does not, Godot
## goes on drawing. Whether Godot can take the picture shows only when there is one;
## see `_borrow`.

const Mirror = preload("res://sfeer/toverlantaarn/nabootsing.gd")
const GROUP := &"toverlantaarn"
## Pictures between two looks at whether the card keeps up: the middle one of them counts.
const LOOK_EVERY := 30
## Below this share of `most_time` there is room for more lines, once it was so for PATIENCE
## looks in a row. Far enough under 1 that the step up does not have to be taken back.
const ROOM := 0.72
const PATIENCE := 6
## The shaders, by how Godot draws. Any other way it cannot take the lantern's picture.
const GLASS: Dictionary[String, String] = {
	"vulkan": "res://addons/toverlantaarn/bin/toverlantaarn.glas",
	"metal": "res://addons/toverlantaarn/bin/toverlantaarn.metaal",
}

## One for as long as the game runs: it holds the graphics card.
static var _lantern: RefCounted
static var _tried := false
## Whether Godot was seen to find the lantern's picture in what it borrowed.
static var _proven := false
## How many lines the card has time for, so a next level begins with what this one found.
static var _lines := 4320.0

## The share of the window's pixels that is drawn, at most and at least; see Beeldstand.
var sharpness := 1.0
var most_lines := 2160
var most_time := 0.0
var least_lines := 720
## Shows one part of the light by itself: the numbers in glas/beeld.comp.
var look := 0
## Milliseconds this frame took here: telling the lantern what changed, and
## waiting for its picture.
var telling := 0.0
var drawing := 0.0

var _mirror: Mirror
var _sheet: TextureRect
var _picture := Texture2DRD.new()
## The lantern's picture as Godot has it, and Godot's own copy, which is what it shows.
var _lent := RID()
var _shown := RID()
var _size := Vector2i.ZERO
var _time := 0.0
var _costs: Array[float] = []
var _easy := 0


## Opens the lantern the first time. False when this computer cannot use it.
static func can() -> bool:
	if _tried:
		return _lantern != null
	_tried = true
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists(&"SlarpLantern"):
		return false
	var driver := RenderingServer.get_current_rendering_driver_name()
	if driver != ("metal" if OS.get_name() == "macOS" else "vulkan"):
		print("[toverlantaarn] off: Godot draws with ", driver, " here")
		return false
	var lantern: RefCounted = ClassDB.instantiate(&"SlarpLantern")
	var card := RenderingServer.get_video_adapter_name().to_utf8_buffer()
	card.append(0)
	if not lantern.open(FileAccess.get_file_as_bytes(GLASS[driver]), card):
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
	_time += delta
	# A window that is covered or put away does not show anything, so then the card rests. Who
	# draws by hand (`force_draw`) wants the picture anyway.
	if RenderingServer.render_loop_enabled and not DisplayServer.window_can_draw():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var size: Vector2i = get_tree().root.size.max(Vector2i(16, 16))
	var drawn := _drawn(size)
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
	if _shown.is_valid():
		_copy()


## How large the world is drawn for a window of this size.
func _drawn(size: Vector2i) -> Vector2i:
	var most := minf(size.y * sharpness, most_lines)
	if most_time <= 0.0:
		return Vector2i(Vector2(size) * most / size.y)
	_look_at_cost(most)
	# In steps of 8, the size of a group on the card: every change begins the shadows anew.
	var lines := snappedf(clampf(_lines, minf(least_lines, most), most), 8.0)
	return Vector2i(Vector2(size) * minf(lines, most) / size.y)


func _look_at_cost(most: float) -> void:
	var cost: float = _lantern.cost()
	if cost > 0.0:
		_costs.append(cost)
	if _costs.size() < LOOK_EVERY:
		return
	# The first ones may still be from before the last change.
	var late := _costs.slice(LOOK_EVERY / 3)
	late.sort()
	var share: float = late[late.size() / 2] / most_time
	_costs.clear()
	_lines = clampf(_lines, minf(least_lines, most), most)
	_easy = _easy + 1 if share < ROOM else 0
	if share > 1.0:
		_lines *= clampf(sqrt(1.0 / share), 0.7, 0.95)
	elif _easy >= PATIENCE:
		_easy = 0
		_lines *= 1.08


## Makes the lantern's picture a texture of Godot. With Vulkan both have their own device
## on the same card, and this is the one piece of memory they share. With Metal they have
## one device, and from here on the lantern sends its commands down Godot's queue. Godot does
## not ask its device for what this needs on Windows, so the first time we look whether it
## worked.
func _borrow() -> void:
	var godot := RenderingServer.get_rendering_device()
	var image: int = _lantern.lend(godot.get_driver_resource(RenderingDevice.DRIVER_RESOURCE_LOGICAL_DEVICE, RID(), 0),
			godot.get_driver_resource(RenderingDevice.DRIVER_RESOURCE_COMMAND_QUEUE, RID(), 0))
	if image != 0:
		_lent = godot.texture_create_from_extension(RenderingDevice.TEXTURE_TYPE_2D, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,
				RenderingDevice.TEXTURE_SAMPLES_1, RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT, image, _size.x, _size.y, 1, 1, 1)
		var format := RDTextureFormat.new()
		format.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
		format.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM)
		format.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB)
		format.width = _size.x
		format.height = _size.y
		format.usage_bits = (RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
				| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT)
		_shown = godot.texture_create(format, RDTextureView.new())
		if not _proven:
			_copy()
			_proven = _lantern.same(godot.texture_get_data(_shown, 0))
	if image == 0 or not _proven:
		print("[toverlantaarn] off: Godot cannot take the picture on this card")
		_let_go()
		_lantern = null   # so `can()` is false from now on, and this node goes
		get_tree().call_group(&"beeld", &"lay")
		return
	_picture.texture_rd_rid = _shown


## Godot cannot show the lent picture itself: it makes a view of it that Vulkan does not
## allow, and reading its pixels stops the card (4.8). The copy costs too little to
## find back in the time of a frame.
func _copy() -> void:
	RenderingServer.get_rendering_device().texture_copy(_lent, _shown, Vector3.ZERO, Vector3.ZERO, Vector3(_size.x, _size.y, 1), 0, 0, 0, 0)


## The lantern takes the picture back at the next `lend`, and not here: Godot may still
## have to send the copy of this frame to the card.
func _let_go() -> void:
	_picture.texture_rd_rid = RID()
	if _lent.is_valid():
		var godot := RenderingServer.get_rendering_device()
		godot.free_rid(_shown)
		godot.free_rid(_lent)
		_shown = RID()
		_lent = RID()


## Milliseconds on the card, by the name of what took them.
func spent() -> Dictionary:
	var out := {}
	var marks: PackedFloat64Array = _lantern.spent()
	for i in range(1, marks.size()):
		var name: String = _lantern.spent_name(i)
		out[name] = out.get(name, 0.0) + marks[i] - marks[i - 1]
	return out
