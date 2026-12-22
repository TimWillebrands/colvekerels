extends "res://core/module.gd"
## Checks the glijbaan pieces (afdaling, bocht, aanloop) through the real
## "structures" service, far above the frozen test level:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn \
##       --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/glijbanen_module.gd
##
## Joining: each new kind joins a glijbaan's end flush by either of its ends
## (the wheel's variant 0 and 1), except that an afdaling hung by its high end
## from a ridge on the ground would sink into the ground and is refused; a
## glijbaan on the high end of an afdaling stands 2 m up; the aanloop's wide
## end joins the top edge of a stack three high.
##
## Pulling: a piece set down on open ground with an end near a free end that
## faces it joins that end, though the aim is at the ground under the piece's
## middle; further off, or standing across the line, it stays on the grid.
##
## Fine turning: on open ground the wheel turns a glijbaan kind 15 degrees a
## notch either way, on top of R's quarter turns, and a vlonder a quarter;
## at a socket the wheel picks the way it fits instead; a glijbaan joined to
## the end of a turned one carries the line on at that angle.
##
## Surfing: a stack five high, an aanloop on its top edge, a glijbaan, an
## afdaling down to the ground and a bocht; a scripted kolver runs off the
## stack over the aanloop and feathers the strafe into the face. Every start
## line from SURF_GOOD_FROM out stays on the faces over every joint (the
## pieces' and the bocht's own), loses little at each and leaves faster than
## it landed. Each ride prints its speed and energy (J/kg) over every joint.
##
## Prints GLIJBANEN PASS or GLIJBANEN FAIL and exits 0 or 1.

const Kolver = preload("res://modules/kolvers/kolver.gd")
const Layers = preload("res://core/layers.gd")

const BASE := Vector3(400.0, 500.0, 400.0)
const NEW_KINDS := ["glijbaan_afdaling", "glijbaan_bocht", "glijbaan_aanloop"]
## The ridge (or the aanloop's middle line) of each kind, in piece space, end to end.
const RIDGES := {
	"glijbaan_aanloop": [Vector3(0, 2.5, -2), Vector3(0, 2.5, 2)],
	"glijbaan": [Vector3(0, 2.5, -4), Vector3(0, 2.5, 4)],
	"glijbaan_afdaling": [Vector3(0, 4.5, -4), Vector3(0, 2.5, 4)],
	"glijbaan_bocht": [Vector3(0, 2.5, -3), Vector3(0.27259, 2.5, -0.92945), Vector3(1.0718, 2.5, 1), Vector3(2.34315, 2.5, 2.65685)],
}
## How high a face is, from its foot to the ridge.
const RIDGE_HEIGHT := 2.5
## The surf line's stack of five decks stands on this cell; the line runs along +Z.
const SURF_STACK := Vector3(-30, 0, 20)
## Start lines on the top deck, metres to the +X side of the ridge.
const SURF_FIRST := 0.2
const SURF_STEP := 0.1
const SURF_LINES := 8
## From this start line out every ride must pass every joint and leave
## faster. Closer in, the kolver runs along the ridge's top instead.
const SURF_GOOD_FROM := 0.4
## Off the faces this many ticks in a row ends the ride (fallen off).
const SURF_OFF_TICKS := 60
## The most ticks in a row a ride that passes may spend off the faces. Where
## the level glijbaan tips into the afdaling the kolver flies 4 to 7 ticks.
const SURF_OFF_MOST := 12
## Metres per second a ride must gain from landing to the end of the line
## (measured 4.3 to 5.5: the 2 m drop and the face given up).
const SURF_GAIN := 3.0
## Joules per kilogram (speed and height together) a ride may lose over one
## joint (measured at most 4.6, where the afdaling meets the bocht).
const JOINT_LOSS_MOST := 8.0
## Speed at a joint is taken this many metres before and after it.
const JOINT_WINDOW := 0.5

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
	await _pulling()
	await _fine_turning()
	await _surf_line()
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


# --- pulling ---------------------------------------------------------------------

