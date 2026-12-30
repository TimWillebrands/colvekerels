extends Node
## Renders the 3D world with the lantern, our own renderer (slarp/toverlantaarn/), instead
## of Godot. Godot keeps the window, the HUD and all other 2D: the image of the lantern lies
## behind that as one texture, where otherwise the lens (`sfeer/lens.tscn`) lies.
##
## `sfeer/beeld/beeld.gd` adds this node when the chosen Beeldstand has `lantern` on.
## `can()` says whether it works on this computer; where it does not, Godot keeps rendering.
## Whether Godot can import the texture shows only when there is one; see `_import_texture`.

const SceneSync = preload("res://sfeer/toverlantaarn/scene_sync.gd")
const GROUP := &"toverlantaarn"
## GPU times are collected over this many frames, and their median decides whether to change
## the resolution.
const SAMPLE_FRAMES := 30
## Below this share of `most_time` there is headroom for a higher resolution, once it was so
## PATIENCE times in a row. It is far enough under 1 that the step up does not have to be
## undone.
const HEADROOM := 0.72
const PATIENCE := 6
## The shader packs, by the rendering driver of Godot. With any other driver it cannot
## import the texture of the lantern.
const SHADERS: Dictionary[String, String] = {
	"vulkan": "res://addons/toverlantaarn/bin/toverlantaarn.spirv",
	"metal": "res://addons/toverlantaarn/bin/toverlantaarn.metal",
}

## One for as long as the game runs: it owns the GPU resources.
static var _lantern: RefCounted
static var _tried := false
## Whether a readback showed that Godot sees the right pixels in the imported texture.
static var _import_verified := false
## The render height in lines that the GPU has time for (dynamic resolution). It is static,
## so the next level starts with what this one found.
static var _lines := 4320.0

## The render scale and its limits; see Beeldstand.
var sharpness := 1.0
var most_lines := 2160
var most_time := 0.0
var least_lines := 720
## A debug view: the numbers in shaders/tonemap.comp.
var debug_view := 0
## CPU milliseconds of this frame: syncing the scene, and recording and waiting for the GPU.
var sync_time := 0.0
var draw_time := 0.0

var _sync: SceneSync
var _screen: TextureRect
var _screen_texture := Texture2DRD.new()
## The texture of the lantern as Godot imported it, and Godot's own copy, which is what it
## shows.
var _shared := RID()
var _copy_texture := RID()
var _size := Vector2i.ZERO
var _time := 0.0
var _gpu_samples: Array[float] = []
var _fast_samples := 0


## Opens the lantern on the first call. False when this computer cannot run it.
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
	var gpu_name := RenderingServer.get_video_adapter_name().to_utf8_buffer()
	gpu_name.append(0)
	if not lantern.open(FileAccess.get_file_as_bytes(SHADERS[driver]), gpu_name):
		print("[toverlantaarn] off: ", lantern.why())
		return false
	_lantern = lantern
	return true


func _ready() -> void:
	# After everything that moves.
	process_priority = 10000
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	_sync = SceneSync.new(_lantern)
	_sync.command(SceneSync.CLEAR)
	_sync.add_all(get_tree().root)
	get_tree().node_added.connect(_sync.add)
	get_tree().node_removed.connect(_sync.remove)
	_screen = TextureRect.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.z_index = RenderingServer.CANVAS_ITEM_Z_MIN
	_screen.texture = _screen_texture
	add_child(_screen)
	get_viewport().disable_3d = true


## Mirrors `GPUParticles3D.restart`, which has no signal.
func restart(emitter: GPUParticles3D) -> void:
	_sync.restart(emitter)


## Mirrors `GPUParticles3D.emit_particle`: see `emit_at` in scene_sync.gd.
func emit_at(emitter: GPUParticles3D, positions: PackedVector3Array) -> void:
	_sync.emit_at(emitter, positions)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_sync.add)
	get_tree().node_removed.disconnect(_sync.remove)
	get_viewport().disable_3d = false
	_release_texture()


func _process(delta: float) -> void:
	_time += delta
	# A window that is covered or minimised shows nothing, so then the GPU rests. Whoever draws
	# by hand (`force_draw`) wants the image anyway.
	if RenderingServer.render_loop_enabled and not DisplayServer.window_can_draw():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var size: Vector2i = get_tree().root.size.max(Vector2i(16, 16))
	var render_size := _render_size(size)
	if size != _size:
		_release_texture()
	var start := Time.get_ticks_usec()
	_sync.sync()
	var synced := Time.get_ticks_usec()
	_sync.command(SceneSync.DRAW, [render_size.x, render_size.y, size.x, size.y, debug_view], [_sync.camera_block(camera, _time, delta).to_byte_array()])
	_lantern.wait_frame()
	sync_time = (synced - start) / 1000.0
	draw_time = (Time.get_ticks_usec() - synced) / 1000.0
	if size != _size:
		_size = size
		_import_texture()
	if _copy_texture.is_valid():
		_copy()


