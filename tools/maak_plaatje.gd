extends SceneTree
## Renders a picture of one or more models for the interface: transparent
## background, the game's warm light, seen at three quarters. Run through
## tools/maak_plaatje.slarp.
##
##   --out=PATH                     the PNG to write
##   --part=NAME[@X,Y,Z[,TURN]]     modellen/NAME.glb, moved to X,Y,Z and turned TURN
##                                  degrees around Z; repeat for a base with its head.
##                                  A NAME that ends in .tscn is that scene
##   --nodes=ID,ID --face=N         whose player a part that shows its player (a
##                                  kolver's doll, modules/kolvers/pop.gd) is of:
##                                  the nodes of the growth web they took
##   --size=PIXELS --yaw=DEG --pitch=DEG
##   --zoom=TIMES --look=SHARE      this many times nearer (1), looking at this
##                                  share of the height (0.5): a doll's top half
##                                  is --zoom=2 --look=0.75

const Args = preload("res://core/args.gd")
const WEB := "res://modules/aanwas/groeiweb.tres"
const Materiaal = preload("res://sfeer/model_materiaal.gd")

## Rendered this many times larger and scaled down, for clean edges.
const OVERSAMPLE := 3


func _initialize() -> void:
	var args := Args.parse(OS.get_cmdline_user_args())
	var target := str(args.get("out", ""))
	var size := int(str(args.get("size", 256)))
	var yaw := deg_to_rad(float(str(args.get("yaw", 35.0))))
	var pitch := deg_to_rad(float(str(args.get("pitch", 24.0))))
	var zoom := maxf(float(str(args.get("zoom", 1.0))), 0.01)
	var look := float(str(args.get("look", 0.5)))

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
		if made.has_method(&"show_traits"):
			var held := str(args.get("nodes", "")).split(",", false)
			var web := load(WEB) as Groeiweb
			for id in held:
				if web.nodes.all(func(knoop: Webknoop) -> bool: return knoop.id != id):
					push_error("[plaatje] the web has no node '%s'" % id)
					quit(1)
					return
			var traits := web.traits_of(held)
			traits["face"] = int(str(args.get("face", 1)))
			made.call(&"show_traits", traits)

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
	middle.y = bounds.position.y + bounds.size.y * look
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
	camera.size = extent * 2.0 * 1.08 / zoom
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
	var model: Node3D
	if part_name.ends_with(".tscn"):
		var scene := load(part_name) as PackedScene
		model = scene.instantiate() as Node3D if scene != null else null
	else:
		var path := part_name if part_name.begins_with("/") else "res://modellen/%s.glb" % part_name
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) == OK:
			model = document.generate_scene(state) as Node3D
			if model != null:
				# Read straight from the .glb, so dress it as the import does.
				Materiaal.dress(model)
	if model == null:
		push_error("[plaatje] cannot read '%s'" % part_name)
		return null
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
		if not (node as Node3D).visible:
			return AABB()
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
