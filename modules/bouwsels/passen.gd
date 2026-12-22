extends RefCounted
## Where a piece goes. Pure functions of plain data, so a test can call them
## without a scene: no physics, no nodes.
##
## A socket is a Dictionary {kind, fits, xf, twists, width}; xf's +Z points out of
## its owner. Sockets in the world also carry `piece` (whose it is: a placed
## piece's id, or a negative number of its own for a tower, a house, a level
## piece), `base` (its owner's Basis), `taken` and `mate` (the `piece` on it).
##
## Mating puts a socket of the new piece on a free socket with the two +Z
## axes opposed and the two +Y axes agreeing. When either socket twists, the
## new piece turns `turns` quarter turns around the target's +Z first.
##
## A kind that may stretch (bouwstuk.gd, group Stretching) closes a gap that
## almost fits: once one of its sockets is mated, a socket on its far side may
## reach a free socket a little off where it lands. The piece then carries a
## `rek` {a, b, d}: `a` the index of its own socket that joined, `b` the index
## of its own socket at the far end, `d` how far socket b moves, in piece
## space. stretch() is the one deformation that rek stands for.

const QUARTER := PI / 2.0
## Metres: sockets this close are in the same place.
const SAME := 0.05
## Metres a stretch may go past a limit, so a rek sent over the network and
## read back still passes.
const LIMIT_SLACK := 0.001


## Where a piece of a kind may go for an aim, best first: [{xf, on_socket,
## target, own}], and on a candidate that stretches also `rek` and `far` (the
## index into `placed` of the socket its far end reaches). `target` and `own`
## are indices into `placed` and `own`, or -1 on the grid. `variant` steps
## through the other candidates: it moves the variant-th one to the front.
##   own     the kind's sockets, in piece space
##   placed  sockets in the world (bouwsels sockets()); taken ones are skipped
##   aim     {point: Vector3 (the aimed spot), yaw: float (where the player faces)}
##   options {snap_radius: float, grid: float, ground: Callable(x, z) -> float, NAN for none,
##            points: Array[Vector3], the corners of the kind's shapes in piece space,
##            stretch: {shorter, longer, aside, rise} the kind's limits in metres (none: it
##            does not stretch), stretch_angle: degrees a far socket may face off,
##            pull: metres an end of the piece on the grid may be from a free socket to join it
##            (0: never), pull_angle: degrees the two may face off}
## With no free socket within snap_radius of the aimed spot that fits, the
## piece goes on the grid, unless that puts one of its ends within `pull` of a
## free socket that faces it: then it joins that socket, by that end first.
## The grid is one candidate: the spot snapped to a world grid of `grid`
## metres, turned in quarter turns from where the player faces plus `turns`,
## then `fine` radians more (the wheel's fine steps), standing on the ground
## under the cell.
static func candidates(own: Array[Dictionary], placed: Array[Dictionary], aim: Dictionary,
		turns: int, variant: int, options: Dictionary, fine := 0.0) -> Array[Dictionary]:
	var point: Vector3 = aim["point"]
	var radius := float(options.get("snap_radius", 1.5))
	var limits: Dictionary = options.get("stretch", {})
	var facing_off := cos(deg_to_rad(float(options.get("stretch_angle", 20.0))))
	var found: Array[Dictionary] = []
	for index in placed.size():
		var target: Dictionary = placed[index]
		var target_xf: Transform3D = target["xf"]
		# Nothing hangs under a piece: a socket that points down (a foot) is
		# where its own piece stands, not a place to build.
		if bool(target.get("taken", false)) or target_xf.basis.z.y < -0.7:
			continue
		var gap := target_xf.origin.distance_to(point)
		if gap > radius:
			continue
		for mine_index in own.size():
			if fit(own[mine_index], target):
				found.append(_joining(own, mine_index, placed, index, turns, gap, limits, facing_off))
	var cell: Variant = null
	if found.is_empty():
		cell = on_grid(point, float(aim.get("yaw", 0.0)), turns, float(options.get("grid", 2.0)), options.get("ground"), fine)
		var pulled := {} if cell == null else _pulled(own, placed, cell, float(options.get("pull", 0.0)),
			cos(deg_to_rad(float(options.get("pull_angle", 45.0)))))
		if not pulled.is_empty():
			var index: int = pulled["target"]
			for mine_index in own.size():
				if fit(own[mine_index], placed[index]):
					var order := 0.0 if mine_index == pulled["own"] else 1.0
					found.append(_joining(own, mine_index, placed, index, turns, order, limits, facing_off))
	# Nearest socket first, then in the order of the kind's own sockets. Of
	# candidates in the same place (a square deck joins with any edge) the one
	# turned most like the piece it joins stays. The same place means the
	# kind's shape lands on itself: an aanloop joined by its wide end or by its
	# narrow end has its middle in one spot but stands two ways.
	var points: Array = options.get("points", [Vector3.ZERO])
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(a["gap"], b["gap"]):
			return a["gap"] < b["gap"]
		return a["own"] < b["own"])
	var kept: Array[Dictionary] = []
	for candidate in found:
		var twin := -1
		for index in kept.size():
			if _same_place(kept[index]["xf"], candidate["xf"], points):
				twin = index
				break
		if twin < 0:
			kept.append(candidate)
		elif candidate["align"] > kept[twin]["align"] + 0.001:
			kept[twin] = candidate
	for candidate in kept:
		candidate.erase("gap")
		candidate.erase("align")
	if kept.is_empty() and cell != null:
		kept.append({"xf": cell, "on_socket": false, "target": -1, "own": -1})
	if kept.size() > 1 and posmod(variant, kept.size()) != 0:
		var first := posmod(variant, kept.size())
		var turned: Array[Dictionary] = []
		for index in kept.size():
			turned.append(kept[(first + index) % kept.size()])
		return turned
	return kept


