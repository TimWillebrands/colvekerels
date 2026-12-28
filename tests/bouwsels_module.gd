extends "res://core/module.gd"
## Checks the building module on the frozen test level:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn --level=res://tests/oefenbaan.tscn \
##       --with=torens:res://modules/torens/torens.tscn --with=bouwsels:res://modules/bouwsels/bouwsels.tscn \
##       --with=test:res://tests/bouwsels_module.gd
##
## First how pieces join and stretch (passen.gd on its own, no scene), a
## deck instance stretched and its model cut to measure, then the host's
## rules with stand-in "treasury" and "progress" that come and go, removing
## and the refund, the support rule, decks against a tower's sides, a tower
## placed against a deck's edge, a row toward a tower (straight and turned,
## 2.4 m and 0.6 m short of it) closed by a stretched deck that a kolver walks
## over, a forged stretch
## refused, pieces over the road (on it, too low, high enough, long, sloped,
## stretched, a zipline's poles, a level's own piece, loose and fixed), the two-point piece, a real kolver
## walking from deck to deck and jumping onto a stacked one, building out of a
## square's edge, looking out over a deck's edges from anywhere on it, and the
## two build modes leaving each other. Prints BOUWSELS PASS or BOUWSELS FAIL and exits
## 0 or 1.
##
## Network (tests/bouwsels_net.sh): --bouwsels-net=host|client|late. The host
## builds a row, a stack and a stretched deck; a client builds a deck (and three
## the host must refuse); every peer reports the pieces it sees and the host
## compares them.

const Passen = preload("res://modules/bouwsels/passen.gd")
const Maatwerk = preload("res://modules/bouwsels/maatwerk.gd")
const Aansluiting = preload("res://modules/bouwsels/aansluiting.gd")

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := -0.3
	var move := Vector2.ZERO
	var jump := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump}


class NepSchatkist extends RefCounted:
	var purse := 1000
	var spent: Array[int] = []
	var added: Array[int] = []

	func coins() -> int:
		return purse

	func spend(amount: int) -> bool:
		if amount > purse:
			return false
		purse -= amount
		spent.append(amount)
		return true

	func add(amount: int, _reason: StringName = &"", _pos: Variant = null) -> void:
		purse += amount
		added.append(amount)


class NepAanwas extends RefCounted:
	var open := false

	func unlocked(_id: String) -> bool:
		return open


var _failed := false
var _brain := StillBrain.new()
var _built: Array[int] = []
var _removed: Array[Dictionary] = []
var _denied: Array[String] = []
var _modes: Array[String] = []
var _reports: Array = []
var _expected_reports := 2


func _module_setup() -> void:
	ctx.bus.on(&"structure.built", func(data: Dictionary) -> void: _built.append(int(data["id"])))
	ctx.bus.on(&"structure.removed", func(data: Dictionary) -> void: _removed.append(data))
	ctx.bus.on(&"structure.denied", func(data: Dictionary) -> void: _denied.append(str(data["reason"])))
	ctx.bus.on(&"structures.mode", func(data: Dictionary) -> void: _modes.append(str(data["kind"])))
	ctx.net.on_event(&"bouwsels_test:report", _host_on_report)
	ctx.net.on_event(&"bouwsels_test:done", func(_sender: int, data: Variant) -> void:
		print("[bouwsels] host says: %s" % data)
		get_tree().quit(0 if str(data) == "PASS" else 1))


func _module_start() -> void:
	var mode := str(ctx.args.get("bouwsels-net", ""))
	if mode == "":
		_run_solo()
	elif mode == "host":
		_run_net_host()
	else:
		_run_net_client(mode)


# --- solo ----------------------------------------------------------------------

func _run_solo() -> void:
	var structures := ctx.service(&"structures")
	var kolvers := ctx.service(&"kolvers")
	var arena := ctx.service(&"arena")
	var mods := ctx.service(&"mods")
	if structures == null or kolvers == null or arena == null or mods == null:
		_finish("a service is missing")
		return
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null or arena.markers(&"pad").is_empty():
		await get_tree().physics_frame
	await _ticks(10)

	# The kinds, in the order of `pieces`, with their scenes' numbers.
	var kinds: Array = structures.kinds()
	var ids: Array = kinds.map(func(k: Dictionary) -> String: return k["id"])
	_expect("the first four kinds in order", ids.slice(0, 4) == ["vlonder", "glijbaan", "tokkelbaan", "springplank"], ids)
	_expect("every kind names its group of the build menu", kinds.all(func(k: Dictionary) -> bool: return str(k["category"]) != "" and not k.has("key")), kinds.map(func(k: Dictionary) -> String: return str(k["category"])))
	var costs := {}
	for kind: Dictionary in kinds:
		costs[kind["id"]] = _scene_number(kind["id"], "cost")
		_expect("%s costs what its scene says" % kind["id"], kind["cost"] == costs[kind["id"]] and kind["base_cost"] == costs[kind["id"]], kind)

	_joining()
	_stretching()
	_drawing()
	_stretched_instance()
	_cut_to_measure()
	_bent_instance()

	var pad: Node = arena.markers(&"pad")[0]
	var open := _open_spot(pad, structures, kolvers)
	_expect("found open ground", open != Vector3.INF, open)
	if open == Vector3.INF:
		_finish("")
		return
	await _rules(structures, kolvers, arena, pad, mods, open, costs)
	await _over_road(structures, kolvers, arena, pad)
	await _removing(structures, kolvers, open, costs)
	await _support(structures, kolvers, open)
	await _tower_sides(structures, kolvers, open)
	await _tower_joins(structures, kolvers, open)
	await _stretched_row(structures, kolvers, open, 0.0, 2.4)
	await _stretched_row(structures, kolvers, open, 10.0, 2.4)
	await _stretched_row(structures, kolvers, open, 0.0, 0.6)
	await _stretched_row(structures, kolvers, open, 10.0, 0.6)
	await _forged(structures, kolvers, open)
	await _two_points(structures, kolvers, open)
	await _walking(structures, kolvers, open)
	await _square_edges(structures, kolvers, arena, pad, open)
	await _looking_out(structures, kolvers, open)
	await _modes_exclude(structures)

	# Reset.
	await _build(structures, "vlonder", _at(open))
	_expect("a piece stands before the reset", structures.count() > 0, structures.count())
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)
	_expect("match.reset removes every piece", structures.count() == 0, structures.count())
	_finish("")


# --- how pieces join, without a scene ------------------------------------------

