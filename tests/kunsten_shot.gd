extends "res://core/module.gd"
## Pictures of the arts of getting about in a real level, and of the five
## classes bare and with their three masters, to check by eye. Needs a window
## (use xvfb-run):
##
##   godot --path . --resolution 1600x900 -- --solo --ruleset=duinen \
##     --with=kunsten:res://modules/kunsten/kunsten.tscn \
##     --with=shot:res://tests/kunsten_shot.gd --kunsten-shot=/tmp/kunsten
##
## Saves PREFIX_pols1..4.png (a vault from the side), PREFIX_eigen1..2.png (the
## same through the player's own eyes), PREFIX_rit.png (on a ball),
## PREFIX_duizel.png (dazed), and PREFIX_kaal.png, _vol.png and _rug.png (the
## classes side by side). --kunsten-draai=DEG turns the kolver where it stands;
## --kunsten-poppen takes only the classes.

const CLASSES: Array[String] = ["mepper", "bezweerder", "hardrijder", "foerier", "bouwkundige"]

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var crouch := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": false, "crouch": crouch, "sprint": false}


var _prefix := ""
var _brain := ScriptedBrain.new()
var _camera: Camera3D
var _me: Node3D
## Where the camera stands from the kolver, right and up and back; or fixed.
var _from := Vector3(5.0, 0.8, -1.0)
var _follow := true


func _module_start() -> void:
	_prefix = str(ctx.args.get("kunsten-shot", ""))
	if _prefix == "" or ctx.headless:
		push_warning("[kunsten_shot] needs --kunsten-shot=PREFIX and a window")
		return
	var kolvers := ctx.service(&"kolvers")
	while kolvers.local_kolver() == null or kolvers.local_kolver().figure() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	_brain.yaw = _me.yaw + deg_to_rad(float(str(ctx.args.get("kunsten-draai", 0.0))))
	kolvers.set_local_brain(_brain)
	var own := get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_camera.fov = 45.0
	add_child(_camera)
	_camera.make_current()
	var classes := ctx.service(&"classes")
	if classes != null:
		classes.request_class("mepper")
	await _wait(1.0)
	for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	if not ctx.args.has("kunsten-poppen"):
		await _arts_in_sight(own)
	await _classes()
	print("[kunsten_shot] done")
	get_tree().quit()


func _arts_in_sight(own: Camera3D) -> void:
	var arts := ctx.service(&"arts")
	var me := ctx.net.local_id()
	var home := _me.global_transform
	_camera.make_current()
	arts.vault()
	for shot: Array in [["pols1", 0.14], ["pols2", 0.12], ["pols3", 0.22], ["pols4", 0.35]]:
		await _wait(shot[1])
		await _save(shot[0])
	await _wait(5.0)
	_me.call(&"teleport", home)
	own.make_current()
	await _wait(0.5)
	arts.vault()
	await _wait(0.12)
	await _save("eigen1")
	await _wait(0.25)
	await _save("eigen2")
	await _wait(2.0)
	_camera.make_current()
	_me.call(&"teleport", home)
	ctx.service(&"mods").set_source(me, &"shot", {"kunst.balrijden": 1.0})
	_brain.crouch = true
	await _wait(0.6)
	ctx.service(&"stroke").request_strike("drijf", 0.3)
	await _wait(0.6)
	await _save("rit")
	_brain.crouch = false
	await _wait(3.0)
	_me.call(&"teleport", home)
	_from = Vector3(0.6, 0.6, -3.0)
	ctx.bus.emit(&"kolver.dazed", {"peer": me, "seconds": 3.0, "by": 0})
	await _wait(0.8)
	await _save("duizel")
	_me.call(&"teleport", home)


func _classes() -> void:
	var web: Groeiweb = load("res://modules/aanwas/groeiweb.tres")
	var masters: Array = web.nodes.filter(func(n: Webknoop) -> bool: return n.size == "meester").map(func(n: Webknoop) -> String: return n.id)
	_me.visible = false
	_follow = false
	var ahead := Basis(Vector3.UP, _brain.yaw)
	var middle := _me.global_position + ahead * Vector3(0, 0, -3.5)
	# A fire beside the camera: the dolls stand with their backs to the lamps.
	var fire := OmniLight3D.new()
	fire.light_color = Color("ffb84a")
	fire.light_energy = 5.0
	fire.omni_range = 14.0
	fire.shadow_enabled = true
	add_child(fire)
	fire.global_position = middle + ahead * Vector3(-2.5, 2.4, 4.6)
	var dolls: Array[Node3D] = []
	for index in CLASSES.size():
		var kind := CLASSES[index]
		var doll := (load("res://modules/kolvers/figuren/%s.tscn" % kind) as PackedScene).instantiate() as Node3D
		add_child(doll)
		# The dolls' front is +Z: toward the camera.
		doll.global_transform = Transform3D(ahead, middle + ahead * Vector3((index - 2) * 1.45, 0, 0))
		dolls.append(doll)
	var nearest := func(kind: String) -> Array:
		masters.sort_custom(func(a: String, b: String) -> bool: return web.route(kind, a).size() < web.route(kind, b).size())
		return masters.slice(0, 3)
	for look: Array in [["kaal", false, 0.0], ["vol", true, 0.0], ["zij", true, -70.0], ["rug", true, 180.0]]:
		for index in dolls.size():
			var held: Array = []
			if look[1]:
				for id: String in nearest.call(CLASSES[index]):
					held.append_array(web.route(CLASSES[index], id))
			var traits := web.traits_of(held)
			traits["face"] = index + 5
			dolls[index].call(&"show_traits", traits)
			dolls[index].global_basis = ahead * Basis(Vector3.UP, deg_to_rad(look[2]))
		_camera.global_position = middle + ahead * Vector3(0, 1.45, 5.4)
		_camera.look_at(middle + Vector3.UP * 0.95)
		await _wait(1.2)
		await _save(look[0])


func _process(_delta: float) -> void:
	if _camera == null or _me == null or not _follow:
		return
	var target: Vector3 = _me.global_position + Vector3.UP * 1.1
	_camera.global_position = target + Basis(Vector3.UP, _brain.yaw) * _from
	_camera.look_at(target)


func _save(what: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s_%s.png" % [_prefix, what]
	var error := get_viewport().get_texture().get_image().save_png(path)
	print("[kunsten_shot] %s: %s" % [path, error_string(error)])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
