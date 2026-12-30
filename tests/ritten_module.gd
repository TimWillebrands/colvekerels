extends "res://core/module.gd"
## Checks riding a zipline and being thrown by a launcher, with a real kolver
## on the frozen test level:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn --level=res://tests/oefenbaan.tscn \
##       --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/ritten_module.gd
##
## Builds a flat line, a downhill line (its high pole stands 3 m up in the
## air; pieces need no support) and a launcher on open ground, then rides and
## bounces: a downhill ride gains speed and ends past the far pole, a flat
## ride with no speed stays put, incoming speed is kept, a jump from under a
## line catches it and walking under it does not, jump and crouch let go, the
## hook drives uphill only with "tokkel.haak", a removed line drops the rider,
## the launcher's apex with and without "springplank.kracht" and no double
## fire. Expectations follow the pieces' and the kolver's numbers. The bonuses
## go through the real "mods" service. Prints RITTEN PASS or RITTEN FAIL and
## exits 0 or 1.
##
## Network (tests/ritten_net.slarp): --ritten-net=host|client. The host builds a
## line and a launcher; host and client each ride and bounce once; each must
## have seen the other's grab, release and launch on its bus.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Tokkelbaan = preload("res://modules/bouwsels/tokkelbaan.gd")
const Springplank = preload("res://modules/bouwsels/springplank.gd")

class Brain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false
	var crouch := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": crouch}


## The line and launcher spots, from the open spot found at the start.
const LINE_LENGTH := 16.0
const HIGH := 3.0

var _failed := false
var _brain := Brain.new()
var _structures: Object
var _kolvers: Object
var _mods: Object
var _me: Kolver
var _line: Tokkelbaan
var _plank: Springplank
var _gravity := 18.0
var _events: Array[Dictionary] = []  # {event, id, by}
var _built: Array[int] = []


func _module_setup() -> void:
	for event: StringName in [&"structure.grabbed", &"structure.released", &"structure.launched"]:
		ctx.bus.on(event, func(data: Dictionary) -> void:
			_events.append({"event": String(event), "id": int(data.get("id", -1)), "by": int(data.get("by", 0))}))
	ctx.bus.on(&"structure.built", func(data: Dictionary) -> void: _built.append(int(data["id"])))
	ctx.net.on_event(&"ritten_test:ready", _host_on_ready)
	ctx.net.on_event(&"ritten_test:report", _host_on_report)
	ctx.net.on_event(&"ritten_test:done", func(_sender: int, data: Variant) -> void:
		print("[ritten] host says: %s" % data)
		print("RITTEN %s" % data)
		get_tree().quit(0 if str(data) == "PASS" else 1))


func _module_start() -> void:
	_structures = ctx.service(&"structures")
	_kolvers = ctx.service(&"kolvers")
	_mods = ctx.service(&"mods")
	if _structures == null or _kolvers == null or _mods == null:
		_finish("a service is missing")
		return
	_kolvers.set_local_brain(_brain)
	var waited := 0
	while _kolvers.local_kolver() == null and waited < 600:
		await get_tree().physics_frame
		waited += 1
	_me = _kolvers.local_kolver()
	_gravity = float((_me.get("config") as Resource).get("gravity"))
	_line = (load("res://modules/bouwsels/tokkelbaan.tscn") as PackedScene).instantiate()
	_plank = (load("res://modules/bouwsels/springplank.tscn") as PackedScene).instantiate()
	var mode := str(ctx.args.get("ritten-net", ""))
	if mode == "":
		await _run_solo()
	elif mode == "host":
		_run_net_host()
	else:
		_run_net_client()


func _module_teardown() -> void:
	_line.free()
	_plank.free()


# --- solo ----------------------------------------------------------------------

func _run_solo() -> void:
	await _ticks(10)
	var open := _open_spot()
	_expect("found open ground", open != Vector3.INF, open)
	if open == Vector3.INF:
		_finish("")
		return
	# Flat: two poles on the ground along -Z. Downhill: from 3 m up at
	# open + (6, 0, 0) down to the ground 16 m along -Z. Launcher beside them.
	var flat := await _build_line(open, open + Vector3(0, 0, -LINE_LENGTH))
	var slope := await _build_line(open + Vector3(6, HIGH, 0), open + Vector3(6, 0, -LINE_LENGTH))
	await _stand(open + Vector3(-6, 0, -4))
	var plank := await _build("springplank", Transform3D(Basis.IDENTITY, open + Vector3(-6, 0, -8)))
	if flat < 0 or slope < 0 or plank < 0:
		_finish("could not build")
		return
	await _downhill(slope)
	await _flat_still(flat)
	await _keeps_speed(flat)
	await _catch_from_below(flat)
	await _walk_under(flat)
	await _let_go(flat)
	await _hook(slope)
	await _launcher(plank, open + Vector3(-6, 0, -8))
	await _removed(flat)
	_finish("")