func _joining() -> void:
	var deck := _sockets_of("vlonder")
	var ramp := _sockets_of("glijbaan")
	var pole := _sockets_of("tokkelbaan")
	var flat := {"snap_radius": 1.5, "grid": 2.0, "ground": func(_x: float, _z: float) -> float: return 0.0}

	# Edge to edge: aim just past the +X edge of a deck at the origin.
	var placed := _placed(deck, Transform3D.IDENTITY, 1)
	var found := Passen.candidates(deck, placed, {"point": Vector3(1.2, 0.45, 0.1), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a deck lies flush against an edge", found, Transform3D(Basis.IDENTITY, Vector3(2, 0, 0)), true)

	# Stack: aim at the middle of the deck.
	found = Passen.candidates(deck, placed, {"point": Vector3(0.1, 0.5, -0.2), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a deck stacks one higher", found, Transform3D(Basis.IDENTITY, Vector3(0, 1, 0)), true)

	# Quarter turns on a stack, and none on an edge.
	found = Passen.candidates(deck, placed, {"point": Vector3(0.1, 0.5, -0.2), "yaw": 0.0}, 1, 0, flat)
	_expect_xf("R turns a stacked deck a quarter", found, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 1, 0)), true)
	found = Passen.candidates(deck, placed, {"point": Vector3(1.2, 0.45, 0.1), "yaw": 0.0}, 3, 0, flat)
	_expect_xf("R does not turn a piece on an edge", found, Transform3D(Basis.IDENTITY, Vector3(2, 0, 0)), true)

	# A ramp on the +Z edge of the top of a stack three high: its ridge is
	# level with the deck and it stands on the ground. Both ends are the same,
	# so there is one way it fits.
	var high_deck := _placed(deck, Transform3D(Basis.IDENTITY, Vector3(0, 2, 0)), 2)
	found = Passen.candidates(ramp, high_deck, {"point": Vector3(0.1, 2.5, 1.3), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a ramp's end joins a deck edge on the ground", found, Transform3D(Basis.IDENTITY, Vector3(0, 0, 5)), true)
	_expect("one way a ramp fits an edge", found.size() == 1, found.size())

	# A ramp on a ramp's end continues the line on the ground.
	var ramp_placed := _placed(ramp, Transform3D.IDENTITY, 3)
	found = Passen.candidates(ramp, ramp_placed, {"point": Vector3(0.2, 2.4, 4.4), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a ramp joins a ramp end to end on the ground", found, Transform3D(Basis.IDENTITY, Vector3(0, 0, 8)), true)

	# A deck on either end of a ramp has its top at the ridge.
	found = Passen.candidates(deck, ramp_placed, {"point": Vector3(0.2, 2.4, 4.4), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a deck on a ramp's front end has its top at the ridge", found, Transform3D(Basis.IDENTITY, Vector3(0, 2, 5)), true)
	found = Passen.candidates(deck, ramp_placed, {"point": Vector3(0.2, 2.4, -4.4), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a deck on a ramp's back end has its top at the ridge", found, Transform3D(Basis.IDENTITY, Vector3(0, 2, -5)), true)

	# A pole stands on a deck's top, its foot on the planks.
	found = Passen.candidates(pole, placed, {"point": Vector3(0.0, 0.5, 0.0), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a pole stands on a deck", found, Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), true)

	# Taken sockets are skipped: with a deck already at +X, aiming at that
	# edge does not offer the same place again.
	var two := _placed(deck, Transform3D.IDENTITY, 1)
	two.append_array(_placed(deck, Transform3D(Basis.IDENTITY, Vector3(2, 0, 0)), 4))
	Passen.mark_taken(two)
	var taken := two.filter(func(s: Dictionary) -> bool: return s["taken"])
	_expect("the shared edge is taken on both decks", taken.size() == 2, taken.size())
	found = Passen.candidates(deck, two, {"point": Vector3(1.2, 0.45, 0.1), "yaw": 0.0}, 0, 0, flat)
	var again := found.filter(func(c: Dictionary) -> bool: return (c["xf"] as Transform3D).origin.distance_to(Vector3(2, 0, 0)) < 0.05)
	_expect("a taken socket is skipped", again.is_empty() and not found.is_empty(), found.map(func(c: Dictionary) -> Vector3: return (c["xf"] as Transform3D).origin))
	var stacked := _placed(deck, Transform3D.IDENTITY, 1)
	stacked.append_array(_placed(deck, Transform3D(Basis.IDENTITY, Vector3(0, 1, 0)), 5))
	Passen.mark_taken(stacked)
	found = Passen.candidates(deck, stacked, {"point": Vector3(0.1, 0.55, 0.1), "yaw": 0.0}, 0, 0, flat)
	_expect("a taken top is not offered again", found.all(func(c: Dictionary) -> bool: return (c["xf"] as Transform3D).origin.distance_to(Vector3(0, 1, 0)) > 0.05), found.map(func(c: Dictionary) -> Vector3: return (c["xf"] as Transform3D).origin))

	# Away from sockets: the grid, turned from where the player faces.
	var none: Array[Dictionary] = []
	found = Passen.candidates(deck, none, {"point": Vector3(3.1, 0.0, -4.9), "yaw": 0.3}, 0, 0, flat)
	_expect_xf("open ground snaps to the grid", found, Transform3D(Basis.IDENTITY, Vector3(4, 0, -4)), false)
	found = Passen.candidates(deck, none, {"point": Vector3(3.1, 0.0, -4.9), "yaw": 1.4}, 1, 0, flat)
	_expect_xf("grid yaw: facing in quarter turns plus R", found, Transform3D(Basis(Vector3.UP, PI), Vector3(4, 0, -4)), false)
	var hilly := {"snap_radius": 1.5, "grid": 2.0, "ground": func(x: float, _z: float) -> float: return 0.3 if x > 5.0 else 0.0}
	found = Passen.candidates(deck, none, {"point": Vector3(6.2, 0.3, 0.4), "yaw": 0.0}, 0, 0, hilly)
	_expect_xf("grid height from the ground under the cell", found, Transform3D(Basis.IDENTITY, Vector3(6, 0.3, 0)), false)
	var fine := {"snap_radius": 1.5, "grid": 0.5, "ground": flat["ground"]}
	found = Passen.candidates(deck, none, {"point": Vector3(6.2, 0.0, 0.4), "yaw": 0.0}, 0, 0, fine)
	_expect_xf("the grid follows its size", found, Transform3D(Basis.IDENTITY, Vector3(6, 0, 0.5)), false)
	var nowhere := {"snap_radius": 1.5, "grid": 2.0, "ground": func(_x: float, _z: float) -> float: return NAN}
	found = Passen.candidates(deck, none, {"point": Vector3(6.2, 0.0, 0.4), "yaw": 0.0}, 0, 0, nowhere)
	_expect("no ground, no place", found.is_empty(), found)
	found = Passen.candidates(deck, placed, {"point": Vector3(4.0, 0.0, 0.0), "yaw": 0.0}, 0, 0, flat)
	_expect_xf("a socket out of snap_radius is ignored", found, Transform3D(Basis.IDENTITY, Vector3(4, 0, 0)), false)


## A deck joined to the +X edge of a deck at the origin, with a wall (one
## edge socket of another owner) facing back at it somewhere past its far
## edge: the deck stretches to reach the wall within the vlonder's limits.
func _stretching() -> void:
	var deck := _sockets_of("vlonder")
	var placed := _placed(deck, Transform3D.IDENTITY, 1)
	var proto: Node = (load("res://modules/bouwsels/vlonder.tscn") as PackedScene).instantiate()
	var limits: Dictionary = proto.stretch_limits()
	proto.free()
	_expect("the vlonder may get 1.75 m shorter or 1 m longer and move 0.4 m aside or up, at any slope",
		limits == {"shorter": 1.75, "longer": 1.0, "aside": 0.4, "rise": 0.4, "slope": 0.0, "bend": 0.0}, limits)
	var options := {"snap_radius": 1.5, "grid": 2.0, "ground": func(_x: float, _z: float) -> float: return 0.0,
		"stretch": limits, "stretch_angle": 20.0}
	var aim := {"point": Vector3(1.2, 0.45, 0.1), "yaw": 0.0}
	# Where the game aims from a deck with a look out over its edge: the edge
	# itself. A wall under a metre off is then within snap_radius too.
	var at_edge := {"point": Vector3(1.0, 0.5, 0.0), "yaw": 0.0}
	# The far edge of the new deck lands at x 3; each wall stands somewhere else.
	for case: Array in [
			["a gap of 2.3 m", Vector3(3.3, 0.5, 0), 0.0, 0.3, aim],
			["a gap of 1.6 m", Vector3(2.6, 0.5, 0), 0.0, -0.4, aim],
			["a gap of 0.6 m", Vector3(1.6, 0.5, 0), 0.0, -1.4, at_edge],
			["a gap of 0.3 m, 0.3 m aside", Vector3(1.3, 0.5, 0.3), 0.0, -1.7, at_edge],
			["0.3 m aside", Vector3(3.0, 0.5, 0.3), 0.0, 0.0, aim],
			["0.3 m up and 0.2 m further", Vector3(3.2, 0.8, 0), 0.0, 0.2, aim],
			["a wall turned 15 degrees", Vector3(3.4, 0.5, 0.1), 15.0, 0.4, aim]]:
		var wall := _wall(case[1], case[2])
		var found := Passen.candidates(deck, _with(placed, wall), case[4], 0, 0, options)
		var what := "with %s the last deck stretches" % case[0]
		if found.is_empty() or not found[0].has("rek"):
			_expect(what, false, found)
			continue
		var rek: Dictionary = found[0]["rek"]
		var p_a: Vector3 = (deck[rek["a"]]["xf"] as Transform3D).origin
		var p_b: Vector3 = (deck[rek["b"]]["xf"] as Transform3D).origin
		var xf: Transform3D = found[0]["xf"]
		var reaches := (xf * Passen.stretch(p_a, p_b, rek["d"]) * p_b).distance_to(case[1])
		var stays := (xf * Passen.stretch(p_a, p_b, rek["d"]) * p_a).distance_to(Vector3(1, 0.5, 0))
		var along: float = (rek["d"] as Vector3).dot((p_b - p_a).normalized())
		_expect(what, xf.origin.distance_to(Vector3(2, 0, 0)) < 0.01 and reaches < 0.001 and stays < 0.001
			and absf(along - case[3]) < 0.001 and found[0]["far"] == placed.size(),
			"%s: far end %.3f m off the wall, near end %.3f m off the edge, %.2f m along" % [rek, reaches, stays, along])
	for case: Array in [
			["a gap of 3.2 m", Vector3(4.2, 0.5, 0), 0.0, aim],
			["a gap of 0.2 m", Vector3(1.2, 0.5, 0), 0.0, at_edge],
			["0.5 m aside", Vector3(3.0, 0.5, 0.5), 0.0, aim],
			["0.5 m up", Vector3(3.0, 1.0, 0), 0.0, aim],
			["a wall turned 25 degrees", Vector3(3.2, 0.5, 0), 25.0, aim]]:
		var found := Passen.candidates(deck, _with(placed, _wall(case[1], case[2])), case[3], 0, 0, options)
		_expect("with %s the deck does not stretch" % case[0], not found.is_empty() and not found[0].has("rek")
			and (found[0]["xf"] as Transform3D).origin.distance_to(Vector3(2, 0, 0)) < 0.01, found.slice(0, 1))
	var exact := Passen.candidates(deck, _with(placed, _wall(Vector3(3, 0.5, 0), 0.0)), aim, 0, 0, options)
	_expect("a far edge that already fits does not stretch", not exact.is_empty() and not exact[0].has("rek"), exact.slice(0, 1))
	var still := options.duplicate()
	still["stretch"] = {"shorter": 0.0, "longer": 0.0, "aside": 0.0, "rise": 0.0}
	var stiff := Passen.candidates(deck, _with(placed, _wall(Vector3(3.3, 0.5, 0), 0.0)), aim, 0, 0, still)
	_expect("a kind with no stretch does not stretch", not stiff.is_empty() and not stiff[0].has("rek"), stiff.slice(0, 1))
	# What the host accepts from a peer.
	var good := {"a": 2, "b": 3, "d": Vector3(0.3, 0, 0)}
	_expect("the host takes a rek within the limits", Passen.rek_ok(good, deck, limits), good)
	var short := {"a": 2, "b": 3, "d": Vector3(-1.7, 0, 0)}
	_expect("the host takes a deck 0.3 m long", Passen.rek_ok(short, deck, limits), short)
	for bad: Variant in [{"a": 2, "b": 3, "d": Vector3(1.3, 0, 0)}, {"a": 2, "b": 3, "d": Vector3(-1.8, 0, 0)}, {"a": 2, "b": 3, "d": Vector3(0, 0, 0.5)},
			{"a": 2, "b": 2, "d": Vector3.ZERO}, {"a": 0, "b": 2, "d": Vector3.ZERO}, {"a": 2, "b": 9, "d": Vector3.ZERO},
			{"a": 2, "b": 3}, "rek"]:
		_expect("the host refuses rek %s" % [bad], not Passen.rek_ok(bad, deck, limits), bad)
	_expect("the host refuses any rek for a kind that does not stretch", not Passen.rek_ok(good, deck, still["stretch"]), good)


## A deck instance stretched 0.4 m longer and 0.2 m aside at its +X edge:
## its far socket and the far side of its planks move there, its near side
## stays, its model is cut to reach there and stays where it is, and
## stretch(null) gives the deck its own shape back. A ghost (no sockets)
## stretches the same way.
## A glijbaan drawn out (passen.gd draw()): its near socket, at z = -4 of a
## piece at the origin and 2.5 m up, stays; its far socket goes where the aim
## is, within the glijbaan's limits.
func _drawing() -> void:
	var ramp := _sockets_of("glijbaan")
	var proto: Node = (load("res://modules/bouwsels/glijbaan.tscn") as PackedScene).instantiate()
	var limits: Dictionary = proto.stretch_limits()
	_expect("the glijbaan is drawn out: 6 m shorter to 8 m longer, 4 m up or down, no steeper than 30 degrees, heading off up to 7.5 degrees",
		proto.get("drawn") == true and limits == {"shorter": 6.0, "longer": 8.0, "aside": 2.0, "rise": 4.0, "slope": 30.0, "bend": 7.5}
		and proto.get("draw_bend_step") == 3.75, limits)
	var cost := float(proto.get("cost"))
	var prices := [proto.price(null), proto.price({"a": 1, "b": 0, "d": Vector3(0, 0, -4)}), proto.price({"a": 1, "b": 0, "d": Vector3(0, 0, 8)}),
		proto.price({"a": 1, "b": 0, "d": Vector3(0, 0, -6)})]
	_expect("its price goes with its length", prices == [cost, cost * 0.5, cost * 2.0, cost * 0.25], prices)
	_expect("a rek says how long it is", is_equal_approx(proto.length({"a": 1, "b": 0, "d": Vector3(0, 3, -4)}), 5.0), proto.length({"a": 1, "b": 0, "d": Vector3(0, 3, -4)}))
	proto.free()
	_expect("it is drawn from its back end to its front end", Passen.ends(ramp) == [1, 0], Passen.ends(ramp))
	_expect("a bocht has no two ends that face opposite ways to draw between", Passen.ends(_sockets_of("glijbaan_bocht")) == [-1, -1], Passen.ends(_sockets_of("glijbaan_bocht")))
	var none: Array[Dictionary] = []
	var options := {"stretch": limits, "stretch_angle": 20.0, "snap_radius": 1.5, "step": 0.5, "turn_step": 15.0, "bend_step": 3.75, "lift": 0.0,
		"ground": func(_x: float, _z: float) -> float: return 0.0}
	var near := Vector3(0, 2.5, -4)
	var here := Transform3D.IDENTITY

	# The length: toward the aim in steps, between the shortest and the longest.
	var made := Passen.draw(ramp, 1, here, false, Vector3(0, 0, 5.3), none, null, options)
	_expect("it goes toward the aim, its length in steps of half a metre, level with its beginning",
		(made["end"] as Vector3).distance_to(Vector3(0, 2.5, 5.5)) < 0.001 and is_equal_approx(made["length"], 9.5)
		and (made["rek"]["d"] as Vector3).distance_to(Vector3(0, 0, 1.5)) < 0.001 and made["rek"]["a"] == 1 and made["rek"]["b"] == 0
		and (made["xf"] as Transform3D).is_equal_approx(here) and made["far"] == -1, made)
	made = Passen.draw(ramp, 1, here, false, near, none, null, options)
	_expect("with the aim on its beginning it is its shortest self", is_equal_approx(made["length"], 2.0) and (made["end"] as Vector3).distance_to(Vector3(0, 2.5, -2)) < 0.001, made)
	made = Passen.draw(ramp, 1, here, false, Vector3(0, 0, 40), none, null, options)
	_expect("it stops at its longest", is_equal_approx(made["length"], 16.0) and Passen.rek_ok(made["rek"], ramp, limits), made)
	made = Passen.draw(ramp, 1, here, false, Vector3(0, 0, 4.1), none, null, options)
	_expect("at the length the scene made it, it has no rek", made["rek"] == null and is_equal_approx(made["length"], 8.0), made)

	# The heading: one that begins on the ground turns about its beginning,
	# one that begins on a socket stays flush there and heads off a little.
	var aside := near + Basis(Vector3.UP, deg_to_rad(40.0)) * Vector3(0, -2.5, 7.2)
	made = Passen.draw(ramp, 1, here, false, aside, none, null, options)
	var heading := Basis(Vector3.UP, deg_to_rad(45.0)) * Vector3.BACK
	var turned: Transform3D = made["xf"]
	_expect("begun on the ground it turns toward the aim in steps of 15 degrees, about its beginning",
		(made["end"] as Vector3).distance_to(near + heading * 7.0) < 0.001 and (turned * (ramp[1]["xf"] as Transform3D).origin).distance_to(near) < 0.001
		and turned.basis.z.distance_to(heading) < 0.001 and (made["rek"]["d"] as Vector3).distance_to(Vector3(0, 0, -1)) < 0.001, made)
	made = Passen.draw(ramp, 1, here, true, Vector3(0.2, 0, 3.2), none, null, options)
	_expect("begun on a socket it goes straight on while the aim is nearly ahead",
		(made["xf"] as Transform3D).is_equal_approx(here) and (made["end"] as Vector3).distance_to(Vector3(0, 2.5, 3.0)) < 0.001
		and not (made["rek"] as Dictionary).has("turn"), made)
	made = Passen.draw(ramp, 1, here, true, aside, none, null, options)
	var bent := Basis(Vector3.UP, deg_to_rad(7.5)) * Vector3.BACK
	var bent_rek: Dictionary = made["rek"]
	_expect("with the aim aside it heads off, no further than 7.5 degrees, and stays where it began; its far face is turned twice as far",
		(made["xf"] as Transform3D).is_equal_approx(here) and (made["end"] as Vector3).distance_to(near + bent * 6.0) < 0.001
		and is_equal_approx(made["length"], 6.0) and is_equal_approx(bent_rek["turn"], deg_to_rad(15.0)) and Passen.rek_ok(bent_rek, ramp, limits), made)
	made = Passen.draw(ramp, 1, here, true, near + Basis(Vector3.UP, deg_to_rad(-4.5)) * Vector3(0, -2.5, 7.2), none, null, options)
	_expect("it heads off in steps of 3.75 degrees, to either side",
		(made["end"] as Vector3).distance_to(near + Basis(Vector3.UP, deg_to_rad(-3.75)) * Vector3.BACK * 7.0) < 0.001
		and is_equal_approx(made["rek"]["turn"], deg_to_rad(-7.5)), made)
	made = Passen.draw(ramp, 1, here, true, near, none, null, options)
	_expect("bent, its shortest self is still 2 m and the host takes it", is_equal_approx(made["length"], 2.0), made)
	made = Passen.draw(ramp, 1, here, true, near + bent * 2.1 + Vector3.DOWN * 2.5, none, null, options)
	_expect("its shortest self heads off too, and the host takes it", is_equal_approx(made["length"], 2.0)
		and is_equal_approx(made["rek"]["turn"], deg_to_rad(15.0)) and Passen.rek_ok(made["rek"], ramp, limits), made)
	# Under the click that set its beginning the aim is still by that
	# beginning, anywhere in the cell: the piece does not swing round to it.
	var by_start := near + Vector3(1.2, -2.5, -0.7)
	var slanted := Transform3D(Basis(Vector3.UP, deg_to_rad(30.0)), Vector3.ZERO)
	slanted.origin = near - slanted.basis * near
	for joined: bool in [false, true]:
		made = Passen.draw(ramp, 1, slanted, joined, by_start, none, null, options)
		_expect("with the aim nearer its beginning than 2 m it keeps its heading (%s)" % ("on a socket" if joined else "on the ground"),
			(made["xf"] as Transform3D).is_equal_approx(slanted) and is_equal_approx(made["length"], 2.0)
			and (made["end"] as Vector3).distance_to(near + slanted.basis.z * 2.0) < 0.001 and not (made["rek"] as Dictionary).has("turn"), made)
	made = Passen.draw(ramp, 1, here, true, aside, none, null, options.merged({"stretch": limits.merged({"bend": 0.0}, true)}, true))
	_expect("a kind that does not bend goes straight on from a socket, as far as the aim is along it",
		(made["xf"] as Transform3D).is_equal_approx(here) and (made["end"] as Vector3).distance_to(Vector3(0, 2.5, 1.5)) < 0.001, made)
	# What the bend does to its shape: the near face stays, the far face turns.
	var shape := Passen.warp(near, Vector3(0, 2.5, 4), bent_rek["d"], bent_rek["turn"])
	var turned_out := Basis(Vector3.UP, deg_to_rad(15.0)) * Vector3.BACK
	var far_face: Array = [Vector3(0, 2.5, 4), Vector3(-2, 0, 4), Vector3(2, 0, 4)].map(func(p: Vector3) -> Vector3: return Passen.warped(shape, p))
	_expect("the far face of a bent piece is upright, turned 15 degrees, level and as wide as it was",
		far_face.all(func(p: Vector3) -> bool: return absf((p - near - bent * 6.0).dot(turned_out)) < 0.001)
		and absf((far_face[1] as Vector3).distance_to(far_face[2]) - 4.0) < 0.001 and is_zero_approx((far_face[1] as Vector3).y) and is_zero_approx((far_face[2] as Vector3).y), far_face)
	_expect("its near face stays as it was", [near, Vector3(-2, 0, -4), Vector3(2, 0, -4)].all(
		func(p: Vector3) -> bool: return Passen.warped(shape, p).distance_to(p) < 0.001), shape)
	var far_socket := Passen.warped_socket(shape, ramp[0]["xf"])
	_expect("its far socket faces out of that face, its near socket stays", far_socket.origin.distance_to(near + bent * 6.0) < 0.001
		and far_socket.basis.z.distance_to(turned_out) < 0.001 and Passen.warped_socket(shape, ramp[1]["xf"]).is_equal_approx(ramp[1]["xf"]), far_socket)

	# The far end joins a free socket by the aimed spot that faces back at it.
	var wall := func(at: Vector3, degrees: float) -> Array[Dictionary]:
		var basis := Basis(Vector3.UP, PI + deg_to_rad(degrees))
		var out: Array[Dictionary] = [{"kind": &"rand", "fits": [&"rand"], "twists": false, "width": 2.0,
			"xf": Transform3D(basis, at), "piece": -7, "base": basis, "taken": false}]
		return out
	var edge := Vector3(0.6, 3.5, 7.0)
	var by_edge := Vector3(0.5, 0, 7.4)
	made = Passen.draw(ramp, 1, here, true, by_edge, wall.call(edge, 0.0), null, options)
	_expect("its far end joins a free socket by the aimed spot: aside, higher and longer",
		made["far"] == 0 and (made["end"] as Vector3).distance_to(edge) < 0.001 and (made["rek"]["d"] as Vector3).distance_to(Vector3(0.6, 1.0, 3.0)) < 0.001
		and Passen.rek_ok(made["rek"], ramp, limits), made)
	_expect("to a socket that faces straight back its far face is not turned", not (made["rek"] as Dictionary).has("turn"), made)
	var off: Array[Dictionary] = wall.call(edge, 10.0)
	made = Passen.draw(ramp, 1, here, true, by_edge, off, null, options)
	shape = Passen.warp(near, Vector3(0, 2.5, 4), made["rek"]["d"], made["rek"]["turn"]) if made["far"] == 0 else {}
	_expect("begun on a socket it stays where it began and turns its far face to a socket that faces 10 degrees off",
		made["far"] == 0 and (made["xf"] as Transform3D).is_equal_approx(here) and (made["end"] as Vector3).distance_to(edge) < 0.001
		and is_equal_approx(made["rek"]["turn"], deg_to_rad(10.0)) and Passen.rek_ok(made["rek"], ramp, limits)
		and Passen.warped_socket(shape, ramp[0]["xf"]).basis.z.distance_to(-(off[0]["xf"] as Transform3D).basis.z) < 0.001, made)
	made = Passen.draw(ramp, 1, here, true, Vector3(3.1, 0, 7.4), wall.call(edge + Vector3(2.5, 0, 0), 0.0), null, options)
	_expect("it leans to reach a socket 3 m aside", made["far"] == 0 and Passen.rek_ok(made["rek"], ramp, limits), made)
	made = Passen.draw(ramp, 1, here, true, Vector3(3.1, 0, 7.4), wall.call(edge + Vector3(2.5, 0, 0), 0.0), null,
		options.merged({"stretch": limits.merged({"bend": 0.0}, true)}, true))
	_expect("a kind that does not bend shifts no further than 2 m aside", made["far"] == -1, made)
	made = Passen.draw(ramp, 1, here, false, by_edge, wall.call(edge, 10.0), null, options)
	turned = made["xf"]
	_expect("begun on the ground it turns to lie flush against that socket",
		made["far"] == 0 and turned.basis.z.distance_to(Basis(Vector3.UP, deg_to_rad(10.0)) * Vector3.BACK) < 0.001
		and (turned * (ramp[1]["xf"] as Transform3D).origin).distance_to(near) < 0.001 and (made["end"] as Vector3).distance_to(edge) < 0.001
		and Passen.rek_ok(made["rek"], ramp, limits), made)
	var cases := [["that faces away", wall.call(edge, 180.0), null], ["that faces 30 degrees off", wall.call(edge, 30.0), null],
		["6 m higher", wall.call(edge + Vector3(0, 5, 0), 0.0), null], ["it would lean 25 degrees to reach", wall.call(edge + Vector3(4.5, 0, 0), 0.0), null],
		["of what it begins on", wall.call(edge, 0.0), -7]]
	for case: Array in cases:
		var spot: Vector3 = (case[1][0]["xf"] as Transform3D).origin
		made = Passen.draw(ramp, 1, here, true, Vector3(spot.x, 0, spot.z + 0.4), case[1], case[2], options)
		_expect("its far end does not join a socket %s" % case[0], made["far"] == -1 and Passen.rek_ok(made["rek"], ramp, limits), made)
	var taken: Array[Dictionary] = wall.call(edge, 0.0)
	taken[0]["taken"] = true
	made = Passen.draw(ramp, 1, here, true, by_edge, taken, null, options)
	_expect("nor a taken one", made["far"] == -1, made)
	made = Passen.draw(ramp, 1, here, true, Vector3(0.5, 0, 30), wall.call(edge, 0.0), null, options)
	_expect("nor one far from the aimed spot", made["far"] == -1, made)
	var passing := options.merged({"sight": [Vector3(0.6, 4.5, -6.0), Vector3(0.6, 0.7, 30.0)], "sight_radius": 0.75})
	made = Passen.draw(ramp, 1, here, true, Vector3(0.6, 0, 30), wall.call(edge, 0.0), null, passing)
	_expect("but it joins one the line of sight passes", made["far"] == 0 and (made["end"] as Vector3).distance_to(edge) < 0.001, made)

	# Edges above each other, as on a stack: the one level with it, or the one
	# the wheel is nearest.
	var stack: Array[Dictionary] = []
	for height: float in [0.5, 1.5, 2.5, 3.5, 4.5]:
		stack.append_array(wall.call(Vector3(0, height, 7), 0.0))
	made = Passen.draw(ramp, 1, here, true, Vector3(0.2, 0, 6.6), stack, null, options)
	_expect("of edges above each other its far end joins the one level with it", made["far"] == 2 and is_zero_approx(made["lift"]), made)
	made = Passen.draw(ramp, 1, here, true, Vector3(0.2, 0, 6.6), stack, null, options.merged({"lift": 2.0}, true))
	_expect("and with the wheel up, a higher one", made["far"] == 4 and is_equal_approx(made["lift"], 2.0), made)
	var raised := Transform3D(Basis.IDENTITY, Vector3(0, 2, 0))
	made = Passen.draw(ramp, 1, raised, true, Vector3(0.2, 0, 30), stack, null, options.merged({"sight": [Vector3(0, 4.6, -6.0), Vector3(0, 2.6, 20.0)], "sight_radius": 0.75}, true))
	_expect("or the one the player looks at", made["far"] == 3, made)
	made = Passen.draw(ramp, 1, here, true, Vector3(0.2, 0, 6.6), stack, null, options.merged({"lift": -2.0}, true))
	_expect("an edge so low that it would stand in the ground there is passed over, also with the wheel down", made["far"] == 2 and is_zero_approx(made["lift"]), made)
	made = Passen.draw(ramp, 1, here, true, Vector3(0.2, 0, 6.6), stack.slice(0, 2), null, options)
	_expect("with only such edges there its far end joins none", made["far"] == -1, made)

	# The height of the far end: level, the wheel moves it, the ground holds it.
	var ends := {}
	for lift: float in [1.0, -1.0, 9.0]:
		ends[lift] = Passen.draw(ramp, 1, here, true, Vector3(0, 0, 4), none, null, options.merged({"lift": lift}, true))
	_expect("the wheel lifts its far end", is_equal_approx((ends[1.0]["end"] as Vector3).y, 3.5) and is_equal_approx(ends[1.0]["lift"], 1.0), ends[1.0])
	_expect("it does not go lower than standing on the ground", is_equal_approx((ends[-1.0]["end"] as Vector3).y, 2.5) and is_zero_approx(ends[-1.0]["lift"]), ends[-1.0])
	_expect("nor higher than 4 m up", is_equal_approx((ends[9.0]["end"] as Vector3).y, 6.5) and is_equal_approx(ends[9.0]["lift"], 4.0), ends[9.0])
	made = Passen.draw(ramp, 1, here, true, near, none, null, options.merged({"lift": 9.0}, true))
	_expect("its shortest self rises no steeper than 30 degrees",
		absf((made["end"] as Vector3).y - 2.5 - 2.0 * tan(deg_to_rad(30.0))) < 0.001 and Passen.rek_ok(made["rek"], ramp, limits), made)
	var high := Transform3D(Basis.IDENTITY, Vector3(0, 2, 0))
	for lift: float in [0.0, -1.0, -5.0]:
		ends[lift] = Passen.draw(ramp, 1, high, true, Vector3(0, 0, 4), none, null, options.merged({"lift": lift}, true))
	_expect("begun 2 m up it stays level", is_equal_approx((ends[0.0]["end"] as Vector3).y, 4.5), ends[0.0])
	_expect("the wheel lowers its far end", is_equal_approx((ends[-1.0]["end"] as Vector3).y, 3.5) and (ends[-1.0]["rek"]["d"] as Vector3).distance_to(Vector3(0, -1, 0)) < 0.001, ends[-1.0])
	_expect("down to standing on the ground", is_equal_approx((ends[-5.0]["end"] as Vector3).y, 2.5) and is_equal_approx(ends[-5.0]["lift"], -2.0), ends[-5.0])
	var hill := options.merged({"ground": func(_x: float, z: float) -> float: return 1.0 if z > 2.0 else 0.0}, true)
	made = Passen.draw(ramp, 1, here, true, Vector3(0, 0, 4), none, null, hill)
	_expect("higher ground under its far end pushes that up", is_equal_approx((made["end"] as Vector3).y, 3.5), made)

	# Bent and sloping at once: the far face stays upright and level.
	made = Passen.draw(ramp, 1, high, true, aside, none, null, options.merged({"lift": -2.0}, true))
	shape = Passen.warp(near, Vector3(0, 2.5, 4), made["rek"]["d"], made["rek"]["turn"])
	var low_face: Array = [Vector3(0, 2.5, 4), Vector3(-2, 0, 4), Vector3(2, 0, 4)].map(func(p: Vector3) -> Vector3: return Passen.warped(shape, p))
	_expect("a bent piece that goes down keeps its far face upright, level and as wide", is_equal_approx(made["rek"]["turn"], deg_to_rad(15.0))
		and low_face.all(func(p: Vector3) -> bool: return absf((p - (low_face[0] as Vector3)).dot(turned_out)) < 0.001)
		and is_equal_approx((low_face[1] as Vector3).y, -2.0) and is_equal_approx((low_face[2] as Vector3).y, -2.0)
		and absf((low_face[1] as Vector3).distance_to(low_face[2]) - 4.0) < 0.001 and Passen.rek_ok(made["rek"], ramp, limits), low_face)

	# The limits, as the host checks them.
	var straight := limits.merged({"bend": 0.0}, true)
	_expect("a turn is refused to a kind that does not bend", not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 0, -1), "turn": 0.2}, ramp, straight)
		and Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 0, -1), "turn": 0.2}, ramp, limits), limits)
	_expect("a far face turned further than the piece may lean off it is refused", not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 0, -1), "turn": 0.4}, ramp, limits)
		and not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(4, 0, 0), "turn": 0.4}, ramp, limits)
		and not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 0, -1), "turn": "0.1"}, ramp, limits)
		and not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 0, -1), "turn": NAN}, ramp, limits), limits)
	_expect("a kind that bends may lean 20 degrees and no more, whatever its stretch_aside", Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(2.8, 0, 0)}, ramp, limits)
		and not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(3.0, 0, 0)}, ramp, limits)
		and not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(2.8, 0, 0)}, ramp, straight), limits)
	_expect("a rek steeper than 30 degrees is refused", not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 2, -6)}, ramp, limits)
		and Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 1, -6)}, ramp, limits), limits)
	_expect("a rek past the longest or the shortest is refused", not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 0, 8.5)}, ramp, limits)
		and not Passen.rek_ok({"a": 1, "b": 0, "d": Vector3(0, 0, -6.5)}, ramp, limits), limits)