## The candidate that puts own socket `mine_index` on placed[index]. `gap` and
## `align` only rank it: the nearest first, and of twins the best aligned.
static func _joining(own: Array[Dictionary], mine_index: int, placed: Array[Dictionary], index: int,
		turns: int, gap: float, limits: Dictionary, facing_off: float) -> Dictionary:
	var target: Dictionary = placed[index]
	var xf := mate(own[mine_index], target, turns)
	var base: Basis = target.get("base", Basis.IDENTITY)
	var candidate := {
		"xf": xf, "on_socket": true, "target": index, "own": mine_index,
		"gap": gap, "align": xf.basis.z.dot(base.z) + xf.basis.x.dot(base.x),
	}
	if stretches(limits):
		candidate.merge(_far_end(own, mine_index, xf, placed, target.get("piece"), limits, facing_off))
	return candidate


## For a piece standing at `xf`: the closest pair of one of its sockets and a
## free socket that fits, at most `pull` metres apart and facing each other
## within acos(facing), as {target, own}; {} when there is none.
static func _pulled(own: Array[Dictionary], placed: Array[Dictionary], xf: Transform3D, pull: float, facing: float) -> Dictionary:
	if pull <= 0.0:
		return {}
	var best := {}
	var best_gap := pull
	for mine_index in own.size():
		var mine: Transform3D = xf * (own[mine_index]["xf"] as Transform3D)
		for index in placed.size():
			var target: Dictionary = placed[index]
			var target_xf: Transform3D = target["xf"]
			var gap := target_xf.origin.distance_to(mine.origin)
			if gap > best_gap or bool(target.get("taken", false)) or target_xf.basis.z.y < -0.7 \
					or not fit(own[mine_index], target) or target_xf.basis.z.dot(mine.basis.z) > -facing + 0.001:
				continue
			best_gap = gap
			best = {"target": index, "own": mine_index}
	return best


## Do these two sockets join?
static func fit(mine: Dictionary, target: Dictionary) -> bool:
	return StringName(mine["kind"]) in target["fits"] and StringName(target["kind"]) in mine["fits"]


