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
##
## A rek may also carry `turn`: the face at the far end is turned that many
## radians about the upright from the face at the near end, which stays as
## it is. The piece then is cut off askew at its far end (warp()): a piece
## that heads off from the socket it begins on lies flush against it, and
## with its far face turned twice as far the next piece lies flush against
## that, carrying on along the bend.
##
## A kind that is drawn out (bouwstuk.gd `drawn`, the glijbaan) takes the same
## `rek` from the player's hand: draw() keeps its near socket where it begins
## and puts its far socket where the player aims, within the same limits.

const QUARTER := PI / 2.0
## Metres: sockets this close are in the same place.
const SAME := 0.05
## Metres a stretch may go past a limit, so a rek sent over the network and
## read back still passes.
const LIMIT_SLACK := 0.001
## draw(): of free sockets about as near the aim, a metre nearer the height
## the far end would have counts as this share of the snap distance.
const HEIGHT_WEIGHT := 0.02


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
	return ["shorter", "longer", "aside", "rise"].any(func(key: String) -> bool: return float(limits.get(key, 0.0)) > 0.0)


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


## How a stretched piece is shaped, for warped(): {by, from, per, side, skew,
## narrows, turn}. `by` is stretch(), and all of it while `turn` is 0. With a
## `turn` the piece is also cut off askew at its far end: the face there is
## turned that many radians about the upright from the face at the near end
## (to the left, seen from above, for a positive turn), and stays upright and
## level, as the piece that comes next has its own. A point slides level
## along the heading of the line between the two sockets, the further the
## nearer the far end and the further aside it lies: `narrows` is the share
## of its length a strip of the piece is shorter for each metre it lies
## toward `side`. A face along that line stays flat on a level piece; on one
## that slopes as well it twists a little, and never gets less steep.
static func warp(p_a: Vector3, p_b: Vector3, d: Vector3, turn := 0.0) -> Dictionary:
	var line := p_b - p_a
	var shape := {
		"by": stretch(p_a, p_b, d), "from": p_a, "per": line / line.length_squared(),
		"side": Vector3.ZERO, "skew": Vector3.ZERO, "narrows": 0.0, "turn": turn,
	}
	var ahead := Vector3(line.x, 0.0, line.z)
	if is_zero_approx(turn) or ahead.length() < 0.001:
		return shape
	ahead = ahead.normalized()
	var side := Vector3.UP.cross(ahead)
	var ridge := line + d
	# How far the line runs through the turned face: none when it lies in it.
	var through := ridge.dot(ahead * cos(turn) + side * sin(turn))
	if absf(through) < 0.05:
		return shape
	shape["side"] = side
	shape["narrows"] = sin(turn) / through
	shape["skew"] = Vector3(ridge.x, 0.0, ridge.z) * (sin(turn) / through)
	return shape


## Where a point of the piece (piece space) is once it is shaped by warp().
static func warped(shape: Dictionary, point: Vector3) -> Vector3:
	var from: Vector3 = point - (shape["from"] as Vector3)
	return (shape["by"] as Transform3D) * point - (shape["skew"] as Vector3) * (from.dot(shape["per"]) * from.dot(shape["side"]))


## Where a socket of the piece (piece space) is once it is shaped by warp():
## moved with it, and turned about the upright as far as the far face is at
## its place along the line, so the socket at the far end faces out of that
## face.
static func warped_socket(shape: Dictionary, socket: Transform3D) -> Transform3D:
	var along := clampf((socket.origin - (shape["from"] as Vector3)).dot(shape["per"]), 0.0, 1.0)
	return Transform3D(Basis(Vector3.UP, float(shape["turn"]) * along) * socket.basis, warped(shape, socket.origin))


## Whether moving the far socket at p_b by d (piece space) keeps to the
## limits {shorter, longer, aside, rise, slope}: along the line from p_a, at
## most `shorter` back and `longer` on; across it, at most `aside` sideways
## and `rise` up or down; and with a `slope` above 0, the line between the
## two sockets no steeper than that many degrees.
static func within(d: Vector3, p_a: Vector3, p_b: Vector3, limits: Dictionary) -> bool:
	var u := (p_b - p_a).normalized()
	var side := u.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var up := side.cross(u)
	var along := d.dot(u)
	var slope := float(limits.get("slope", 0.0))
	var line := p_b + d - p_a
	if slope > 0.0 and absf(line.y) > Vector2(line.x, line.z).length() * tan(deg_to_rad(slope)) + LIMIT_SLACK:
		return false
	return along >= -float(limits.get("shorter", 0.0)) - LIMIT_SLACK \
		and along <= float(limits.get("longer", 0.0)) + LIMIT_SLACK \
		and absf(d.dot(side)) <= float(limits.get("aside", 0.0)) + LIMIT_SLACK \
		and absf(d.dot(up)) <= float(limits.get("rise", 0.0)) + LIMIT_SLACK


