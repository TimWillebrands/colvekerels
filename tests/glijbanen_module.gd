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
## Drawing out: the glijbaan itself is drawn with two clicks (begin() and
## draw()). From the top edge of a stack three high it begins on that edge
## as its shortest self and is drawn out over the ground, level, its price
## by its length; the next one begins on its end and reaches the edge of a
## second stack that stands off the line, so both its ends join. On an edge
## too low for it the reason says so. On open ground it begins on the grid
## and turns to where it is drawn. A forged rek is refused. And a line
## drawn from a stack five high (an aanloop, 6 m level, 10 m down to the
## ground, 12 m level) is ridden like the line above.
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
## The bent line: [degrees a piece heads off, metres drawn out, wheel notches,
## the height its far end comes to].
const BENT_LINE := [[0.0, 6.0, 0, 4.5], [-7.5, 8.0, 0, 4.5], [-7.5, 8.0, -2, 3.5], [-7.5, 4.0, 0, 3.5], [7.5, 6.0, 0, 3.5], [7.5, 2.0, 0, 3.5], [7.5, 8.0, 0, 3.5]]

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
	await _drawing()
	await _drawn_line()
	await _bent_line()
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


# --- drawing out -----------------------------------------------------------------

## A look straight down on a spot (relative to BASE), facing +Z.
func _down_on(spot: Vector3) -> Dictionary:
	return {"origin": BASE + Vector3(spot.x, spot.y + 6.0, spot.z), "dir": Vector3.DOWN, "yaw": PI}


## A look back at the free socket at `at` (relative to BASE) whose +Z is `out`.
func _back_at(at: Vector3, out: Vector3) -> Dictionary:
	return {"origin": BASE + at + out * 4.4 + Vector3.DOWN * 0.1, "dir": -out}


## Whether the socket at `at` (relative to BASE) has a piece on it.
func _taken(at: Vector3) -> bool:
	for socket: Dictionary in _structures.sockets():
		if (socket["xf"] as Transform3D).origin.distance_to(BASE + at) < 0.05 and bool(socket["taken"]):
			return true
	return false


