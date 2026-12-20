extends SceneTree
## Renders a picture of one or more models for the interface: transparent
## background, the game's warm light, seen at three quarters. Run through
## tools/maak_plaatje.sh.
##
##   --out=PATH                     the PNG to write
##   --part=NAME[@X,Y,Z[,TURN]]     modellen/NAME.glb, moved to X,Y,Z and turned TURN
##                                  degrees around Z; repeat for a base with its head
##   --size=PIXELS --yaw=DEG --pitch=DEG

const Args = preload("res://core/args.gd")

## Rendered this many times larger and scaled down, for clean edges.
const OVERSAMPLE := 3


func _initialize() -> void:
	var args := Args.parse(OS.get_cmdline_user_args())
	var target := str(args.get("out", ""))
	var size := int(str(args.get("size", 256)))
	var yaw := deg_to_rad(float(str(args.get("yaw", 35.0))))
	var pitch := deg_to_rad(float(str(args.get("pitch", 24.0))))

	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * size * OVERSAMPLE
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var subject := Node3D.new()
	viewport.add_child(subject)
	for part: Variant in Args.list(args, "part"):
		var made := _part(str(part))
		if made == null:
			quit(1)
			return
		subject.add_child(made)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.82, 0.9)
	environment.ambient_light_energy = 0.85
	var sky := WorldEnvironment.new()
	sky.environment = environment
	viewport.add_child(sky)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38.0), yaw + deg_to_rad(40.0), 0.0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.25
	viewport.add_child(sun)

	var bounds := _bounds(subject, Transform3D.IDENTITY)
	var middle := bounds.get_center()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	var away := Basis(Vector3.UP, yaw) * (Basis(Vector3.RIGHT, -pitch) * Vector3.BACK)
	var reach := maxf(bounds.size.length(), 0.2)
	camera.look_at_from_position(middle + away * reach * 3.0, middle)
	camera.far = reach * 8.0
	# Fit what the camera sees of the box, with a little air around it.
	var extent := 0.0
	for corner in 8:
		var seen := camera.transform.affine_inverse() * bounds.get_endpoint(corner)
		extent = maxf(extent, maxf(absf(seen.x), absf(seen.y)))
	camera.size = extent * 2.0 * 1.08
	camera.current = true

	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	var saved := image.save_png(target)
	print("[plaatje] saved %s: %s" % [target, error_string(saved)])
	quit(0 if saved == OK else 1)


func _part(text: String) -> Node3D:
	var at := text.find("@")
	var part_name := text if at < 0 else text.substr(0, at)
	var path := part_name if part_name.begins_with("/") else "res://modellen/%s.glb" % part_name
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_error("[plaatje] cannot read '%s'" % path)
		return null
	var model := document.generate_scene(state) as Node3D
	if at >= 0:
		var numbers := text.substr(at + 1).split_floats(",")
		if numbers.size() >= 3:
			model.position = Vector3(numbers[0], numbers[1], numbers[2])
		if numbers.size() >= 4:
			model.rotation.z = deg_to_rad(numbers[3])
	return model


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
