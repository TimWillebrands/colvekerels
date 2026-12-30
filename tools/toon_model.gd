extends SceneTree
## Photographs one model the way the game lights it, to check it by eye:
## at night, under the moon and beside one fire. Run through tools/toon_model.slarp.
##
## The model is read straight from the .glb, so it need not be imported yet,
## and dressed in the game's material (sfeer/model_materiaal.gd).
## Next to it stands a post as tall as a kolver, 1.8 m.

const Args = preload("res://core/args.gd")
const Materiaal = preload("res://sfeer/model_materiaal.gd")
const Palet = preload("res://sfeer/palet.gd")


func _initialize() -> void:
	var args := Args.parse(OS.get_cmdline_user_args())
	var source := str(args.get("model", ""))
	var target := str(args.get("out", ""))
	var yaw := deg_to_rad(float(str(args.get("yaw", 35.0))))
	var pitch := deg_to_rad(float(str(args.get("pitch", 22.0))))

	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(source, state)
	if error != OK or target == "":
		push_error("[toon] cannot read '%s' (%s), or no --out" % [source, error_string(error)])
		quit(1)
		return
	var model := document.generate_scene(state) as Node3D
	# Read straight from the .glb, so dress it as the import does.
	Materiaal.dress(model)
	root.add_child(model)

	var bounds := _bounds(model, Transform3D.IDENTITY)
	var reach := maxf(bounds.size.length(), 1.0)
	var middle := bounds.get_center()

	# The stage: a wet yard at night, under the moon and beside one fire, as the
	# game lights a model (docs/design.md); or `--licht=werk`, a grey workshop
	# light with nothing to hide a shape.
	var night := str(args.get("licht", "nacht")) != "werk"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.035, 0.05, 0.09) if night else Color(0.42, 0.45, 0.5)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.3, 0.42, 0.8) if night else Color(0.8, 0.82, 0.86)
	environment.ambient_light_energy = 0.55 if night else 1.1
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.ssao_enabled = true
	environment.glow_enabled = true
	environment.glow_intensity = 0.5
	environment.glow_hdr_threshold = 1.1
	if night:
		environment.fog_enabled = true
		environment.fog_light_color = Color(0.06, 0.09, 0.17)
		environment.fog_density = 0.012
	var sky := WorldEnvironment.new()
	sky.environment = environment
	root.add_child(sky)

	var moon := DirectionalLight3D.new()
	moon.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(150.0 if night else 40.0), 0.0)
	moon.light_color = Color(0.6, 0.74, 1.0) if night else Color(1.0, 0.96, 0.9)
	moon.light_energy = 1.3 if night else 1.2
	moon.shadow_enabled = true
	root.add_child(moon)
	if night:
		var fire := OmniLight3D.new()
		fire.light_color = Palet.BARNSTEEN
		# A hat stands a hand from the fire and a house ten paces: the same
		# flame would burn the one white and leave the other dark.
		fire.light_energy = clampf(reach * 2.4, 2.0, 9.0)
		fire.omni_range = reach * 2.2 + 3.0
		fire.omni_attenuation = 1.4
		fire.shadow_enabled = true
		fire.position = middle + Basis(Vector3.UP, yaw) * Vector3(reach * 0.5, reach * 0.3, reach * 0.6)
		root.add_child(fire)

	var mud := StandardMaterial3D.new()
	mud.albedo_color = Color(0.17, 0.15, 0.12) if night else Color(0.4, 0.38, 0.34)
	mud.roughness = 0.55 if night else 1.0
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * reach * 12.0
	plane.material = mud
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	root.add_child(ground)

	var coat := StandardMaterial3D.new()
	coat.albedo_color = Palet.LAKROOD
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.5, 1.8, 0.3)
	post_mesh.material = coat
	var post := MeshInstance3D.new()
	post.mesh = post_mesh
	post.position = Vector3(bounds.end.x + 0.9, 0.9, middle.z)
	root.add_child(post)

	var camera := Camera3D.new()
	camera.fov = 40.0
	root.add_child(camera)
	var away := Basis(Vector3.UP, yaw) * (Basis(Vector3.RIGHT, -pitch) * Vector3.BACK)
	camera.look_at_from_position(middle + away * reach * 1.9, middle)
	camera.current = true

	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var saved := root.get_texture().get_image().save_png(target)
	print("[toon] %s, %.2f x %.2f x %.2f m, saved %s: %s" % [
		source.get_file(), bounds.size.x, bounds.size.y, bounds.size.z, target, error_string(saved)])
	quit(0 if saved == OK else 1)


func _bounds(node: Node, parent_space: Transform3D) -> AABB:
	var space := parent_space
	if node is Node3D:
		space = parent_space * (node as Node3D).transform
	var found := AABB()
	var any := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		found = space * (node as MeshInstance3D).mesh.get_aabb()
		any = true
	for child in node.get_children():
		var inner := _bounds(child, space)
		if inner.size != Vector3.ZERO:
			found = inner if not any else found.merge(inner)
			any = true
	return found