func _drawing() -> void:
	var site := Vector3(30, 0, 30)
	for level in 3:
		if await _place("vlonder", site + Vector3(0, level + 3.0, 0), Vector3.DOWN) < 0:
			return
	var edge := site + Vector3(0, 2.5, 1)
	_stand(site + Vector3(4, 0, 3))
	await _ticks(3)

	# It begins on the stack's top edge, as its shortest self.
	var begun: Dictionary = _structures.begin("glijbaan", _back_at(edge, Vector3.BACK))
	var own := _sockets_of("glijbaan")
	var near: int = begun["begin"].get("own", -1)
	_expect("a glijbaan begins on the top edge of a stack three high, 2 m long",
		begun["ok"] and begun["on_socket"] and near >= 0 and _socket_on("glijbaan", begun["begin"]["xf"], BASE + edge, Vector3.BACK) == near
		and (begun["rek"]["d"] as Vector3).length() > 5.99, begun)
	if not begun["ok"]:
		return

	# Drawn out over the ground: straight on from the edge, level, in steps.
	var drawn: Dictionary = _structures.draw("glijbaan", begun["begin"], _down_on(site + Vector3(0.3, 0, 11.2)))
	var cost := roundi(20.0 * 10.0 / 8.0)
	_expect("drawn out to 10.2 m off it is 10 m long, level, and costs by its length",
		drawn["ok"] and not drawn["on_socket"] and is_equal_approx(drawn["length"], 10.0) and drawn["cost"] == cost and drawn["lift"] == 0, drawn)
	var first := await _build_rek("glijbaan", drawn["xf"], drawn["rek"])
	if first < 0:
		return
	var end := site + Vector3(0, 2.5, 11)
	_expect("built, it is what was drawn and what it cost is kept", _structures.info(first)["paid"] == cost
		and _structures.info(first)["rek"] == drawn["rek"] and _taken(edge) and not _taken(end), _structures.info(first))
	var lifted: Dictionary = _structures.draw("glijbaan", begun["begin"], _down_on(site + Vector3(4.0, 0, 11.2)), 2)
	_expect("where one stands another is refused", not lifted["ok"] and lifted["reason"] == "Daar staat iets in de weg", lifted)

	# The next one begins on its end and reaches a stack that stands off the line.
	var other := site + Vector3(0.7, 0, 22.4)
	_stand(other + Vector3(4, 0, 0))
	await _ticks(3)
	for level in 3:
		if await _build("vlonder", Transform3D(Basis.IDENTITY, BASE + other + Vector3(0, level, 0))) < 0:
			return
	var far_edge := other + Vector3(0, 2.5, -1)
	_stand(site + Vector3(4, 0, 13))
	await _ticks(3)
	begun = _structures.begin("glijbaan", _back_at(end, Vector3.BACK))
	_expect("the next one begins on its end", begun["ok"] and begun["on_socket"]
		and ((begun["begin"]["at"] as Vector3) - BASE).distance_to(end) < 0.01, begun)
	drawn = _structures.draw("glijbaan", begun["begin"], _down_on(other + Vector3(0.1, 0, -1.3)))
	_expect("drawn to the foot of that stack its far end joins the stack's edge, 0.7 m aside",
		drawn["ok"] and drawn["on_socket"] and absf(float(drawn["length"]) - Vector2(0.7, 10.4).length()) < 0.01, drawn)
	var second := await _build_rek("glijbaan", drawn["xf"], drawn["rek"])
	if second < 0:
		return
	_expect("both its ends are joined", _taken(end) and _taken(far_edge), [_taken(end), _taken(far_edge)])
	# The stack's edges lie above each other: the taken one is passed over, and
	# the ones under it are too low for a glijbaan to stand at.
	var lower: Dictionary = _structures.draw("glijbaan", begun["begin"], _down_on(other + Vector3(0.1, 0, -1.3)))
	_expect("a taken socket is not joined again, and the edges under it are too low: its far end joins none",
		not lower["on_socket"], lower)
	lower = _structures.draw("glijbaan", begun["begin"], _down_on(other + Vector3(0.1, 0, -1.3)), -4)
	_expect("nor with the wheel four notches down: it does not go lower than standing on the ground",
		not lower["on_socket"] and (lower["rek"] == null or is_zero_approx((lower["rek"]["d"] as Vector3).y)), lower)

	# An edge too low for it.
	var low := site + Vector3(10, 0, 0)
	for level in 2:
		if await _place("vlonder", low + Vector3(0, level + 3.0, 0), Vector3.DOWN) < 0:
			return
	_stand(low + Vector3(4, 0, 3))
	await _ticks(3)
	begun = _structures.begin("glijbaan", _back_at(low + Vector3(0, 1.5, 1), Vector3.BACK))
	_expect("on the edge of a stack two high it is refused: too low", begun["on_socket"] and not begun["ok"]
		and begun["reason"] == "Te laag: een glijbaan is 2,5 m hoog", begun)
	# A look out over that edge at the ground 5 m beyond it: the edge will not
	# take it, so it begins on that ground.
	var over := {"origin": BASE + low + Vector3(0, 3.2, -1), "dir": (Vector3(0, 0, 6) - Vector3(0, 3.2, -1)).normalized()}
	var passed: Dictionary = _structures.snap("vlonder", over)
	begun = _structures.begin("glijbaan", over)
	_expect("with a look out over that edge at the ground beyond, it begins on that ground instead",
		passed["on_socket"] and begun["ok"] and not begun["on_socket"]
		and ((begun["begin"]["at"] as Vector3) - BASE).distance_to(low + Vector3(0, 2.5, 6)) < 0.01, [passed, begun])

	# On open ground: it begins on the grid and turns to where it is drawn.
	var ground := site + Vector3(-10, 0, 0)
	_stand(ground + Vector3(3, 0, -3))
	await _ticks(3)
	begun = _structures.begin("glijbaan", _down_on(ground + Vector3(-0.3, 0, 0.4)))
	_expect("on open ground it begins on the grid, heading where the player faces", begun["ok"] and not begun["on_socket"]
		and ((begun["begin"]["at"] as Vector3) - BASE).distance_to(ground + Vector3(0, 2.5, 0)) < 0.01
		and ((begun["xf"] as Transform3D).basis * (own[0]["xf"] as Transform3D).basis.z).distance_to(Vector3.BACK) < 0.01, begun)
	var way := Basis(Vector3.UP, deg_to_rad(50.0)) * Vector3.BACK
	drawn = _structures.draw("glijbaan", begun["begin"], _down_on(ground + way * 6.2))
	var ridge_end: Vector3 = (drawn["xf"] as Transform3D) * ((own[drawn["rek"]["b"]]["xf"] as Transform3D).origin + drawn["rek"]["d"]) - BASE
	var snapped_way := Basis(Vector3.UP, deg_to_rad(45.0)) * Vector3.BACK
	_expect("drawn 6.2 m out at 50 degrees it turns 45 and is 6 m long, standing on the ground",
		drawn["ok"] and ridge_end.distance_to(ground + Vector3(0, 2.5, 0) + snapped_way * 6.0) < 0.01, [drawn, ridge_end])
	if await _build_rek("glijbaan", drawn["xf"], drawn["rek"]) < 0:
		return

	# What the host refuses.
	_denied.clear()
	_structures.request_build("glijbaan", drawn["xf"].translated(Vector3(0, 0, 30)), null, {"a": 1, "b": 0, "d": Vector3(0, 2, -6)})
	_structures.request_build("glijbaan", drawn["xf"].translated(Vector3(0, 0, 30)), null, {"a": 1, "b": 0, "d": Vector3(0, 0, 9)})
	_structures.request_build("glijbaan_bocht", drawn["xf"].translated(Vector3(0, 0, 30)), null, {"a": 1, "b": 0, "d": Vector3(0, 0, 1)})
	await _ticks(3)
	_expect("the host refuses a rek too steep, one too long, and one for a kind that does not stretch",
		_denied == ["Zo ver rekt het niet", "Zo ver rekt het niet", "Zo ver rekt het niet"], _denied)
	var no_begin: Dictionary = _structures.begin("glijbaan_bocht", _down_on(ground))
	_expect("a kind that is not drawn does not begin", not no_begin["ok"] and no_begin["begin"].is_empty(), no_begin)