## The piece's transform when its socket `mine` sits on `target`.
static func mate(mine: Dictionary, target: Dictionary, turns: int) -> Transform3D:
	var at: Transform3D = target["xf"]
	if bool(target.get("twists", false)) or bool(mine.get("twists", false)):
		at = at * Transform3D(Basis(Vector3.BACK, turns * QUARTER), Vector3.ZERO)
	var facing := at * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var xf := facing * (mine["xf"] as Transform3D).affine_inverse()
	xf.basis = xf.basis.orthonormalized()
	return xf


## Whether a kind with these limits {shorter, longer, aside, rise} stretches
## at all.
static func stretches(limits: Dictionary) -> bool:
	return limits.values().any(func(metres: Variant) -> bool: return float(metres) > 0.0)


## The deformation of a stretched piece, in piece space, as an affine
## transform: with p_a and p_b the origins of its sockets a and b, L their
## distance and u the unit vector from a to b, it takes a point p to
## p + d * ((p - p_a).dot(u) / L). The near end stays, p_b lands on p_b + d,
## and the part of d along u lengthens the piece while the rest shifts or
## slopes it.
static func stretch(p_a: Vector3, p_b: Vector3, d: Vector3) -> Transform3D:
	var line := p_b - p_a
	var per := line / line.length_squared()  # u / L
	var basis := Basis(Vector3.RIGHT + d * per.x, Vector3.UP + d * per.y, Vector3.BACK + d * per.z)
	return Transform3D(basis, -d * per.dot(p_a))


## Whether moving the far socket at p_b by d (piece space) keeps to the
## limits {shorter, longer, aside, rise}: along the line from p_a, at most
## `shorter` back and `longer` on; across it, at most `aside` sideways and
## `rise` up or down.
static func within(d: Vector3, p_a: Vector3, p_b: Vector3, limits: Dictionary) -> bool:
	var u := (p_b - p_a).normalized()
	var side := u.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var up := side.cross(u)
	var along := d.dot(u)
	return along >= -float(limits.get("shorter", 0.0)) - LIMIT_SLACK \
		and along <= float(limits.get("longer", 0.0)) + LIMIT_SLACK \
		and absf(d.dot(side)) <= float(limits.get("aside", 0.0)) + LIMIT_SLACK \
		and absf(d.dot(up)) <= float(limits.get("rise", 0.0)) + LIMIT_SLACK


## Whether `rek` (anything a peer sent) is a stretch a kind with sockets
## `own` and these limits may have: null, or {a, b, d} with a and b two of
## its sockets facing opposite ways and d within the limits.
static func rek_ok(rek: Variant, own: Array[Dictionary], limits: Dictionary) -> bool:
	if rek == null:
		return true
	if not (rek is Dictionary) or not stretches(limits):
		return false
	var a: Variant = (rek as Dictionary).get("a")
	var b: Variant = (rek as Dictionary).get("b")
	var d: Variant = (rek as Dictionary).get("d")
	if not (a is int and b is int and d is Vector3) or a == b or a < 0 or b < 0 or a >= own.size() or b >= own.size():
		return false
	var at_a: Transform3D = own[a]["xf"]
	var at_b: Transform3D = own[b]["xf"]
	return _opposite(at_a, at_b) and within(d, at_a.origin, at_b.origin, limits)


## For a piece at xf whose own socket `a` is mated: of its sockets facing the
## other way, the nearest reach to a free socket of an owner other than
## `skip` that fits it, faces back at it within acos(facing_off) and lies
## within `limits` of where it is. {rek: {a, b, d}, far: index into placed},
## or {} when there is none or the far end already sits on one.
static func _far_end(own: Array[Dictionary], a: int, xf: Transform3D, placed: Array[Dictionary],
		skip: Variant, limits: Dictionary, facing_off: float) -> Dictionary:
	var at_a: Transform3D = own[a]["xf"]
	var best := {}
	var best_gap := INF
	for b in own.size():
		var at_b: Transform3D = own[b]["xf"]
		if b == a or not _opposite(at_a, at_b):
			continue
		var world_b := xf * at_b
		for index in placed.size():
			var other: Dictionary = placed[index]
			var other_xf: Transform3D = other["xf"]
			if bool(other.get("taken", false)) or other_xf.basis.z.y < -0.7 or other.get("piece") == skip \
					or not fit(own[b], other) or other_xf.basis.z.dot(world_b.basis.z) > -facing_off:
				continue
			var d := xf.basis.inverse() * (other_xf.origin - world_b.origin)
			if d.length() < best_gap and within(d, at_a.origin, at_b.origin, limits):
				best_gap = d.length()
				best = {"rek": {"a": a, "b": b, "d": d}, "far": index}
	return best if best_gap >= 0.001 else {}


