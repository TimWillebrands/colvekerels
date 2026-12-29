extends RefCounted
## Rows of numbers for the building part of the core (slarp/bouwsels/), and back:
## places, points, sockets and the `rek` of a piece.

## How many numbers a Transform3D and a `rek` take.
const PLACE := 12
const REK := 7
## The core keeps the kinds of socket that one fits as the bits of a number, and a
## float holds no more than this many.
const MOST_KINDS := 52

static var _kinds: Dictionary[StringName, int] = {}  # what a socket is -> its number


static func of_place(xf: Transform3D) -> PackedFloat64Array:
	return of_points([xf.basis.x, xf.basis.y, xf.basis.z, xf.origin])


static func place(row: PackedFloat64Array, at := 0) -> Transform3D:
	return Transform3D(vector(row, at), vector(row, at + 3), vector(row, at + 6), vector(row, at + 9))


static func vector(row: PackedFloat64Array, at: int) -> Vector3:
	return Vector3(row[at], row[at + 1], row[at + 2])


static func of_points(points: Variant) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	for point: Vector3 in points:
		row.append_array([point.x, point.y, point.z])
	return row


static func points(row: PackedFloat64Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for at in range(0, row.size(), 3):
		out.append(vector(row, at))
	return out


## A socket in the space of its owner (aansluiting.gd describe()).
static func of_socket(socket: Dictionary) -> PackedFloat64Array:
	var fits := 0
	for kind: StringName in socket["fits"]:
		fits |= 1 << _number(kind)
	var row := PackedFloat64Array([_number(socket["kind"]), fits])
	row.append_array(of_place(socket["xf"]))
	row.append_array([float(bool(socket.get("twists", false))), float(socket.get("width", 0.0))])
	return row


static func of_sockets(sockets: Array[Dictionary]) -> PackedFloat64Array:
	var row := PackedFloat64Array()
	for socket in sockets:
		row.append_array(of_socket(socket))
	return row


## A socket in the world, with its `piece` and `base`.
static func of_world_socket(socket: Dictionary) -> PackedFloat64Array:
	var row := of_socket(socket)
	var base: Basis = socket["base"]
	row.append(int(socket["piece"]))
	row.append_array(of_points([base.x, base.z]))
	return row


## A `rek` {a, b, d, turn}, or null for a piece as its scene made it. Anything
## else that a peer may send becomes one that the core refuses.
static func of_rek(rek: Variant) -> PackedFloat64Array:
	if rek == null:
		return PackedFloat64Array([0, -1, -1, 0, 0, 0, 0])
	if rek is Dictionary:
		var turn: Variant = rek.get("turn", 0.0)
		if rek.get("a") is int and rek.get("b") is int and rek.get("d") is Vector3 and (turn is float or turn is int):
			var d: Vector3 = rek["d"]
			return PackedFloat64Array([1, rek["a"], rek["b"], d.x, d.y, d.z, turn])
	return PackedFloat64Array([1, -1, -1, 0, 0, 0, 0])


## The `rek` in a row, without a `turn` when its far face is not turned.
static func rek(row: PackedFloat64Array, at := 0) -> Variant:
	if row[at] == 0.0:
		return null
	var out := {"a": int(row[at + 1]), "b": int(row[at + 2]), "d": vector(row, at + 3)}
	if row[at + 6] != 0.0:
		out["turn"] = row[at + 6]
	return out


static func _number(kind: StringName) -> int:
	if not _kinds.has(kind):
		if _kinds.size() == MOST_KINDS:
			push_error("[bouwsels] more than %d kinds of socket: '%s' joins nothing" % [MOST_KINDS, kind])
			return MOST_KINDS
		_kinds[kind] = _kinds.size()
	return _kinds[kind]
