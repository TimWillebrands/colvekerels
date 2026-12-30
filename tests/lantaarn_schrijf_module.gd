extends "res://core/module.gd"
## Captures the commands that build a level in the lantern, for
## slarp/toverlantaarn/replay.slarp, and quits. Every camera of tests/landschap_shot_module.gd becomes a shot.
## Needs a window (xvfb-run):
##
##   --with=schrijf:res://tests/lantaarn_schrijf_module.gd --lantaarn-bal=/tmp/stroe.bal
##   --foto-cam=NAME:x,h,z:tx,th,tz[;NAME:...]   other shots; h above the ground

const SceneSync = preload("res://sfeer/toverlantaarn/scene_sync.gd")
const Lantern = preload("res://sfeer/toverlantaarn/toverlantaarn.gd")
const Shots = preload("res://tests/landschap_shot_module.gd")


func _module_start() -> void:
	var lantern := SlarpLantern.new()
	var shaders: String = Lantern.SHADERS[RenderingServer.get_current_rendering_driver_name()]
	if not lantern.open(FileAccess.get_file_as_bytes(shaders), PackedByteArray()):
		push_error("[schrijf] " + lantern.why())
		get_tree().quit(1)
		return
	await get_tree().create_timer(2.0).timeout
	var path := str(ctx.args.get("lantaarn-bal", "/tmp/level.bal"))
	var name_bytes := path.to_utf8_buffer()
	name_bytes.append(0)
	lantern.start_capture(name_bytes)
	var scene_sync := SceneSync.new(lantern)
	var begin := Time.get_ticks_msec()
	scene_sync.add_all(get_tree().root)
	scene_sync.sync()
	# A label is sent one frame after it was first seen.
	await get_tree().process_frame
	scene_sync.sync()
	print("[schrijf] synced in %d ms: %d instances, %d meshes, %d materials, %d lights" % [Time.get_ticks_msec() - begin, scene_sync._instances.size(),
			scene_sync._meshes.size(), scene_sync._materials.size(), scene_sync._lights.size()])
	for material: Material in scene_sync._materials:
		if scene_sync._materials[material].number < 0:
			print("[schrijf] unsupported material: ", (material as ShaderMaterial).shader.resource_path if material is ShaderMaterial else str(material))
	var level := str(ctx.args.get("ruleset", "")).get_file().get_basename()
	var shots: Dictionary = (Shots.SHOTS.get(level, {}) as Dictionary).duplicate()
	if ctx.args.has("foto-cam"):
		shots.clear()
		for text in str(ctx.args["foto-cam"]).split(";"):
			var parts := text.split(":")
			var eye := parts[1].split_floats(",")
			var target := parts[2].split_floats(",")
			shots[parts[0]] = [Vector3(eye[0], eye[1], eye[2]), Vector3(target[0], target[1], target[2]), 72.0]
	var camera := Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	var i := 0
	for shot_name: String in shots:
		var shot: Array = shots[shot_name]
		camera.fov = shot[2]
		camera.look_at_from_position(_above_ground(shot[0]), _above_ground(shot[1]))
		scene_sync.command(SceneSync.DRAW, [64, 64, 64, 64, 0], [scene_sync.camera_block(camera, 20.0, 1.0 / 60.0).to_byte_array()])
		print("[schrijf] shot %d: %s" % [i, shot_name])
		i += 1
	lantern.stop_capture()
	get_tree().quit(0)


func _above_ground(spot: Vector3) -> Vector3:
	if ctx.args.has("foto-vrij"):	# heights are those of the world
		return spot
	for piece in get_tree().get_nodes_in_group("veld"):
		if piece.get("solid"):
			return Vector3(spot.x, piece.call("ground_at", spot) + spot.y, spot.z)
	return spot