func _pulling() -> void:
	# A glijbaan off the 2 m grid: its free end at z 3, a metre short of where
	# the end of a piece on the grid lands.
	var line := Vector3(-24, 0, 0)
	_stand(line + Vector3(5, 0, 6))
	await _ticks(3)
	if await _build("glijbaan", Transform3D(Basis.IDENTITY, BASE + line + Vector3(0, 0, -1))) < 0:
		return
	var end := BASE + line + Vector3(0, 2.5, 3)
	var down := func(at: Vector3, yaw: float) -> Dictionary:
		return {"origin": BASE + line + at + Vector3.UP * 3.0, "dir": Vector3.DOWN, "yaw": yaw}
	var near: Dictionary = _structures.snap("glijbaan_afdaling", down.call(Vector3(0, 0, 8), PI))
	_expect("an afdaling with its low end a metre from a free end joins it",
		near["ok"] and near["on_socket"] and _socket_on("glijbaan_afdaling", near["xf"], end, Vector3.BACK) == 0
		and ((near["xf"] as Transform3D).origin - BASE).distance_to(line + Vector3(0, 0, 7)) < 0.01, near)
	var other: Dictionary = _structures.snap("glijbaan_afdaling", down.call(Vector3(0, 0, 8), PI), 0, 1)
	_expect("there the wheel offers its other end", other["on_socket"]
		and _socket_on("glijbaan_afdaling", other["xf"], end, Vector3.BACK) == 1, other)
	for case: Array in [["three metres further out", Vector3(0, 0, 10), PI], ["two metres aside", Vector3(2, 0, 8), PI],
			["across the line", Vector3(4, 0, 4), PI / 2.0]]:
		var free: Dictionary = _structures.snap("glijbaan", down.call(case[1], case[2]))
		_expect("a glijbaan %s stays on the grid" % case[0], not free["on_socket"]
			and ((free["xf"] as Transform3D).origin - BASE).distance_to(line + case[1]) < 0.01, free)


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


# --- surfing over the joints -------------------------------------------------------

## Builds a stack five high, an aanloop on its top edge (standing 2 m up), a
## glijbaan, an afdaling down to the ground and a bocht bending to the +X
## side, then rides it from several start lines on the top deck.
func _surf_line() -> void:
	var stack := SURF_STACK
	for level in 5:
		if await _place("vlonder", stack + Vector3(0, level + 3.0, 0), Vector3.DOWN) < 0:
			return
	var pieces: Array[Dictionary] = []  # {kind, xf}
	var run_up := await _join("glijbaan_aanloop", stack + Vector3(0, 4.5, 1), Vector3.BACK, 0)
	if run_up.is_empty():
		return
	pieces.append(run_up)
	var ramp := await _join("glijbaan", stack + Vector3(0, 4.5, 5), Vector3.BACK, -1)
	if ramp.is_empty():
		return
	pieces.append(ramp)
	var drop := await _join("glijbaan_afdaling", stack + Vector3(0, 4.5, 13), Vector3.BACK, 1)
	if drop.is_empty():
		return
	pieces.append(drop)
	var low := stack + Vector3(0, 2.5, 21)
	var bend := {}
	for variant in 2:
		var tried := await _join("glijbaan_bocht", low, Vector3.BACK, -1, variant, false)
		var far := (tried["xf"] as Transform3D) * Vector3(2.34315, 2.5, 2.65685) - BASE
		var near := (tried["xf"] as Transform3D) * Vector3(0, 2.5, -3) - BASE
		var other_end := far if near.distance_to(low) < 0.01 else near
		if other_end.x > low.x + 1.0:
			bend = await _join("glijbaan_bocht", low, Vector3.BACK, -1, variant)
			break
	_expect("a bocht bends to the +X side on the afdaling's low end", not bend.is_empty(), bend)
	if bend.is_empty():
		return
	pieces.append(bend)
	var ridge := _ridge(pieces)
	print("[glijbanen] line: %.1f m along the ridge, joints at %s" % [ridge["length"], ridge["joints"]])

	var rides: Array[Dictionary] = []
	for step in SURF_LINES:
		var line := SURF_FIRST + step * SURF_STEP
		var ride := await _ride(line, ridge)
		rides.append(ride)
		var joints := ""
		for joint: Dictionary in ride["joints"]:
			joints += "  %.1f m %.2f>%.2f m/s (%+.1f J/kg)" % [joint["at"], joint["before"], joint["after"], -float(joint["lost"])]
		var offs := ""
		for off: Dictionary in ride["offs"]:
			offs += " %d at %.1f m" % [off["ticks"], off["at"]]
		print("[glijbanen] ride x %.1f: %s, landed %.2f m/s at %.1f m, %.2f s on the faces, %+.1f J/kg landing to end, off the faces (ticks)%s; joints%s" % [
			line, "end %.2f m/s" % ride["exit"] if ride["reached"] else "fell off at %.1f m" % ride["left_s"],
			ride["entry"], ride["touch"], ride["seconds"], -float(ride["lost"]), offs, joints])
	for ride in rides:
		if ride["line"] < SURF_GOOD_FROM - 0.001:
			continue
		var ahead := (ridge["joints"] as Array).filter(func(joint: float) -> bool: return joint > float(ride["touch"]) + JOINT_WINDOW)
		var worst := 0.0
		for joint: Dictionary in ride["joints"]:
			worst = maxf(worst, joint["lost"])
		_expect("ride x %.1f stays on the faces over every joint to the end" % ride["line"],
			ride["reached"] and ride["joints"].size() >= ahead.size() and ride["off_most"] <= SURF_OFF_MOST,
			"%s, %d of %d joints, longest off the faces %d ticks" % [
				"end" if ride["reached"] else "fell at %.1f m" % ride["left_s"], ride["joints"].size(), ahead.size(), ride["off_most"]])
		_expect("ride x %.1f loses at most %.0f J/kg at any joint" % [ride["line"], JOINT_LOSS_MOST], worst <= JOINT_LOSS_MOST, "%.1f J/kg" % worst)
		_expect("ride x %.1f leaves the line %.0f m/s faster than it landed" % [ride["line"], SURF_GAIN],
			ride["reached"] and ride["exit"] >= ride["entry"] + SURF_GAIN, "%.2f -> %.2f m/s" % [ride["entry"], ride["exit"]])


