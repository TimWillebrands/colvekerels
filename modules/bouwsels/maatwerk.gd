extends RefCounted
## Cuts the model of a stretched piece to measure (`rek`,
## slarp/bouwsels/maatwerk.slarp), as a carpenter would: no part is pulled long
## or squeezed, so the paint keeps its 64 texels to the metre
## (docs/design.md, rule 1) and a post stays as thick as it was. The model is
## still the one from Crocotile: this only saws it and moves its parts.
##
## The mesh falls apart into parts: triangles that share a corner. Seen along
## the line from socket a to socket b:
##   - a part that runs along at least `share` of that line (the planks, a
##     beam under them) is sawn. Shorter, it shows the model up to the cut;
##     longer, it goes on with the same part again from its start. The faces
##     at its two ends stay its ends. Its paint is not touched. Only where
##     the part would start again for less than PULL of its length is the
##     paint pulled over that bit: a seam a hand from the end is worse.
##   - any other part (a post, a beam across) keeps its size. Parts that
##     stand at the same place along the line move as one. They move with
##     the stretch, stay inside the piece, and where a short piece has no
##     room for those of both ends, those of the far end are left off and
##     the others stand in the middle. On a slope their tops slope along.
## A piece whose far end is cut off askew (a rek with a `turn`) is sawn askew
## there: a plank that lies aside runs on further or stops sooner, its paint
## as it was, and what is kept lies along the cut where it stands.
## Pure functions of meshes and numbers: no nodes. Where the stretch takes a point
## of the piece is the core's to say (SlarpMeasure).

const Rij = preload("res://modules/bouwsels/rij.gd")

## Metres: corners this close are one corner, and a face this close to the
## end of its part is that end.
const SAME := 0.002
## The share of a sawn part's length its paint may be pulled longer, so that
## it does not start again for a sliver.
const PULL := 0.05
## The bits of a surface's format that say how its custom arrays are packed.
const CUSTOM_FORMAT := 0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE
const CUSTOM := [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]