func _stretched_instance() -> void:
	var rek := {"a": 2, "b": 3, "d": Vector3(0.4, 0, 0.2)}
	var deck: Node = (load("res://modules/bouwsels/vlonder.tscn") as PackedScene).instantiate()
	var box: Shape3D = (deck.get_node(^"Dek") as CollisionShape3D).shape
	var own_mesh := _model_mesh(deck).mesh
	deck.stretch(rek)
	var far := deck.get_node(^"RandRechts") as Node3D
	var near := deck.get_node(^"RandLinks") as Node3D
	_expect("the far socket of a stretched deck moves by d and keeps its heading", far.position.distance_to(Vector3(1.4, 0.5, 0.2)) < 0.001
		and _same_basis(far.basis, Basis(Vector3.UP, PI / 2.0)), far.transform)
	_expect("its near socket stays", near.position.distance_to(Vector3(-1, 0.5, 0)) < 0.001, near.transform)
	var dek := deck.get_node(^"Dek") as CollisionShape3D
	var points := (dek.shape as ConvexPolygonShape3D).points if dek.shape is ConvexPolygonShape3D else PackedVector3Array()
	var xs := Array(points).map(func(p: Vector3) -> float: return p.x)
	var far_corners := Array(points).filter(func(p: Vector3) -> bool: return p.x > 1.3)
	_expect("its planks reach from the near edge to the stretched far edge", not points.is_empty() and is_equal_approx(xs.min(), -1.0)
		and is_equal_approx(xs.max(), 1.4) and far_corners.all(func(p: Vector3) -> bool: return absf(absf(p.z - 0.2) - 1.0) < 0.001), points)
	var model := deck.get_node(^"Model") as Node3D
	var top: Array = _faces(deck).filter(_is_top)
	var top_corners: Array = []
	for face: Dictionary in top:
		top_corners.append_array(Array(face["p"]))
	var top_xs := top_corners.map(func(p: Vector3) -> float: return p.x)
	var top_far := top_corners.filter(func(p: Vector3) -> bool: return p.x > 1.399).map(func(p: Vector3) -> float: return p.z)
	_expect("its model stays in place and is cut to the same shape", model.transform.is_equal_approx(Transform3D.IDENTITY)
		and _model_mesh(deck).mesh != own_mesh and not top.is_empty() and absf(top_xs.min() + 1.0) < 0.001 and absf(top_xs.max() - 1.4) < 0.001
		and not top_far.is_empty() and absf(top_far.min() + 0.8) < 0.001 and absf(top_far.max() - 1.2) < 0.001, [model.transform, top_corners])
	deck.stretch(null)
	_expect("stretch(null) gives the deck its own shape back", dek.shape == box and dek.position.is_equal_approx(Vector3(0, 0.425, 0))
		and far.position.is_equal_approx(Vector3(1, 0.5, 0)) and model.transform.is_equal_approx(Transform3D.IDENTITY)
		and _model_mesh(deck).mesh == own_mesh, [dek.shape, far.position, model.transform, _model_mesh(deck).mesh])
	deck.free()
	var ghost: Node = (load("res://modules/bouwsels/vlonder.tscn") as PackedScene).instantiate()
	var see_through := StandardMaterial3D.new()
	ghost.make_ghost(see_through)
	ghost.stretch(rek)
	var ghost_xs: Array = []
	for face: Dictionary in _faces(ghost).filter(_is_top):
		ghost_xs.append_array(Array(face["p"]).map(func(p: Vector3) -> float: return p.x))
	_expect("a ghost stretches too, and stays a ghost", not ghost_xs.is_empty() and absf(ghost_xs.max() - 1.4) < 0.001
		and _model_mesh(ghost).material_override == see_through
		and (ghost.get_node(^"Dek") as CollisionShape3D).shape is ConvexPolygonShape3D, ghost_xs)
	ghost.free()