## A line drawn from a stack five high: an aanloop, 6 m level, 10 m down to
## the ground and 12 m level, ridden like the line of whole pieces.
func _drawn_line() -> void:
	var stack := Vector3(-42, 0, 20)
	for level in 5:
		if await _place("vlonder", stack + Vector3(0, level + 3.0, 0), Vector3.DOWN) < 0:
			return
	var run_up := await _join("glijbaan_aanloop", stack + Vector3(0, 4.5, 1), Vector3.BACK, 0)
	if run_up.is_empty():
		return
	# [metres drawn out, wheel notches, the height its far end comes to]
	var points: Array[Vector3] = [BASE + stack + Vector3(0, 4.5, 1), BASE + stack + Vector3(0, 4.5, 5)]
	for part: Array in [[6.0, 0, 4.5], [10.0, -4, 2.5], [12.0, 0, 2.5]]:
		var from := points[-1] - BASE
		_stand(from + Vector3(4, -from.y, 2))
		await _ticks(3)
		var begun: Dictionary = _structures.begin("glijbaan", _back_at(from, Vector3.BACK))
		var drawn: Dictionary = _structures.draw("glijbaan", begun["begin"], _down_on(Vector3(from.x, 0, from.z + part[0] + 0.1)), part[1])
		var to := from + Vector3(0, float(part[2]) - from.y, part[0])
		_expect("the line goes on %.0f m to %.1f m high" % [part[0], part[2]], begun["ok"] and drawn["ok"]
			and absf(float(drawn["length"]) - from.distance_to(to)) < 0.01 and drawn["lift"] == part[1], [begun, drawn])
		if not drawn["ok"] or await _build_rek("glijbaan", drawn["xf"], drawn["rek"]) < 0:
			return
		points.append(BASE + to)
	var joints: Array[float] = []
	for index in range(1, points.size() - 1):
		joints.append(_length(points.slice(0, index + 1)))
	var ridge := {"points": points, "length": _length(points), "joints": joints}
	print("[glijbanen] drawn line: %.1f m along the ridge, joints at %s" % [ridge["length"], joints])
	for step in SURF_LINES:
		var line := SURF_FIRST + step * SURF_STEP
		var ride := await _ride(line, ridge, stack)
		var worst := 0.0
		for joint: Dictionary in ride["joints"]:
			worst = maxf(worst, joint["lost"])
		print("[glijbanen] drawn ride x %.1f: %s, landed %.2f m/s at %.1f m, worst joint %.1f J/kg, longest off the faces %d ticks" % [
			line, "end %.2f m/s" % ride["exit"] if ride["reached"] else "fell off at %.1f m" % ride["left_s"], ride["entry"], ride["touch"], worst, ride["off_most"]])
		if line < SURF_GOOD_FROM - 0.001:
			continue
		var ahead := joints.filter(func(joint: float) -> bool: return joint > float(ride["touch"]) + JOINT_WINDOW)
		_expect("drawn ride x %.1f stays on the faces over every joint to the end" % line,
			ride["reached"] and ride["joints"].size() >= ahead.size() and ride["off_most"] <= SURF_OFF_MOST,
			"%s, %d of %d joints, longest off the faces %d ticks" % [
				"end" if ride["reached"] else "fell at %.1f m" % ride["left_s"], ride["joints"].size(), ahead.size(), ride["off_most"]])
		_expect("drawn ride x %.1f loses at most %.0f J/kg at any joint" % [line, JOINT_LOSS_MOST], worst <= JOINT_LOSS_MOST, "%.1f J/kg" % worst)
		_expect("drawn ride x %.1f leaves the line %.0f m/s faster than it landed" % [line, SURF_GAIN],
			ride["reached"] and ride["exit"] >= ride["entry"] + SURF_GAIN, "%.2f -> %.2f m/s" % [ride["entry"], ride["exit"]])


