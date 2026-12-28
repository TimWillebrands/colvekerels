extends "res://core/module.gd"
## Pictures of the towers, to check them by eye. Needs a window (xvfb-run):
##
##   godot --path . -- --solo --ruleset=res://tests/oefenkaal.tscn --level=res://tests/oefenbaan.tscn \
##       --with=torens:res://modules/torens/torens.tscn --with=shot:res://tests/torens_shot.gd \
##       --torens-shot=vuur --shot=/tmp/vuur.png [--shot-after=14]
##
##   --torens-shot=goed     build mode, the ghost on open ground
##   --torens-shot=fout     build mode, the ghost on the road
##   --torens-shot=steiger  a tower in its scaffold, one finished beside it
##   --torens-shot=kijk     looking at a tower: its ring and the sell text
##   --torens-shot=vuur     all three towers working on spirits
##   --torens-shot=wind     a windmill blowing stand-in spirits back
##   --torens-shot=soorten  the kinds in --torens-soorten=a,b,c in a row
##   --torens-shot=rij      the three finished towers in a row, from the front
##   --shot-burst=N         N pictures a quarter second apart: PATH_0.png ...
## Add the real spirits with --with=geesten:res://modules/geesten/geesten.tscn;
## without them stand-in spirits are drawn as cyan balls.

const NepGeesten = preload("res://tests/torens_nep_geesten.gd")

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := -0.3

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


var _brain := StillBrain.new()
var _fake: NepGeesten
var _fake_bodies: Dictionary = {}


func _module_start() -> void:
	if ctx.headless:
		push_warning("[torens_shot] needs a window")
		return
	_run()


func _physics_process(delta: float) -> void:
	if _fake == null:
		return
	_fake.tick(delta)
	for id: int in _fake_bodies.keys():
		if not _fake.spirits.has(id):
			(_fake_bodies[id] as Node).queue_free()
			_fake_bodies.erase(id)
	for id: int in _fake.spirits:
		if not _fake_bodies.has(id):
			var ball := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.45
			sphere.height = 0.9
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("4fd6c8")
			sphere.material = material
			ball.mesh = sphere
			add_child(ball)
			_fake_bodies[id] = ball
		(_fake_bodies[id] as Node3D).global_position = _fake.position_of(id)


