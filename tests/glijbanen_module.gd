extends "res://core/module.gd"
## Checks the glijbaan pieces (afdaling, bocht, aanloop) through the real
## "structures" service, far above the frozen test level:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn \
##       --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/glijbanen_module.gd
##
## Joining: each new kind joins a glijbaan's end flush by either of its ends
## (the wheel's variant 0 and 1), except that an afdaling hung by its high end
## from a ridge on the ground would sink into the ground and is refused; a
## glijbaan on the high end of an afdaling stands 2 m up; the aanloop's wide
## end joins the top edge of a stack three high.
##
## Fine turning: on open ground the wheel turns a glijbaan kind 15 degrees a
## notch either way, on top of R's quarter turns, and a vlonder a quarter;
## at a socket the wheel picks the way it fits instead; a glijbaan joined to
## the end of a turned one carries the line on at that angle.
##
## Prints GLIJBANEN PASS or GLIJBANEN FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(400.0, 500.0, 400.0)
const NEW_KINDS := ["glijbaan_afdaling", "glijbaan_bocht", "glijbaan_aanloop"]

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false
	var crouch := false
	var sprint := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": crouch, "sprint": sprint}


var _brain := StillBrain.new()
var _me: Kolver
var _structures: Object
var _built: Array[int] = []
var _denied: Array[String] = []
var _failed := false


func _module_start() -> void:
	ctx.bus.on(&"structure.built", func(data: Dictionary) -> void: _built.append(int(data["id"])))
	ctx.bus.on(&"structure.denied", func(data: Dictionary) -> void: _denied.append(str(data["reason"])))
	_floor()
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_me = kolvers.local_kolver()
	_structures = ctx.service(&"structures")
	if _structures == null:
		_expect("the structures service is there", false, "add --with=bouwsels:res://modules/bouwsels/bouwsels.tscn")
		_finish()
		return
	await _ticks(5)
	_kinds()
	await _joining()
	await _fine_turning()
	_finish()


# --- the kinds -------------------------------------------------------------------

func _kinds() -> void:
	var listed := {}
	for kind: Dictionary in _structures.kinds():
		listed[kind["id"]] = kind
	for id: String in NEW_KINDS:
		var kind: Dictionary = listed.get(id, {})
		_expect("%s is listed under glijbanen, unlocked, with a picture" % id,
			not kind.is_empty() and kind["category"] == &"glijbanen" and kind["unlocked"]
			and ResourceLoader.exists(str(kind["icon"])) and str(kind["label"]) != "", kind)


# --- joining ---------------------------------------------------------------------

