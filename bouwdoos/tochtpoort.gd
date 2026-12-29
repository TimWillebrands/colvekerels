@tool
class_name Tochtpoort
extends Model
## A gate to a chapter of the campaign: a brick gate with doors. Strike a ball
## through its doorway, or stand in it for a moment, and the party sets out.
## Its front, with the sign, faces +Z.
##
## Type the id of a chapter in `chapter`; the list offers the ones of the
## campaigns in veldtochten/. Leave it empty for the gate that leads back to
## the hub. A gate knows no module: whoever runs the campaign finds it with
## arena.markers("tochtpoort"), asks crossed() and covers(), and says what is
## on the sign and whether the doors stand open. Until then they are shut.
##
## The model may have a node "Deuren": the doors, solid and in sight while the
## gate is shut.

const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"tochtpoort"
const CAMPAIGNS := "res://veldtochten"
const DOORS := "Deuren"

## The id of the chapter behind this gate. Empty: back to the hub.
@export var chapter := "":
	set(value):
		chapter = value
		_show_preview()
		update_configuration_warnings()
## The opening a ball goes through and a kolver stands in, in metres: how wide,
## and how high from the ground.
@export var doorway := Vector2(3.0, 2.9)
## How far before and behind the doors a kolver still stands in the doorway,
## in metres.
@export_range(0.3, 5.0, 0.1) var doorstep := 1.1
## How long a kolver stands in the doorway before that counts as asking.
@export_range(0.2, 10.0, 0.1) var hold_seconds := 1.5

@export_group("Sign")
## The middle of the sign, from the gate, in the gate's own space.
@export var board_offset := Vector3(0.0, 4.25, 0.66):
	set(value):
		board_offset = value
		_place_sign()
## The widest a line on the sign gets, in metres; a longer one gets smaller
## letters.
@export_range(0.5, 20.0, 0.1) var board_width := 3.7:
	set(value):
		board_width = value
		_place_sign()
@export_range(8, 256) var title_size := 112:
	set(value):
		title_size = value
		_place_sign()
@export_range(8, 256) var line_size := 62:
	set(value):
		line_size = value
		_place_sign()
## Another font for the title. Empty: the small caps of the paper look.
@export var title_font: Font:
	set(value):
		title_font = value
		_place_sign()
## Another font for the second line. Empty: that of the paper look.
@export var font: Font:
	set(value):
		font = value
		_place_sign()
@export var title_color := Color("f4ecd6")
## The colour of the second line while the gate is open, while its chapter is
## won, while it waits for another chapter, and while it cannot be used.
@export var open_color := Color("ffb84a")
@export var won_color := Color("9fd18b")
@export var locked_color := Color("b9b2a2")
@export var closed_color := Color("d98a6f")

@export_group("Light")
## The lamplight before an open gate; a shut one has none.
@export var light_color := Color("ffb84a")
@export_range(0.0, 16.0, 0.1) var light_energy := 4.0
@export_range(1.0, 30.0, 0.5) var light_range := 9.0
@export var light_offset := Vector3(0.0, 2.6, 1.6)

const PIXEL := 0.005

var _title: Label3D
var _line: Label3D
var _light: OmniLight3D
var _doors: Node3D
var _door_shape: CollisionShape3D
var _state := &"closed"


func _init() -> void:
	if model == null:
		model = load("res://modellen/tochtpoort.glb")


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	super()
	_show_preview()


## Whether something that went from `from` to `to`, in the world, went through
## the doorway.
func crossed(from: Vector3, to: Vector3) -> bool:
	var a := to_local(from)
	var b := to_local(to)
	if (a.z < 0.0) == (b.z < 0.0):
		return false
	var at := a.lerp(b, a.z / (a.z - b.z))
	return absf(at.x) <= doorway.x * 0.5 and at.y >= 0.0 and at.y <= doorway.y


## Whether a point in the world lies in the doorway, or on its doorstep.
func covers(point: Vector3) -> bool:
	var at := to_local(point)
	return absf(at.x) <= doorway.x * 0.5 and absf(at.z) <= doorstep and at.y >= -0.5 and at.y <= doorway.y


## Writes the sign and sets the doors. `state`: &"open" and &"won" stand open;
## &"locked" (waits for another chapter) and &"closed" (cannot be used) are shut.
func show_sign(title: String, line: String, state: StringName) -> void:
	_state = state
	if _title == null:
		return
	_title.text = title
	_line.text = line
	_title.modulate = title_color
	_place_sign()
	_line.modulate = {
		&"open": open_color, &"won": won_color, &"locked": locked_color,
	}.get(state, closed_color)
	var opened := is_open()
	_light.visible = opened
	if _doors != null:
		_doors.visible = not opened
	if _door_shape != null and _door_shape.disabled != opened:
		Kit.switch.call_deferred(_door_shape, not opened)


func is_open() -> bool:
	return _state == &"open" or _state == &"won"