## Whether a kind that bends (a `bend` limit above 0) may have its far socket
## at p_b moved by d and its far face turned by `turn` radians. Such a piece
## is a straight one that leans: the line between its sockets, seen from
## above, is at most `shorter` shorter and `longer` longer than it was made,
## and leans no further off the face at either end than `bend` or `angle`
## degrees, whichever is more; `aside` does not count. `rise` and `slope`
## are as in within().
static func bent_within(d: Vector3, turn: float, p_a: Vector3, p_b: Vector3, limits: Dictionary) -> bool:
	var line := p_b - p_a
	var ahead := Vector3(line.x, 0.0, line.z)
	var ridge := Vector3(line.x + d.x, 0.0, line.z + d.z)
	if ahead.length() < 0.001 or ridge.length() < 0.001:
		return false
	var slope := float(limits.get("slope", 0.0))
	if slope > 0.0 and absf(line.y + d.y) > ridge.length() * tan(deg_to_rad(slope)) + LIMIT_SLACK:
		return false
	var most := deg_to_rad(maxf(float(limits.get("bend", 0.0)), float(limits.get("angle", 20.0)))) + 0.001
	var leans := ahead.signed_angle_to(ridge, Vector3.UP)
	var longer := ridge.length() - ahead.length()
	return absf(leans) <= most and absf(turn - leans) <= most \
		and longer >= -float(limits.get("shorter", 0.0)) - LIMIT_SLACK \
		and longer <= float(limits.get("longer", 0.0)) + LIMIT_SLACK \
		and absf(d.y) <= float(limits.get("rise", 0.0)) + LIMIT_SLACK


## Whether `rek` (anything a peer sent) is a stretch a kind with sockets
## `own` and these limits may have: null, or {a, b, d} with a and b two of
## its sockets facing opposite ways and d within the limits (within()). A
## kind with a `bend` limit may have a `turn` too, and is held to
## bent_within().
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
	var turn: Variant = (rek as Dictionary).get("turn", 0.0)
	if not (turn is float or turn is int) or is_nan(float(turn)):
		return false
	var at_a: Transform3D = own[a]["xf"]
	var at_b: Transform3D = own[b]["xf"]
	if not _opposite(at_a, at_b):
		return false
	if float(limits.get("bend", 0.0)) > 0.0:
		return bent_within(d, float(turn), at_a.origin, at_b.origin, limits)
	return is_zero_approx(float(turn)) and within(d, at_a.origin, at_b.origin, limits)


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


## The two sockets a drawn kind is drawn out between, as [near, far]: the
## first pair that face opposite ways, the far one toward the piece's front
## (+Z). [-1, -1] for a kind without such a pair.
static func ends(own: Array[Dictionary]) -> Array[int]:
	var found: Array[int] = [-1, -1]
	for a in own.size():
		var b := far_socket(own, a)
		if b < 0:
			continue
		if found[0] < 0:
			found = [a, b]
		if (own[b]["xf"] as Transform3D).origin.z > (own[a]["xf"] as Transform3D).origin.z:
			return [a, b]
	return found


## The socket of a kind that faces the other way from its socket `a`: the
## far end of a piece drawn out from `a`. -1 when it has none.
static func far_socket(own: Array[Dictionary], a: int) -> int:
	for b in own.size():
		if b != a and _opposite(own[a]["xf"], own[b]["xf"]):
			return b
	return -1


