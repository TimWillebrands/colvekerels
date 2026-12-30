@tool
class_name Aanleg
extends Marker3D
## A row of spots where a build piece may stand, so players can build out from
## here: the edge of a quay, a platform, a jetty. The row runs along the
## marker's X axis, centred on it, `length` long, a spot every `spacing`
## metres. A piece on a spot faces the marker's +Z, so put the marker where
## the first piece should stand, its +Z pointing away from the firm side.
## A `Plein` offers the same row along each of its edges by itself.
##
## In group "aanleg": a module asks sockets() for the spots in the world, as
## sockets [{kind, fits, xf, twists, base}] (see slarp/bouwsels/passen.slarp).
## A spot is a socket of kind "top" pointing up; a piece's "voet" fits it.

const Kit = preload("res://bouwdoos/kit.gd")
const GROUP := &"aanleg"
const PREVIEW_MARK := &"aanleg"

## On: pieces may stand on the spots.
@export var offers := true:
	set(value):
		offers = value
		_refresh()
## The length of the row, in metres.
@export_range(0.5, 200.0, 0.5) var length := 8.0:
	set(value):
		length = value
		_refresh()
## Metres between spots: the width of the piece that should stand on them.
@export_range(0.5, 20.0, 0.25) var spacing := 2.0:
	set(value):
		spacing = value
		_refresh()


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_refresh()


func sockets() -> Array[Dictionary]:
	if not offers:
		return []
	return row(global_transform, length, spacing)


## The spots of a row through `xf` along its X axis, facing its +Z: as many as
## fit in `row_length`, centred.
static func row(xf: Transform3D, row_length: float, step: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	step = maxf(step, 0.1)
	var count := maxi(floori(row_length / step + 0.001), 1)
	var flat := Basis(Vector3.UP, atan2(xf.basis.z.x, xf.basis.z.z))
	# Turned like a deck's own "top" socket: +Z up, +Y forward.
	var up := flat * Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0))
	for index in count:
		var along := (index - (count - 1) * 0.5) * step
		out.append({
			"kind": &"top", "fits": [&"voet"], "twists": true,
			"xf": Transform3D(up, xf * Vector3(along, 0.0, 0.0)), "base": flat,
		})
	return out


## Small yellow dots on the spots, in the editor only.
func _refresh() -> void:
	if not Kit.is_edited() or not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(PREVIEW_MARK):
			remove_child(child)
			child.queue_free()
	if offers:
		add_child(preview(sockets(), global_transform), false, Node.INTERNAL_MODE_BACK)


## A node with a dot on each spot, placed under a node at `under`.
static func preview(spots: Array[Dictionary], under: Transform3D) -> Node3D:
	var holder := Node3D.new()
	holder.set_meta(PREVIEW_MARK, true)
	var dot := SphereMesh.new()
	dot.radius = 0.2
	dot.height = 0.4
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(1.0, 0.88, 0.54, 0.8)
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = ink
	for spot in spots:
		var mark := MeshInstance3D.new()
		mark.mesh = dot
		mark.position = under.affine_inverse() * (spot["xf"] as Transform3D).origin
		holder.add_child(mark)
	return holder