func _build_rek(kind: String, xf: Transform3D, rek: Variant) -> int:
	var before := _built.size()
	_structures.request_build(kind, xf, null, rek)
	await _ticks(2)
	if _built.size() == before:
		_expect("%s is built" % kind, false, _denied)
		return -1
	return _built.back()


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
## `stack` is the cell of the stack five high the line begins on.
## A line that bends: drawn like the one above, but each glijbaan heads off
## from the edge it begins on, to one side and then the other, one of them
## going down as well. Every piece lies flush against the one before it, so
## the ridge only kinks, and a surfer rides it to the end. Then the line
## reaches a glijbaan that stands apart at an angle.
func _bent_line() -> void:
	var stack := Vector3(40, 0, -36)
	for level in 5:
		if await _place("vlonder", stack + Vector3(0, level + 3.0, 0), Vector3.DOWN) < 0:
			return
	var run_up := await _join("glijbaan_aanloop", stack + Vector3(0, 4.5, 1), Vector3.BACK, 0)
	if run_up.is_empty():
		return
	var points: Array[Vector3] = [BASE + stack + Vector3(0, 4.5, 1), BASE + stack + Vector3(0, 4.5, 5)]
	var out := Vector3.BACK
	# [degrees it heads off, metres drawn out, wheel notches, the height its far end comes to]
	for part: Array in BENT_LINE:
		var from := points[-1] - BASE
		var lean := deg_to_rad(part[0])
		var heading := Basis(Vector3.UP, lean) * out
		_stand(from + Vector3(4, -from.y, 2))
		await _ticks(3)
		var begun: Dictionary = _structures.begin("glijbaan", _back_at(from, out))
		var spot := from + heading * (float(part[1]) + 0.1)
		var drawn: Dictionary = _structures.draw("glijbaan", begun["begin"], _down_on(Vector3(spot.x, 0, spot.z)), part[2])
		var to := from + heading * float(part[1])
		to.y = part[3]
		var turn := float((drawn["rek"] as Dictionary).get("turn", 0.0)) if drawn["rek"] != null else 0.0
		_expect("the line heads off %.1f degrees for %.0f m to %.1f m high, its far face turned twice as far" % [part[0], part[1], part[3]],
			begun["ok"] and drawn["ok"] and absf(float(drawn["length"]) - from.distance_to(to)) < 0.01 and absf(turn - 2.0 * lean) < 0.001
			and ((drawn["xf"] as Transform3D) * Vector3(0, 2.5, -4)).distance_to(BASE + from) < 0.01, [begun, drawn])
		var id := await _build_rek("glijbaan", drawn["xf"], drawn["rek"]) if drawn["ok"] else -1
		if id < 0:
			return
		points.append(BASE + to)
		out = Basis(Vector3.UP, 2.0 * lean) * out
		_expect("built, it is what was drawn; its far edge lies at the end of its ridge, facing on along the bend",
			_structures.info(id)["rek"] == drawn["rek"] and not _edge_facing(to, out).is_empty(), [to, out, _structures.info(id)])
	var joints: Array[float] = []
	for index in range(1, points.size() - 1):
		joints.append(_length(points.slice(0, index + 1)))
	var ridge := {"points": points, "length": _length(points), "joints": joints}
	print("[glijbanen] bent line: %.1f m along the ridge, joints at %s" % [ridge["length"], joints])
	for step in SURF_LINES:
		var line := SURF_FIRST + step * SURF_STEP
		var ride := await _ride(line, ridge, stack)
		var worst := 0.0
		for joint: Dictionary in ride["joints"]:
			worst = maxf(worst, joint["lost"])
		print("[glijbanen] bent ride x %.1f: %s, landed %.2f m/s at %.1f m, worst joint %.1f J/kg, longest off the faces %d ticks" % [
			line, "end %.2f m/s" % ride["exit"] if ride["reached"] else "fell off at %.1f m" % ride["left_s"], ride["entry"], ride["touch"], worst, ride["off_most"]])
		if line < SURF_GOOD_FROM - 0.001:
			continue
		var ahead := joints.filter(func(joint: float) -> bool: return joint > float(ride["touch"]) + JOINT_WINDOW)
		_expect("bent ride x %.1f stays on the faces over every joint to the end" % line,
			ride["reached"] and ride["joints"].size() >= ahead.size() and ride["off_most"] <= SURF_OFF_MOST,
			"%s, %d of %d joints, longest off the faces %d ticks" % [
				"end" if ride["reached"] else "fell at %.1f m" % ride["left_s"], ride["joints"].size(), ahead.size(), ride["off_most"]])
		_expect("bent ride x %.1f loses at most %.0f J/kg at any joint" % [line, JOINT_LOSS_MOST], worst <= JOINT_LOSS_MOST, "%.1f J/kg" % worst)

	# A glijbaan that stands on its own ahead of the line, turned 15 degrees
	# from it: the line reaches its near edge. The piece that does leans to
	# get there and turns its far face to it, so both its ends lie flush.
	var end := points[-1] - BASE
	var apart := end + Basis(Vector3.UP, deg_to_rad(8.0)) * Vector3(0, -end.y, 9)
	var turned := Basis(Vector3.UP, deg_to_rad(15.0)) * out
	_stand(apart + Vector3(4, 0, 2))
	await _ticks(3)
	var alone: Dictionary = _structures.begin("glijbaan", _down_on(apart))
	var its_edge: Vector3 = (alone["begin"]["at"] as Vector3) - BASE if alone["ok"] else apart
	var stood: Dictionary = _structures.draw("glijbaan", alone["begin"], _down_on(Vector3(its_edge.x, 0, its_edge.z) + turned * 6.1)) if alone["ok"] else {"ok": false}
	_expect("a glijbaan stands on its own ahead of the line, turned 15 degrees from it", alone["ok"] and not alone["on_socket"] and stood["ok"]
		and (stood["xf"] as Transform3D).basis.z.distance_to(turned) < 0.01, [alone, stood])
	if not stood["ok"] or await _build_rek("glijbaan", stood["xf"], stood["rek"]) < 0:
		return
	_stand(end + Vector3(4, -end.y, 2))
	await _ticks(3)
	var last: Dictionary = _structures.begin("glijbaan", _back_at(end, out))
	var reach: Dictionary = _structures.draw("glijbaan", last["begin"], _down_on(Vector3(its_edge.x, 0, its_edge.z)))
	var leans := out.signed_angle_to(Vector3(its_edge.x - end.x, 0, its_edge.z - end.z), Vector3.UP)
	var far_turn := float((reach["rek"] as Dictionary).get("turn", 0.0)) if reach["rek"] != null else 0.0
	_expect("the line reaches its near edge: it leans %.1f degrees to get there and its far face turns 15 degrees to lie flush" % rad_to_deg(leans),
		last["ok"] and reach["ok"] and reach["on_socket"] and absf(far_turn - deg_to_rad(15.0)) < 0.001
		and absf(float(reach["length"]) - end.distance_to(its_edge)) < 0.01, [last, reach])
	if not reach["ok"] or await _build_rek("glijbaan", reach["xf"], reach["rek"]) < 0:
		return
	_expect("both its ends are joined", _taken(end) and _taken(its_edge), [_taken(end), _taken(its_edge)])


## The free socket at `at` (relative to BASE) whose +Z is `out`, or {}.
func _edge_facing(at: Vector3, out: Vector3) -> Dictionary:
	for socket: Dictionary in _structures.sockets():
		var xf: Transform3D = socket["xf"]
		if xf.origin.distance_to(BASE + at) < 0.02 and xf.basis.z.distance_to(out) < 0.01 and not bool(socket["taken"]):
			return socket
	return {}


func _ride(line: float, ridge: Dictionary, stack := SURF_STACK) -> Dictionary:
	var points: Array[Vector3] = ridge["points"]
	var total: float = ridge["length"]
	var joints: Array = ridge["joints"]
	_brain.yaw = PI
	_brain.move = Vector2.ZERO
	_brain.jump = false
	_me.velocity = Vector3.ZERO
	_me.teleport(Transform3D(Basis.IDENTITY, BASE + stack + Vector3(line, 4.55, -0.65)))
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