## Aims at the free socket at `at` (relative to BASE, its +Z along `out`) the
## way a player looks back at it, and builds `kind` there. `own` is the
## kind's socket that must sit on it (the wheel turns until it does; -1:
## any), `variant` the wheel notch to start from. Returns {kind, xf}, or {}
## after a failed check.
func _join(kind: String, at: Vector3, out: Vector3, own: int, variant := 0, build := true) -> Dictionary:
	_stand(at + out * 3.0 + Vector3(4, -at.y, 0))
	await _ticks(3)
	var verdict: Dictionary
	var mine := -1
	for notch in 2:
		verdict = _structures.snap(kind, {"origin": BASE + at + out * 4.4 + Vector3.DOWN * 0.1, "dir": -out}, 0, variant + notch)
		mine = _socket_on(kind, verdict["xf"], BASE + at, out)
		if own < 0 or mine == own:
			break
	if not build:
		return {"kind": kind, "xf": verdict["xf"]}
	var good: bool = verdict["ok"] and mine >= 0 and (own < 0 or mine == own)
	_expect("%s joins the line by its socket %d" % [kind, mine], good, verdict)
	if not good or await _build(kind, verdict["xf"]) < 0:
		return {}
	return {"kind": kind, "xf": verdict["xf"]}


## The ridge of the line as one polyline in the world, and where along it the
## ridge kinks (where pieces meet, and the bocht's 15 degree joints):
## {points, length, joints: [metres]}.
func _ridge(pieces: Array[Dictionary]) -> Dictionary:
	var points: Array[Vector3] = []
	var joints: Array[float] = []
	for piece in pieces:
		var own: Array = RIDGES[piece["kind"]]
		var placed: Array[Vector3] = []
		for point: Vector3 in own:
			placed.append((piece["xf"] as Transform3D) * point)
		if not points.is_empty() and placed.back().distance_to(points.back()) < placed[0].distance_to(points.back()):
			placed.reverse()
		if not points.is_empty():
			placed.remove_at(0)
		points.append_array(placed)
	for index in range(1, points.size() - 1):
		joints.append(_length(points.slice(0, index + 1)))
	return {"points": points, "length": _length(points), "joints": joints}


func _length(points: Array[Vector3]) -> float:
	var total := 0.0
	for index in range(1, points.size()):
		total += _flat(points[index] - points[index - 1]).length()
	return total


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## Where `at` is along the ridge, seen from above: {along (metres), height
## (the ridge's there)}.
func _along(at: Vector3, points: Array[Vector3]) -> Dictionary:
	var best := {"along": 0.0, "height": points[0].y, "gap": INF}
	var walked := 0.0
	for index in range(1, points.size()):
		var a := points[index - 1]
		var b := points[index]
		var span := _flat(b - a)
		var t := clampf(_flat(at - a).dot(span) / span.length_squared(), 0.0, 1.0)
		var gap := _flat(at - a.lerp(b, t)).length()
		if gap < float(best["gap"]):
			best = {"along": walked + t * span.length(), "height": lerpf(a.y, b.y, t), "gap": gap}
		walked += span.length()
	return best


