@tool
class_name Oefenpop
extends Marker3D
## A training dummy's post: a spirit that stands here instead of walking its
## road, to strike balls at and to try towers on. Put it on a `Pad`: it
## belongs to the road nearest to it and faces the way that road runs, so
## stand at the road's end to meet it head-on. Beaten, a fresh one stands here
## after `respawn_seconds`.
##
## Modules find it with arena.markers("oefenpop"). In the editor it shows as
## a pale figure with its kind above it.

const Kit = preload("res://bouwdoos/kit.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"oefenpop"

const PREVIEW_MARK := &"bouwsel"

## The kind of spirit, by its id in the spirits module: "kaasdief",
## "dwaallicht" or "bullebak".
@export var kind := "kaasdief":
	set(value):
		kind = value
		_refresh()
## Its health, as a factor on the kind's own. A high factor makes a dummy
## that outlasts a long test.
@export_range(0.1, 1000.0, 0.1) var hp_scale := 1.0:
	set(value):
		hp_scale = value
		_refresh()
## Seconds after it is beaten until a fresh one stands here.
@export_range(0.0, 120.0, 0.5) var respawn_seconds := 3.0
## On: a board at the post shows the numbers: health, the last hit, damage
## per second, the hardest hit and the total.
@export var board := true:
	set(value):
		board = value
		_refresh()
## Where the board hangs, from the post, in the post's own space.
@export var board_offset := Vector3(0.0, 3.2, 0.0):
	set(value):
		board_offset = value
		_refresh()


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


## Where the board hangs, in the world.
func board_position() -> Vector3:
	return global_transform * board_offset


## A pale figure and a label, in the editor only.
func _refresh() -> void:
	if not Kit.is_edited() or not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(PREVIEW_MARK):
			remove_child(child)
			child.queue_free()
	var figure := CapsuleMesh.new()
	figure.radius = 0.4
	figure.height = 1.8
	var ghost := StandardMaterial3D.new()
	ghost.albedo_color = Color(0.31, 0.84, 0.78, 0.45)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	figure.material = ghost
	var preview := MeshInstance3D.new()
	preview.mesh = figure
	preview.position = Vector3.UP * 0.9
	preview.set_meta(PREVIEW_MARK, true)
	add_child(preview, false, Node.INTERNAL_MODE_BACK)
	var label := Label3D.new()
	Opschrift.dress(label)
	label.text = kind if is_equal_approx(hp_scale, 1.0) else "%s ×%s" % [kind, String.num(hp_scale, 1)]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.008
	label.position = board_offset if board else Vector3.UP * 2.2
	label.set_meta(PREVIEW_MARK, true)
	add_child(label, false, Node.INTERNAL_MODE_BACK)
