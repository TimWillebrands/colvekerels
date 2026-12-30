extends RefCounted
## Where a thing stands and the line it follows (docs/werkplaats.md, "How a file is
## written"): from the keys of the document to Godot, and back for who draws a
## handle or writes a file. Everything here is static.

const KEYS: PackedStringArray = ["at", "yaw", "turn", "scale", "basis"]
const LINE_KEYS: PackedStringArray = ["way", "curve"]
## How far a matrix may be from what `yaw`, `turn` and `scale` say. The levels were
## written with four decimals, so more says nothing.
const SLACK := 0.00006


static func vector(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])


static func transform_of(keys: Dictionary) -> Transform3D:
	var at := vector(keys["at"]) if keys.has("at") else Vector3.ZERO
	if keys.has("basis"):
		var n: Array = keys["basis"]
		return Transform3D(Basis(Vector3(n[0], n[3], n[6]), Vector3(n[1], n[4], n[7]), Vector3(n[2], n[5], n[8])), at)
	var turn := Vector3(0.0, float(keys.get("yaw", 0.0)), 0.0)
	if keys.has("turn"):
		turn = vector(keys["turn"])
	return Transform3D(_basis(turn, _scale(keys.get("scale", 1.0))), at)


## The fewest keys, with the fewest decimals, that give this transform.
static func keys_of(transform: Transform3D) -> Dictionary:
	var keys := {}
	if not transform.origin.is_zero_approx():
		keys["at"] = [transform.origin.x, transform.origin.y, transform.origin.z]
	var basis := transform.basis
	if apart(basis, Basis.IDENTITY) < 0.0000005:
		return keys
	if basis.determinant() > 0.000001:
		var size := basis.get_scale()
		# Close to straight up and down four decimals leave the turn unsure, so the
		# whole matrix has a say in it.
		var turn := Basis(basis.orthonormalized().get_rotation_quaternion()).get_euler(EULER_ORDER_YXZ) * 180.0 / PI
		for level_only: bool in [true, false]:
			for places in 5:
				var step := pow(10.0, -places)
				var round_turn := Vector3(0.0, _half_turn(snappedf(turn.y, step)), 0.0)
				if not level_only:
					round_turn = Vector3(_half_turn(snappedf(turn.x, step)), round_turn.y, _half_turn(snappedf(turn.z, step)))
				for size_places in 5:
					var round_size := size.snappedf(pow(10.0, -size_places))
					if apart(_basis(round_turn, round_size), basis) > SLACK:
						continue
					if level_only and round_turn.y != 0.0:
						keys["yaw"] = round_turn.y
					elif not level_only:
						keys["turn"] = [round_turn.x, round_turn.y, round_turn.z]
					if round_size.x == round_size.y and round_size.y == round_size.z:
						if round_size.x != 1.0:
							keys["scale"] = round_size.x
					else:
						keys["scale"] = [round_size.x, round_size.y, round_size.z]
					return keys
	keys["basis"] = rows_of(basis)
	return keys


## The nine numbers of `basis`, row by row as in a scene of Godot.
static func rows_of(basis: Basis) -> Array:
	var x := basis.x
	var y := basis.y
	var z := basis.z
	return [x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z]


## The greatest difference between two numbers of these.
static func apart(a: Basis, b: Basis) -> float:
	var most := 0.0
	for column in 3:
		for row in 3:
			most = maxf(most, absf(a[column][row] - b[column][row]))
	return most


## The line of a thing, or null when it has none.
static func curve_of(keys: Dictionary) -> Curve3D:
	var rows: Array = keys.get("curve", keys.get("way", []))
	if rows.is_empty():
		return null
	var bends: Array = []
	if keys.has("curve"):
		for row: Array in rows:
			bends.append([Vector3(row[3], row[4], row[5]), Vector3(row[6], row[7], row[8])])
	else:
		bends = handles(rows)
	var curve := Curve3D.new()
	for index in rows.size():
		curve.add_point(vector(rows[index]), bends[index][0], bends[index][1])
	return curve


## {"way": ...} when a smooth line through its points is this same line, else {"curve": ...}.
static func keys_of_curve(curve: Curve3D) -> Dictionary:
	var points: Array = []
	for index in curve.point_count:
		var at := curve.get_point_position(index)
		points.append([at.x, at.y, at.z])
	var bends := handles(points)
	var smooth := true
	for index in points.size():
		var off: Vector3 = (curve.get_point_in(index) - bends[index][0]).abs().max((curve.get_point_out(index) - bends[index][1]).abs())
		smooth = smooth and maxf(off.x, maxf(off.y, off.z)) <= SLACK
	var rows: Array = []
	for index in points.size():
		var row: Array = points[index]
		if not smooth:
			var back := curve.get_point_in(index)
			var on := curve.get_point_out(index)
			row.append_array([back.x, back.y, back.z, on.x, on.y, on.z])
		rows.append(row)
	return {"way" if smooth else "curve": rows}


## The handles [in, out] of a smooth line: each points along the way from the point
## before to the point after, a third as long as the way to its neighbour. The rule
## of levels/duinen/bouwkist.slarp, with its four decimals: how many pieces a dike
## gets hangs on the length of its line, so a hair of a difference can move a slope.
static func handles(points: Array) -> Array:
	var made := []
	var last := points.size() - 1
	for index in points.size():
		var before: Array = points[maxi(index - 1, 0)]
		var after: Array = points[mini(index + 1, last)]
		var along := _apart(before, after)
		var back := _apart(points[index], before) / 3.0 / maxf(along, 0.000001)
		var on := _apart(points[index], after) / 3.0 / maxf(along, 0.000001)
		var bends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		for axis in 3:
			# As numbers of Godot's own size, not as a Vector3: that is half as exact.
			var way := float(after[axis]) - float(before[axis])
			bends[0][axis] = snappedf(-way * back, 0.0001)
			bends[1][axis] = snappedf(way * on, 0.0001)
		made.append(bends)
	return made


static func _apart(a: Array, b: Array) -> float:
	return sqrt(pow(float(a[0]) - float(b[0]), 2.0) + pow(float(a[1]) - float(b[1]), 2.0) + pow(float(a[2]) - float(b[2]), 2.0))


static func _basis(degrees: Vector3, size: Vector3) -> Basis:
	return Basis.from_euler(degrees * PI / 180.0, EULER_ORDER_YXZ) * Basis.from_scale(size)


static func _scale(value: Variant) -> Vector3:
	return vector(value) if value is Array else Vector3.ONE * float(value)


static func _half_turn(degrees: float) -> float:
	return 180.0 if degrees == -180.0 else degrees + 0.0