## A deck made to measure is sawn, not pulled (maatwerk.gd). From 0.25 m to
## 3 m, along its planks and across them, also skewed and sloped: its top is
## whole, the paint on it keeps 64 texels to the metre both ways, every face
## keeps to its own tiles of the atlas, and its posts stay 0.15 m thick and
## inside the deck. A deck too short for the posts of both ends stands on
## those of one, in its middle. A deck longer than its planks goes on with
## the same planks again, but not for a sliver.
func _cut_to_measure() -> void:
	var scene := load("res://modules/bouwsels/vlonder.tscn") as PackedScene
	var cases: Array = []
	for pair: Array in [[2, 3, Vector3.RIGHT], [1, 0, Vector3.BACK]]:
		for now: float in [0.25, 0.3, 0.6, 1.2, 2.0, 2.01, 3.0]:
			cases.append([pair[0], pair[1], pair[2] * (now - 2.0)])
		cases.append([pair[0], pair[1], pair[2] * 0.4 + pair[2].cross(Vector3.UP) * 0.2 + Vector3.UP * 0.4])
		cases.append([pair[0], pair[1], pair[2] * -1.4 + pair[2].cross(Vector3.UP) * -0.4 + Vector3.UP * -0.3])
	for case: Array in cases:
		var deck: Node = scene.instantiate()
		var rek := {"a": case[0], "b": case[1], "d": case[2]}
		var what := "a deck cut by %s between sockets %d and %d" % [case[2], case[0], case[1]]
		deck.stretch(rek)
		var u: Vector3 = ((deck.sockets()[case[1]]["xf"] as Transform3D).origin - (deck.sockets()[case[0]]["xf"] as Transform3D).origin).normalized()
		var by: Transform3D = deck.deformation(rek)
		var along := (by.basis * u).normalized()
		var across := u.cross(Vector3.UP)
		var now := 2.0 + (case[2] as Vector3).dot(u)
		var faces := _faces(deck)
		var texels: Vector2 = (_model_mesh(deck).mesh.surface_get_material(0) as ShaderMaterial).get_shader_parameter("albedo_texture").get_size()

		var area := 0.0
		var grain: Array[float] = []
		for face: Dictionary in faces.filter(_is_top):
			var p: PackedVector3Array = face["p"]
			area += (p[1] - p[0]).cross(p[2] - p[0]).length() * 0.5
			if (p[1] - p[0]).cross(p[2] - p[0]).length() < 0.00001:
				continue
			grain.append(_grain(face, along, texels))
			grain.append(_grain(face, across, texels))
		# The top at rest is 2 m along the line and 2 m across it.
		var whole := (by.basis * u).cross(across).length() * 4.0
		_expect("the top of %s is whole" % what, absf(area - whole) < 0.002, [area, whole])
		_expect("the paint on the top of %s has 64 texels to the metre both ways" % what,
			not grain.is_empty() and absf(float(grain.min()) - 64.0) < 0.5 and absf(float(grain.max()) - 64.0) < 0.5, [grain.min(), grain.max()])

		var astray: Array = []
		for face: Dictionary in faces:
			for uv: Vector2 in face["uv"]:
				if not (face["rect"] as Rect2).grow(0.0001).has_point(uv):
					astray.append([uv, face["rect"]])
		_expect("every face of %s keeps to its own tiles" % what, astray.is_empty(), astray.slice(0, 3))

		# The posts are the only parts that reach below the ground. Flat, so
		# that a slope does not count: where they stand along the deck.
		var stands := {}
		for face: Dictionary in faces:
			for corner: Vector3 in face["p"]:
				if corner.y < -0.5:
					stands[snappedf((corner - Vector3(-u.x, 0.0, -u.z)).dot(u), 0.001)] = true
		var sides: Array = stands.keys()
		sides.sort()
		var rows := 1 if now < 0.36 else 2
		var thick := sides.size() == rows * 2
		for row in rows if thick else 0:
			thick = thick and absf(float(sides[row * 2 + 1]) - float(sides[row * 2]) - 0.15) < 0.002
		_expect("the posts of %s are 0.15 m thick, in %d row(s), inside the deck" % [what, rows],
			thick and float(sides[0]) > -0.001 and float(sides[-1]) < now + 0.001, sides)
		if rows == 1 and thick:
			_check("the one row of posts of %s stands in its middle" % what, (float(sides[0]) + float(sides[1])) * 0.5, now * 0.5, 0.002)
		deck.free()

	# Its planks start again where the deck is longer than they are, but not
	# for a sliver: a deck a hair longer, or only skewed, keeps its one run.
	for case: Array in [[Vector3(0.01, 0, 0), 2], [Vector3(0.08, 0, 0), 2], [Vector3(0, 0, 0.4), 2], [Vector3(0.2, 0, 0), 5], [Vector3(1.0, 0, 0), 5]]:
		var deck: Node = scene.instantiate()
		deck.stretch({"a": 2, "b": 3, "d": case[0]})
		var top := _faces(deck).filter(_is_top).size()
		_expect("the top of a deck stretched by %s is %d triangles" % [case[0], case[1]], top == case[1], top)
		deck.free()


## A glijbaan that heads off, also sloping, short and long: its far socket,
## its hull and its model agree. The model is sawn askew at the far end, not
## pulled: it lies between the two faces and reaches both, the paint along
## its planks keeps its 64 texels to the metre (less by the bit a part may be
## pulled, maatwerk.gd PULL), and every face keeps to its own tiles.
func _bent_instance() -> void:
	var scene := load("res://modules/bouwsels/glijbaan.tscn") as PackedScene
	var made: Node = scene.instantiate()
	var front := -INF
	var back := INF
	var planks := 0
	for face: Dictionary in _faces(made):
		for corner: Vector3 in face["p"]:
			front = maxf(front, corner.z)
			back = minf(back, corner.z)
		planks += 1 if _is_slant(face) else 0
	var texels: Vector2 = (_model_mesh(made).mesh.surface_get_material(0) as ShaderMaterial).get_shader_parameter("albedo_texture").get_size()
	made.free()
	_expect("the model of the glijbaan as made reaches its two ends and has slanting faces", absf(front - 4.0) < 0.1 and absf(back + 4.0) < 0.1 and planks > 0, [back, front, planks])
	# [degrees it leans off its near face, degrees its far face is turned, metres long, metres it rises]
	for case: Array in [[7.5, 15.0, 6.0, 0.0], [-7.5, -15.0, 12.0, -2.0], [7.5, 15.0, 2.0, 0.0], [3.75, 7.5, 16.0, 3.0], [15.0, 25.0, 8.0, 1.0], [-12.0, 0.0, 7.0, 0.0]]:
		var piece: Node = scene.instantiate()
		var heading := Basis(Vector3.UP, deg_to_rad(case[0])) * Vector3.BACK
		var rek := {"a": 1, "b": 0, "d": heading * float(case[2]) + Vector3.UP * float(case[3]) - Vector3(0, 0, 8)}
		if case[1] != 0.0:
			rek["turn"] = deg_to_rad(case[1])
		var what := "a glijbaan of %s m that leans %s degrees, its far face turned %s, and rises %s m" % [case[2], case[0], case[1], case[3]]
		_expect("the host takes %s" % what, Passen.rek_ok(rek, piece.sockets(), piece.stretch_limits()), rek)
		piece.stretch(rek)
		var end := Vector3(0, 2.5, -4) + heading * float(case[2]) + Vector3.UP * float(case[3])
		var out := Basis(Vector3.UP, deg_to_rad(case[1])) * Vector3.BACK
		var far := piece.get_node(^"RandVoor") as Node3D
		var near := piece.get_node(^"RandAchter") as Node3D
		_expect("the far socket of %s is at its end and faces out of its far face" % what,
			far.position.distance_to(end) < 0.001 and far.basis.z.distance_to(out) < 0.001 and near.position.distance_to(Vector3(0, 2.5, -4)) < 0.001
			and near.basis.z.distance_to(Vector3.FORWARD) < 0.001, [far.transform, near.transform])
		var hull := (piece.get_node(^"Nok") as CollisionShape3D).shape as ConvexPolygonShape3D
		# The hull is made of the corners of a drawn shape: each comes more than once.
		var points: Array = []
		for point in (hull.points if hull != null else PackedVector3Array()):
			if not points.any(func(p: Vector3) -> bool: return p.distance_to(point) < 0.0005):
				points.append(point)
		var at_near := points.filter(func(p: Vector3) -> bool: return absf(p.z + 4.0) < 0.001)
		var at_far := points.filter(func(p: Vector3) -> bool: return absf((p - end).dot(out)) < 0.001)
		var feet := at_far.filter(func(p: Vector3) -> bool: return absf(p.y - float(case[3])) < 0.001)
		var wide := 4.0 * cos(deg_to_rad(case[0])) / cos(deg_to_rad(float(case[1]) - float(case[0])))
		_expect("the hull of %s keeps its near face and has its far face there, upright and level" % what,
			points.size() == 6 and at_near.size() == 3 and at_far.size() == 3 and feet.size() == 2
			and absf((feet[0] as Vector3).distance_to(feet[1]) - wide) < 0.001, points)
		var faces := _faces(piece)
		var beyond := -INF
		var behind := INF
		var grain: Array[float] = []
		var astray: Array = []
		var along := (end - Vector3(0, 2.5, -4)).normalized()
		for face: Dictionary in faces:
			var p: PackedVector3Array = face["p"]
			for corner in p:
				beyond = maxf(beyond, (corner - end).dot(out))
				behind = minf(behind, corner.z + 4.0)
			for uv: Vector2 in face["uv"]:
				if not (face["rect"] as Rect2).grow(0.0001).has_point(uv):
					astray.append([uv, face["rect"]])
			if _is_slant(face) and (p[1] - p[0]).cross(p[2] - p[0]).length() > 0.02:
				grain.append(_grain(face, along, texels))
		_expect("the model of %s lies between its two faces and reaches both" % what,
			absf(beyond - (front - 4.0)) < 0.02 and absf(behind - (back + 4.0)) < 0.02, [behind, back + 4.0, beyond, front - 4.0])
		_expect("the paint along the planks of %s keeps 64 texels to the metre" % what,
			not grain.is_empty() and float(grain.min()) > 64.0 / (1.0 + Maatwerk.PULL) - 0.5 and float(grain.max()) < 64.5, [grain.min(), grain.max(), grain.size()])
		_expect("every face of %s keeps to its own tiles" % what, astray.is_empty(), astray.slice(0, 3))
		piece.free()


## Whether a face of the glijbaan's model is one a surfer rides: it slants
## like the two sides of the ridge.
func _is_slant(face: Dictionary) -> bool:
	var p: PackedVector3Array = face["p"]
	var normal := (p[1] - p[0]).cross(p[2] - p[0])
	if normal.length() < 0.0001:
		return false
	normal = normal.normalized()
	return absf(normal.y) > 0.5 and absf(normal.y) < 0.75 and absf(normal.x) > 0.6


## The MeshInstance3D of a piece's model.
func _model_mesh(piece: Node) -> MeshInstance3D:
	return piece.get_node(^"Model").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


## The triangles of a piece's model, in piece space: [{p, uv, rect}], its
## corners, their place in the atlas and the tiles the face may use.
func _faces(piece: Node) -> Array:
	var instance := _model_mesh(piece)
	var mesh := instance.mesh
	var to_piece := Transform3D.IDENTITY
	var at: Node = instance
	while at != piece:
		to_piece = (at as Node3D).transform * to_piece
		at = at.get_parent()
	var faces: Array = []
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var places: PackedVector3Array = to_piece * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var rects: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
		for first in range(0, places.size() - 2, 3):
			faces.append({"p": places.slice(first, first + 3), "uv": uvs.slice(first, first + 3),
				"rect": Rect2(rects[first * 4], rects[first * 4 + 1], rects[first * 4 + 2] - rects[first * 4], rects[first * 4 + 3] - rects[first * 4 + 1])})
	return faces


## Whether a face of the deck's model is its top: the planks, two tiles by two.
func _is_top(face: Dictionary) -> bool:
	return (face["rect"] as Rect2).is_equal_approx(Rect2(0.0, 0.0, 0.25, 0.25))


