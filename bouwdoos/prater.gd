@tool
class_name Prater
extends Node3D
## Something that talks, anywhere in a level or under a model: a voice of the
## orchestra (modules/muziek/stemmen) that says its lines, with the words
## above it as they are said. It speaks when a kolver comes near, when a ball
## strikes it, or when somebody calls speak(). Looks and sound only, and every
## peer hears it for itself, in the same words.
##
## A piece of a level has no context. The module "muziek" comes by its group,
## "prater", and tells it whom to talk through: heed(). Without that module, or
## before it came by, the line is shown whole.

const Kit = preload("res://bouwdoos/kit.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")

## What the inspector suggests; tests/babbel_module.gd holds them against the
## lists of the node Babbel in modules/muziek/muziek.tscn. Any other id works too.
const VOICES := "vat,voorzitter,buurvrouw,dwaallicht,zoemer,voorzanger,ratelaar,foet,oudste,notulist,smid,nixen,heldin,mannen"
const MOODS := "gewoon,blij,boos,bang,droef,plechtig,dronken,geheimzinnig,spottend,fluister,prevel,grom,schreeuw,duister,voluit,brul"

enum Wanneer {
	## A kolver comes within `near`.
	NADERT,
	## A ball comes within `reach`.
	GERAAKT,
	## Only when speak() is called.
	GEROEPEN,
}

## What it says, one line after the other, and round again. {boos} in a line
## changes the mood from there, {} changes it back.
@export var lines: PackedStringArray = ["Wie daar?"]:
	set(value):
		lines = value
		_preview()
## Whose voice it has: an id from modules/muziek/stemmen. Empty: the first there is.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, VOICES) var voice: StringName = &"vat"
## An id from modules/muziek/gemoederen. Empty: the words of the line decide.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, MOODS) var mood: StringName = &""
@export var when := Wanneer.NADERT:
	set(value):
		when = value
		_listen()
## How near a kolver must come. It speaks again once everybody has been out of
## this circle.
@export_range(0.5, 40.0, 0.5, "suffix:m") var near := 5.0
## Where a ball counts as a hit.
@export_range(0.2, 5.0, 0.1, "suffix:m") var reach := 1.3
## The least time between the end of one line and the start of the next.
@export_range(0.0, 120.0, 0.5, "suffix:s") var rest_seconds := 3.0

@export_group("Caption")
## The words above it.
@export var caption := true:
	set(value):
		caption = value
		_preview()
## Where they hang, from this node.
@export var caption_at := Vector3(0.0, 0.6, 0.0):
	set(value):
		caption_at = value
		_preview()
@export_range(16, 128) var caption_size := 44:
	set(value):
		caption_size = value
		_preview()
## Metres a line of it may be wide.
@export_range(0.5, 10.0, 0.1, "suffix:m") var caption_width := 2.6:
	set(value):
		caption_width = value
		_preview()
## How long they stay when all is said.
@export_range(0.0, 10.0, 0.1, "suffix:s") var linger_seconds := 1.4
## Seconds a line stands there where nobody can say it.
@export_range(0.5, 20.0, 0.1, "suffix:s") var silent_seconds := 2.8

const PIXEL := 0.006

var _music: Object        # the service "music", while there is one
var _praat: Praat
var _label: Label3D
var _shown := ""          # the caption, broken into lines
var _left := 0.0          # seconds the caption still stands when nobody talks
var _rested := 0.0        # seconds until it may speak again by itself
var _next := 0
var _met := false         # a kolver is near


func _init() -> void:
	add_to_group(&"prater")


func _ready() -> void:
	_listen()
	_preview()


func _exit_tree() -> void:
	hush()


## The module "muziek" comes by: whom to talk through and where the kolvers are.
func heed(music: Object, places: Array[Vector3]) -> void:
	_music = music
	if when != Wanneer.NADERT:
		return
	var here := global_position
	var met := places.any(func(at: Vector3) -> bool: return at.distance_squared_to(here) <= near * near)
	if met and not _met and not _can_start():
		return   # they are met once it is ready for them
	if met and not _met:
		speak()
	_met = met


## Where a ball strikes it, and what that does: see modules/ballen.
func ear() -> Vector3:
	return global_position


