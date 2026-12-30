extends RefCounted
## What hangs on the pointer until it is put down: one thing, a line that is laid point by
## point, or a stroke of the brush, for a note or to set copies out. wereld.gd passes on
## what the hand does; this shows it and makes the request.

const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")
const Volger = preload("res://modules/werkplaats/wereld_volger.gd")
const Maten = preload("res://modules/werkplaats/wereld_maten.gd")
const Streek = preload("res://modules/werkplaats/wereld_streek.gd")
const Schrift = preload("res://modules/werkplaats/wereld_schrift.gd")
const Colours = preload("res://core/ui/colours.gd")
const Schim = preload("res://sfeer/schim.gd")

const FOLDERS: PackedStringArray = ["place", "map", "knoop", "prefab"]
## What follows the line it is put in, and has no place of its own.
const ON_A_LINE: PackedStringArray = ["rij", "straat", "keienweg"]
## The ground follows from these, or they are as wide as it: their height is 0, and only
## their edge shows.
const LAID: PackedStringArray = ["heuvel", "golving", "dijk", "pad", "sloot", "veld", "water", "zee"]
## Lines that lie on the ground by themselves: their points are at the height 0.
const LIES: PackedStringArray = ["pad", "sloot"]
## A light on the ground lights nothing.
const LIGHT_HEIGHT := 2.0
const FINE := 1.0

var kind := ""
var keys := {}
## Degrees it is turned.
var turned := 0.0
## Where it would come now, or null.
var at: Variant = null
## It is a line, and these are its points so far.
var is_line := false
var points: Array[Vector3] = []
var is_painting := false
var shape: Streek                     # of the stroke that is painted now

var _world: Node3D
var _apart := 3.0
var _turn := 360.0
var _spread := 0.15
var _ghost: Node3D
var _dress := 0
var _foot := 0.0                      # metres from its foot to its origin
var _seed := 1


func _init(world: Node3D) -> void:
	_world = world


## Something new on the pointer. False when it is in no place: then it was made at once.
func begin(new_kind: String, new_keys: Dictionary) -> bool:
	stop()
	kind = new_kind
	keys = new_keys
	turned = 0.0
	var group := _group()
	if ON_A_LINE.has(kind) or group == "uur" or kind == "knoop":
		_put_at_once()
		return false
	is_line = _kinds().has(kind) and bool(_kinds().of(kind)["keys"].get("line", false)) and not keys.has("way")
	if not is_line:
		_make_ghost()
	return true


func begin_setting_out(new_kind: String, new_keys: Dictionary, apart: float, turn: float, spread: float) -> void:
	stop()
	kind = new_kind
	keys = new_keys
	_apart = apart
	_turn = turn
	_spread = spread


func stop() -> void:
	at = null
	points.clear()
	is_line = false
	is_painting = false
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null


# --- one thing -------------------------------------------------------------

## What the pointer is on, or null: the ghost goes there.
func hover(here: Variant) -> void:
	if _ghost != null:
		_ghost.visible = here != null
	at = null
	if here == null:
		return
	var there: Vector3 = _world.snapped_on_ground(here)
	if is_line or not _is_laid():
		var low: Variant = _world.rest_under(there + Vector3.UP * 0.5, _ghost)
		there.y = snappedf(float(low) if low != null else there.y, 0.001)
	if LIES.has(kind) or not is_line and _is_laid():
		there.y = 0.0
	at = there + Vector3.UP * (0.0 if is_line else _foot)
	if _ghost == null:
		return
	_ghost.transform = space()
	if _dress > 0:       # some pieces make themselves a frame later
		_dress -= 1
		var look := Schim.material()
		look.albedo_color = Color(Colours.GOLD, Schim.ALPHA)
		_let_through(_ghost, look)


func space() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(turned)), at)


func turn_by(steps: float, fine: bool) -> void:
	turned = wrapf(turned + steps * (FINE if fine else maxf(_world.steps.y, FINE)), -180.0, 180.0)
	if at != null and _ghost != null:
		_ghost.transform = space()