## Texels to the metre on a face, measured along `direction` (in its plane).
func _grain(face: Dictionary, direction: Vector3, texels: Vector2) -> float:
	var p: PackedVector3Array = face["p"]
	var uv: PackedVector2Array = face["uv"]
	var one := p[1] - p[0]
	var two := p[2] - p[0]
	var det := one.dot(one) * two.dot(two) - one.dot(two) * one.dot(two)
	var a := (direction.dot(one) * two.dot(two) - direction.dot(two) * one.dot(two)) / det
	var b := (direction.dot(two) * one.dot(one) - direction.dot(one) * one.dot(two)) / det
	return ((uv[1] - uv[0]) * a * texels + (uv[2] - uv[0]) * b * texels).length()


## An edge socket of a wall (another owner) at `at`, facing -X turned
## `degrees` around Y.
func _wall(at: Vector3, degrees: float) -> Dictionary:
	var basis := Basis(Vector3.UP, deg_to_rad(degrees)) * Basis(Vector3.UP, -PI / 2.0)
	return {"kind": &"rand", "fits": [&"rand"], "twists": false, "width": 2.0, "xf": Transform3D(basis, at),
		"piece": -1, "base": basis, "taken": false}


func _with(placed: Array[Dictionary], socket: Dictionary) -> Array[Dictionary]:
	var out := placed.duplicate()
	out.append(socket)
	return out


func _sockets_of(kind: String) -> Array[Dictionary]:
	var piece: Node = (load("res://modules/bouwsels/%s.tscn" % kind) as PackedScene).instantiate()
	var out: Array[Dictionary] = piece.sockets()
	piece.free()
	return out


func _placed(own: Array[Dictionary], xf: Transform3D, id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for socket in own:
		out.append({
			"kind": socket["kind"], "fits": socket["fits"], "twists": socket["twists"],
			"xf": xf * (socket["xf"] as Transform3D), "piece": id, "base": xf.basis, "taken": false,
		})
	return out


func _expect_xf(what: String, found: Array[Dictionary], wanted: Transform3D, on_socket: bool) -> void:
	if found.is_empty():
		_expect(what, false, "no candidate")
		return
	var xf: Transform3D = found[0]["xf"]
	var good := xf.origin.distance_to(wanted.origin) < 0.01 and _same_basis(xf.basis, wanted.basis) \
		and bool(found[0]["on_socket"]) == on_socket
	_expect(what, good, "%s, on socket %s" % [xf, found[0]["on_socket"]])


func _same_basis(a: Basis, b: Basis) -> bool:
	return a.x.distance_to(b.x) < 0.01 and a.y.distance_to(b.y) < 0.01 and a.z.distance_to(b.z) < 0.01


# --- the host's rules ------------------------------------------------------------

func _rules(structures: Object, kolvers: Object, arena: Object, pad: Node, mods: Object, open: Vector3, costs: Dictionary) -> void:
	var me := ctx.net.local_id()
	_stand(kolvers, open + Vector3(3, 0, 0))
	await _ticks(5)
	_reason(structures, "open ground", "vlonder", _at(open), "")
	var on_road: Vector3 = pad.point_at(pad.length() * 0.5)
	_stand(kolvers, on_road + pad.side_at(pad.length() * 0.5) * (pad.width * 0.5 + 2.0))
	await _ticks(5)
	_reason(structures, "on the road", "vlonder", _at(Vector3(on_road.x, 0, on_road.z)), "Niet op de weg")
	# A deck 0.4 m off the road may stand; stretched 0.8 m toward it, it may not.
	var side: Vector3 = pad.side_at(pad.length() * 0.5)
	side = Vector3(side.x, 0, side.z).normalized()
	_stand(kolvers, on_road + side * (pad.width * 0.5 + 5.0))
	await _ticks(5)
	var beside := Transform3D(Basis(-side, Vector3.UP, (-side).cross(Vector3.UP)), Vector3(on_road.x, 0, on_road.z) + side * (pad.width * 0.5 + 1.4))
	_reason(structures, "beside the road", "vlonder", beside, "")
	var toward := {"a": 2, "b": 3, "d": Vector3(0.8, 0, 0)}
	var verdict: Dictionary = structures.can_place("vlonder", beside, null, toward)
	_expect("placement stretched onto the road", not verdict["ok"] and verdict["reason"] == "Niet op de weg", verdict)
	var verbod: Node3D = arena.markers(&"bouwverbod")[0]
	var in_verbod := _spot_in_verbod(verbod, pad)
	_stand(kolvers, in_verbod + Vector3(0, 0, 3))
	await _ticks(5)
	_reason(structures, "in the no-build circle", "vlonder", _at(in_verbod), "")
	var towers := ctx.service(&"towers")
	if towers != null:
		var tower_verdict: Dictionary = towers.can_place("pijltoren", in_verbod)
		_expect("a tower is still refused in the no-build circle", not tower_verdict["ok"] and tower_verdict["reason"] == "Hier mag niet gebouwd worden", tower_verdict)
	verbod.set("forbids_pieces", true)
	_reason(structures, "in a no-build circle that forbids pieces", "vlonder", _at(in_verbod), "Hier mag niet gebouwd worden")
	verbod.set("forbids_pieces", false)
	_stand(kolvers, Vector3(-5, 0, 10.5))
	await _ticks(5)
	_reason(structures, "in the shed", "vlonder", _at(Vector3(-5, 0, 7)), "Daar staat iets in de weg")
	_stand(kolvers, open + Vector3(3, 0, 0))
	await _ticks(5)
	_reason(structures, "too far away", "vlonder", _at(open + Vector3(-12, 0, 0)), "Te ver weg")
	_reason(structures, "on the builder", "vlonder", _at(open + Vector3(3, 0, 0)), "Je staat er zelf op: stap opzij")
	mods.set_source(me, &"test", {"bouwsel.bereik": 1.0})
	_reason(structures, "bouwsel.bereik reaches further", "vlonder", _at(open + Vector3(-9, 0, 0)), "")
	mods.set_source(me, &"test", {})

	# Purse.
	var purse := NepSchatkist.new()
	purse.purse = costs["vlonder"] - 1
	ctx.provide(&"treasury", purse)
	_reason(structures, "purse short", "vlonder", _at(open), "Te weinig duiten")
	purse.purse = 1000

	# Locked kinds.
	var progress := NepAanwas.new()
	ctx.provide(&"progress", progress)
	_reason(structures, "tokkelbaan locked", "tokkelbaan", _at(open), "Nog op slot")
	_reason(structures, "springplank locked", "springplank", _at(open), "Nog op slot")
	_reason(structures, "vlonder never locked", "vlonder", _at(open), "")
	var kinds: Array = structures.kinds()
	var free := kinds.filter(func(k: Dictionary) -> bool: return k["unlocked"]).map(func(k: Dictionary) -> String: return k["id"])
	_expect("kinds() says which are locked", free.has("vlonder") and free.has("trap") and free.has("ladder") and free.size() == 3, kinds.map(func(k: Dictionary) -> bool: return k["unlocked"]))
	structures.select("springplank")
	_expect("selecting a locked kind is refused", structures.selected() == "" and _denied.has("Nog op slot"), _denied)
	progress.open = true
	_reason(structures, "springplank unlocked", "springplank", _at(open), "")
	ctx.withdraw(&"progress")

	# Discount.
	mods.set_source(me, &"test", {"bouwsel.korting": 0.5})
	var discounted := roundi(costs["glijbaan"] * 0.5)
	_expect("bouwsel.korting lowers the cost", structures.kinds()[1]["cost"] == discounted, structures.kinds()[1])
	var ramp_at := Transform3D(Basis.IDENTITY, open + Vector3(0, 0, -6))
	_stand(kolvers, open + Vector3(3, 0, -6))
	await _ticks(3)
	var ramp := await _build(structures, "glijbaan", ramp_at)
	_expect("building spends the discounted cost", purse.spent == [discounted], purse.spent)
	mods.set_source(me, &"test", {})

	# The host checks a request again and says why it refuses.
	_denied.clear()
	structures.request_build("vlonder", ramp_at.translated(Vector3(0, 1.2, 0)))
	await _ticks(3)
	_expect("the host refuses a piece through another", _denied == ["Daar staat iets in de weg"], _denied)
	_denied.clear()
	structures.request_build("vlonder", _at(open + Vector3(-15, 0, 0)))
	await _ticks(3)
	_expect("the host refuses a piece out of reach", _denied == ["Te ver weg"], _denied)
	var most: int = structures.get("max_pieces")
	structures.set("max_pieces", structures.count())
	_reason(structures, "too many pieces", "vlonder", _at(open), "Er staan al genoeg bouwsels")
	structures.set("max_pieces", most)
	structures.request_remove(ramp)
	await _ticks(3)

	# A piece made to measure costs what its length does.
	var half := {"a": 1, "b": 0, "d": Vector3(0, 0, -4)}
	var half_cost := roundi(costs["glijbaan"] * 0.5)
	_expect("half a glijbaan costs half", structures.cost_for("glijbaan", me, half) == half_cost, structures.cost_for("glijbaan", me, half))
	purse.purse = half_cost - 1
	var short_verdict: Dictionary = structures.can_place("glijbaan", ramp_at, null, half)
	_expect("purse short for that length", not short_verdict["ok"] and short_verdict["reason"] == "Te weinig duiten", short_verdict)
	purse.purse = half_cost
	purse.spent.clear()
	var short_ramp := await _build(structures, "glijbaan", ramp_at, null, half)
	_expect("building it spends that", purse.spent == [half_cost] and structures.info(short_ramp).get("paid") == half_cost, purse.spent)
	structures.request_remove(short_ramp)
	await _ticks(3)
	ctx.withdraw(&"treasury")


## Pieces over the road: refused on it and too low above it, allowed from
## road_clearance up, judged by every solid part and not only by corners.
## Where the pieces stand comes from the module's road_clearance, the road's
## own width and height and the lowest solid point of each kind.
func _over_road(structures: Object, kolvers: Object, arena: Object, pad: Node) -> void:
	const LOW := "Te laag boven de weg"
	const ON := "Niet op de weg"
	var clearance: float = structures.get("road_clearance")
	_expect("the tallest spirit walks under with air to spare", clearance > _tallest_spirit() + 0.2, [clearance, _tallest_spirit()])
	var halfway: float = pad.length() * 0.5
	var middle: Vector3 = pad.point_at(halfway)
	var side: Vector3 = pad.side_at(halfway)
	_stand(kolvers, middle + side * (pad.width * 0.5 + 4.0))
	await _ticks(5)
	# Across: a piece's +Z runs from one side of the road to the other.
	var across := Basis(Vector3.UP.cross(side), Vector3.UP, side)
	var along := Basis(-side, Vector3.UP, Vector3.UP.cross(side))
	for kind: String in ["vlonder", "trap", "springplank", "glijbaan", "glijbaan_afdaling", "glijbaan_bocht", "glijbaan_aanloop", "ladder", "tokkelbaan"]:
		var up := clearance - _lowest(kind)
		var there := middle + Vector3.UP * up
		_reason(structures, "%s just high enough over the road" % kind, kind, Transform3D(across, there + Vector3.UP * 0.02), "")
		_reason(structures, "%s just too low over the road" % kind, kind, Transform3D(across, there + Vector3.DOWN * 0.05), LOW)
		_reason(structures, "%s on the road" % kind, kind, Transform3D(across, middle), ON)
	_reason(structures, "a deck one level up over the road", "vlonder", Transform3D(across, middle + Vector3.UP), LOW)

	# Longer than the road is wide: both ends off the road, the body across it.
	_expect("a glijbaan is longer than the road is wide", 8.0 > pad.width + 1.0, pad.width)
	var ends_off := true
	for end: float in [-4.0, 4.0]:
		for x: float in [-2.0, 2.0]:
			ends_off = ends_off and not pad.covers(middle + across * Vector3(x, 0, end))
	_expect("its corners all lie beside the road", ends_off, middle)
	_reason(structures, "a glijbaan across the road, on the ground", "glijbaan", Transform3D(across, middle), ON)
	_reason(structures, "a glijbaan across the road, one level up", "glijbaan", Transform3D(across, middle + Vector3.UP * (clearance - 0.5)), LOW)
	_reason(structures, "a glijbaan across the road, high up", "glijbaan", Transform3D(across, middle + Vector3.UP * clearance), "")
	# Sloped: the afdaling's low end may hang under the clearance beside the
	# road, when the slope over the road is above it. It falls 2 m over 8 m
	# toward +Z, so at the road's far edge it is 0.25 m a metre higher.
	var past: float = 4.0 - pad.width * 0.5
	var slope_up: float = clearance - past * 0.25
	_reason(structures, "a slope whose low end hangs beside the road", "glijbaan_afdaling", Transform3D(across, middle + Vector3.UP * (slope_up + 0.1)), "")
	_reason(structures, "a slope a little lower", "glijbaan_afdaling", Transform3D(across, middle + Vector3.UP * (slope_up - 0.15)), LOW)

	# Stretched toward the road, from a place beside it.
	var beside := Transform3D(along, middle + side * (pad.width * 0.5 + 1.4) + Vector3.UP)
	var toward := {"a": 2, "b": 3, "d": Vector3(0.8, 0, 0)}
	_reason(structures, "one level up beside the road", "vlonder", beside, "")
	var verdict: Dictionary = structures.can_place("vlonder", beside, null, toward)
	_expect("placement stretched low over the road", not verdict["ok"] and verdict["reason"] == LOW, verdict)
	beside.origin.y = middle.y + clearance
	verdict = structures.can_place("vlonder", beside, null, toward)
	_expect("placement stretched high over the road", verdict["ok"], verdict)

	# A zipline: either pole is held to the clearance, the rope is not.
	var west := Transform3D(across, middle - side * (pad.width * 0.5 + 3.0))
	var east := Transform3D(across, middle + side * (pad.width * 0.5 + 1.5))
	_reason2(structures, "over the road, both poles beside it", east, west, "")
	var pole := Transform3D(across, middle)
	_reason2(structures, "second pole on the road", east, pole, ON)
	pole.origin.y = middle.y + clearance - 0.5
	_reason2(structures, "second pole too low over the road", east, pole, LOW)
	_reason2(structures, "first pole too low over the road", pole, west, LOW)
	pole.origin.y = middle.y + clearance
	_reason2(structures, "second pole high over the road", east, pole, "")

	# The road's own height counts, not the world's.
	var deck := Transform3D(across, middle + Vector3.UP * clearance)
	pad.position.y += 1.0
	_reason(structures, "the same deck over a road a metre higher", "vlonder", deck, LOW)
	pad.position.y -= 1.0

	# A road that climbs 1 m over 4: the end of a deck on the uphill side is
	# the one that must clear it.
	var hill := Pad.new()
	hill.width = pad.width
	hill.curve = Curve3D.new()
	hill.curve.add_point(Vector3(0, 0, 0))
	hill.curve.add_point(Vector3(20, 5, 0))
	pad.get_parent().add_child(hill)
	hill.global_position = Vector3(20, 0, -34)
	_stand(kolvers, hill.global_position + Vector3(10, 0, 5))
	await _ticks(5)
	var over_hill := hill.global_position + Vector3(10, 11.0 * 0.25 + clearance - _lowest("vlonder"), 0)
	_reason(structures, "just high enough over a climbing road", "vlonder", Transform3D(Basis.IDENTITY, over_hill + Vector3.UP * 0.02), "")
	_reason(structures, "just too low over a climbing road", "vlonder", Transform3D(Basis.IDENTITY, over_hill + Vector3.DOWN * 0.05), LOW)
	hill.free()
	_stand(kolvers, middle + side * (pad.width * 0.5 + 4.0))
	await _ticks(5)

	# The number is the module's; the host holds a request to it too.
	structures.set("road_clearance", 100.0)
	_reason(structures, "with a clearance out of reach", "vlonder", deck, LOW)
	_denied.clear()
	structures.request_build("vlonder", deck)
	await _ticks(3)
	_expect("the host refuses a deck too low over the road", _denied == [LOW], _denied)
	structures.set("road_clearance", clearance)
	var built := await _build(structures, "vlonder", deck)
	_expect("the host builds a deck high over the road", not structures.info(built).is_empty(), structures.info(built))
	structures.request_remove(built)
	await _ticks(3)

	# A no-build circle that forbids pieces does so at any height.
	var verbod: Node3D = arena.markers(&"bouwverbod")[0]
	var home := verbod.global_position
	verbod.global_position = middle
	verbod.set("forbids_pieces", true)
	_reason(structures, "high over the road in a circle that forbids pieces", "vlonder", deck, "Hier mag niet gebouwd worden")
	verbod.set("forbids_pieces", false)
	verbod.global_position = home

	# A piece the level holds is held to no rule: here one on the road itself.
	var work := Bouwwerk.new()
	work.kind = "vlonder"
	pad.get_parent().add_child(work)
	work.global_transform = Transform3D(across, middle)
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)
	var stands: Array = structures.ids().filter(func(id: int) -> bool: return (structures.info(id)["xf"] as Transform3D).origin.distance_to(middle) < 0.01)
	_expect("a level's own deck stands on the road", stands.size() == 1, structures.ids())
	await _fixed(structures, kolvers, work, middle)
	work.free()
	ctx.bus.emit(&"match.reset", {})
	await _ticks(3)