func _downhill(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	var a: Vector3 = rope["a"]
	var b: Vector3 = rope["b"]
	_events.clear()
	await _hang_at(a.lerp(b, 0.1), Vector3.ZERO)
	_expect("caught the downhill rope", _structures.riding() == id, _structures.riding())
	_expect("structure.grabbed with who", _has_event("structure.grabbed", id, ctx.net.local_id()), _events)
	await _ticks(30)
	var early := _me.velocity.length()
	await _ticks(30)
	var later := _me.velocity.length()
	_expect("a downhill ride gains speed", later > early + 1.0, "%.2f then %.2f m/s" % [early, later])
	var dir := (b - a).normalized()
	_expect("the ride follows the rope", absf(_me.velocity.normalized().dot(dir)) > 0.999, _me.velocity)
	var top := _me.global_position.y
	var fastest := 0.0
	for tick in 240:
		if _structures.riding() != id:
			break
		fastest = maxf(fastest, _me.velocity.length())
		await _ticks(1)
	var drop := top - _me.global_position.y
	var free_fall := sqrt(2.0 * _gravity * maxf(drop, 0.0))
	var flat_past := Vector2(_me.global_position.x - b.x, _me.global_position.z - b.z).dot(Vector2(dir.x, dir.z).normalized())
	_expect("the ride ends at the far pole", _structures.riding() == -1 and absf(flat_past) < 1.0, "%.2f m from the pole" % flat_past)
	_expect("speed at the end is gravity's less a little drag", fastest > free_fall * 0.8 and fastest <= free_fall * 1.01,
		"%.2f m/s, frictionless %.2f m/s" % [fastest, free_fall])
	print("[ritten] measure downhill: %.2f m drop over %.1f m, %.2f m/s at the end (frictionless %.2f)" % [drop, a.distance_to(b), fastest, free_fall])
	await _ticks(30)
	var past := Vector2(_me.global_position.x - b.x, _me.global_position.z - b.z).dot(Vector2(dir.x, dir.z).normalized())
	_expect("and flies on past the far pole", past > 1.5, "%.2f m past it" % past)
	_expect("structure.released with who", _has_event("structure.released", id, ctx.net.local_id()), _events)
	await _ticks(60)


func _flat_still(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	await _hang_at((rope["a"] as Vector3).lerp(rope["b"], 0.5), Vector3.ZERO)
	await _ticks(20)
	var from: Vector3 = _me.global_position
	await _ticks(120)
	_expect("a flat ride with no speed stays put", _structures.riding() == id and _me.global_position.distance_to(from) < 0.05,
		"%s, moved %.3f m" % [_structures.riding(), _me.global_position.distance_to(from)])
	var hang: float = (rope["a"] as Vector3).y - _me.global_position.y
	_check("hanging below the rope", hang, _line.hang, 0.05)
	await _off()


func _keeps_speed(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	var dir := ((rope["b"] as Vector3) - (rope["a"] as Vector3)).normalized()
	var side := dir.cross(Vector3.UP)
	# About 6 m/s along the rope and 3 m/s across it: the across part is lost.
	var incoming := await _hang_at((rope["a"] as Vector3).lerp(rope["b"], 0.25), dir * 6.0 + side * 3.0)
	var along: float = _me.velocity.dot(dir)
	_check("incoming speed along the rope is kept", along, incoming.dot(dir), 0.05)
	_expect("moving fast when caught", incoming.dot(dir) > 5.0 and absf(incoming.dot(side)) > 2.0, incoming)
	_check("speed across the rope is not", _me.velocity.dot(side), 0.0, 0.01)
	await _ticks(60)
	_check("drag takes a little per second", _me.velocity.dot(dir), along * exp(-_line.drag * 1.0), 0.1)
	await _off()


func _catch_from_below(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	var under: Vector3 = (rope["a"] as Vector3).lerp(rope["b"], 0.5)
	await _stand(Vector3(under.x + 0.3, 0, under.z))
	_expect("standing under the rope", _structures.riding() == -1, _structures.riding())
	_expect("the hint says to jump", _structures.hint() == "Spring om de kabel te grijpen", _structures.hint())
	_brain.jump = true
	await _ticks(3)
	_brain.jump = false
	await _ticks(20)
	_expect("a jump from under the rope catches it", _structures.riding() == id, _structures.riding())
	_check("drawn up to hang", under.y - _me.global_position.y, _line.hang, 0.05)
	_expect("the hint shows the keys", _structures.hint().begins_with("{jump}"), _structures.hint())
	await _off()


func _walk_under(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	var a: Vector3 = rope["a"]
	var b: Vector3 = rope["b"]
	await _stand(Vector3(a.x, 0, a.lerp(b, 0.15).z))
	_brain.yaw = 0.0  # looking -Z, along the rope
	_brain.move = Vector2(0, 1)
	var caught := false
	for tick in 90:
		await _ticks(1)
		caught = caught or _structures.riding() >= 0
	_brain.move = Vector2.ZERO
	_expect("walking under the rope does not catch it", not caught and _me.global_position.distance_to(a) > 5.0, _me.global_position)
	await _off()


func _let_go(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	# The jump already held when the rope is caught does not count.
	_brain.jump = true
	await _hang_at((rope["a"] as Vector3).lerp(rope["b"], 0.5), Vector3.ZERO, false)
	await _ticks(10)
	_expect("a held jump does not let go at once", _structures.riding() == id, _structures.riding())
	_brain.jump = false
	await _ticks(2)
	_events.clear()
	_brain.jump = true
	await _ticks(2)
	_brain.jump = false
	_expect("jump lets go", _structures.riding() == -1 and not _kolvers.carried_local(), _structures.riding())
	_expect("with a hop", _me.velocity.y > _line.release_hop - 1.0, _me.velocity)
	await _ticks(2)
	_expect("structure.released on letting go", _has_event("structure.released", id, ctx.net.local_id()), _events)
	await _ticks(12)
	_expect("no grab again at once", _structures.riding() == -1, _structures.riding())
	await _ticks(60)

	await _hang_at((rope["a"] as Vector3).lerp(rope["b"], 0.5), Vector3.ZERO)
	await _ticks(10)
	_brain.crouch = true
	await _ticks(2)
	_brain.crouch = false
	_expect("crouch drops", _structures.riding() == -1 and _me.velocity.y <= 0.0, _me.velocity)
	await _ticks(60)


func _hook(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	var a: Vector3 = rope["a"]
	var b: Vector3 = rope["b"]
	var me: int = ctx.net.local_id()
	# Look uphill (toward a, +Z) and press forward.
	for case: Dictionary in [{}, {"tokkel.haak": 1.0}, {"tokkel.haak": 1.0, "tokkel.snelheid": 0.5}]:
		_mods.set_source(me, &"ritten_test", case)
		await _ticks(2)
		# Without the hook it slides down, so it starts in the middle.
		await _hang_at(a.lerp(b, 0.5 if case.is_empty() else 0.9), Vector3.ZERO, false)
		_brain.yaw = PI
		_brain.move = Vector2(0, 1)
		await _ticks(60)
		_expect("still on the rope", _structures.riding() == id, _structures.riding())
		var uphill: float = _me.velocity.dot((a - b).normalized())
		if case.is_empty():
			_expect("without the hook forward does nothing: slides down", uphill < -1.0, "%.2f m/s uphill" % uphill)
		else:
			var wanted := _line.hook_speed * (1.0 + float(case.get("tokkel.snelheid", 0.0)))
			_check("the hook drives uphill with %s" % case, uphill, wanted, 0.05)
			print("[ritten] measure hook %s: %.2f m/s uphill" % [case, uphill])
		_brain.move = Vector2.ZERO
		await _off()
	_mods.set_source(me, &"ritten_test", {})
	await _ticks(2)


func _launcher(id: int, at: Vector3) -> void:
	var me: int = ctx.net.local_id()
	var deck := at.y + 0.5
	for kracht: float in [0.0, 0.25]:
		_mods.set_source(me, &"ritten_test", {"springplank.kracht": kracht} if kracht > 0.0 else {})
		await _stand(at + Vector3(0, 0, 3))
		_events.clear()
		_me.teleport(Transform3D(Basis.IDENTITY, at + Vector3(0, 0.55, 0)))
		var peak := -INF
		var first_flight := 0
		for tick in 120:
			await _ticks(1)
			peak = maxf(peak, _me.global_position.y)
			if tick == 60:
				first_flight = _count("structure.launched")
		var speed := _plank.launch_speed * (1.0 + kracht)
		var wanted := speed * speed / (2.0 * _gravity)
		_check("launcher apex with springplank.kracht %.2f" % kracht, peak - deck, wanted, 0.3)
		print("[ritten] measure launch: kracht %.2f, %.2f m above the deck (v %.1f m/s)" % [kracht, peak - deck, speed])
		_expect("one launch, not two", first_flight == 1, _events)
		_expect("structure.launched with where and who", _has_event("structure.launched", id, me), _events)
	_mods.set_source(me, &"ritten_test", {})
	await _stand(at + Vector3(0, 0, 4))


func _removed(id: int) -> void:
	var rope: Dictionary = _structures.line(id)
	await _hang_at((rope["a"] as Vector3).lerp(rope["b"], 0.4), Vector3.ZERO)
	_expect("riding before the line goes", _structures.riding() == id, _structures.riding())
	var high: float = _me.global_position.y
	_events.clear()
	_structures.request_remove(id)
	await _ticks(30)
	_expect("a removed line drops the rider", _structures.riding() == -1 and not _kolvers.carried_local() and _me.global_position.y < high - 1.0,
		"%.2f m lower" % (high - _me.global_position.y))
	_expect("structure.released when the line goes", _has_event("structure.released", id, ctx.net.local_id()), _events)
	await _ticks(60)


# --- network -------------------------------------------------------------------

const NET_SPOT := Vector3(30, 0, -30)
var _net_line := -1
var _net_plank := -1


func _run_net_host() -> void:
	await _ticks(10)
	_net_line = await _build_line(NET_SPOT, NET_SPOT + Vector3(0, 0, -LINE_LENGTH))
	await _stand(NET_SPOT + Vector3(-6, 0, -4))
	_net_plank = await _build("springplank", Transform3D(Basis.IDENTITY, NET_SPOT + Vector3(-6, 0, -8)))
	await _stand(NET_SPOT + Vector3(-12, 0, 0))
	print("[ritten] host built line %d and launcher %d" % [_net_line, _net_plank])


func _host_on_ready(sender: int, _data: Variant) -> void:
	print("[ritten] client %d is ready; the host rides" % sender)
	await _ride_and_bounce(0.3)


func _host_on_report(sender: int, data: Variant) -> void:
	var theirs: Array = data
	print("[ritten] client %d saw %s; host saw %s" % [sender, theirs, _events])
	var me: int = ctx.net.local_id()
	for event: String in ["structure.grabbed", "structure.released", "structure.launched"]:
		var id := _net_plank if event == "structure.launched" else _net_line
		_expect("the client saw the host's %s" % event, theirs.any(func(e: Dictionary) -> bool:
			return e["event"] == event and e["id"] == id and e["by"] == me), theirs)
		_expect("the host saw the client's %s" % event, _has_event(event, id, sender), _events)
	ctx.net.send_to(sender, &"ritten_test:done", "PASS" if not _failed else "FAIL")
	await _ticks(30)
	_finish("")


func _run_net_client() -> void:
	var waited := 0
	while _structures.count() < 2 and waited < 900:
		await get_tree().physics_frame
		waited += 1
	_net_line = -1
	for id: int in _structures.ids():
		var kind := str(_structures.info(id)["kind"])
		if kind == "tokkelbaan":
			_net_line = id
		elif kind == "springplank":
			_net_plank = id
	_expect("the client sees the line and the launcher", _net_line >= 0 and _net_plank >= 0, _structures.ids())
	ctx.net.send_to_host(&"ritten_test:ready", null)
	await _ride_and_bounce(0.7)
	await _seconds(2.0)
	ctx.net.send_to_host(&"ritten_test:report", _events)


## Ride the net line from `share` of the way for a second, jump off, then
## bounce once on the launcher.
func _ride_and_bounce(share: float) -> void:
	var rope: Dictionary = _structures.line(_net_line)
	await _hang_at((rope["a"] as Vector3).lerp(rope["b"], share), Vector3.ZERO)
	await _seconds(1.0)
	_brain.jump = true
	await _ticks(2)
	_brain.jump = false
	await _seconds(1.0)
	var at: Vector3 = (_structures.info(_net_plank)["xf"] as Transform3D).origin
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, at + Vector3(0, 0.55, 0)))
	await _ticks(10)
	await _stand(at + Vector3(0, 0, 4 if share < 0.5 else -4))


# --- helpers -------------------------------------------------------------------

func _build_line(from: Vector3, to: Vector3) -> int:
	await _stand(Vector3(from.x + 2.0, 0, from.z))
	return await _build("tokkelbaan", Transform3D(Basis.IDENTITY, from), Transform3D(Basis.IDENTITY, to))


func _build(kind: String, xf: Transform3D, xf2: Variant = null) -> int:
	var before := _built.size()
	_structures.request_build(kind, xf, xf2)
	var waited := 0
	while _built.size() == before and waited < 120:
		await _ticks(1)
		waited += 1
	if _built.size() == before:
		_expect("build %s at %s" % [kind, xf.origin], false, _structures.can_place(kind, xf, xf2))
		return -1
	return _built.back()


## Somewhere on the test level where both lines and the launcher fit.
func _open_spot() -> Vector3:
	var arena := ctx.service(&"arena")
	var pad: Node = arena.markers(&"pad")[0] if arena != null and not arena.markers(&"pad").is_empty() else null
	for x in range(14, 50, 4):
		for z in range(-40, 10, 4):
			var spot := Vector3(x, 0, z)
			if pad != null and (pad.distance_to(spot) < 12.0 or pad.distance_to(spot + Vector3(0, 0, -LINE_LENGTH)) < 12.0):
				continue
			_me.teleport(Transform3D(Basis.IDENTITY, Vector3(spot.x + 2.0, 0.1, spot.z)))
			if not _structures.can_place("tokkelbaan", _at(spot), _at(spot + Vector3(0, 0, -LINE_LENGTH)))["ok"]:
				continue
			if not _structures.can_place("tokkelbaan", Transform3D(Basis.IDENTITY, spot + Vector3(6, HIGH, 0)), _at(spot + Vector3(6, 0, -LINE_LENGTH)))["ok"]:
				continue
			_me.teleport(Transform3D(Basis.IDENTITY, Vector3(spot.x - 6.0, 0.1, spot.z - 4.0)))
			if _structures.can_place("springplank", _at(spot + Vector3(-6, 0, -8)))["ok"]:
				return spot
	return Vector3.INF


func _at(spot: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.z))


## Stand still on the ground at (x, z), with no input.
func _stand(at: Vector3) -> void:
	_brain.yaw = 0.0
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_brain.crouch = false
	if _structures.riding() >= 0:
		await _off()
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, Vector3(at.x, at.y + 0.1, at.z)))
	await _ticks(20)


## Put the kolver in the air where it hangs from a rope point, moving `vel`,
## and wait until it caught the rope and rides. Returns its velocity at the
## moment it caught it.
func _hang_at(point: Vector3, vel: Vector3, clear_input := true) -> Vector3:
	if clear_input:
		_brain.jump = false
	_brain.move = Vector2.ZERO
	_brain.crouch = false
	_me.teleport(Transform3D(Basis.IDENTITY, point + Vector3.DOWN * _line.hang + Vector3(0.3, 0, 0)))
	_me.velocity = vel
	for tick in 5:
		await _ticks(1)
		if _structures.riding() >= 0:
			var caught := _me.velocity
			await _ticks(1)
			return caught
	return Vector3.ZERO


## Let go with crouch and stand somewhere quiet.
func _off() -> void:
	_brain.crouch = true
	await _ticks(2)
	_brain.crouch = false
	await _ticks(40)


func _has_event(event: String, id: int, by: int) -> bool:
	return _events.any(func(e: Dictionary) -> bool: return e["event"] == event and e["id"] == id and e["by"] == by)


func _count(event: String) -> int:
	return _events.filter(func(e: Dictionary) -> bool: return e["event"] == event).size()


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _seconds(seconds: float) -> void:
	await _ticks(int(round(seconds * Engine.physics_ticks_per_second)))


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[ritten] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(why: String) -> void:
	if why != "":
		_failed = true
		print("[ritten] %s" % why)
	print("RITTEN FAIL" if _failed else "RITTEN PASS")
	get_tree().quit(1 if _failed else 0)