## Puts it down here.
func put() -> void:
	if at != null:
		_add([_op(space(), folder())], "Add %s" % _called())


func _put_at_once() -> void:
	var into := folder()
	if ON_A_LINE.has(kind) and into == 0:
		_world.refused.emit("Choose the line that it has to follow first")
		return
	_add([{"op": "add", "in": into, "text": Schrift.thing({"kind": kind, "keys": keys}, _params())}], "Add %s" % _called())


func _add(ops: Array, why: String) -> void:
	_world.change(ops, why, func(answer: Dictionary) -> void:
		if not (answer.get("ids", []) as Array).is_empty():
			_world.choose([int(answer["ids"][0])]))


# --- a line ----------------------------------------------------------------

func add_point() -> void:
	if at != null and (points.is_empty() or not points[-1].is_equal_approx(at)):
		points.append(at)


func remove_point() -> void:
	points.pop_back()


## The line is as it should be. False when it has no two points yet.
func end_line() -> bool:
	if points.size() < 2:
		return false
	var into := folder()
	var back := _space_of(into).affine_inverse()
	var way := points.map(func(point: Vector3) -> Array: return _world.rounded(back * point))
	_add([{"op": "add", "in": into, "text": Schrift.thing({"kind": kind, "keys": {"way": way}.merged(keys)}, _params())}], "Add %s" % _called())
	points.clear()
	return true


## The lines to show for what is on the pointer and has no shape to see: the line so far,
## to the pointer, or the edge of what is laid in the ground.
func plan() -> Array[PackedVector3Array]:
	var lines: Array[PackedVector3Array] = []
	if at == null:
		return lines
	var rows: Array = []
	if is_line:
		rows = points.map(func(point: Vector3) -> Array: return [point.x, point.y, point.z])
		if points.is_empty() or not points[-1].is_equal_approx(at):
			rows.append([at.x, at.y, at.z])
	elif keys.has("way"):
		rows = (keys["way"] as Array).map(func(row: Array) -> Array:
			var there := space() * Plaats.vector(row)
			return [there.x, there.y, there.z])
	if rows.size() > 1:
		var curve := Plaats.curve_of({"way": rows})
		var length := curve.get_baked_length()
		var line := PackedVector3Array()
		var many := clampi(ceili(length), 2, 240)
		for index in many + 1:
			line.append(_on_ground(curve.sample_baked(length * index / many, true)))
		lines.append(line)
	elif not is_line and (_is_laid() or _group() == "licht"):
		var wide: Variant = null
		for name: String in Maten.AROUND:
			if _params().has(name):
				wide = keys.get(name, _params()[name]["keys"].get("default"))
		if wide != null:
			var ring := PackedVector3Array()
			for step in 49:
				ring.append(at + Vector3(cos(TAU * step / 48.0), 0.0, sin(TAU * step / 48.0)) * float(wide))
				if _is_laid():
					ring[-1] = _on_ground(ring[-1])
			lines.append(ring)
		elif _params().has("size"):
			var size: Array = keys.get("size", _params()["size"]["keys"].get("default"))
			var edge := PackedVector3Array()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
				edge.append(space() * Vector3(corner.x * size[0] * 0.5, 0.0, corner.y * size[1] * 0.5))
			lines.append(edge)
	return lines


## What it does not show itself has a sign on the pointer: which node would that be?
func bare() -> Node:
	return _ghost.get_child(0) if _ghost != null and _ghost.get_child_count() > 0 else null


func _on_ground(there: Vector3) -> Vector3:
	var ground: Variant = _world.follower.ground_at(there)
	return Vector3(there.x, maxf(float(ground), there.y) if ground != null else there.y, there.z)


# --- the brush -------------------------------------------------------------

func paint(here: Vector3, radius: float) -> void:
	if not is_painting:
		is_painting = true
		_world.grips.lift()
		shape = Streek.new(_world.follower.ground_at)
	if _world.grips.paint(here, radius):
		shape.add(Vector4(here.x, here.y, here.z, radius))


