extends "res://core/module.gd"
## Pictures of a kolver's figure doing everything it can, to check by eye.
## Needs a window (use xvfb-run):
##
##   godot --path . --resolution 1600x900 -- --solo --ruleset=res://tests/oefenspel.tscn \
##     --with=shot:res://tests/figuur_shot.gd --figuur-shot=/tmp/figuur --figuur-ambacht=bouwkundige
##
## Saves PREFIX_<beat>.png for every beat: sta, ren, zij (running sideways),
## terug (backwards), lucht, hurk, sluip, span (wound up), slag1..3, bouw1..2,
## and PREFIX_eigen.png, the wind-up through the player's own camera.
## --figuur-yaw=DEG turns the camera around the kolver (0 is from the front).
## --figuur-eigen takes every picture through the player's own camera.

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false
	var crouch := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": crouch, "sprint": false}


var _prefix := ""
var _brain := ScriptedBrain.new()
var _camera: Camera3D
var _own: Camera3D
var _me: Node3D
var _orbit := 0.0


func _module_start() -> void:
	_prefix = str(ctx.args.get("figuur-shot", ""))
	if _prefix == "" or ctx.headless:
		push_warning("[figuur_shot] needs --figuur-shot=PREFIX and a window")
		return
	_orbit = deg_to_rad(float(str(ctx.args.get("figuur-yaw", 35.0))))
	var kolvers := ctx.service(&"kolvers")
	var classes := ctx.service(&"classes")
	var me := ctx.net.local_id()
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	_brain.yaw = _me.yaw
	kolvers.set_local_brain(_brain)
	if classes != null:
		classes.request_class(str(ctx.args.get("figuur-ambacht", "mepper")))
	while _me.figure() == null:
		await get_tree().physics_frame
	_own = get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_camera.fov = 40.0
	add_child(_camera)
	if ctx.args.has("figuur-eigen"):
		# Follow nothing: _own stays the camera, and "span" is taken twice.
		_camera.queue_free()
		_camera = _own
	_camera.make_current()

	await _beat("sta", 1.2)
	_brain.move = Vector2(0, 1)
	await _beat("ren", 0.8)
	_brain.move = Vector2(1, 0)
	await _beat("zij", 0.7)
	_brain.move = Vector2(0, -1)
	await _beat("terug", 0.7)
	_brain.move = Vector2(0, 1)
	_brain.jump = true
	await _beat("lucht", 0.45)
	_brain.jump = false
	_brain.move = Vector2.ZERO
	_brain.crouch = true
	await _beat("hurk", 1.0)
	_brain.move = Vector2(0, 1)
	await _beat("sluip", 0.9)
	_brain.move = Vector2.ZERO
	_brain.crouch = false
	await get_tree().create_timer(0.5).timeout

	ctx.bus.emit(&"stroke.windup", {"peer": me, "charge": 1.0})
	await _beat("span", 0.6)
	_own.make_current()
	await _beat("eigen", 0.1)
	_camera.make_current()
	ctx.bus.emit(&"stroke.windup", {"peer": me, "charge": 0.0})
	var stroke := ctx.service(&"stroke")
	if stroke != null:
		stroke.request_strike(stroke.current_kind(), 1.0)
	else:
		kolvers.gesture(me, &"slag")
	await _beat("slag1", 0.07)
	await _beat("slag2", 0.07)
	await _beat("slag3", 0.12)
	await get_tree().create_timer(0.8).timeout
	kolvers.gesture(me, &"bouw")
	await _beat("bouw1", 0.2)
	await _beat("bouw2", 0.12)
	print("[figuur_shot] done")
	get_tree().quit(0)


func _process(_delta: float) -> void:
	if _camera == null or _me == null or _camera == _own:
		return
	# In front of the kolver, turned by --figuur-yaw around it.
	var target: Vector3 = _me.global_position + Vector3.UP * 0.95
	var forward := Basis(Vector3.UP, _me.yaw + _orbit) * Vector3.FORWARD
	_camera.global_position = target + forward * 5.2 + Vector3.UP * 0.7
	_camera.look_at(target)


func _beat(beat: String, seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png("%s_%s.png" % [_prefix, beat])
	if error != OK:
		push_error("[figuur_shot] cannot save %s: %s" % [beat, error_string(error)])
