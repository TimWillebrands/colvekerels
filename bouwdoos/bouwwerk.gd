@tool
class_name Bouwwerk
extends Marker3D
## A build piece that stands in the level from the start: a deck, a ramp, a
## launcher, stairs, a zipline. The building module stands the piece of this
## `kind` here when the level loads. Players join their own pieces to it and
## may remove it, unless it is `fixed`. The marker's origin is the piece's: the middle of its
## footprint, on the ground or on what it stands on, its front facing +Z. A
## deck on a deck stands 1 m higher; a zipline pole on a deck 0.5 m.
##
## A piece with two ends (a zipline) has its first end here and its second at
## `far`, in this marker's own space.
##
## In group "bouwwerk": a module reads `kind` and the marker's place and asks
## far_end() for the second end. The game shows the piece itself; the editor
## shows `editor_model`, or the model of this kind's name from modellen/.

const Kit = preload("res://bouwdoos/kit.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"bouwwerk"

const PREVIEW_MARK := &"bouwsel"

## The kind of piece, by its id in the building module: "vlonder", "trap",
## "ladder", "springplank", "tokkelbaan", "glijbaan", "glijbaan_afdaling",
## "glijbaan_bocht" or "glijbaan_aanloop".
@export var kind := "vlonder":
	set(value):
		kind = value
		_refresh()
## Where the second end stands, from this one, for a piece with two ends.
## Zero for a piece with one.
@export var far := Vector3.ZERO:
	set(value):
		far = value
		_refresh()
## Part of the level: no player can take it down with X.
@export var fixed := false
## What the editor shows here when no model in modellen/ has this kind's name
## (a zipline shows its pole: tokkelpaal.glb). Looks only.
@export var editor_model: PackedScene:
	set(value):
		editor_model = value
		_refresh()


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


## The second end in the world, or null for a piece with one end.
func far_end() -> Variant:
	if far.is_zero_approx():
		return null
	return global_transform * Transform3D(Basis.IDENTITY, far)


## The piece's model at each end and a line between them, in the editor only.
func _refresh() -> void:
	if not Kit.is_edited() or not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(PREVIEW_MARK):
			remove_child(child)
			child.queue_free()
	var scene := editor_model
	var path := "res://modellen/%s.glb" % kind
	if scene == null and ResourceLoader.exists(path):
		scene = load(path) as PackedScene
	var ends: Array[Vector3] = [Vector3.ZERO]
	if not far.is_zero_approx():
		ends.append(far)
	for at in ends:
		var shown: Node3D
		if scene != null:
			shown = scene.instantiate() as Node3D
		if shown == null:
			var stand_in := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(2.0, 0.5, 2.0)
			stand_in.mesh = box
			stand_in.position = Vector3.UP * 0.25
			shown = Node3D.new()
			shown.add_child(stand_in)
		shown.position = at
		shown.set_meta(PREVIEW_MARK, true)
		add_child(shown, false, Node.INTERNAL_MODE_BACK)
	var label := Label3D.new()
	Opschrift.dress(label)
	label.text = kind
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.position = Vector3.UP * 3.0
	label.set_meta(PREVIEW_MARK, true)
	add_child(label, false, Node.INTERNAL_MODE_BACK)