## A level's own piece goes when a player takes it down, unless it is fixed.
func _fixed(structures: Object, kolvers: Object, work: Bouwwerk, at: Vector3) -> void:
	var standing := func() -> Array:
		return structures.ids().filter(func(id: int) -> bool: return (structures.info(id)["xf"] as Transform3D).origin.distance_to(at) < 0.01)
	_expect("a level's piece is not fixed by itself", not work.fixed, work.fixed)
	work.fixed = true
	ctx.bus.emit(&"match.reset", {})
	_stand(kolvers, at + Vector3(0.0, 2.0, 0.0))
	await _ticks(30)
	_brain.pitch = -1.5
	await _ticks(20)
	var ids: Array = standing.call()
	_expect("a fixed piece stands", ids.size() == 1, ids)
	_expect("X does not offer a fixed piece", structures.call(&"_find_aimed") == -1, structures.call(&"_find_aimed"))
	_denied.clear()
	structures.request_remove(ids[0])
	await _ticks(3)
	_expect("a fixed piece stays", standing.call().size() == 1 and _denied == ["Dit hoort bij het huis"], _denied)
	work.fixed = false
	ctx.bus.emit(&"match.reset", {})
	await _ticks(20)
	ids = standing.call()
	_expect("X offers a loose one", ids.size() == 1 and structures.call(&"_find_aimed") == ids[0], ids)
	structures.request_remove(ids[0])
	await _ticks(3)
	_expect("and it goes", standing.call().is_empty(), standing.call())
	_brain.pitch = -0.3


## The top of the tallest spirit's hit shape above the road, from the scenes.
func _tallest_spirit() -> float:
	var tallest := 0.0
	for kind: String in ["bullebak", "kaasdief", "dwaallicht"]:
		var body: Node = (load("res://modules/geesten/geest_%s.tscn" % kind) as PackedScene).instantiate()
		var hit := body.get_node(^"Raak/Vorm") as CollisionShape3D
		var box := hit.shape.get_debug_mesh().get_aabb()
		tallest = maxf(tallest, hit.position.y + box.end.y)
		body.free()
	return tallest


## The lowest solid point of a kind over its own middle, above its origin; a
## slope counts where the road's near edge lies under it. The ladder is solid
## nowhere: its model hangs down to its origin.
func _lowest(kind: String) -> float:
	var road: float = (ctx.service(&"arena").markers(&"pad")[0] as Node).width
	match kind:
		"trap", "vlonder", "springplank":
			return 0.35
		"glijbaan_afdaling":
			return (4.0 - road * 0.5) * 0.25
	return 0.0


func _removing(structures: Object, kolvers: Object, open: Vector3, costs: Dictionary) -> void:
	var purse := NepSchatkist.new()
	ctx.provide(&"treasury", purse)
	_stand(kolvers, open + Vector3(3, 0, -6))
	await _ticks(3)
	var ramp := await _build(structures, "glijbaan", Transform3D(Basis.IDENTITY, open + Vector3(0, 0, -6)))
	var before: int = structures.count()
	_removed.clear()
	structures.request_remove(ramp)
	await _ticks(3)
	var back: int = roundi(costs["glijbaan"] * float(structures.get("refund")))
	_expect("removing refunds its share of what was paid", purse.added == [back] and structures.count() == before - 1, purse.added)
	_expect("structure.removed says the refund", _removed.size() == 1 and int(_removed[0]["refund"]) == back and str(_removed[0]["kind"]) == "glijbaan", _removed)
	_stand(kolvers, open + Vector3(30, 0, 0))
	await _ticks(3)
	var deck := await _build_from(structures, kolvers, "vlonder", _at(open), open + Vector3(3, 0, 0))
	_stand(kolvers, open + Vector3(-14, 0, 0))
	await _ticks(3)
	_denied.clear()
	structures.request_remove(deck)
	await _ticks(3)
	_expect("removing from afar is refused", _denied == ["Te ver weg"] and structures.info(deck).size() > 0, _denied)
	_stand(kolvers, open + Vector3(3, 0, 0))
	await _ticks(3)
	structures.request_remove(deck)
	await _ticks(3)
	_expect("then it goes", structures.info(deck).is_empty(), structures.count())
	ctx.withdraw(&"treasury")


func _support(structures: Object, kolvers: Object, open: Vector3) -> void:
	_stand(kolvers, open + Vector3(3, 0, 0))
	await _ticks(3)
	var low := await _build(structures, "vlonder", _at(open))
	var aim := {"origin": open + Vector3(3, 2.5, 0), "dir": (open + Vector3(0, 0.5, 0) - (open + Vector3(3, 2.5, 0))).normalized(), "yaw": 0.0}
	var snapped: Dictionary = structures.snap("vlonder", aim)
	_expect("aiming at a deck's middle offers a stack", snapped["ok"] and snapped["on_socket"]
		and (snapped["xf"] as Transform3D).origin.distance_to(open + Vector3(0, 1, 0)) < 0.01, snapped)
	var high := await _build(structures, "vlonder", snapped["xf"])
	_denied.clear()
	structures.request_remove(low)
	await _ticks(3)
	_expect("a deck that carries another stays", _denied == ["Er staat iets op"] and structures.info(low).size() > 0, _denied)
	structures.request_remove(high)
	await _ticks(3)
	structures.request_remove(low)
	await _ticks(3)
	_expect("the top one goes, then the bottom one", structures.info(low).is_empty() and structures.info(high).is_empty(), structures.ids())

	var towers := ctx.service(&"towers")
	if towers == null:
		return
	var deck := await _build(structures, "vlonder", _at(open))
	var tower_before: int = towers.count()
	towers.request_build("pijltoren", open + Vector3(0, 0.5, 0), 0.0)
	await _ticks(3)
	_expect("a tower stands on a deck", towers.count() == tower_before + 1, towers.can_place("pijltoren", open + Vector3(0, 0.5, 0)))
	_denied.clear()
	structures.request_remove(deck)
	await _ticks(3)
	_expect("a deck under a tower stays", _denied == ["Er staat iets op"], _denied)
	for id: int in towers.ids():
		towers.request_sell(id)
	await _ticks(3)
	structures.request_remove(deck)
	await _ticks(3)
	_expect("without the tower it goes", structures.info(deck).is_empty(), structures.ids())


## A tower offers an edge on each side: a deck asked for with an aim at its
## side lies flush against it and may stand there. That deck can be removed
## while the tower stands, and selling the tower frees the deck's edge again.
func _tower_sides(structures: Object, kolvers: Object, open: Vector3) -> void:
	var towers := ctx.service(&"towers")
	if towers == null:
		_expect("towers is there for the tower sides", false, null)
		return
	_stand(kolvers, open + Vector3(6, 0, 0.5))
	await _ticks(3)
	var before: int = towers.count()
	towers.request_build("pijltoren", open, 0.0)
	await _ticks(3)
	_expect("a tower to build against", towers.count() == before + 1, towers.can_place("pijltoren", open))
	if towers.count() == before:
		return
	var tower: int = towers.ids().back()
	var at: Vector3 = towers.info(tower)["pos"]
	var face := _side_of("pijltoren", Vector3.RIGHT)
	var wanted := Transform3D(Basis.IDENTITY, at + Vector3(face.x + 1.0, 0, 0))
	var eye: Vector3 = kolvers.local_aim()["origin"]
	var aim := {"origin": eye, "dir": (at + Vector3(face.x, 0.8, 0.3) - eye).normalized(), "yaw": 0.0}
	var snapped: Dictionary = structures.snap("vlonder", aim)
	_expect("a deck aimed at a tower's side lies flush against it", snapped["on_socket"]
		and (snapped["xf"] as Transform3D).origin.distance_to(wanted.origin) < 0.01, snapped)
	_expect("and may stand there", snapped["ok"], snapped)
	var deck := await _build(structures, "vlonder", snapped["xf"])
	_expect("the tower's side is taken by the deck", _edge_at(structures, at + face, deck) == "taken", _edge_at(structures, at + face, deck))
	structures.request_remove(deck)
	await _ticks(3)
	_expect("a deck against a tower can be removed", structures.info(deck).is_empty(), structures.ids())
	deck = await _build(structures, "vlonder", wanted)
	towers.request_sell(tower)
	await _ticks(3)
	_expect("selling the tower frees the deck's edge", towers.info(tower).is_empty() and _edge_at(structures, at + face, deck) == "free", _edge_at(structures, at + face, deck))
	structures.request_remove(deck)
	await _ticks(3)


## A tower being placed with an aim near a deck's free edge stands flush
## against it, its own socket on that one, turned with it; the host agrees
## from kind, place and yaw alone. Away from sockets it is placed freely.
func _tower_joins(structures: Object, kolvers: Object, open: Vector3) -> void:
	var towers := ctx.service(&"towers")
	if towers == null:
		return
	_stand(kolvers, open + Vector3(7, 0, 4))
	await _ticks(3)
	var deck := await _build(structures, "vlonder", _at(open))
	var eye: Vector3 = kolvers.local_aim()["origin"]
	var found: Dictionary = towers.snap("pijltoren", {"origin": eye, "dir": (open + Vector3(1.6, 0, 0.2) - eye).normalized()})
	var side := _side_of("pijltoren", Vector3.LEFT)
	var wanted := open + Vector3(1.0 - side.x, 0, 0)
	var facing := Basis(Vector3.UP, float(found["yaw"])) * side
	_expect("a tower aimed near a deck's edge stands flush against it", found["on_socket"]
		and (found["pos"] as Vector3).distance_to(wanted) < 0.01, found)
	_expect("with its own side on the deck's edge", (wanted + facing).distance_to(open + Vector3(1, 0.5, 0)) < 0.01, wanted + facing)
	_expect("and may stand there", found["ok"], found)
	var verdict: Dictionary = towers.can_place("pijltoren", found["pos"], found["yaw"])
	_expect("the host agrees from kind, place and yaw alone", verdict["ok"], verdict)
	var before: int = towers.count()
	towers.request_build("pijltoren", found["pos"], found["yaw"])
	await _ticks(3)
	_expect("the tower is built against the deck", towers.count() == before + 1, _denied)
	_expect("the deck's edge is taken by the tower", _edge_at(structures, open + Vector3(1, 0.5, 0), deck) == "taken", _edge_at(structures, open + Vector3(1, 0.5, 0), deck))
	_stand(kolvers, open + Vector3(0, 0, 4))
	await _ticks(3)
	var over: Vector3 = (open + Vector3(0.6, 0.5, 0.5) - kolvers.local_aim()["origin"]).normalized()
	_brain.yaw = atan2(-over.x, -over.z)
	_brain.pitch = asin(over.y)
	await _ticks(3)
	_expect("a look at the deck beside the tower is at the deck: X removes that, and the tower does not offer to be sold",
		structures._find_aimed() == deck and towers._find_aimed() == -1, [structures._find_aimed(), towers._find_aimed()])
	_brain.yaw = 0.0
	_brain.pitch = 0.0
	_stand(kolvers, open + Vector3(7, 0, 4))
	await _ticks(3)
	var free: Dictionary = towers.snap("pijltoren", {"origin": eye, "dir": (open + Vector3(8, 0, -7) - eye).normalized()})
	_expect("away from sockets a tower is placed freely", not free["on_socket"] and free["ok"], free)
	for id: int in towers.ids():
		towers.request_sell(id)
	await _ticks(3)
	var me: Node = kolvers.local_kolver()
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, open + Vector3(0.3, 0.6, 0)))
	await _ticks(12)
	eye = kolvers.local_aim()["origin"]
	var beyond: Dictionary = towers.snap("pijltoren", {"origin": eye, "dir": (open + Vector3(-9, 0, 0.5) - eye).normalized()})
	_expect("from on the deck, a look out over its edge to far beyond places the tower there, not on the edge", not beyond["on_socket"]
		and (beyond["pos"] as Vector3).distance_to(open + Vector3(-9, 0, 0.5)) < 0.5, beyond)
	_stand(kolvers, open + Vector3(7, 0, 4))
	await _ticks(3)
	structures.request_remove(deck)
	await _ticks(3)