## One ride: stand on the top deck `line` metres to the +X side of the ridge,
## run off along +Z over the aanloop, then feather the strafe into the +X
## face looking along the velocity (surf_module.gd's "veer"), aiming to come
## down from where it landed to 0.6 m above the foot of the face at the end.
func _ride(line: float, ridge: Dictionary) -> Dictionary:
	var points: Array[Vector3] = ridge["points"]
	var total: float = ridge["length"]
	var joints: Array = ridge["joints"]
	_brain.yaw = PI
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + SURF_STACK + Vector3(line, 4.55, -0.65)))
	await _ticks(20)
	_brain.move = Vector2(0, 1)
	var ride := {"line": line, "entry": -1.0, "exit": 0.0, "reached": false, "seconds": 0.0, "left_s": 0.0,
		"off_most": 0, "joints": [], "offs": [], "touch": 0.0, "entry_energy": 0.0, "lost": 0.0}
	var on_face := 0
	var off_face := 0
	var touch_s := 0.0
	var touch_depth := 0.0
	var pending: Array[Dictionary] = []  # joints crossed whose speed after is still to come
	var last_s := 0.0
	var off_from := 0.0
	for tick in 900:
		await _ticks(1)
		var at := _me.global_position
		var where := _along(at, points)
		var s: float = where["along"]
		var depth: float = float(where["height"]) - at.y
		var speed := _me.velocity.length()
		var riding := _me.floor_type == SUCC.FloorType.RAMP
		var started: bool = ride["entry"] >= 0.0
		if riding and not started:
			ride["entry"] = speed
			ride["entry_energy"] = _energy()
			touch_s = s
			ride["touch"] = s
			touch_depth = depth
			started = true
		if started and _me.floor_type != SUCC.FloorType.FLOOR:
			var aim := lerpf(touch_depth, RIDGE_HEIGHT - 0.6, clampf((s - touch_s) / maxf(total - touch_s, 1.0), 0.0, 1.0))
			_brain.move = Vector2(1, 0) if depth - aim - 0.25 * _me.velocity.y > 0.0 else Vector2.ZERO
			if Vector2(_me.velocity.x, _me.velocity.z).length() > 1.0:
				_brain.yaw = atan2(-_me.velocity.x, -_me.velocity.z)
		if started:
			for joint: float in joints:
				if last_s < joint - JOINT_WINDOW and s >= joint - JOINT_WINDOW:
					pending.append({"at": joint, "before": speed, "energy": _energy(), "after": -1.0, "lost": 0.0})
			for entry in pending.duplicate():
				if s >= float(entry["at"]) + JOINT_WINDOW:
					entry["after"] = speed
					entry["lost"] = float(entry["energy"]) - _energy()
					(ride["joints"] as Array).append(entry)
					pending.erase(entry)
		last_s = s
		if riding:
			if off_face > 0:
				(ride["offs"] as Array).append({"at": off_from, "ticks": off_face})
			on_face += 1
			off_face = 0
			ride["left_s"] = s
		elif started:
			if off_face == 0:
				off_from = s
			off_face += 1
			ride["off_most"] = maxi(ride["off_most"], off_face)
		if (started and off_face >= SURF_OFF_TICKS) or at.y < BASE.y + 0.1:
			break
		if riding and s >= total - 0.5:
			ride["reached"] = true
			ride["exit"] = speed
			ride["lost"] = float(ride["entry_energy"]) - _energy()
			break
	ride["seconds"] = on_face / float(Engine.physics_ticks_per_second)
	return ride


## The kolver's speed and height as one number, joules per kilogram: what
## a ride over the faces keeps when nothing bleeds speed.
func _energy() -> float:
	return 0.5 * _me.velocity.length_squared() + _me.config.gravity * _me.global_position.y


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
	shape.size = Vector3(100, 1, 120)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.position = BASE + Vector3(0, -0.5, 20)
	body.add_child(collision)
	add_child(body)