## `mesh` cut to the stretch that moves socket b (at p_b) by d while socket a
## (at p_a) stays, as `measure` (SlarpMeasure) was set out for it; the
## places are in piece space, and `to_piece` takes the mesh there. Null
## when the mesh cannot be taken apart (no triangles, a skin, blend shapes):
## the caller then stretches it whole.
static func cut(mesh: ArrayMesh, to_piece: Transform3D, measure: RefCounted, p_a: Vector3, p_b: Vector3, d: Vector3, share: float) -> ArrayMesh:
	var line := p_b - p_a
	var length := line.length()
	if mesh == null or length < 0.001 or mesh.get_blend_shape_count() > 0:
		return null
	var u := line / length
	# How the piece is shaped: `by`, and askew for what lies toward `side`.
	var shape: PackedFloat64Array = measure.shape()
	var by := Rij.place(shape)
	var side := Kern.vector(shape, 12)
	var skew := Kern.vector(shape, 15)
	var narrows := shape[18]
	# How much longer the piece is along the line, and how much longer the
	# line itself has become now that it also leans: the paint runs along it,
	# `paint` times the length of a part.
	var along := 1.0 + d.dot(u) / length
	if along < 0.001:
		return null
	var paint := (by.basis * u).length()
	if paint >= 1.0 and paint - floorf(paint) < PULL:
		paint = floorf(paint)
	var back := to_piece.affine_inverse()
	var made := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			return null
		var source := mesh.surface_get_arrays(surface)
		if source[Mesh.ARRAY_VERTEX] == null or source[Mesh.ARRAY_BONES] != null:
			return null
		var own: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = source[Mesh.ARRAY_INDEX] if source[Mesh.ARRAY_INDEX] != null \
				else PackedInt32Array(range(own.size()))
		var places := PackedVector3Array()
		var runs := PackedFloat32Array()
		# How much paint goes along a strip through each corner, as a share
		# of the strip's length at rest: less where the askew cut comes sooner.
		var fits := PackedFloat32Array()
		places.resize(own.size())
		runs.resize(own.size())
		fits.resize(own.size())
		for at in own.size():
			places[at] = to_piece * own[at]
			runs[at] = (places[at] - p_a).dot(u)
			fits[at] = paint * maxf(1.0 - narrows * (places[at] - p_a).dot(side), 0.02)
		var part_of := _parts(places, corners)
		var parts := _measured(runs, corners, part_of, share * length)
		_stand(parts, length, along)

		# What is made, a corner at a time: the source corner it is (`from`),
		# or lies toward (`to`) by `mix`, where it stands, and which part's
		# turn its normal takes.
		var from := PackedInt32Array()
		var to := PackedInt32Array()
		var mix := PackedFloat32Array()
		var stands := PackedVector3Array()
		var at_rest := PackedInt32Array()  # which of `stands` the stretch must still take along
		var turned := PackedInt32Array()
		var turns: Array[Basis] = []
		for part: Dictionary in parts.values():
			part["turn"] = turns.size()
			if part["sawn"]:
				# A point of the paint lies 1 / paint as far along the line
				# before the stretch takes it.
				var less := 1.0 / paint - 1.0
				var laid := Basis(Vector3.RIGHT + u * (u.x * less), Vector3.UP + u * (u.y * less), Vector3.BACK + u * (u.z * less))
				turns.append(back.basis * by.basis * laid * to_piece.basis)
			else:
				part["xf"] = _kept(part, p_a, u, d, 1.0 / (length * along), side, skew)
				turns.append(back.basis * (part["xf"] as Transform3D).basis * to_piece.basis)

		for first in range(0, corners.size() - 2, 3):
			@warning_ignore("integer_division")
			var part: Dictionary = parts[part_of[first / 3]]
			var three := [corners[first], corners[first + 1], corners[first + 2]]
			if not part["sawn"]:
				if part["left_off"]:
					continue
				for corner: int in three:
					_add(from, to, mix, stands, turned, corner, corner, 0.0, (part["xf"] as Transform3D) * places[corner], part["turn"])
				continue
			var start: float = part["from"]
			var span: float = part["span"]
			var run := [runs[three[0]] - start, runs[three[1]] - start, runs[three[2]] - start]
			var low: float = run.min()
			var high: float = run.max()
			if high <= SAME or low >= span - SAME:
				# An end of the part: it stays that end.
				for corner: int in three:
					at_rest.append(stands.size())
					_add(from, to, mix, stands, turned, corner, corner, 0.0, places[corner], part["turn"])
				continue
			var fit := [fits[three[0]], fits[three[1]], fits[three[2]]]
			var copy := 0
			while true:
				# How far the paint of this copy runs through each corner.
				var limits := [span * fit[0] - copy * span, span * fit[1] - copy * span, span * fit[2] - copy * span]
				if limits.max() <= SAME:
					break
				var cut_corners := _sawn(run, limits)
				for fan in range(1, cut_corners.size() - 1):
					for which: int in [0, fan, fan + 1]:
						var corner: Array = cut_corners[which]
						var a: int = three[corner[0]]
						var b: int = three[corner[1]]
						var rest := places[a].lerp(places[b], corner[2])
						var at := lerpf(run[corner[0]], run[corner[1]], corner[2])
						# The paint at `at` metres along the part, in copy
						# `copy`, lies where the stretch takes this point.
						var place := rest + u * ((at + copy * span) / lerpf(fit[corner[0]], fit[corner[1]], corner[2]) - at)
						at_rest.append(stands.size())
						_add(from, to, mix, stands, turned, a, b, corner[2], place, part["turn"])
				copy += 1

		var bent := PackedVector3Array()
		for at in at_rest:
			bent.append(stands[at])
		bent = Rij.points(measure.points(Rij.of_points(bent)))
		for at in at_rest.size():
			stands[at_rest[at]] = bent[at]
		stands = back * stands

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = stands
		if source[Mesh.ARRAY_NORMAL] != null:
			var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
			var leans: Array[Basis] = []
			for each in turns:
				leans.append(each.inverse().transposed())
			var out := PackedVector3Array()
			out.resize(from.size())
			for at in from.size():
				out[at] = (leans[turned[at]] * normals[from[at]].lerp(normals[to[at]], mix[at])).normalized()
			arrays[Mesh.ARRAY_NORMAL] = out
		if source[Mesh.ARRAY_TANGENT] != null:
			var tangents: PackedFloat32Array = source[Mesh.ARRAY_TANGENT]
			var out := PackedFloat32Array()
			out.resize(from.size() * 4)
			for at in from.size():
				var a := from[at] * 4
				var b := to[at] * 4
				var tangent := (turns[turned[at]] * Vector3(tangents[a], tangents[a + 1], tangents[a + 2]).lerp(
						Vector3(tangents[b], tangents[b + 1], tangents[b + 2]), mix[at])).normalized()
				out[at * 4] = tangent.x
				out[at * 4 + 1] = tangent.y
				out[at * 4 + 2] = tangent.z
				out[at * 4 + 3] = tangents[a + 3]
			arrays[Mesh.ARRAY_TANGENT] = out
		for kind: int in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if source[kind] != null:
				arrays[kind] = _mixed(source[kind], from, to, mix)
		for kind: int in CUSTOM:
			if source[kind] != null:
				arrays[kind] = _carried(source[kind], from, own.size())
		if stands.is_empty():
			continue
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_format(surface) & CUSTOM_FORMAT)
		var index := made.get_surface_count() - 1
		made.surface_set_name(index, mesh.surface_get_name(surface))
		made.surface_set_material(index, mesh.surface_get_material(surface))
	return made