func _joining() -> void:
	# A glijbaan on open ground, its ridge along Z, its +Z end at (0, 2.5, 4).
	var ramp := await _place("glijbaan", Vector3(0, 3, 0), Vector3.DOWN)
	if ramp < 0:
		return
	var end := BASE + Vector3(0, 2.5, 4)
	var at_end := {"origin": BASE + Vector3(0, 2.4, 8.4), "dir": Vector3.FORWARD}
	_stand(Vector3(5, 0, 6))
	await _ticks(3)
	for kind: String in NEW_KINDS:
		var ends := {}
		for variant in 2:
			var verdict: Dictionary = _structures.snap(kind, at_end, 0, variant)
			var mine := _socket_on(kind, verdict["xf"], end, Vector3.BACK)
			ends[mine] = verdict
			var high_end := kind == "glijbaan_afdaling" and mine == 1
			_expect("%s variant %d joins the glijbaan's end flush by its socket %d" % [kind, variant, mine],
				mine >= 0 and bool(verdict["on_socket"]), verdict)
			if high_end:
				_expect("an afdaling hung by its high end from a ridge on the ground is refused",
					not verdict["ok"] and verdict["reason"] == "Daar staat iets in de weg", verdict)
			else:
				_expect("%s variant %d may stand there" % [kind, variant], verdict["ok"], verdict)
		_expect("%s joins by both its ends" % kind, ends.has(0) and ends.has(1), ends.keys())
		if kind == "glijbaan_bocht" and ends.has(0) and ends.has(1):
			var bends: Array[float] = []
			for mine: int in [0, 1]:
				var far: Vector3 = (ends[mine]["xf"] as Transform3D) * _sockets_of(kind)[1 - mine]["xf"].origin - BASE
				bends.append(far.x)
			_expect("the bocht bends one way by one end and the other way by the other", bends[0] * bends[1] < -1.0, bends)
		if kind == "glijbaan_afdaling" and ends.has(0):
			var rising: Transform3D = ends[0]["xf"]
			var high := rising * (_sockets_of(kind)[1]["xf"] as Transform3D).origin - BASE
			_expect("joined by its low end the afdaling rises 2 m", high.distance_to(Vector3(0, 4.5, 12)) < 0.01, high)

	# Build the rising afdaling; a glijbaan on its high end stands 2 m up.
	var rise: Dictionary = _structures.snap("glijbaan_afdaling", at_end, 0, 0)
	var rise_id := await _build("glijbaan_afdaling", rise["xf"])
	if rise_id >= 0:
		_stand(Vector3(5, 0, 12))
		await _ticks(3)
		var raised: Dictionary = _structures.snap("glijbaan", {"origin": BASE + Vector3(0, 4.4, 16.4), "dir": Vector3.FORWARD})
		var origin := (raised["xf"] as Transform3D).origin - BASE
		_expect("a glijbaan on the afdaling's high end stands 2 m up", raised["ok"] and origin.distance_to(Vector3(0, 2, 16)) < 0.01, raised)

	# The aanloop's wide end on the top edge of a stack three high: its flat
	# top is level with the top deck and it stands on the ground.
	var stack := Vector3(-12, 0, 0)
	for level in 3:
		if await _place("vlonder", stack + Vector3(0, level + 3.0, 0), Vector3.DOWN) < 0:
			return
	_stand(stack + Vector3(5, 0, 3))
	await _ticks(3)
	var edge := BASE + stack + Vector3(0, 2.5, 1)
	var run_up: Dictionary = _structures.snap("glijbaan_aanloop", {"origin": BASE + stack + Vector3(0, 2.4, 5), "dir": Vector3.FORWARD})
	var mine := _socket_on("glijbaan_aanloop", run_up["xf"], edge, Vector3.BACK)
	_expect("the aanloop's wide end joins the top edge of a stack three high",
		run_up["ok"] and mine == 0 and ((run_up["xf"] as Transform3D).origin - BASE).distance_to(stack + Vector3(0, 0, 3)) < 0.01, run_up)


# --- fine turning ----------------------------------------------------------------