## A piece drawn out by hand: its near socket `a` stays where the piece at
## `begin` has it, and its far socket goes where the player aims. Returns
## {xf, rek, far, end, length, lift}: the piece's place, its stretch ({a, b,
## d}, or null when it is as the scene made it), the index into `placed` of
## the socket its far end joins (-1: none), where its far socket ends up, how
## long the line between its two sockets is, and the lift it got. {} for a
## kind without two sockets facing opposite ways.
##   joined  the near socket sits on a socket: the piece stays as it is at
##           `begin`, flush against that socket. With a `bend` limit it may
##           head off from straight on toward where the player aims, in
##           steps of `bend_step`; its far face is then turned twice as far
##           (rek `turn`), so the line curves on. Not joined, it turns about
##           its near socket to where the player aims, in steps of
##           `turn_step`.
##   aim     the aimed spot; only where it is seen from above counts
##   skip    the `piece` the near end sits on: the far end does not join it
##   options {stretch: the kind's limits {shorter, longer, aside, rise, slope, bend},
##            stretch_angle: degrees a socket the far end joins may face off,
##            snap_radius: metres, seen from above, from the aimed spot to a
##            free socket for the far end to join it, sight: [from, to] the
##            line of sight, and sight_radius: metres from it to a free socket
##            for the far end to join that too, step: metres the length
##            goes in (0: any), turn_step and bend_step: degrees, lift: metres the far end
##            is moved up, ground: Callable(x, z) -> float, the height of the
##            ground, NAN for none, sink: metres the piece may stand lower
##            than on that ground at a socket its far end joins}
## The far end joins the nearest free socket by the aimed spot, or that the
## line of sight passes, that fits it, faces back at it, lies within the
## limits and is not so low that the piece would stand in the ground there;
## of sockets as near, the one nearest the height `lift` gives the far end. A piece with a `bend` limit that began on a socket turns its far
## face to lie flush against the socket it reaches. Else it goes toward the aimed
## spot, as far as the limits let it, level with the near end: `lift` moves it
## up or down, the ground under it pushes it up, and it never goes lower than
## standing on that ground. While the aimed spot is nearer its beginning than
## its shortest self is long, it keeps the heading it has at `begin`.
static func draw(own: Array[Dictionary], a: int, begin: Transform3D, joined: bool, aim: Vector3,
		placed: Array[Dictionary], skip: Variant, options: Dictionary) -> Dictionary:
	var b := far_socket(own, a)
	if b < 0:
		return {}
	var limits: Dictionary = options.get("stretch", {})
	var facing_off := cos(deg_to_rad(float(options.get("stretch_angle", 20.0))))
	var bend := deg_to_rad(float(limits.get("bend", 0.0)))
	var p_a: Vector3 = (own[a]["xf"] as Transform3D).origin
	var p_b: Vector3 = (own[b]["xf"] as Transform3D).origin
	var rest := p_b - p_a
	var rest_run := Vector2(rest.x, rest.z).length()
	var from := begin * p_a
	var ahead := begin.basis * Vector3(rest.x, 0.0, rest.z).normalized()
	var out_b: Vector3 = (own[b]["xf"] as Transform3D).basis.z

	# A free socket by the aimed spot, or that the look passes, that the far
	# end may join. Each distance counts as a share of what is allowed; of
	# sockets as near (the edges of a stack lie above each other) the one
	# nearest the height the far end would have wins, so the wheel picks.
	var best := {}
	var best_gap := INF
	var sight: Array = options.get("sight", [])
	var sight_radius := float(options.get("sight_radius", 0.0))
	var ground: Variant = options.get("ground")
	var ground_at: Callable = ground if ground is Callable else Callable()
	var wanted := from.y + rest.y + float(options.get("lift", 0.0))
	for index in placed.size():
		var other: Dictionary = placed[index]
		var other_xf: Transform3D = other["xf"]
		var gap := Vector2(other_xf.origin.x - aim.x, other_xf.origin.z - aim.z).length() / maxf(float(options.get("snap_radius", 1.5)), 0.001)
		if sight.size() == 2 and sight_radius > 0.0:
			gap = minf(gap, Geometry3D.get_closest_point_to_segment(other_xf.origin, sight[0], sight[1]).distance_to(other_xf.origin) / sight_radius)
		if gap > 1.0:
			continue
		gap += HEIGHT_WEIGHT * absf(other_xf.origin.y - wanted)
		if gap >= best_gap or bool(other.get("taken", false)) or other_xf.basis.z.y < -0.7 \
				or (skip != null and other.get("piece") == skip) or not fit(own[b], other):
			continue
		# Not a socket so low that the piece would stand in the ground there.
		if ground_at.is_valid():
			var floor_there := float(ground_at.call(other_xf.origin.x, other_xf.origin.z))
			if not is_nan(floor_there) and other_xf.origin.y < floor_there + p_b.y - float(options.get("sink", 0.05)):
				continue
		# A piece that begins on a socket keeps its heading; one that begins
		# on the ground turns to lie flush against the socket it reaches. Its
		# far end may then lie aside: the piece leans to reach it, but no
		# further than the two sockets may face off.
		var back := Vector3(-other_xf.basis.z.x, 0.0, -other_xf.basis.z.z)
		if back.length() < 0.3:
			continue
		back = back.normalized()
		var xf := begin if joined else _turned(begin, from, ahead, back)
		var d := xf.basis.inverse() * (other_xf.origin - xf * p_b)
		var line := xf.basis * (rest + d)
		var turn := 0.0
		if bend > 0.0:
			# Its far face turns to that socket; it may lean as far off the
			# socket it begins on as off the one it reaches.
			turn = ahead.signed_angle_to(back, Vector3.UP) if joined else 0.0
			if not bent_within(d, turn, p_a, p_b, limits):
				continue
		elif Vector3(line.x, 0.0, line.z).normalized().dot(back) < facing_off \
				or other_xf.basis.z.dot(xf.basis * out_b) > -facing_off or not within(d, p_a, p_b, limits):
			continue
		best_gap = gap
		best = {"xf": xf, "d": d, "far": index, "turn": turn}

	if best.is_empty():
		var toward := Vector3(aim.x - from.x, 0.0, aim.z - from.z)
		var heading := ahead
		var turn_step := deg_to_rad(float(options.get("turn_step", 0.0)))
		var bend_step := deg_to_rad(float(options.get("bend_step", 0.0)))
		var bent := 0.0
		# Nearer its beginning than its shortest self is long there is nothing
		# to aim at yet: it keeps the heading it has, so it does not swing
		# round under the click that set its beginning.
		var aimed := toward.length() > maxf(rest_run - float(limits.get("shorter", 0.0)), 0.25)
		if joined and bend > 0.0 and aimed:
			bent = ahead.signed_angle_to(toward.normalized(), Vector3.UP)
			bent = clampf(snappedf(bent, bend_step) if bend_step > 0.0 else bent, -bend, bend)
			heading = Basis(Vector3.UP, bent) * ahead
		elif not joined and aimed:
			var yaw := atan2(toward.x, toward.z)
			yaw = snappedf(yaw, turn_step) if turn_step > 0.0 else yaw
			heading = Vector3(sin(yaw), 0.0, cos(yaw))
		var run := toward.dot(heading)
		var step := float(options.get("step", 0.0))
		run = snappedf(run, step) if step > 0.0 else run
		run = clampf(run, maxf(rest_run - float(limits.get("shorter", 0.0)), 0.1), rest_run + float(limits.get("longer", 0.0)))
		var end := from + heading * run
		# Level with the near end; the ground pushes it up, the wheel moves it.
		var level := from.y + rest.y
		var standing := -INF
		if ground_at.is_valid():
			var floor_y := float(ground_at.call(end.x, end.z))
			if not is_nan(floor_y):
				standing = floor_y + p_b.y
		var most := float(limits.get("rise", 0.0))
		var slope := float(limits.get("slope", 0.0))
		if slope > 0.0:
			most = minf(most, run * tan(deg_to_rad(slope)))
		end.y = clampf(maxf(level + float(options.get("lift", 0.0)), standing), level - most, level + most)
		var xf := begin if joined else _turned(begin, from, ahead, heading)
		best = {"xf": xf, "d": xf.basis.inverse() * (end - xf * p_b), "far": -1, "turn": 2.0 * bent}

	var d: Vector3 = best["d"]
	var placed_xf: Transform3D = best["xf"]
	var end_at := placed_xf * p_b + placed_xf.basis * d
	var rek: Variant = null
	if d.length() >= 0.001 or not is_zero_approx(best["turn"]):
		rek = {"a": a, "b": b, "d": d}
		if not is_zero_approx(best["turn"]):
			rek["turn"] = float(best["turn"])
	return {
		"xf": placed_xf, "rek": rek, "far": best["far"],
		"end": end_at, "length": (rest + d).length(), "lift": end_at.y - (from.y + rest.y),
	}


## The piece at `xf` turned about the upright line through `pivot`, so that
## what pointed along `ahead` points along `heading` (both level).
static func _turned(xf: Transform3D, pivot: Vector3, ahead: Vector3, heading: Vector3) -> Transform3D:
	var turn := Basis(Vector3.UP, ahead.signed_angle_to(heading, Vector3.UP))
	return Transform3D((turn * xf.basis).orthonormalized(), pivot + turn * (xf.origin - pivot))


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
