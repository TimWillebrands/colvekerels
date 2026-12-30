extends "res://core/module.gd"
## Takes pictures of the level from fixed cameras and quits, to judge the
## level by eye. Added like any module, in a window (xvfb-run):
##
##   --with=baanfoto:res://tests/baan_shot_module.gd --baan-dir=/tmp/shots
##   --baan-shots=boven,markt     which shots (default: all of SHOTS)
##   --baan-cam=x,y,z:tx,ty,tz    one extra shot "eigen" from there to there
##   --baan-after=SECONDS         wait before the first shot (default 3)
##   --baan-hud=1                 keep the HUD in the pictures

## name -> [eye, target, fov]
const SHOTS := {
	"boven": [Vector3(0, 125, 8), Vector3(0, 0, 0.5), 50.0],
	"schuin": [Vector3(55, 48, 58), Vector3(-2, 0, -4), 55.0],
	"hof": [Vector3(14, 3, 14), Vector3(0, 1, 0), 70.0],
	# The korpshuis: its hall, its yard, the house from the yard's far wall.
	"zaal": [Vector3(0, 1.8, 15), Vector3(0, 3.5, -16), 72.0],
	"erf": [Vector3(23, 1.8, 24), Vector3(41, 0.8, 21), 72.0],
	"huis": [Vector3(47, 3.0, 30), Vector3(4, 13.0, -4), 72.0],
}


func _module_start() -> void:
	if ctx.headless:
		push_warning("[baanfoto] needs a window")
		return
	var folder := str(ctx.args.get("baan-dir", "/tmp"))
	var wanted: Array = SHOTS.keys()
	if ctx.args.has("baan-shots"):
		wanted = str(ctx.args["baan-shots"]).split(",")
	var shots := SHOTS.duplicate()
	if ctx.args.has("baan-cam"):
		var parts := str(ctx.args["baan-cam"]).split(":")
		var eye := parts[0].split_floats(",")
		var target := parts[1].split_floats(",")
		shots["eigen"] = [Vector3(eye[0], eye[1], eye[2]), Vector3(target[0], target[1], target[2]), 70.0]
		wanted = ["eigen"]
	await get_tree().create_timer(float(str(ctx.args.get("baan-after", 3.0)))).timeout
	if not ctx.args.has("baan-hud"):
		for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = false
	# Drawn by hand: a window that is covered, as on a desktop in use, is never drawn by itself.
	RenderingServer.render_loop_enabled = false
	var camera := Camera3D.new()
	camera.far = 600.0
	add_child(camera)
	for shot_name in wanted:
		if not shots.has(shot_name):
			continue
		var shot: Array = shots[shot_name]
		camera.fov = shot[2]
		camera.look_at_from_position(shot[0], shot[1], Vector3.UP if absf((shot[1] - shot[0]).normalized().y) < 0.99 else Vector3.FORWARD)
		camera.make_current()
		for i in 8:
			await get_tree().process_frame
			RenderingServer.force_draw(false)
		var path := "%s/%s.png" % [folder, shot_name]
		var error := get_viewport().get_texture().get_image().save_png(path)
		print("[baanfoto] %s: %s" % [path, error_string(error)])
	get_tree().quit(0)
