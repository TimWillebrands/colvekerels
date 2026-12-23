extends SceneTree
## Photographs one model the way the game lights it, to check it by eye.
## Run through tools/toon_model.sh.
##
## The model is read straight from the .glb, so it need not be imported yet,
## and dressed in the game's material (sfeer/model_materiaal.gd).
## Next to it stands a post as tall as a kolver, 1.8 m.

const Args = preload("res://core/args.gd")
const Materiaal = preload("res://sfeer/model_materiaal.gd")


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

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.62, 0.74, 0.86)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.76, 0.86)
	environment.ambient_light_energy = 0.75
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var sky := WorldEnvironment.new()
	sky.environment = environment
	root.add_child(sky)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(40.0), 0.0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)

	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.42, 0.6, 0.24)
	grass.roughness = 1.0
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * reach * 12.0
	plane.material = grass
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	root.add_child(ground)

	var coat := StandardMaterial3D.new()
	coat.albedo_color = Color(0.71, 0.28, 0.18)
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
