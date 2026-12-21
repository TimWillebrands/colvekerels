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

const QUARTER := PI / 2.0
## Metres: sockets this close are in the same place.
const SAME := 0.05


## Where a piece of a kind may go for an aim, best first: [{xf, on_socket,
## target, own}]. `target` and `own` are indices into `placed` and `own`, or
## -1 on the grid. `variant` steps through the other candidates: it moves the
## variant-th one to the front.
##   own     the kind's sockets, in piece space
##   placed  sockets in the world (bouwsels sockets()); taken ones are skipped
##   aim     {point: Vector3 (the aimed spot), yaw: float (where the player faces)}
##   options {snap_radius: float, grid: float, ground: Callable(x, z) -> float, NAN for none,
##            points: Array[Vector3], the corners of the kind's shapes in piece space}
## With no free socket within snap_radius of the aimed spot that fits, the
## one candidate is the grid: the spot snapped to a world grid of `grid`
## metres, turned in quarter turns from where the player faces plus `turns`,
## then `fine` radians more (the wheel's fine steps), standing on the ground
## under the cell.
static func candidates(own: Array[Dictionary], placed: Array[Dictionary], aim: Dictionary,
		turns: int, variant: int, options: Dictionary, fine := 0.0) -> Array[Dictionary]:
	var point: Vector3 = aim["point"]
	var radius := float(options.get("snap_radius", 1.5))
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
			var mine: Dictionary = own[mine_index]
			if not fit(mine, target):
				continue
			var xf := mate(mine, target, turns)
			var base: Basis = target.get("base", Basis.IDENTITY)
			found.append({
				"xf": xf, "on_socket": true, "target": index, "own": mine_index,
				"gap": gap, "align": xf.basis.z.dot(base.z) + xf.basis.x.dot(base.x),
			})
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
	if kept.is_empty():
		var cell: Variant = on_grid(point, float(aim.get("yaw", 0.0)), turns, float(options.get("grid", 2.0)), options.get("ground"), fine)
		if cell != null:
			kept.append({"xf": cell, "on_socket": false, "target": -1, "own": -1})
	if kept.size() > 1 and posmod(variant, kept.size()) != 0:
		var first := posmod(variant, kept.size())
		var turned: Array[Dictionary] = []
		for index in kept.size():
			turned.append(kept[(first + index) % kept.size()])
		return turned
	return kept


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
						if other.get("piece") == socket.get("piece"):
							continue
						var other_xf: Transform3D = other["xf"]
						if other_xf.origin.distance_to(xf.origin) < SAME \
								and other_xf.basis.z.dot(xf.basis.z) < -0.9 and fit(socket, other):
							socket["taken"] = true
							socket["mate"] = other.get("piece")


static func _cell(at: Vector3) -> Vector3i:
	return Vector3i(roundi(at.x * 4.0), roundi(at.y * 4.0), roundi(at.z * 4.0))