## Which part each triangle belongs to: triangles that share a corner are one
## part. A number per triangle, the same for all of one part.
static func _parts(places: PackedVector3Array, corners: PackedInt32Array) -> PackedInt32Array:
	@warning_ignore("integer_division")
	var triangles := corners.size() / 3
	var parent := PackedInt32Array(range(triangles))
	var seen := {}  # a corner's place, rounded -> a triangle with a corner there
	for at in triangles * 3:
		@warning_ignore("integer_division")
		var triangle := at / 3
		var key := Vector3i((places[corners[at]] / SAME).round())
		if not seen.has(key):
			seen[key] = triangle
			continue
		var one := _root(parent, triangle)
		var other := _root(parent, seen[key])
		if one != other:
			parent[one] = other
	for triangle in triangles:
		parent[triangle] = _root(parent, triangle)
	return parent


static func _root(parent: PackedInt32Array, at: int) -> int:
	while parent[at] != at:
		parent[at] = parent[parent[at]]
		at = parent[at]
	return at


## The parts by their number: {from, span} where each starts along the line
## and how long it is there, and `sawn`: whether it is at least `least` long,
## so that it is cut and not kept.
static func _measured(runs: PackedFloat32Array, corners: PackedInt32Array, part_of: PackedInt32Array, least: float) -> Dictionary:
	var parts := {}
	for at in corners.size():
		@warning_ignore("integer_division")
		var number := part_of[at / 3]
		var run := runs[corners[at]]
		if not parts.has(number):
			parts[number] = {"from": run, "to": run}
			continue
		var part: Dictionary = parts[number]
		part["from"] = minf(part["from"], run)
		part["to"] = maxf(part["to"], run)
	for part: Dictionary in parts.values():
		part["span"] = float(part["to"]) - float(part["from"])
		part["sawn"] = part["span"] >= least - SAME and part["span"] > SAME
		part["left_off"] = false
	return parts


## Says where each kept part stands along the stretched piece: `middle` at
## rest and `stands` now, both from socket a, and `half` the length of its
## group. Parts that overlap along the line are one group and move as one.
static func _stand(parts: Dictionary, length: float, along: float) -> void:
	var kept: Array = parts.values().filter(func(part: Dictionary) -> bool: return not part["sawn"])
	kept.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one["from"] < other["from"])
	var groups: Array[Dictionary] = []  # {from, to, parts}
	for part: Dictionary in kept:
		if not groups.is_empty() and part["from"] < float(groups[-1]["to"]) - SAME:
			groups[-1]["to"] = maxf(groups[-1]["to"], part["to"])
			(groups[-1]["parts"] as Array).append(part)
		else:
			groups.append({"from": part["from"], "to": part["to"], "parts": [part]})
	var now := length * along
	var placed: Array[Dictionary] = []  # groups that stand, in order: {stands, half, wish: [..]}
	for group in groups:
		var middle := (float(group["from"]) + float(group["to"])) * 0.5
		var half := (float(group["to"]) - float(group["from"])) * 0.5
		var wish := middle * along
		# A group that stood inside the piece stays inside it.
		if group["from"] >= -SAME and group["to"] <= length + SAME:
			wish = now * 0.5 if now < half * 2.0 else clampf(wish, half, now - half)
		group["middle"] = middle
		if not placed.is_empty() and wish - half < float(placed[-1]["stands"]) + float(placed[-1]["half"]) - SAME:
			# No room for both: this one is left off, and the one before it
			# stands between where the two would.
			var before := placed[-1]
			(before["wishes"] as Array).append(wish)
			var sum := 0.0
			for each: float in before["wishes"]:
				sum += each
			before["stands"] = sum / (before["wishes"] as Array).size()
			for part: Dictionary in group["parts"]:
				part["left_off"] = true
			continue
		group["stands"] = wish
		group["half"] = half
		group["wishes"] = [wish]
		placed.append(group)
	for group in placed:
		for part: Dictionary in group["parts"]:
			part["middle"] = group["middle"]
			part["stands"] = group["stands"]
			part["half"] = group["half"]