func _run() -> void:
	var towers := ctx.service(&"towers")
	var kolvers := ctx.service(&"kolvers")
	var arena := ctx.service(&"arena")
	var mods := ctx.service(&"mods")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null or arena.markers(&"pad").is_empty():
		await get_tree().physics_frame
	var pad: Node = arena.markers(&"pad")[0]
	var real := ctx.service(&"mobs")
	if real == null:
		_fake = NepGeesten.new(pad)
		ctx.provide(&"mobs", _fake)
	await _ticks(10)
	var scene := str(ctx.args.get("torens-shot", "vuur"))
	var after := float(str(ctx.args.get("shot-after", 3.0)))
	var me := ctx.net.local_id()

	var d := 32.0
	var side: Vector3 = pad.side_at(d)
	var road: Vector3 = pad.point_at(d)
	var near: Vector3 = road + side * (pad.width * 0.5 + 3.0)
	var far: Vector3 = road - side * (pad.width * 0.5 + 3.0)
	match scene:
		"goed", "fout":
			var aim_at: Vector3 = near + side * 4.0 if scene == "goed" else road
			var stand: Vector3 = aim_at + side * 7.0 + pad.forward_at(d) * 3.0
			_stand(kolvers, stand)
			_look(stand, aim_at, 1.55)
			if scene == "goed":
				mods.set_source(me, &"shot", {"bouw.tempo": 200.0})
				await _build(towers, kolvers, "pijltoren", far + pad.forward_at(d) * 5.0, stand)
				_stand(kolvers, stand)
			await _ticks(20)
			towers.select("ijspegeltoren" if scene == "goed" else "pijltoren")
		"steiger":
			var stand: Vector3 = road + side * 14.0
			_stand(kolvers, stand)
			mods.set_source(me, &"shot", {"bouw.tempo": 200.0})
			await _build(towers, kolvers, "windmolen", near + pad.forward_at(d) * 3.5, stand)
			mods.set_source(me, &"shot", {"bouw.tempo": -0.8})
			await _build(towers, kolvers, "pijltoren", near - pad.forward_at(d) * 1.5, stand)
			_look(stand, near, 2.5)
			after = maxf(after, 9.0)
		"kijk":
			mods.set_source(me, &"shot", {"bouw.tempo": 200.0})
			var stand: Vector3 = near + side * 7.0
			await _build(towers, kolvers, "ijspegeltoren", near, stand)
			_stand(kolvers, stand)
			_look(stand, near + Vector3.UP * 1.0, 1.55)
		"rij":
			mods.set_source(me, &"shot", {"bouw.tempo": 200.0})
			var along: Vector3 = pad.forward_at(d)
			var stand: Vector3 = near + side * 11.0
			await _build(towers, kolvers, "pijltoren", near - along * 4.0, stand)
			await _build(towers, kolvers, "windmolen", near, stand)
			await _build(towers, kolvers, "ijspegeltoren", near + along * 4.0, stand)
			_stand(kolvers, stand)
			_look(stand, near + Vector3.UP * 1.5, 1.55)
		"soorten":
			# Any towers in a row, fed and at work on what comes down the road.
			mods.set_source(me, &"shot", {"bouw.tempo": 200.0})
			var along: Vector3 = pad.forward_at(d)
			var stand: Vector3 = near + side * 9.0
			var kinds: PackedStringArray = str(ctx.args.get("torens-soorten", "donderbus,blijde")).split(",")
			for index in kinds.size():
				await _build(towers, kolvers, kinds[index], near + along * 5.0 * (index - (kinds.size() - 1) * 0.5), stand)
			_stand(kolvers, stand)
			_look(stand, near + Vector3.UP * 2.6, 1.55)
			if _fake != null:
				for index in 6:
					_fake.add(d - 11.0 - index * 1.5, 1.0e6, 0.0)
			for id: int in towers.ids():
				for ball in 12:
					towers.feed(id, str(towers.info(id).get("stof", "")), 1.0, me)
		"wind":
			mods.set_source(me, &"shot", {"bouw.tempo": 200.0})
			var stand: Vector3 = near + side * 9.0 + pad.forward_at(d) * 6.0
			await _build(towers, kolvers, "windmolen", near, stand)
			_stand(kolvers, stand)
			_look(stand, road + Vector3.UP * 1.0, 1.55)
			if _fake != null:
				for index in 5:
					_fake.add(d - 8.0 - index * 1.5, 1.0e6, 2.6)
		_:
			mods.set_source(me, &"shot", {"bouw.tempo": 200.0})
			var along: Vector3 = pad.forward_at(d)
			var stand: Vector3 = road - side * 15.0 - along * 2.0
			await _build(towers, kolvers, "windmolen", near, stand)
			await _build(towers, kolvers, "pijltoren", far + along * 2.0, stand)
			await _build(towers, kolvers, "ijspegeltoren", far - along * 6.0, stand)
			_stand(kolvers, stand)
			_look(stand, road + Vector3.UP * 0.5, 1.55)
			if _fake != null:
				for index in 6:
					_fake.add(d - 14.0 - index * 3.0, 400.0, 2.6)
			else:
				after = maxf(after, 5.0)
				for index in 7:
					real.spawn(real.kinds()[index % 2] if real.kinds().size() > 1 else real.kinds()[0])
					await _seconds(1.0)

	await _seconds(after)
	var path := str(ctx.args.get("shot", "/tmp/torens.png"))
	var burst := int(str(ctx.args.get("shot-burst", 1)))
	var error := OK
	for index in burst:
		await RenderingServer.frame_post_draw
		var named := path if burst == 1 else path.replace(".png", "_%d.png" % index)
		error = get_viewport().get_texture().get_image().save_png(named)
		print("[torens_shot] saved %s: %s" % [named, error_string(error)])
		await _seconds(0.25)
	get_tree().quit(0 if error == OK else 1)


func _build(towers: Object, kolvers: Object, kind: String, at: Vector3, stand: Vector3) -> void:
	_stand(kolvers, at + (stand - at).normalized() * 5.0)
	await _ticks(3)
	var verdict: Dictionary = towers.can_place(kind, at)
	if not verdict["ok"]:
		print("[torens_shot] cannot place %s at %s: %s" % [kind, at, verdict["reason"]])
	towers.request_build(kind, at, atan2(stand.x - at.x, stand.z - at.z))
	await _ticks(3)


func _stand(kolvers: Object, at: Vector3) -> void:
	var me: Node = kolvers.local_kolver()
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, Vector3(at.x, 0.1, at.z)))


## Turns the kolver so its eye looks at a point.
func _look(from: Vector3, at: Vector3, eye: float) -> void:
	var direction := at - (from + Vector3.UP * eye)
	_brain.yaw = atan2(-direction.x, -direction.z)
	_brain.pitch = atan2(direction.y, Vector2(direction.x, direction.z).length())


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _seconds(seconds: float) -> void:
	await _ticks(int(round(seconds * Engine.physics_ticks_per_second)))
