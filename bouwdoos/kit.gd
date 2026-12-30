@tool
extends RefCounted
## Shared helpers of the building kit. Every piece is made of boxes: one unit
## cube scaled to size, and one material per colour.
##
## Pieces build their boxes as internal children. Those are not saved in the
## scene and do not show in the scene dock; they are rebuilt from the piece's
## properties, in the editor and in the game alike.

const MARK := &"bouwsel"

## On while somebody works on the level in the workshop (docs/werkplaats.md). The module
## there switches it on before the level comes and off when it goes.
static var workshop := false


static var _unit_box: BoxMesh
static var _materials: Dictionary = {}


## Whether somebody is making the level now, in Godot's editor or in the workshop: then a
## piece follows every change around it, and shows what a player does not get to see.
static func is_edited() -> bool:
	return workshop or Engine.is_editor_hint()


static func material(color: Color, glow: bool) -> StandardMaterial3D:
	var key := "%s/%s" % [color.to_html(), glow]
	var found: StandardMaterial3D = _materials.get(key)
	if found != null:
		return found
	var made := StandardMaterial3D.new()
	made.albedo_color = color
	made.roughness = 0.9
	if glow:
		made.emission_enabled = true
		made.emission = color
		made.emission_energy_multiplier = 2.5
	_materials[key] = made
	return made


## Removes everything a piece built earlier.
static func clear(piece: Node) -> void:
	for child in piece.get_children(true):
		if child.has_meta(MARK):
			piece.remove_child(child)
			child.queue_free()


## A visible box. `center` and `size` are in the piece's own space.
static func box(piece: Node3D, center: Vector3, size: Vector3, color: Color, glow: bool = false) -> void:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
	var visual := MeshInstance3D.new()
	visual.mesh = _unit_box
	visual.position = center
	visual.scale = size
	visual.material_override = material(color, glow)
	visual.set_meta(MARK, true)
	piece.add_child(visual, false, Node.INTERNAL_MODE_BACK)


## A box to collide with. The piece must be a physics body. With `enabled`
## off the shape is there but nothing touches it.
static func solid(piece: CollisionObject3D, center: Vector3, size: Vector3, enabled: bool = true) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	collider.disabled = not enabled
	collider.set_meta(MARK, true)
	piece.add_child(collider, false, Node.INTERNAL_MODE_BACK)


## Makes a shape of a body in the tree solid, or not. It goes out and comes back,
## for that is what core/natuur.gd looks at.
static func switch(collider: CollisionShape3D, on: bool) -> void:
	collider.disabled = not on
	var body := collider.get_parent()
	if body != null:
		body.remove_child(collider)
		body.add_child(collider, false, Node.INTERNAL_MODE_BACK)