## Where a kept part goes: moved along the line to where it stands now and
## aside and up with the piece there, its shape kept but for the slope its
## top takes, and for lying along the cut there when the far end is cut off
## askew (`side` and `skew`, maatwerk.slarp warp). `per` is 1 / the piece's length along
## the line now.
static func _kept(part: Dictionary, p_a: Vector3, u: Vector3, d: Vector3, per: float, side: Vector3, skew: Vector3) -> Transform3D:
	if part["left_off"]:
		return Transform3D.IDENTITY
	var middle: float = part["middle"]
	var stands: float = part["stands"]
	var across := d - u * d.dot(u)
	var slope := across.y * per
	var basis := Basis(Vector3.RIGHT + Vector3.UP * (slope * u.x), Vector3.UP + Vector3.UP * (slope * u.y), Vector3.BACK + Vector3.UP * (slope * u.z))
	var origin := u * (stands - middle) + Vector3(across.x, 0.0, across.z) * (stands * per) \
			+ Vector3.UP * (slope * (stands - middle - p_a.dot(u)))
	# Askew: a point slides this far for each metre it lies aside. As far as
	# the piece does at the side of the part nearest an end, so that a post at
	# an end stands flush with that end.
	var half: float = part["half"]
	var edge := stands - half if stands * per < 0.5 else stands + half
	var slides: Vector3 = skew * clampf(edge * per, 0.0, 1.0)
	basis = Basis(basis.x - slides * side.x, basis.y - slides * side.y, basis.z - slides * side.z)
	return Transform3D(basis, origin + slides * p_a.dot(side))


## A triangle whose corners lie `run` metres along its part, sawn off where
## the cut passes each corner at `limits` metres (all the same for a square
## cut): the corners of what is left, in order, each [i, j, share] for a
## point `share` of the way from corner i to corner j. Empty when all of it
## lies past the cut.
static func _sawn(run: Array, limits: Array) -> Array:
	var left := []
	for i in 3:
		var j := (i + 1) % 3
		var here: bool = run[i] <= limits[i]
		var next: bool = run[j] <= limits[j]
		if here:
			left.append([i, i, 0.0])
		if here != next:
			var over: float = float(limits[i]) - float(run[i])
			left.append([i, j, over / (over - (float(limits[j]) - float(run[j])))])
	return left


static func _add(from: PackedInt32Array, to: PackedInt32Array, mix: PackedFloat32Array, stands: PackedVector3Array,
		turned: PackedInt32Array, a: int, b: int, share: float, place: Vector3, turn: int) -> void:
	from.append(a)
	to.append(b)
	mix.append(share)
	stands.append(place)
	turned.append(turn)


## `values` (one per source corner: colours, UVs) for the made corners, mixed
## where a corner lies between two.
static func _mixed(values: Variant, from: PackedInt32Array, to: PackedInt32Array, mix: PackedFloat32Array) -> Variant:
	var out: Variant = values.duplicate()
	out.resize(from.size())
	for at in from.size():
		out[at] = values[from[at]].lerp(values[to[at]], mix[at])
	return out


## `values` (some numbers per source corner, the same over a face) for the
## made corners.
static func _carried(values: Variant, from: PackedInt32Array, corners: int) -> Variant:
	@warning_ignore("integer_division")
	var per: int = values.size() / corners
	var out: Variant = values.duplicate()
	out.resize(from.size() * per)
	for at in from.size():
		for part in per:
			out[at * per + part] = values[from[at] * per + part]
	return out