## The render size for a window of this size.
func _render_size(size: Vector2i) -> Vector2i:
	var most := minf(size.y * sharpness, most_lines)
	if most_time <= 0.0:
		return Vector2i(Vector2(size) * most / size.y)
	_adjust_lines(most)
	# In steps of 8, the size of a workgroup: every change resets the shadow history.
	var lines := snappedf(clampf(_lines, minf(least_lines, most), most), 8.0)
	return Vector2i(Vector2(size) * minf(lines, most) / size.y)


func _adjust_lines(most: float) -> void:
	var gpu_time: float = _lantern.gpu_time()
	if gpu_time > 0.0:
		_gpu_samples.append(gpu_time)
	if _gpu_samples.size() < SAMPLE_FRAMES:
		return
	# The first samples may still be from before the last change.
	var recent := _gpu_samples.slice(SAMPLE_FRAMES / 3)
	recent.sort()
	var gpu_load: float = recent[recent.size() / 2] / most_time
	_gpu_samples.clear()
	_lines = clampf(_lines, minf(least_lines, most), most)
	_fast_samples = _fast_samples + 1 if gpu_load < HEADROOM else 0
	if gpu_load > 1.0:
		_lines *= clampf(sqrt(1.0 / gpu_load), 0.7, 0.95)
	elif _fast_samples >= PATIENCE:
		_fast_samples = 0
		_lines *= 1.08


## Imports the final image of the lantern as a texture of Godot. With Vulkan both have their
## own device on the same GPU, and this is the one piece of memory they share. With Metal
## they have one device, and from here on the lantern submits to Godot's queue. On Windows
## Godot does not enable the device extensions that this needs, so the first time we read
## the texture back to see whether it worked.
func _import_texture() -> void:
	var godot := RenderingServer.get_rendering_device()
	var image: int = _lantern.export_texture(godot.get_driver_resource(RenderingDevice.DRIVER_RESOURCE_LOGICAL_DEVICE, RID(), 0),
			godot.get_driver_resource(RenderingDevice.DRIVER_RESOURCE_COMMAND_QUEUE, RID(), 0))
	if image != 0:
		_shared = godot.texture_create_from_extension(RenderingDevice.TEXTURE_TYPE_2D, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,
				RenderingDevice.TEXTURE_SAMPLES_1, RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT, image, _size.x, _size.y, 1, 1, 1)
		var format := RDTextureFormat.new()
		format.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
		format.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM)
		format.add_shareable_format(RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB)
		format.width = _size.x
		format.height = _size.y
		format.usage_bits = (RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
				| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT)
		_copy_texture = godot.texture_create(format, RDTextureView.new())
		if not _import_verified:
			_copy()
			_import_verified = _lantern.texture_matches(godot.texture_get_data(_copy_texture, 0))
	if image == 0 or not _import_verified:
		print("[toverlantaarn] off: Godot cannot import the texture on this GPU")
		_release_texture()
		_lantern = null   # so `can()` is false from now on, and this node is freed
		get_tree().call_group(&"beeld", &"lay")
		return
	_screen_texture.texture_rd_rid = _copy_texture


## Godot cannot show the imported texture itself: it creates an image view of it that Vulkan
## does not allow, and reading its pixels stops the GPU (4.8). The copy costs too little to
## measure in the frame time.
func _copy() -> void:
	RenderingServer.get_rendering_device().texture_copy(_shared, _copy_texture, Vector3.ZERO, Vector3.ZERO, Vector3(_size.x, _size.y, 1), 0, 0, 0, 0)


## The lantern releases the exported texture at the next `export_texture`, and not here:
## Godot may still have to submit the copy of this frame.
func _release_texture() -> void:
	_screen_texture.texture_rd_rid = RID()
	if _shared.is_valid():
		var godot := RenderingServer.get_rendering_device()
		godot.free_rid(_copy_texture)
		godot.free_rid(_shared)
		_copy_texture = RID()
		_shared = RID()


## GPU milliseconds of each pass, by its label.
func gpu_times() -> Dictionary:
	var out := {}
	var timestamps: PackedFloat64Array = _lantern.timestamps()
	for i in range(1, timestamps.size()):
		var name: String = _lantern.timestamp_label(i)
		out[name] = out.get(name, 0.0) + timestamps[i] - timestamps[i - 1]
	return out