## The points of the stroke, [x, y, z, radius], and the brush is up.
func lift() -> Array:
	var rows: Array = []
	var stroke: PackedFloat64Array = _world.grips.stroke()
	for index in range(0, stroke.size(), 4):
		rows.append(Schrift.numbers([snappedf(stroke[index], 0.01), snappedf(stroke[index + 1], 0.01), snappedf(stroke[index + 2], 0.01), stroke[index + 3]]))
	is_painting = false
	_world.grips.lift()
	return rows


## Sets copies out along the stroke.
func set_out() -> void:
	_seed += 1
	var rows: PackedFloat64Array = _world.grips.set_out(_apart, _turn, _spread, _seed)
	var ops: Array = []
	var into := folder()
	for index in range(0, rows.size(), 5):
		var there := Kern.vector(rows, index)
		var rest: Variant = _world.rest_under(there)
		if rest != null:
			there.y = rest
			var size := snappedf(rows[index + 4], 0.01)
			ops.append(_op(Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(roundf(rows[index + 3])), 0.0)).scaled(Vector3.ONE * size), there), into))
	is_painting = false
	_world.grips.lift()
	if not ops.is_empty():
		_world.change(ops, "Set out %d" % ops.size())


# --- where it goes and what it is ------------------------------------------

## The thing in which this comes: the folder that is chosen or that is around what is
## chosen. What follows a line goes in that line, and a shape in its body; 0 without one.
func folder() -> int:
	var follower: Volger = _world.follower
	var chosen: Array[int] = _world.chosen()
	var id: int = chosen[-1] if not chosen.is_empty() else follower.root_id
	var of_line := ON_A_LINE.has(kind)
	while id != follower.root_id:
		var around := str(follower.builder.thing_of(id)["kind"])
		if of_line and follower.builder.node_of(id) is Path3D or kind == "vorm" and around == "lichaam":
			return id
		if not of_line and FOLDERS.has(around):
			return id
		id = follower.above(id)
	return 0 if of_line else id


func _op(there: Transform3D, into: int) -> Dictionary:
	var local := _space_of(into).affine_inverse() * there
	var place_keys := Plaats.keys_of(local)
	var all := {}
	if place_keys.has("at"):
		all["at"] = _world.rounded(local.origin)
	place_keys.erase("at")
	all.merge(place_keys)
	all.merge(keys)
	return {"op": "add", "in": into, "text": Schrift.thing({"kind": kind, "keys": all}, _params())}


func _space_of(into: int) -> Transform3D:
	var node: Object = _world.follower.builder.node_of(into)
	return (node as Node3D).global_transform if node is Node3D else Transform3D.IDENTITY


func _kinds() -> RefCounted:
	return _world.follower.builder.kinds


func _params() -> Dictionary:
	return _kinds().of(kind)["params"] if _kinds().has(kind) else {}


func _group() -> String:
	return str(_kinds().of(kind)["keys"].get("group", "")) if _kinds().has(kind) else ""


func _called() -> String:
	return str(keys.get("model", kind)).replace("_", " ")


func _is_laid() -> bool:
	return LAID.has(kind)


func _make_ghost() -> void:
	_ghost = Node3D.new()
	_ghost.visible = false
	_world.add_child(_ghost)
	_foot = LIGHT_HEIGHT if kind == "vuurlicht" else 0.0
	if Maten.AROUND_THE_MIDDLE.has(kind) and _params().has("size"):
		_foot = float((keys.get("size", _params()["size"]["keys"].get("default", [0.0, 0.0, 0.0])) as Array)[1]) * 0.5
	if _is_laid():
		return
	var made := Bouwer.new(_world.follower.kinds()).build(_world.follower.loose(kind, keys)) as Node3D
	if made != null:
		_let_through(made, null)
		_ghost.add_child(made)
		_dress = 6


## Nothing meets it, and with a `look` one sees through it. The pieces of the game keep what
## they make of themselves where only `get_children(true)` finds it.
static func _let_through(node: Node, look: Material) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
	if look != null:
		Schim.dress(node, look)
	for child in node.get_children(true):
		_let_through(child, look)