static func _opposite(a: Transform3D, b: Transform3D) -> bool:
	return a.basis.z.dot(b.basis.z) < -0.9


## The grid cell under a spot, or null when `ground` finds nothing there.
## The piece faces where the player does in quarter turns, plus `turns`
## quarter turns and `fine` radians.
static func on_grid(point: Vector3, yaw: float, turns: int, size: float, ground: Variant, fine := 0.0) -> Variant:
	size = maxf(size, 0.1)
	var x := snappedf(point.x, size)
	var z := snappedf(point.z, size)
	var y := point.y
	if ground is Callable and (ground as Callable).is_valid():
		y = float((ground as Callable).call(x, z))
	if is_nan(y):
		return null
	var turned := snappedf(yaw, QUARTER) + turns * QUARTER + fine
	return Transform3D(Basis(Vector3.UP, turned), Vector3(x, y, z))


## Whether a piece at a and one at b fill the same space: each of its
## `points` (piece space) at a lands on one of them at b.
static func _same_place(a: Transform3D, b: Transform3D, points: Array) -> bool:
	if a.origin.distance_to(b.origin) >= SAME:
		return false
	for point: Vector3 in points:
		var here := a * point
		if not points.any(func(other: Vector3) -> bool: return (b * other).distance_to(here) < SAME):
			return false
	return true


## Sets `taken` on every socket that has a socket of another owner on it:
## the same place, +Z axes opposed, and the two fit.
static func mark_taken(sockets: Array[Dictionary]) -> void:
	var cells: Dictionary = {}  # Vector3i -> Array[int]
	for index in sockets.size():
		sockets[index]["taken"] = false
		var key := _cell((sockets[index]["xf"] as Transform3D).origin)
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(index)
	for index in sockets.size():
		var socket: Dictionary = sockets[index]
		var xf: Transform3D = socket["xf"]
		var key := _cell(xf.origin)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for dz in range(-1, 2):
					for other_index: int in cells.get(key + Vector3i(dx, dy, dz), []):
						var other: Dictionary = sockets[other_index]
						if other.get("piece") != socket.get("piece") and lands(socket, other):
							socket["taken"] = true
							socket["mate"] = other.get("piece")


## Whether socket `mine` sits on `other`: the same place, +Z axes opposed,
## and the two fit.
static func lands(mine: Dictionary, other: Dictionary) -> bool:
	var xf: Transform3D = mine["xf"]
	var other_xf: Transform3D = other["xf"]
	return other_xf.origin.distance_to(xf.origin) < SAME and other_xf.basis.z.dot(xf.basis.z) < -0.9 and fit(mine, other)


## The owners (`piece`) of the sockets in `placed` that a socket of a piece
## lands on; `mine` are its sockets in the world, `me` its own `piece` (null
## for a piece not built yet). What the piece joins, and so may touch.
static func joined(mine: Array[Dictionary], placed: Array[Dictionary], me: Variant = null) -> Array:
	var out: Array = []
	for other in placed:
		if other.get("piece") == me or out.has(other.get("piece")):
			continue
		if mine.any(func(socket: Dictionary) -> bool: return lands(socket, other)):
			out.append(other.get("piece"))
	return out


static func _cell(at: Vector3) -> Vector3i:
	return Vector3i(roundi(at.x * 4.0), roundi(at.y * 4.0), roundi(at.z * 4.0))
