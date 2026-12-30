@tool
class_name Geestenbron
extends Marker3D
## A source of spirits for a training ground: while it runs, a spirit of
## `kind` sets out every `interval` seconds, with no wave or match around it.
## It feeds the road (`Pad`) nearest to it, from that road's start; put it
## there, so the level shows where they come from. Several sources may feed
## one road.
##
## Modules find it with arena.markers("geestenbron"). In the editor it shows
## as a disc with its kind and pace above it.

const Kit = preload("res://bouwdoos/kit.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")

const GROUP := &"geestenbron"

const PREVIEW_MARK := &"bouwsel"

## The kind of spirit, by its id in the spirits module: "kaasdief",
## "dwaallicht" or "bullebak".
@export var kind := "kaasdief":
	set(value):
		kind = value
		_refresh()
## Seconds between one spirit and the next.
@export_range(0.2, 120.0, 0.1) var interval := 2.5:
	set(value):
		interval = value
		_refresh()
## Their health, as a factor on the kind's own.
@export_range(0.1, 1000.0, 0.1) var hp_scale := 1.0
## On: it runs as soon as the level is there. Off: it waits until the players
## switch the sources on.
@export var runs_at_start := false


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


## A disc on the ground and a label, in the editor only.
func _refresh() -> void:
	if not Kit.is_edited() or not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(PREVIEW_MARK):
			remove_child(child)
			child.queue_free()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.2
	disc.bottom_radius = 1.2
	disc.height = 0.05
	var ghost := StandardMaterial3D.new()
	ghost.albedo_color = Color(0.31, 0.84, 0.78, 0.45)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material = ghost
	var preview := MeshInstance3D.new()
	preview.mesh = disc
	preview.position = Vector3.UP * 0.05
	preview.set_meta(PREVIEW_MARK, true)
	add_child(preview, false, Node.INTERNAL_MODE_BACK)
	var label := Label3D.new()
	Opschrift.dress(label)
	label.text = "bron: %s, elke %s s" % [kind, String.num(interval, 1)]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.008
	label.position = Vector3.UP * 1.6
	label.set_meta(PREVIEW_MARK, true)
	add_child(label, false, Node.INTERNAL_MODE_BACK)