func strike() -> void:
	if _can_start():
		speak()


## Says a text, or its next line. It cuts itself short.
func speak(text := "") -> void:
	if text == "":
		if lines.is_empty():
			return
		text = lines[_next % lines.size()]
		_next += 1
	hush()
	set_process(true)
	if not is_instance_valid(_music):
		_write(_bare(text))
		_left = silent_seconds
		_show(_shown.length())
		return
	_praat = _music.call(&"say", text, voice, {"from": self, "mood": mood})
	_write(_praat.text)
	_left = linger_seconds
	_show(0)


func hush() -> void:
	if _praat != null and is_instance_valid(_music):
		_music.call(&"hush", _praat)
	_praat = null
	_left = 0.0
	_clear()


func is_talking() -> bool:
	return _praat != null and _praat.is_playing()


## How open its mouth is, 0..1: for whoever gives it a face.
func mouth() -> float:
	return _praat.mouth() if _praat != null else 0.0


## What it is saying, or has just said: the whole line. Empty when it is silent.
func remark() -> String:
	return _shown.replace("\n", " ") if _left > 0.0 else ""


## The part of that line which has been heard.
func said() -> String:
	return remark().left(_praat.heard()) if _praat != null else remark()


func _can_start() -> bool:
	return not is_talking() and _rested <= 0.0


func _process(delta: float) -> void:
	if is_talking():
		_rested = rest_seconds
		_show(_praat.heard())
		return
	_rested = maxf(_rested - delta, 0.0)
	if _left > 0.0:
		if _praat != null and _praat.at >= _praat.seconds:
			_show(_shown.length())
		_left = maxf(_left - delta, 0.0)
		if _left <= 0.0:
			_clear()
	if _left <= 0.0 and _rested <= 0.0:
		_praat = null
		set_process(false)


func _listen() -> void:
	if when == Wanneer.GERAAKT:
		add_to_group(&"balbel")
	else:
		remove_from_group(&"balbel")


# --- the caption -------------------------------------------------------------

func _make_label() -> void:
	if _label == null:
		_label = Label3D.new()
		_label.set_meta(Kit.MARK, true)
		add_child(_label, false, Node.INTERNAL_MODE_BACK)
	_label.font_size = caption_size
	Opschrift.dress(_label)
	_label.pixel_size = PIXEL
	_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_label.position = caption_at
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM


## A text without what is for the voice alone, for where nobody divides it: the
## tags of the moods there are, and the stars around a word.
static func _bare(text: String) -> String:
	var tag := RegEx.create_from_string("\\{(%s)?\\}" % MOODS.replace(",", "|"))
	var star := RegEx.create_from_string("(?<![\\p{L}\\p{N}*])\\*+([^*\\s](?:[^*\\n]*[^*\\s])?)\\*+")
	return star.sub(tag.sub(text, "", true), "$1", true)


## Breaks a line to the width there is. The words are set from the left of the
## whole, so none of them moves while the rest is still to come.
func _write(text: String) -> void:
	_shown = text
	if not caption:
		return
	_make_label()
	var font := _label.font
	var widest := caption_width / PIXEL
	var begin := 0
	var space := -1
	for i in text.length() + 1:
		if i < text.length() and text[i] != " ":
			continue
		if space > begin and font.get_string_size(text.substr(begin, i - begin), HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size).x > widest:
			_shown[space] = "\n"
			begin = space + 1
		space = i
	var size := font.get_multiline_string_size(_shown, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_size)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.offset = Vector2(-size.x * 0.5, 0.0)


func _show(count: int) -> void:
	if _label == null or not caption:
		return
	# Every line that is still to come keeps its place. A label gives no height
	# to an empty last line, but it does to a blank.
	_label.text = _shown.left(count) + "\n\u00a0".repeat(_shown.count("\n", count) if count < _shown.length() else 0)
	_label.visible = count > 0


func _clear() -> void:
	if _label != null:
		_label.visible = false


## In the editor its first line hangs there, to put it in its place.
func _preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if not caption or lines.is_empty():
		_clear()
		return
	_write(_bare(lines[0]))
	_show(_shown.length())
