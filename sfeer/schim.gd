extends RefCounted
## The see-through look of a thing that is not built yet: the tower or the piece in a
## player's hands. All of it wears one material, whose colour says whether it may stand:
##
##   const Schim = preload("res://sfeer/schim.gd")
##   var material := Schim.material()
##   Schim.dress(node, material)
##   material.albedo_color = Color(color, Schim.ALPHA)

const ALPHA := 0.5


static func material() -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	made.roughness = 1.0
	return made


## Gives `node` and all under it this material. It throws no shadow, has no fire and is
## in nobody's way.
static func dress(node: Node, look: Material) -> void:
	if node is Light3D:
		(node as Light3D).visible = false
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		geometry.material_override = look
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		dress(child, look)
