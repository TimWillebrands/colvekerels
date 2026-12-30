extends "res://core/module.gd"
## Takes pictures of a level with hills and quits. As tests/baan_shot_module.gd,
## but every camera stands a height above the ground under it, so a shot keeps
## working when the land changes. In a window (xvfb-run):
##
##   --with=foto:res://tests/landschap_shot_module.gd --foto-dir=/tmp/shots
##   --foto-shots=wagen,kamp     which shots of this level (default: all)
##   --foto-cam=NAME:x,h,z:tx,th,tz[;NAME:...]   other shots; h above the ground
##   --foto-hud=1                keep the HUD in the pictures

## ruleset -> name -> [eye, target, fov]; y is metres above the ground there.
const SHOTS := {
	"duinen": {
		"boven": [Vector3(0, 118, 14), Vector3(0, 0, 0.5), 62.0],
		"wagen": [Vector3(66, 2.6, 13.5), Vector3(46, 1.5, -2), 72.0],
		"bos": [Vector3(37, 1.8, -13), Vector3(26, 2.0, -42), 72.0],
		"kam": [Vector3(4, 1.8, -25.5), Vector3(-38, 1.0, 4), 72.0],
		"kamp": [Vector3(-20, 2.0, 5), Vector3(-40, 3.5, 2), 72.0],
		"vallei": [Vector3(27, 1.8, 33), Vector3(-6, 1.5, 42), 72.0],
		"strand": [Vector3(-50, 1.8, 41), Vector3(-60, 1.0, -4), 72.0],
		"vergadering": [Vector3(-49.6, 1.5, 50.4), Vector3(-52, 0.6, 53.5), 72.0],
		"surf": [Vector3(7, 2.0, 15.6), Vector3(-22, 0.0, 33), 72.0],
	},
	"stroe": {
		"boven": [Vector3(0, 112, 14), Vector3(0, 0, 0.5), 62.0],
		"kerk": [Vector3(11.5, 1.8, 15.5), Vector3(8, 3.4, 0), 72.0],
		"dijk": [Vector3(-52, 1.8, -24), Vector3(-30, 1.0, -8), 72.0],
		"planken": [Vector3(26, 1.8, -51), Vector3(28, 1.0, -30), 72.0],
		"hoeve": [Vector3(-22, 1.8, 27), Vector3(-10, 2.0, 38), 72.0],
		"terp": [Vector3(38, 2.0, 24), Vector3(8, 4.0, 0), 72.0],
		"jas": [Vector3(-20.6, 1.7, -26), Vector3(-25.4, 0.7, -29.6), 72.0],
		"poel": [Vector3(-45, 1.8, 4), Vector3(-62, 0.0, 16), 72.0],
		"heilige": [Vector3(-8.8, 1.0, -36.6), Vector3(-10.2, 0.6, -39.2), 72.0],
	},
	"wiron": {
		"boven": [Vector3(0, 122, 14), Vector3(0, 0, 0.5), 62.0],
		"kade": [Vector3(-23, 1.8, -38), Vector3(-46, 3.6, -26), 72.0],
		"steiger": [Vector3(-54, 4.6, -31), Vector3(-10, 5.0, -24), 72.0],
		"kerkplein": [Vector3(47, 1.8, 12), Vector3(34, 5.0, -6), 72.0],
		"straat": [Vector3(-14, 1.8, -29), Vector3(20, 3.0, -28), 72.0],
		"haven": [Vector3(3, 2.4, 11), Vector3(-27, 3.5, 19), 72.0],
		"strand": [Vector3(-8, 1.8, 54), Vector3(-34, 3.0, 43), 72.0],
		"daken": [Vector3(16, 9.6, 36.6), Vector3(4, 2.0, -10), 72.0],
		"havendam": [Vector3(-54, 4.5, -43.6), Vector3(-26, 4.0, 4), 72.0],
		"muurpad": [Vector3(26, 5.8, 36), Vector3(60, 4.0, 28), 72.0],
	},
}


func _module_start() -> void:
	if ctx.headless:
		push_warning("[foto] needs a window")
		return
	var folder := str(ctx.args.get("foto-dir", "/tmp"))
	var level := str(ctx.args.get("ruleset", "")).get_file().get_basename()
	var shots: Dictionary = (SHOTS.get(level, {}) as Dictionary).duplicate()
	if ctx.args.has("foto-shots"):
		var wanted := str(ctx.args["foto-shots"]).split(",")
		for shot_name: String in shots.keys():
			if shot_name not in wanted:
				shots.erase(shot_name)
	if ctx.args.has("foto-cam"):
		shots.clear()
		for text in str(ctx.args["foto-cam"]).split(";"):
			var parts := text.split(":")
			var eye := parts[1].split_floats(",")
			var target := parts[2].split_floats(",")
			shots[parts[0]] = [Vector3(eye[0], eye[1], eye[2]), Vector3(target[0], target[1], target[2]), 72.0]
	await get_tree().create_timer(4.0).timeout
	if not ctx.args.has("foto-hud"):
		for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = false
	# Drawn by hand: a window that is covered, as on a desktop in use, is never drawn by itself.
	RenderingServer.render_loop_enabled = false
	var camera := Camera3D.new()
	camera.far = 900.0
	add_child(camera)
	for shot_name: String in shots:
		var shot: Array = shots[shot_name]
		camera.fov = shot[2]
		camera.look_at_from_position(_above_ground(shot[0]), _above_ground(shot[1]))
		camera.make_current()
		for i in 30:
			await get_tree().process_frame
			RenderingServer.force_draw(false)
		var path := "%s/%s.png" % [folder, shot_name]
		var error := get_viewport().get_texture().get_image().save_png(path)
		print("[foto] %s: %s, %d fps, %d draw calls, %dk triangles" % [path, error_string(error), Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	get_tree().quit(0)


func _above_ground(spot: Vector3) -> Vector3:
	for piece in get_tree().get_nodes_in_group("veld"):
		if piece.get("solid"):
			return Vector3(spot.x, piece.call("ground_at", spot) + spot.y, spot.z)
	return spot