func _fine_turning() -> void:
	var cell := Vector3(14, 0, 0)
	_stand(cell + Vector3(5, 0, 0))
	await _ticks(3)
	var down := {"origin": BASE + cell + Vector3(0.3, 3, 0.4), "dir": Vector3.DOWN, "yaw": 0.0}
	for case: Array in [["glijbaan", 0, 1, 15.0], ["glijbaan", 0, -2, -30.0], ["glijbaan", 1, 1, 105.0],
			["glijbaan_bocht", 0, 3, 45.0], ["vlonder", 0, 1, 90.0]]:
		var kind: String = case[0]
		var verdict: Dictionary = _structures.snap(kind, down, case[1], 0, case[2])
		var xf: Transform3D = verdict["xf"]
		var wanted := Basis(Vector3.UP, deg_to_rad(case[3]))
		_expect("%s with R %d and %d wheel notches on open ground turns %.0f degrees on the grid cell" % case,
			verdict["ok"] and not verdict["on_socket"] and (xf.origin - BASE).distance_to(cell) < 0.01
			and xf.basis.is_equal_approx(wanted), verdict)

	# At a socket (the afdaling's free high end) the fine notches do nothing.
	var at_end := {"origin": BASE + Vector3(0, 4.4, 16.4), "dir": Vector3.FORWARD}
	_stand(Vector3(5, 0, 14))
	await _ticks(3)
	var plain: Dictionary = _structures.snap("glijbaan_bocht", at_end, 0, 1, 0)
	var notched: Dictionary = _structures.snap("glijbaan_bocht", at_end, 0, 1, 3)
	_expect("fine notches do not turn a piece that joins a socket",
		plain["on_socket"] and (plain["xf"] as Transform3D).is_equal_approx(notched["xf"]), [plain, notched])

	# Build a glijbaan turned 15 degrees; the next one carries the line on.
	_stand(cell + Vector3(5, 0, 0))
	await _ticks(3)
	var turned: Dictionary = _structures.snap("glijbaan", down, 0, 0, 1)
	if await _build("glijbaan", turned["xf"]) < 0:
		return
	var along := Vector3(sin(deg_to_rad(15.0)), 0, cos(deg_to_rad(15.0)))
	var end := BASE + cell + Vector3(0, 2.5, 0) + along * 4.0
	_stand(cell + along * 6.0 + Vector3(4, 0, 0))
	await _ticks(3)
	var next: Dictionary = _structures.snap("glijbaan", {"origin": end + along * 4.4 + Vector3.DOWN * 0.1, "dir": -along})
	var next_xf: Transform3D = next["xf"]
	_expect("a glijbaan joined to a turned one carries the line on at its angle",
		next["ok"] and next_xf.origin.distance_to(BASE + cell + along * 8.0) < 0.01
		and absf(next_xf.basis.z.dot(along)) > 0.9999 and _socket_on("glijbaan", next_xf, end, along) >= 0, next)


## Which of the kind's sockets, for a piece at xf, sits on the socket at `at`
## whose +Z is `out` (so its own +Z points back along -out); -1 for none.
func _socket_on(kind: String, xf: Transform3D, at: Vector3, out: Vector3) -> int:
	var own := _sockets_of(kind)
	for index in own.size():
		var socket := xf * (own[index]["xf"] as Transform3D)
		if socket.origin.distance_to(at) < 0.01 and socket.basis.z.dot(out) < -0.999:
			return index
	return -1


func _sockets_of(kind: String) -> Array[Dictionary]:
	var piece: Node = (load("res://modules/bouwsels/%s.tscn" % kind) as PackedScene).instantiate()
	var out: Array[Dictionary] = piece.sockets()
	piece.free()
	return out


# --- helpers ---------------------------------------------------------------------

## Aims from `from` (relative to BASE) along `dir`, snaps a piece there and
## builds it. Returns its id, or -1.
func _place(kind: String, from: Vector3, dir: Vector3) -> int:
	_stand(Vector3(from.x + 5.0, 0.0, from.z))
	await _ticks(3)
	var verdict: Dictionary = _structures.snap(kind, {"origin": BASE + from, "dir": dir})
	if not verdict["ok"]:
		_expect("%s can stand where it snaps" % kind, false, verdict)
		return -1
	return await _build(kind, verdict["xf"])


func _build(kind: String, xf: Transform3D) -> int:
	var before := _built.size()
	_structures.request_build(kind, xf)
	await _ticks(2)
	if _built.size() == before:
		_expect("%s is built" % kind, false, _denied)
		return -1
	return _built.back()


func _stand(at: Vector3) -> void:
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + at + Vector3(0, 0.1, 0)))


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[glijbanen] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish() -> void:
	print("GLIJBANEN FAIL" if _failed else "GLIJBANEN PASS")
	get_tree().quit(1 if _failed else 0)


func _floor() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(80, 1, 120)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = BASE + Vector3(0, -0.5, 20)
	body.add_child(collision)
	add_child(body)
