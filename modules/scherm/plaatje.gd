extends Control
## A picture from modellen/plaatjes, or a wax seal with a letter while that
## picture does not exist yet. Pictures are looked for at run time, so new ones
## appear without touching this scene.

const FOLDER := "res://modellen/plaatjes/%s.png"

static var _cache: Dictionary = {}  # path -> Texture2D or null

## Grey when the thing is not available (locked, cannot afford).
@export var dimmed := false:
	set(value):
		dimmed = value
		_apply_dim()

@onready var _picture: TextureRect = $Beeld
@onready var _seal: TextureRect = $Zegel
@onready var _letter: Label = $Zegel/Letter


func _ready() -> void:
	resized.connect(_fit_letter)
	_fit_letter()


## `icon` is what a service handed out: a Texture2D, a res:// path or a name.
## `names` are picture names to try after it. `title` gives the seal's letter.
func show_for(icon: Variant, names: Array, title: String, tint: Color) -> void:
	var texture := find(icon, names)
	_picture.texture = texture
	_picture.visible = texture != null
	_seal.visible = texture == null
	_seal.self_modulate = tint
	_letter.text = title.substr(0, 1).to_upper() if title != "" else "?"
	# Dark ink on a light seal, light on a dark one.
	var light := tint.get_luminance() < 0.45
	_letter.add_theme_color_override(&"font_color", Color(0.957, 0.925, 0.839) if light else Color(0.169, 0.129, 0.094))
	_apply_dim()


static func find(icon: Variant, names: Array) -> Texture2D:
	if icon is Texture2D:
		return icon
	var tries: Array[String] = []
	var text := str(icon) if icon != null else ""
	if text.begins_with("res://"):
		tries.append(text)
	elif text != "":
		tries.append(FOLDER % text)
	for name: Variant in names:
		tries.append(FOLDER % str(name))
	for path in tries:
		if not _cache.has(path):
			_cache[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if _cache[path] != null:
			return _cache[path]
	return null


## Lets go of the pictures, when the match ends.
static func forget() -> void:
	_cache.clear()


func _fit_letter() -> void:
	_letter.add_theme_font_size_override(&"font_size", maxi(14, int(minf(size.x, size.y) * 0.5)))


func _apply_dim() -> void:
	if not is_node_ready():
		return
	modulate = Color(0.55, 0.53, 0.5, 0.85) if dimmed else Color.WHITE