## A tower turned `degrees` from the axes, and a row of two decks from the
## west whose line ends `gap` metres short of the tower's west side and 0.2 m
## aside of it: 2.4 m, so the last deck gets longer, or 0.6 m, as when a tower
## was put down just past the row's end, so it is a plank's length. The last
## deck, aimed past the row's end, comes back from snap
## stretched to reach the tower's side, may stand (a turned tower's side
## meets its far edge at an angle and pokes in), is built with both ends
## taken, and a real kolver walks from the row over it to the tower.
func _stretched_row(structures: Object, kolvers: Object, open: Vector3, degrees: float, gap: float) -> void:
	var towers := ctx.service(&"towers")
	if towers == null:
		return
	var what := "(tower turned %d degrees, %.1f m off)" % [roundi(degrees), gap]
	var yaw := deg_to_rad(degrees)
	_stand(kolvers, open + Vector3(4, 0, 4))
	await _ticks(3)
	var before: int = towers.count()
	towers.request_build("pijltoren", open, yaw)
	await _ticks(3)
	_expect("a tower to build toward %s" % what, towers.count() == before + 1, towers.can_place("pijltoren", open, yaw))
	if towers.count() == before:
		return
	var tower: int = towers.ids().back()
	var at: Vector3 = towers.info(tower)["pos"]
	var face: Vector3 = at + Basis(Vector3.UP, yaw) * _side_of("pijltoren", Vector3.LEFT)
	var row_z := face.z - 0.2
	var row_end := face.x - gap
	_stand(kolvers, Vector3(row_end - 2, 0, row_z - 3.5))
	await _ticks(3)
	var row: Array[int] = []
	for index in 2:
		row.append(await _build(structures, "vlonder", _at(Vector3(row_end - 1 - 2 * index, 0, row_z))))
	var eye := Vector3(row_end - 0.6, 3.0, row_z)
	var look := {"origin": eye, "dir": (Vector3(row_end + 0.6, 0, row_z) - eye).normalized(), "yaw": 0.0}
	var snapped: Dictionary = structures.snap("vlonder", look)
	var rek: Variant = snapped.get("rek")
	var xf: Transform3D = snapped["xf"]
	_expect("the last deck comes back stretched %s" % what, rek != null and xf.origin.distance_to(Vector3(row_end + 1, 0, row_z)) < 0.01, snapped)
	if rek == null:
		return
	var far_spot := Vector3(face.x, face.y, face.z)
	var d: Vector3 = xf.basis * (rek["d"] as Vector3)
	_expect("its far edge reaches the tower's side, 0.2 m aside %s" % what, d.distance_to(Vector3(gap - 2.0, 0, 0.2)) < 0.25 and absf(d.x - (gap - 2.0)) < 0.001, d)
	_expect("and it may stand there %s" % what, snapped["ok"], snapped)
	# As a player lays it: from the row's end, toes at the gap.
	var me: Node = kolvers.local_kolver()
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, Vector3(row_end - 0.3, 0.6, row_z)))
	await _ticks(20)
	var from_end: Dictionary = structures.snap("vlonder", look)
	_expect("also with its builder at the row's end %s" % what, from_end["ok"] and from_end.get("rek") == rek and absf(me.global_position.y - 0.5) < 0.06,
		[from_end, me.global_position])
	var deck := await _build(structures, "vlonder", xf, null, rek)
	_expect("it is built stretched %s" % what, deck >= 0 and structures.info(deck).get("rek") == rek, structures.info(deck))
	_expect("its near end is taken by the row %s" % what, _edge_at(structures, Vector3(row_end, 0.5, row_z), deck) == "taken", _edge_at(structures, Vector3(row_end, 0.5, row_z), deck))
	_expect("its far end is taken by the tower's side %s" % what, _edge_at(structures, far_spot, deck) == "taken", _edge_at(structures, far_spot, deck))
	var space := get_world_3d().direct_space_state
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(far_spot + Vector3(-0.15, 1, 0), far_spot + Vector3(-0.15, -1, 0), 1))
	_expect("its planks reach the tower's side %s" % what, not down.is_empty() and (down["collider"] as Object).get_meta(&"structure_id", -1) == deck
		and absf((down["position"] as Vector3).y - 0.5) < 0.01, down)
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, Vector3(row_end - 3, 0.6, row_z)))
	_brain.yaw = -PI / 2.0
	await _ticks(20)
	_brain.move = Vector2(0, 1)
	var lowest := INF
	var walked := 0
	while me.global_position.x < face.x - minf(0.6, gap * 0.5) and walked < 300:
		await get_tree().physics_frame
		lowest = minf(lowest, me.global_position.y)
		walked += 1
	_brain.move = Vector2.ZERO
	await _ticks(20)
	_expect("a kolver walks from the row over it to the tower's side without falling %s" % what,
		me.global_position.x > face.x - minf(0.8, gap * 0.5 + 0.2) and lowest > 0.44 and absf(me.global_position.y - 0.5) < 0.06,
		"at %s after %d ticks, lowest %.2f" % [me.global_position, walked, lowest])
	_brain.yaw = 0.0
	_stand(kolvers, Vector3(row_end - 1, 0, row_z - 3.5))
	await _ticks(3)
	structures.request_remove(deck)
	await _ticks(3)
	for id in row:
		structures.request_remove(id)
	await _ticks(3)
	_stand(kolvers, open + Vector3(4, 0, 4))
	await _ticks(3)
	towers.request_sell(tower)
	await _ticks(3)
	_expect("all gone again %s" % what, structures.count() == 0 and towers.count() == before, [structures.ids(), towers.ids()])


## A rek beyond the kind's limits, or for a kind that does not stretch, is
## refused by the host.
func _forged(structures: Object, kolvers: Object, open: Vector3) -> void:
	_stand(kolvers, open + Vector3(3, 0, 0))
	await _ticks(3)
	_denied.clear()
	var before: int = structures.count()
	structures.request_build("vlonder", _at(open), null, {"a": 2, "b": 3, "d": Vector3(1.5, 0, 0)})
	structures.request_build("vlonder", _at(open), null, {"a": 2, "b": 3, "d": Vector3(0.3, 0, 0.9)})
	structures.request_build("springplank", _at(open), null, {"a": 0, "b": 1, "d": Vector3(0.1, 0, 0)})
	await _ticks(3)
	_expect("the host refuses a forged rek", structures.count() == before and _denied == ["Zo ver rekt het niet", "Zo ver rekt het niet", "Zo ver rekt het niet"], _denied)


## Where the socket on a tower kind's side facing `out` sits, from its middle.
func _side_of(kind: String, out: Vector3) -> Vector3:
	var tower: Node = (load("res://modules/torens/%s.tscn" % kind) as PackedScene).instantiate()
	var found := Vector3.INF
	for socket: Dictionary in Aansluiting.of(tower):
		if (socket["xf"] as Transform3D).basis.z.dot(out) > 0.99:
			found = (socket["xf"] as Transform3D).origin
	tower.free()
	return found


## "taken" or "free" for the socket of piece `id` at `spot`, or "none".
func _edge_at(structures: Object, spot: Vector3, id: int) -> String:
	for socket: Dictionary in structures.sockets():
		if int(socket["piece"]) == id and (socket["xf"] as Transform3D).origin.distance_to(spot) < 0.05:
			return "taken" if socket["taken"] else "free"
	return "none"


func _two_points(structures: Object, kolvers: Object, open: Vector3) -> void:
	var pole_top: float = _scene_number("tokkelbaan", "line_point").y
	var first := _at(open)
	_stand(kolvers, open + Vector3(3, 0, 0))
	await _ticks(3)
	_reason(structures, "the first pole alone", "tokkelbaan", first, "")
	_reason2(structures, "poles too close", first, _at(open + Vector3(0, 0, -2)), "Te kort")
	_reason2(structures, "poles too far apart", first, _at(open + Vector3(0, 0, -45)), "Te lang")
	_reason2(structures, "second pole on the road", first, _at(Vector3(5, 0, -20)), "Niet op de weg")
	_stand(kolvers, Vector3(-5, 0, 11))
	await _ticks(3)
	_reason2(structures, "the shed in the way", _at(Vector3(-5, 0, 9)), _at(Vector3(-5, 0, 1)), "Lijn geblokkeerd")
	_stand(kolvers, open + Vector3(3, 0, 0))
	await _ticks(3)
	_denied.clear()
	structures.request_build("tokkelbaan", first)
	await _ticks(3)
	_expect("one pole alone is refused", _denied == ["Zet ook de tweede paal"], _denied)
	var second := _at(open + Vector3(0, 0, -12))
	var before := _built.size()
	structures.request_build("tokkelbaan", first, second)
	await _ticks(3)
	_expect("a zipline is built", _built.size() == before + 1, _denied)
	if _built.size() == before:
		return
	var id: int = _built.back()
	var rope: Dictionary = structures.line(id)
	_expect("line() runs top to top", not rope.is_empty() and (rope["a"] as Vector3).distance_to(first.origin + Vector3.UP * pole_top) < 0.01
		and (rope["b"] as Vector3).distance_to(second.origin + Vector3.UP * pole_top) < 0.01, rope)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(second.origin + Vector3(0, 2, 2), second.origin + Vector3(0, 2, -2), 1))
	_expect("the far pole is solid", not hit.is_empty() and (hit["collider"] as Object).has_meta(&"structure_id"), hit)
	structures.request_remove(id)
	await _ticks(3)
	_expect("the zipline goes as one", structures.info(id).is_empty(), structures.ids())


## A real kolver walks from deck to deck along -Z and jumps onto a stacked one.
func _walking(structures: Object, kolvers: Object, open: Vector3) -> void:
	_stand(kolvers, open + Vector3(3, 0, -2))
	await _ticks(3)
	var row: Array[int] = []
	for index in 3:
		row.append(await _build(structures, "vlonder", _at(open + Vector3(0, 0, -2.0 * index))))
	var stack := await _build(structures, "vlonder", Transform3D(Basis.IDENTITY, open + Vector3(0, 1, -4)))
	var me: Node = kolvers.local_kolver()
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, open + Vector3(0, 0.6, 0.4)))
	_brain.yaw = 0.0
	await _ticks(20)
	_check("standing on the first deck", me.global_position.y, 0.5, 0.06)
	_brain.move = Vector2(0, 1)
	var walked := 0
	while me.global_position.z > open.z - 1.9 and walked < 240:
		await get_tree().physics_frame
		walked += 1
	_brain.move = Vector2.ZERO
	await _ticks(30)
	_check("walked onto the second deck", me.global_position.y, 0.5, 0.06)
	_expect("and is over it", absf(me.global_position.z - (open.z - 2.0)) < 1.0, me.global_position)
	_brain.move = Vector2(0, 1)
	_brain.jump = true
	walked = 0
	while me.global_position.z > open.z - 3.6 and walked < 240:
		await get_tree().physics_frame
		walked += 1
	_brain.jump = false
	_brain.move = Vector2.ZERO
	await _ticks(40)
	_check("jumped onto the stacked deck", me.global_position.y, 1.5, 0.06)
	_stand(kolvers, open + Vector3(3, 0, -2))
	await _ticks(3)
	structures.request_remove(stack)
	await _ticks(3)
	for id in row:
		structures.request_remove(id)
	await _ticks(3)


## A square 1 m above the ground offers spots along its edges: a deck aimed
## at the west edge stands on the square, its outer edge on the square's edge,
## at the square's height; a look past its far edge onto the lower ground
## lays the next one flush and level. Off, the square offers nothing.
func _square_edges(structures: Object, kolvers: Object, arena: Object, pad: Node, open: Vector3) -> void:
	var plein := Plein.new()
	plein.size = Vector2(6, 6)
	plein.position = open + Vector3(0, 1, 0)
	var level: Node = pad.owner if pad.owner != null else pad.get_parent()
	level.add_child(plein)
	ctx.bus.emit(&"arena.loaded", {"path": "plein"})
	_expect("the square is an aanleg marker", arena.markers(&"aanleg").has(plein), arena.markers(&"aanleg").size())
	_stand(kolvers, open + Vector3(1, 0, 4))
	await _ticks(3)
	var edge := open + Vector3(-3, 1, 0)
	var eye := open + Vector3(1, 3, 0)
	var first: Dictionary = structures.snap("vlonder", {"origin": eye, "dir": (edge + Vector3(1, 0, 0.2) - eye).normalized(), "yaw": 0.0})
	var first_xf: Transform3D = first["xf"]
	_expect("aimed at the edge, a deck stands on the square's spot", first["ok"] and first["on_socket"]
		and first_xf.origin.distance_to(open + Vector3(-2, 1, 0)) < 0.01, first)
	_expect("it faces out, its front edge on the square's edge", (first_xf * Vector3(0, 0, 1)).distance_to(edge) < 0.01, first_xf)
	var one := await _build(structures, "vlonder", first_xf)
	var below := open + Vector3(-5.5, 0, 0)
	var past: Dictionary = structures.snap("vlonder", {"origin": eye, "dir": (below - eye).normalized(), "yaw": 0.0})
	_expect("a look past its far edge onto lower ground lays the next one flush and level", past["ok"] and past["on_socket"]
		and (past["xf"] as Transform3D).origin.distance_to(open + Vector3(-4, 1, 0)) < 0.01, past)
	var two := await _build(structures, "vlonder", past["xf"])
	structures.request_remove(two)
	await _ticks(3)
	structures.request_remove(one)
	await _ticks(3)
	plein.build_from_edges = false
	ctx.bus.emit(&"arena.loaded", {"path": "plein"})
	var none: Dictionary = structures.snap("vlonder", {"origin": eye, "dir": (edge + Vector3(1, 0, 0.2) - eye).normalized(), "yaw": 0.0})
	_expect("with build_from_edges off the square offers no spot", not none["on_socket"], none)
	plein.queue_free()
	await _ticks(2)
	ctx.bus.emit(&"arena.loaded", {"path": "plein"})