## The model with its triangles as Model makes them, but the doors apart, and
## the sign and the light.
func _rebuild() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	_doors = null
	_door_shape = null
	if model != null:
		var visual := model.instantiate()
		visual.set_meta(Kit.MARK, true)
		add_child(visual, false, Node.INTERNAL_MODE_BACK)
		_doors = visual.find_child(DOORS, true, false) as Node3D
		if solid:
			var leaves := PackedVector3Array()
			var frame := PackedVector3Array()
			if _doors != null:
				# Out of the model while the frame is measured.
				var holder := _doors.get_parent()
				_collect(_doors, _space_of(holder, visual), leaves)
				holder.remove_child(_doors)
				_collect(visual, Transform3D.IDENTITY, frame)
				holder.add_child(_doors)
			else:
				_collect(visual, Transform3D.IDENTITY, frame)
			_add_shape(frame)
			_door_shape = _add_shape(leaves)
	_title = _make_label(Opschrift.HEADING, title_size)
	_line = _make_label(Opschrift.TEXT, line_size)
	_light = OmniLight3D.new()
	_light.light_color = light_color
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.position = light_offset
	_light.distance_fade_enabled = true
	_light.set_meta(Kit.MARK, true)
	add_child(_light, false, Node.INTERNAL_MODE_BACK)
	_place_sign()
	_show_preview()


## Where `node` lies in this piece's own space; `top` is the model's root.
func _space_of(node: Node, top: Node) -> Transform3D:
	var space := Transform3D.IDENTITY
	while node != null:
		if node is Node3D:
			space = (node as Node3D).transform * space
		if node == top:
			break
		node = node.get_parent()
	return space


func _add_shape(faces: PackedVector3Array) -> CollisionShape3D:
	if faces.is_empty():
		return null
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.set_meta(Kit.MARK, true)
	add_child(collider, false, Node.INTERNAL_MODE_BACK)
	return collider


func _make_label(style: StringName, size: int) -> Label3D:
	var label := Label3D.new()
	label.pixel_size = PIXEL
	label.font_size = size
	Opschrift.dress(label, style)
	label.set_meta(Kit.MARK, true)
	add_child(label, false, Node.INTERNAL_MODE_BACK)
	return label


## The title above the middle of the sign, the line under it.
func _place_sign() -> void:
	if _title == null:
		return
	_title.font = title_font if title_font != null else Opschrift.THEME.get_font(&"font", Opschrift.HEADING)
	_line.font = font if font != null else Opschrift.THEME.get_font(&"font", Opschrift.TEXT)
	_title.position = board_offset
	_line.position = board_offset
	_title.font_size = _fitting(_title, title_size)
	_line.font_size = _fitting(_line, line_size)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# The title takes the upper part of the sign.
	_title.position.y -= title_size * PIXEL * 0.12
	_line.position.y -= title_size * PIXEL * 0.12


func _fitting(label: Label3D, size: int) -> int:
	var wide := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * PIXEL
	return size if wide <= board_width else maxi(int(size * board_width / wide), 1)


# --- in the editor ---------------------------------------------------------

## What the sign says until someone runs a campaign: the chapter this gate is
## for. The doors are left open in the editor, so the doorway shows.
func _show_preview() -> void:
	if _title == null or not Engine.is_editor_hint():
		if _title != null and _title.text == "":
			show_sign("", "", _state)
		return
	if chapter == "":
		show_sign("Terug", "naar de thuisbasis van de veldtocht", &"open")
		return
	var campaign := _campaign_with(chapter)
	if campaign == null:
		show_sign(chapter, "onbekend hoofdstuk", &"closed")
		return
	var entry: Resource = campaign.call(&"chapter", chapter)
	show_sign(str(entry.get(&"title")), str(entry.get(&"place")), &"closed" if campaign.call(&"fault_of", chapter) != "" else &"open")


func _get_configuration_warnings() -> PackedStringArray:
	if chapter == "":
		return []
	var campaign := _campaign_with(chapter)
	if campaign == null:
		return ["No campaign in %s has a chapter '%s'. The gate stays shut." % [CAMPAIGNS, chapter]]
	var fault := str(campaign.call(&"fault_of", chapter))
	return ["The gate to '%s' stays shut: %s." % [chapter, fault]] if fault != "" else []


## The inspector offers the chapters there are; any other text may be typed.
func _validate_property(property: Dictionary) -> void:
	if property["name"] != "chapter" or not Engine.is_editor_hint():
		return
	var ids: PackedStringArray = []
	for campaign in _campaigns():
		for entry: Resource in campaign.get(&"chapters"):
			if entry != null:
				ids.append(str(entry.get(&"id")))
	property["hint"] = PROPERTY_HINT_ENUM_SUGGESTION
	property["hint_string"] = ",".join(ids)


func _campaign_with(id: String) -> Resource:
	for campaign in _campaigns():
		if campaign.call(&"chapter", id) != null:
			return campaign
	return null


func _campaigns() -> Array[Resource]:
	var found: Array[Resource] = []
	for file in ResourceLoader.list_directory(CAMPAIGNS):
		if file.ends_with(".tres"):
			var campaign := load(CAMPAIGNS.path_join(file))
			if campaign != null and campaign.has_method(&"fault_of"):
				found.append(campaign)
	return found