## A real kolver stands on a deck stacked on another, so every edge of the top
## deck is free and the ground past it lies 1.5 m lower, with the lower deck's
## free edges just under it. From nine spots across the top deck it looks out
## over each edge, anywhere along it: every look lays the next deck flush
## against that edge and level with it. A look at the middle stacks.
func _looking_out(structures: Object, kolvers: Object, open: Vector3) -> void:
	_stand(kolvers, open + Vector3(3, 0, -2))
	await _ticks(3)
	var low := await _build(structures, "vlonder", _at(open))
	var top_xf := Transform3D(Basis.IDENTITY, open + Vector3(0, 1, 0))
	var high := await _build(structures, "vlonder", top_xf)
	var me: Node = kolvers.local_kolver()
	var planks := top_xf.origin.y + 0.5
	var outs: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]
	var looks := 0
	var misses: Array[String] = []
	var stacked := 0
	for u: float in [-0.7, 0.0, 0.7]:
		for v: float in [-0.7, 0.0, 0.7]:
			var spot := top_xf.origin + Vector3(u, 0, v)
			me.velocity = Vector3.ZERO
			me.teleport(Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.6))
			await _ticks(12)
			var eye: Vector3 = kolvers.local_aim()["origin"]
			for out in outs:
				var along := Vector3.UP.cross(out)
				var wanted := top_xf.origin + out * 2.0
				for side: float in [-0.85, -0.4, 0.0, 0.4, 0.85]:
					for over: float in [0.4, 1.0]:
						var crossing := top_xf.origin + out + along * side + Vector3.UP * (0.5 + over)
						var found: Dictionary = structures.snap("vlonder", {"origin": eye, "dir": (crossing - eye).normalized(), "yaw": 0.0})
						looks += 1
						var at: Vector3 = (found["xf"] as Transform3D).origin
						if not found["on_socket"] or at.distance_to(wanted) > 0.01:
							misses.append("from %s over %s at %.2f,%.1f -> %s" % [Vector2(u, v), out, side, over, at])
			var middle: Dictionary = structures.snap("vlonder", {"origin": eye, "dir": (Vector3(open.x + 0.2, planks, open.z - 0.1) - eye).normalized(), "yaw": 0.0})
			if middle["on_socket"] and (middle["xf"] as Transform3D).origin.distance_to(top_xf.origin + Vector3.UP) < 0.01:
				stacked += 1
	_expect("from anywhere on a deck, a look out over any free edge joins it flush and level (%d looks)" % looks,
		misses.is_empty(), "%d missed: %s" % [misses.size(), misses.slice(0, 6)])
	_expect("from anywhere on it, a look at its middle stacks", stacked == 9, "%d of 9" % stacked)
	_stand(kolvers, open + Vector3(3, 0, -2))
	await _ticks(3)
	structures.request_remove(high)
	await _ticks(3)
	structures.request_remove(low)
	await _ticks(3)


func _modes_exclude(structures: Object) -> void:
	structures.select("vlonder")
	_expect("select enters build mode", structures.selected() == "vlonder" and _modes.back() == "vlonder", _modes)
	structures.select("")
	_expect("select('') leaves it", structures.selected() == "" and _modes.back() == "", _modes)
	var towers := ctx.service(&"towers")
	if towers == null:
		_expect("towers is there for the mode check", false, null)
		return
	towers.select("pijltoren")
	structures.select("vlonder")
	_expect("picking a piece leaves tower mode", towers.selected() == "" and structures.selected() == "vlonder", [towers.selected(), structures.selected()])
	towers.select("pijltoren")
	_expect("picking a tower leaves build mode", towers.selected() == "pijltoren" and structures.selected() == "", [towers.selected(), structures.selected()])
	towers.select("")


# --- helpers -------------------------------------------------------------------

func _scene_number(kind: String, property: String) -> Variant:
	var piece: Node = (load("res://modules/bouwsels/%s.tscn" % kind) as PackedScene).instantiate()
	var value: Variant = piece.get(property)
	piece.free()
	return value


func _at(spot: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.0, spot.z))


func _open_spot(pad: Node, structures: Object, kolvers: Object) -> Vector3:
	for x in range(14, 50, 4):
		for z in range(-44, 0, 4):
			var spot := Vector3(x, 0, z)
			if pad.distance_to(spot) < 14.0 or pad.distance_to(spot + Vector3(0, 0, -12)) < 10.0:
				continue
			_stand(kolvers, spot + Vector3(3, 0, 0))
			if structures.can_place("vlonder", _at(spot))["ok"] and structures.can_place("glijbaan", _at(spot + Vector3(0, 0, -6)))["ok"]:
				return spot
	return Vector3.INF


func _spot_in_verbod(verbod: Node3D, pad: Node) -> Vector3:
	var radius := float(verbod.get("radius"))
	for step in 16:
		var angle := TAU * step / 16.0
		var spot := verbod.global_position + Vector3(sin(angle), 0, cos(angle)) * radius * 0.5
		if pad.distance_to(spot) > pad.width * 0.5 + 2.0:
			return spot
	return verbod.global_position


func _stand(kolvers: Object, at: Vector3) -> void:
	var me: Node = kolvers.local_kolver()
	me.velocity = Vector3.ZERO
	me.teleport(Transform3D(Basis.IDENTITY, Vector3(at.x, 0.1, at.z)))


func _build(structures: Object, kind: String, xf: Transform3D, xf2: Variant = null, rek: Variant = null) -> int:
	var before := _built.size()
	structures.request_build(kind, xf, xf2, rek)
	await _ticks(2)
	if _built.size() == before:
		_expect("build %s at %s" % [kind, xf.origin], false, structures.can_place(kind, xf, xf2, rek))
		return -1
	return _built.back()


func _build_from(structures: Object, kolvers: Object, kind: String, xf: Transform3D, from: Vector3) -> int:
	_stand(kolvers, from)
	await _ticks(3)
	return await _build(structures, kind, xf)


func _reason(structures: Object, what: String, kind: String, xf: Transform3D, wanted: String) -> void:
	var verdict: Dictionary = structures.can_place(kind, xf)
	var good: bool = (wanted == "" and verdict["ok"]) or (wanted != "" and not verdict["ok"] and verdict["reason"] == wanted)
	_expect("placement %s" % what, good, verdict)


func _reason2(structures: Object, what: String, xf: Transform3D, xf2: Transform3D, wanted: String) -> void:
	var verdict: Dictionary = structures.can_place("tokkelbaan", xf, xf2)
	var good: bool = (wanted == "" and verdict["ok"]) or (wanted != "" and not verdict["ok"] and verdict["reason"] == wanted)
	_expect("zipline %s" % what, good, verdict)


# --- network -------------------------------------------------------------------

## Pieces the host builds: a row of three along -Z and one stacked on the
## last, from a spot well away from the road.
const NET_SPOT := Vector3(30, 0, -30)


func _run_net_host() -> void:
	_expected_reports = int(str(ctx.args.get("bouwsels-reports", 2)))
	var structures := ctx.service(&"structures")
	var kolvers := ctx.service(&"kolvers")
	kolvers.set_local_brain(_brain)
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	await _ticks(10)
	_stand(kolvers, NET_SPOT + Vector3(3, 0, -2))
	await _ticks(3)
	for index in 3:
		await _build(structures, "vlonder", _at(NET_SPOT + Vector3(0, 0, -2.0 * index)))
	await _build(structures, "vlonder", Transform3D(Basis(Vector3.UP, PI / 2.0), NET_SPOT + Vector3(0, 1, -4)))
	# A deck off the row's first one, a deck off the grid 2.3 m past it and
	# 0.2 m aside, and the deck between them, stretched to close the gap.
	await _build(structures, "vlonder", _at(NET_SPOT + Vector3(2, 0, 0)))
	await _build(structures, "vlonder", _at(NET_SPOT + Vector3(6.3, 0, -0.2)))
	var eye := NET_SPOT + Vector3(2.5, 3, 0)
	var snapped: Dictionary = structures.snap("vlonder", {"origin": eye, "dir": (NET_SPOT + Vector3(3.6, 0, 0) - eye).normalized(), "yaw": 0.0})
	_expect("host: the deck between comes back stretched", snapped["ok"] and snapped["rek"] != null, snapped)
	await _build(structures, "vlonder", snapped["xf"], null, snapped["rek"])
	# A glijbaan on open ground that heads off 7.5 degrees, its far face turned 15.
	var bent := {"a": 1, "b": 0, "d": Basis(Vector3.UP, deg_to_rad(7.5)) * Vector3.BACK * 6.0 - Vector3(0, 0, 8), "turn": deg_to_rad(15.0)}
	_stand(kolvers, NET_SPOT + Vector3(7, 0, 4))
	await _ticks(3)
	await _build(structures, "glijbaan", _at(NET_SPOT + Vector3(3, 0, 7)), null, bent)
	_stand(kolvers, NET_SPOT + Vector3(-12, 0, 0))
	print("[bouwsels] host built %s, waits for %d report(s)" % [_describe(), _expected_reports])


func _host_on_report(sender: int, data: Variant) -> void:
	var mine := _describe()
	var theirs: Dictionary = data
	print("[bouwsels] report from %d: %s, denied %s; host sees %s" % [sender, theirs["pieces"], theirs["denied"], mine])
	_expect("peer %d sees the same pieces" % sender, theirs["pieces"] == mine and mine.size() == 9, theirs["pieces"])
	_expect("peer %d sees the stretched deck" % sender, (theirs["pieces"] as Array).any(func(piece: String) -> bool: return piece.contains("vlonder") and piece.contains("rek")), theirs["pieces"])
	_expect("peer %d sees the bent glijbaan, its far end turned 15 degrees" % sender, (theirs["pieces"] as Array).any(
		func(piece: String) -> bool: return piece.contains("glijbaan") and piece.contains("turn 15.00 facing 0.26,0.97")), theirs["pieces"])
	if str(theirs["mode"]) == "client":
		_expect("the host refused the client's piece on the road, the one low over it and its forged stretch", theirs["denied"] == ["Niet op de weg", "Te laag boven de weg", "Zo ver rekt het niet"], theirs["denied"])
	_reports.append(sender)
	ctx.net.send_to(sender, &"bouwsels_test:done", "PASS" if not _failed else "FAIL")
	if _reports.size() >= _expected_reports:
		await _seconds(0.5)
		_finish("")


func _run_net_client(mode: String) -> void:
	var structures := ctx.service(&"structures")
	var kolvers := ctx.service(&"kolvers")
	var arena := ctx.service(&"arena")
	kolvers.set_local_brain(_brain)
	var waited := 0
	while (kolvers.local_kolver() == null or arena.markers(&"pad").is_empty()) and waited < 600:
		await get_tree().physics_frame
		waited += 1
	await _seconds(0.5)
	if mode == "client":
		var pad: Node = arena.markers(&"pad")[0]
		var road: Vector3 = pad.point_at(pad.length() * 0.5)
		_stand(kolvers, road + pad.side_at(pad.length() * 0.5) * (pad.width * 0.5 + 2.0))
		await _seconds(0.5)
		# Asked without looking first: the host must say no.
		structures.request_build("vlonder", _at(road))
		structures.request_build("vlonder", _at(road).translated(Vector3.UP))
		_stand(kolvers, NET_SPOT + Vector3(-3, 0, 0))
		await _seconds(0.5)
		structures.request_build("vlonder", _at(NET_SPOT + Vector3(-2, 0, 0)), null, {"a": 2, "b": 3, "d": Vector3(1.5, 0, 0)})
		await _seconds(0.5)
		var before: int = structures.count()
		structures.request_build("vlonder", _at(NET_SPOT + Vector3(-2, 0, 0)))
		waited = 0
		while structures.count() == before and waited < 300:
			await get_tree().physics_frame
			waited += 1
	waited = 0
	while structures.count() < 9 and waited < 600:
		await get_tree().physics_frame
		waited += 1
	await _seconds(0.5)
	print("[bouwsels] %s sees %s, denied %s" % [mode, _describe(), _denied])
	ctx.net.send_to_host(&"bouwsels_test:report", {"pieces": _describe(), "denied": _denied, "mode": mode})


## Every piece as text: kind, where (to 0.01 m) and which way its front
## faces; for a stretched piece also its rek and where its far socket stands
## in this peer's scene, and for one with a turned far face how far and which
## way that socket faces there.
func _describe() -> Array:
	var structures := ctx.service(&"structures")
	var out: Array = []
	for id: int in structures.ids():
		var data: Dictionary = structures.info(id)
		var xf: Transform3D = data["xf"]
		var text := "%d:%s@%.2f,%.2f,%.2f>%.2f,%.2f" % [id, data["kind"], xf.origin.x, xf.origin.y, xf.origin.z, xf.basis.z.x, xf.basis.z.z]
		if data["rek"] != null:
			var marks: Array = structures.get_node("Bouwsel%d" % id).get_children().filter(func(child: Node) -> bool: return child is Aansluiting)
			var far: Vector3 = (marks[data["rek"]["b"]] as Node3D).global_position
			var d: Vector3 = data["rek"]["d"]
			text += " rek %d>%d %.2f,%.2f,%.2f far %.2f,%.2f,%.2f" % [data["rek"]["a"], data["rek"]["b"], d.x, d.y, d.z, far.x, far.y, far.z]
			if (data["rek"] as Dictionary).has("turn"):
				var facing: Vector3 = (marks[data["rek"]["b"]] as Node3D).global_basis.z
				text += " turn %.2f facing %.2f,%.2f" % [rad_to_deg(data["rek"]["turn"]), facing.x, facing.z]
		out.append(text)
	out.sort()
	return out


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _seconds(seconds: float) -> void:
	await _ticks(int(round(seconds * Engine.physics_ticks_per_second)))


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.2f, wanted %.2f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[bouwsels] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(why: String) -> void:
	if why != "":
		_failed = true
		print("[bouwsels] %s" % why)
	print("BOUWSELS FAIL" if _failed else "BOUWSELS PASS")
	get_tree().quit(1 if _failed else 0)
