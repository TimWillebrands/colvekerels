extends Node3D
## The open file as a world: you look around in it and change it with your hands
## (docs/werkplaats.md). The document decides; this shows it, and turns what a hand does
## into one request `change`.
##
##   var world := World.new(ctx, workshop, together)     `together`: wereld_samen.gd, or null
##   add_child(world)                      after the panels: then the mouse and Esc come here first
##   world.open("veldtochten/wiron/stroe")
##   world.follow()                        on "workshop.changed"
##   world.choose([12])                    from the tree; world.chosen_changed goes back to it
##   world.set_middle(rect)                the part of the window that the panels leave
##   world.set_grid(0.5, 15.0)             steps for moving and turning; 0 is none
##   world.brush()                         a stroke for a note: world.painted
##   world.set_out("model", {"model": "den"}, 3.0)       a stroke that sets copies out
##   world.place("model", {"model": "den"})              something new on the pointer
##   world.pictures.picture("model", {"model": "den"})   a small picture (wereld_plaatje.gd)
##
## The left button chooses and pulls, and draws a box from where there is no handle; Shift
## adds and takes away. W moves, E turns, R scales, F frames, G drops on the ground, Delete
## takes the chosen point out of a line, Esc lets go. While pulling: Ctrl or Cmd turns the
## steps off, or on when they are off, and Shift goes up and down. The right button flies,
## and without moving it asks for a menu (wereld_oog.gd).
##
## What hangs on the pointer (wereld_nieuw.gd): a click puts it down, with Shift another
## follows, the wheel or R turns it. A line goes on point by point until a double click or
## Enter. Esc or the right button stops.

const Context = preload("res://core/context.gd")
const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Plaats = preload("res://modules/werkplaats/bouwer_plaats.gd")
const Volger = preload("res://modules/werkplaats/wereld_volger.gd")
const Maten = preload("res://modules/werkplaats/wereld_maten.gd")
const Kiezer = preload("res://modules/werkplaats/wereld_kiezer.gd")
const Tekening = preload("res://modules/werkplaats/wereld_tekening.gd")
const Streek = preload("res://modules/werkplaats/wereld_streek.gd")
const Schrift = preload("res://modules/werkplaats/wereld_schrift.gd")
const Blikken = preload("res://modules/werkplaats/wereld_samen.gd")
const Oog = preload("res://modules/werkplaats/wereld_oog.gd")
const Licht = preload("res://modules/werkplaats/wereld_licht.gd")
const Nieuw = preload("res://modules/werkplaats/wereld_nieuw.gd")
const Plaatje = preload("res://modules/werkplaats/wereld_plaatje.gd")
const Colours = preload("res://core/ui/colours.gd")

signal opened(path: String)
## The file is gone, or cannot stand in the world.
signal closed(why: String)
signal chosen_changed(ids: Array)
## Somebody double clicked a prefab: they want its file.
signal open_wanted(path: String)
## A change was not taken, and why.
signal refused(why: String)
## A stroke for a note: [[x, y, z, r], ...].
signal painted(strokes: Array)
signal mode_changed(mode: int)
signal tool_changed(tool: int)
## The right button, without moving: what is chosen there, and where in the window.
signal menu_wanted(ids: Array, at: Vector2)

enum Mode { MOVE, TURN, SCALE }
enum Tool { HAND, BRUSH, SET_OUT, PLACE }

const Grip := Tekening.Grip
## Pixels beside a handle that still count, and that a hand may shake.
const SLACK := 10.0
const SHAKE := 3.0
const HOUR := "uur"
const MOST_FAR := 900.0
## With more things than this chosen each has one line around it.
const FEW := 8
## How many steps the grid reaches from what moves, and the least metres between two lines.
const GRID_REACH := 10
const GRID_LEAST := 0.5
## Two gestures of the trackpad with less than this between them are one, in ms.
const GESTURE := 250

## Metres, degrees and a share of the size: a pull goes to multiples of these.
@export var steps := Vector3(0.25, 15.0, 0.1)
## How wide the brush is, in metres from its middle.
@export_range(0.25, 40.0, 0.25) var radius := 3.0

var follower: Volger
var eye: Oog
var grips: RefCounted
var pictures: Plaatje
var tool := Tool.HAND
var mode := Mode.MOVE

var _ctx: Context
var _workshop: Object
var _together: Blikken
var _sizes: Maten
var _chooser: Kiezer
var _light: Licht
var _new: Nieuw
var _drawing: Tekening
var _chosen: Array[int] = []
var _rows: Array[Dictionary] = []     # the numbers that can be pulled, of the one that is chosen
var _lifts := PackedFloat64Array()    # how much higher each point of the line shows than it is
var _point := -1
var _pressed := false
var _press_at := Vector2.ZERO
var _pointer := Vector2.ZERO
var _pulling := false                 # a handle is in the hand
var _began := false                   # and it has moved
var _boxing := false                  # a box is drawn from where it was pressed
var _last := []                       # the pointer and the keys at the last pull
var _held := {}                       # id -> [its place, its lines, whether the ground follows it] at the start of a pull
var _ctrl := false
var _shift := false
var _moves_in_steps := true
var _turns_in_steps := true
var _handles := PackedFloat64Array()
var _outlines := {}                   # id -> lines, until something changes
var _met: Array[int] = []             # what lay under the last click, and which was chosen
var _met_at := Vector2.INF
var _sketch: Streek                   # what was painted for a note that is not there yet
var _notes := 0                       # what the open notes said last
var _strokes: Array = []              # of the open notes: [shape, colour, number]
var _grid_at := []                    # what the grid that is drawn was made for
var _gesture := 0                     # when the last one of the trackpad was
var _late := 0                        # frames until the marks are counted again


func _init(ctx: Context, workshop: Object, together: Blikken = null) -> void:
	name = "Wereld"
	# What the hand moves is there at once, and so is the eye.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_ctx = ctx
	_workshop = workshop
	_together = together
	follower = Volger.new(workshop, ctx.physics)
	_sizes = Maten.new(follower)
	_chooser = Kiezer.new(follower, _sizes)
	grips = Kern.make(&"SlarpWorkshopGrips")
	eye = Oog.new()
	_light = Licht.new()
	_drawing = Tekening.new()
	_drawing.eye = eye
	_new = Nieuw.new(self)
	pictures = Plaatje.new(follower)
	add_child(eye)
	add_child(_light)
	add_child(_drawing)
	add_child(pictures)
	follower.changed.connect(_on_changed)
	follower.ground_changed.connect(_on_ground)
	follower.closed.connect(func(why: String) -> void: closed.emit(why))


func _ready() -> void:
	eye.make_current()


# --- the file --------------------------------------------------------------

func open(path: String) -> bool:
	cancel()
	_chosen.clear()
	chosen_changed.emit([])
	if not follower.open(path, self):
		return false
	_look_at_all()
	_read_notes()
	opened.emit(path)
	return true


func close() -> void:
	cancel()
	choose([])
	follower.close()
	_strokes.clear()
	_notes = 0


func follow() -> void:
	follower.follow()
	_read_notes()


func _on_changed(_ids: Array, _who: String) -> void:
	_outlines.clear()
	var here: Array = _chosen.filter(func(id: int) -> bool: return follower.builder.node_of(id) != null)
	if here.size() != _chosen.size():
		_chosen.assign(here)
		cancel()
		chosen_changed.emit(here)
	_count_marks()
	_late = 4
	_light.show_light(not _has_hour(follower.builder.thing_of(follower.root_id)))
	_light.show_floor(not follower.fields().any(func(field: Node) -> bool: return bool(field.get(&"solid"))))
	if not _pulling:
		_tell_grips()


func _count_marks() -> void:
	_chooser.look_again()


func _on_ground() -> void:
	_outlines.clear()
	for stroke in _strokes:
		stroke[0].lay_again()
	_chooser.settle()
	if not _pulling:
		_tell_grips()


## A use holds the parts it makes too, so an hour in a prefab counts.
func _has_hour(thing: Dictionary) -> bool:
	if _group(thing.get("kind", "")) == HOUR:
		return true
	for part: Dictionary in thing.get("parts", []):
		if _has_hour(part):
			return true
	return false


func _group(kind: String) -> String:
	return str(follower.builder.kinds.of(kind)["keys"].get("group", "")) if follower.builder.kinds.has(kind) else ""


## From the south and above, so that what stands in the file fits.
func _look_at_all() -> void:
	var box := AABB()
	var none := true
	for id in follower.ids():
		var node := follower.builder.node_of(id) as Node3D
		if node == null or id == follower.root_id or Maten.FOLDERS.has(follower.builder.thing_of(id)["kind"]) or _group(follower.builder.thing_of(id)["kind"]) in [HOUR, "grond"] \
				or follower.builder.thing_of(id)["kind"] == "lichaam":
			continue
		var its := node.global_transform * Maten.bounds(node)
		box = its if none else box.merge(its)
		none = false
	if none:
		box = AABB(Vector3(-10.0, 0.0, -10.0), Vector3(20.0, 2.0, 20.0))
	# Not all of a level: from further away its mist hides everything.
	var far := clampf(box.size.length() * 0.75, 7.0, 34.0)
	var middle := box.get_center()
	middle.y = box.position.y + minf(box.size.y * 0.4, 5.0)
	eye.look(middle + Vector3(0.35, 0.6, 0.85).normalized() * far, middle)


# --- choosing --------------------------------------------------------------

func chosen() -> Array[int]:
	return _chosen


func choose(ids: Array) -> void:
	var here: Array[int] = []
	for id: Variant in ids:
		if follower.builder != null and follower.builder.node_of(int(id)) is Node3D and not here.has(int(id)):
			here.append(int(id))
	if here == _chosen:
		return
	cancel()
	_chosen = here
	_point = -1
	_tell_grips()
	chosen_changed.emit(_chosen.duplicate())


## What lies under this place of the window, nearest first.
func under(at: Vector2) -> Array[int]:
	return _chooser.under(eye, at, _chosen)


func frame() -> void:
	if _chosen.is_empty():
		_look_at_all()
		return
	var box := AABB()
	for id in _chosen:
		for line in _outline(id):
			for at in line:
				box = AABB(at, Vector3.ZERO) if box == AABB() else box.expand(at)
	if box == AABB():
		_look_at_all()
		return
	eye.frame(box.get_center(), box.size.length() * 0.5)


func set_mode(to: int) -> void:
	if mode == to:
		return
	cancel()
	mode = to as Mode
	grips.set_mode(mode)
	mode_changed.emit(mode)


## Where the free middle of the window is, in its pixels: the panels lie around it. What is
## framed or looked at comes in the middle of that.
func set_middle(to: Rect2) -> void:
	eye.free = to


## Moving goes in steps of `metres` and turning in steps of `degrees`; 0 is no steps. Ctrl
## or Cmd then turns on the steps that there were before.
func set_grid(metres: float, degrees: float) -> void:
	_moves_in_steps = metres > 0.0
	_turns_in_steps = degrees > 0.0
	steps = Vector3(metres if _moves_in_steps else steps.x, degrees if _turns_in_steps else steps.y, steps.z)
	grips.set_steps(steps.x, steps.y, steps.z)


## Whether what the hand does now goes without steps.
func _is_free(turning := false) -> bool:
	return (_turns_in_steps if turning else _moves_in_steps) == _ctrl


## A place on the ground for something new: on a step, seen from above.
func snapped_on_ground(at: Vector3) -> Vector3:
	if _is_free():
		return Vector3(snappedf(at.x, 0.01), at.y, snappedf(at.z, 0.01))
	var rest: PackedFloat64Array = grips.rest_at(at.x, at.z)
	return Vector3(rest[0], at.y, rest[1])


## True while Esc has something to let go here.
func is_busy() -> bool:
	return _pulling or _boxing or tool != Tool.HAND


## Lets go of what is in the hand, without a change.
func cancel() -> void:
	if _pulling:
		_pulling = false
		grips.let_go()
		_put_back()
		_tell_grips()
	_pressed = false
	_boxing = false
	if _new.is_painting:
		_new.lift()


func _click(at: Vector2, more: bool) -> void:
	var met := under(at)
	if met.is_empty():
		if not more:
			choose([])
		_met = met
		return
	var one: int = met[0]
	if met == _met and at.distance_to(_met_at) < SLACK and not _chosen.is_empty() and not more:
		one = met[(met.find(_chosen[-1]) + 1) % met.size()]
	_met = met
	_met_at = at
	if not more:
		choose([one])
	elif _chosen.has(one):
		choose(_chosen.filter(func(id: int) -> bool: return id != one))
	else:
		choose(_chosen + [one])


## What stands in the box that was drawn. `more`: it comes to what is chosen, or goes from
## it when all of it was chosen.
func _choose_box(more: bool) -> void:
	var here := _chooser.within(eye, _box())
	if not more:
		choose(here)
	elif here.all(func(id: int) -> bool: return _chosen.has(id)):
		choose(_chosen.filter(func(id: int) -> bool: return not here.has(id)))
	else:
		choose(_chosen + here)


func _box() -> Rect2:
	return Rect2(_press_at, _pointer - _press_at).abs()


func _slack() -> float:
	return SLACK * 2.0 * tan(deg_to_rad(eye.fov) * 0.5) / maxf(get_viewport().get_visible_rect().size.y, 1.0)


# --- the handles -----------------------------------------------------------

## The things that are pulled along: not those in another one that is chosen.
func _movable() -> Array[int]:
	var found: Array[int] = []
	for id in _chosen:
		var around := follower.above(id)
		while around != 0 and not _chosen.has(around):
			around = follower.above(around)
		if around == 0 and id != follower.root_id:
			found.append(id)
	return found


func _tell_grips() -> void:
	if grips == null or follower.builder == null:
		return
	var rows := PackedFloat64Array()
	var ids := _movable()
	for id in ids:
		var node := follower.builder.node_of(id) as Node3D
		_say(rows, _around(node))
		_say(rows, node.transform)
		_say_place(rows, _sizes.heart(id))
	grips.set_steps(steps.x, steps.y, steps.z)
	grips.choose(rows)
	_rows.clear()
	if ids.size() == 1:
		var node := follower.builder.node_of(ids[0]) as Node3D
		if _sizes.has_line(ids[0]):
			var place := PackedFloat64Array()
			var points := PackedFloat64Array()
			_say(place, node.global_transform)
			_lifts.clear()
			for point: Array in _sizes.line_of(ids[0]):
				# A road or a ditch lies on the ground, whatever its points say.
				var at := Plaats.vector(point)
				var there := node.global_transform * at
				var ground: Variant = follower.ground_at(there) if node is Pad or node is Sloot else null
				_lifts.append(maxf(float(ground) - there.y, 0.0) if ground != null else 0.0)
				_say_place(points, at + Vector3(0.0, _lifts[-1], 0.0))
			grips.set_line(place, points)
		for size in _sizes.sizes(ids[0]):
			var foot: Vector3 = size["foot"]
			var way: Vector3 = size["way"]
			if grips.add_size(Kern.row({"x": foot.x, "y": foot.y, "z": foot.z, "dx": way.x, "dy": way.y, "dz": way.z, "per": size["per"],
					"value": size["value"], "low": size["low"], "high": size["high"], "step": size["step"]}, grips.size_names())):
				_rows.append(size)


static func _around(node: Node3D) -> Transform3D:
	var parent := node.get_parent()
	return (parent as Node3D).global_transform if parent is Node3D else Transform3D.IDENTITY


static func _say(rows: PackedFloat64Array, space: Transform3D) -> void:
	for part: Vector3 in [space.basis.x, space.basis.y, space.basis.z, space.origin]:
		_say_place(rows, part)


static func _say_place(rows: PackedFloat64Array, at: Vector3) -> void:
	rows.append(at.x)
	rows.append(at.y)
	rows.append(at.z)


static func _space(rows: PackedFloat64Array, index: int) -> Transform3D:
	return Transform3D(Basis(Kern.vector(rows, index), Kern.vector(rows, index + 3), Kern.vector(rows, index + 6)), Kern.vector(rows, index + 9))


func _pull(at: Vector2, free: bool, up: bool) -> void:
	if not _began:
		if at.distance_to(_press_at) < SHAKE:
			return
		_began = true
		_held.clear()
		for id in _movable():
			var node := follower.builder.node_of(id) as Node3D
			_held[id] = [node.global_transform, _outline(id), follower.is_ground(node)]
	if grips.pull(eye.global_position, eye.towards(at), free, up):
		_show_pull()


## Only this view shows it: the document hears of it when the hand lets go. What the
## ground follows from stays where it is until then, and its outline goes along.
func _show_pull() -> void:
	var kind: int = grips.held_kind()
	var ids := _movable()
	match kind:
		Grip.POINT, Grip.BETWEEN:
			_outlines[ids[0]] = _sizes.outline(ids[0], null, _line_keys(ids[0]))
		Grip.NUMBER:
			var size := _rows[grips.held_index()]
			var now: Variant = _number_value(ids[0], size)
			if not _held[ids[0]][2] and not _sizes.has_line(ids[0]):
				_show_number(ids[0], size["key"], now)
			_outlines[ids[0]] = _sizes.outline(ids[0], null, {size["key"]: now})
		_:
			var spaces: PackedFloat64Array = grips.things_now()
			for index in ids.size():
				var node := follower.builder.node_of(ids[index]) as Node3D
				var space := _space(spaces, index * 12)
				if _held[ids[index]][2]:
					_outlines[ids[index]] = _sizes.outline(ids[index], _around(node) * space, {}, _chosen.size() > FEW)
				else:
					node.transform = space
					var by: Transform3D = node.global_transform * (_held[ids[index]][0] as Transform3D).affine_inverse()
					_outlines[ids[index]] = (_held[ids[index]][1] as Array).map(func(line: PackedVector3Array) -> PackedVector3Array: return by * line)


func _show_number(id: int, key: String, value: Variant) -> void:
	var kind := str(follower.builder.thing_of(id)["kind"])
	if not follower.builder.kinds.has(kind):
		return
	var param: Dictionary = follower.builder.kinds.of(kind)["params"].get(key, {})
	if not param.has("prop") or kind == "vorm":
		return
	follower.builder.node_of(id).set(param["prop"], follower.builder.kinds.default_of(kind, param["prop"]) if value == null
			else follower.builder.kinds.value_of(kind, param, value))


## Everything that is chosen as the document has it.
func _put_back() -> void:
	for id in _movable():
		var node := follower.builder.node_of(id) as Node3D
		if node == null:
			continue
		var keys: Dictionary = follower.builder.thing_of(id)["keys"]
		if not follower.is_ground(node):
			node.transform = Plaats.transform_of(keys)
			for size in _rows:
				_show_number(id, size["key"], keys.get(size["key"]))
	_outlines.clear()


## The line with the point that is in the hand, as the document would have it.
func _line_keys(id: int) -> Dictionary:
	var numbers: PackedFloat64Array = grips.line_now()
	var rows: Array = []
	var lifts := _lifts.duplicate()
	if grips.held_kind() == Grip.BETWEEN:
		var after: int = grips.held_index() + 1
		lifts.insert(after, (lifts[after - 1] + lifts[after]) * 0.5)
	for index in numbers.size() / 3:
		rows.append(rounded(Kern.vector(numbers, index * 3) - Vector3(0.0, lifts[index], 0.0)))
	return _with_bends(id, rows, grips.held_index() + 1 if grips.held_kind() == Grip.BETWEEN else -1, -1)


## `way`, or `curve` with the bends that each point had. `came` and `went`: which point is
## new, or was taken out.
func _with_bends(id: int, rows: Array, came: int, went: int) -> Dictionary:
	var keys: Dictionary = follower.builder.thing_of(id)["keys"]
	if not keys.has("curve"):
		return {"way": rows}
	var before: Array = (keys["curve"] as Array).duplicate()
	if went >= 0:
		before.remove_at(went)
	if came >= 0:
		var way := (Plaats.vector(before[came]) - Plaats.vector(before[came - 1])) / 6.0
		before.insert(came, [0.0, 0.0, 0.0, -way.x, -way.y, -way.z, way.x, way.y, way.z])
	var made: Array = []
	for index in rows.size():
		made.append((rows[index] as Array) + (before[index] as Array).slice(3))
	return {"curve": made}


func _number_value(id: int, size: Dictionary) -> Variant:
	var now: Variant = Schrift.tidy(grips.number_now())
	if size["part"] < 0:
		return now
	var kind := str(follower.builder.thing_of(id)["kind"])
	var params: Dictionary = follower.builder.kinds.of(kind)["params"]
	var all: Array = (follower.builder.thing_of(id)["keys"].get(size["key"], params[size["key"]]["keys"].get("default")) as Array).duplicate()
	all[size["part"]] = now
	return all


static func rounded(at: Vector3) -> Array:
	return Schrift.numbers([snappedf(at.x, 0.001), snappedf(at.y, 0.001), snappedf(at.z, 0.001)])


func _let_go() -> void:
	_pulling = false
	if not _began or not grips.is_other():
		if grips.held_kind() == Grip.POINT:
			_point = grips.held_index()
		grips.let_go()
		_put_back()
		_tell_grips()
		return
	var kind: int = grips.held_kind()
	var ids := _movable()
	var ops: Array = []
	var why := ""
	match kind:
		Grip.POINT, Grip.BETWEEN:
			why = "Move a point" if kind == Grip.POINT else "Add a point"
			_point = grips.held_index() + (1 if kind == Grip.BETWEEN else 0)
			var keys := _line_keys(ids[0])
			for key: String in keys:
				ops.append({"op": "set", "at": ids[0], "key": key, "value": keys[key]})
		Grip.NUMBER:
			var size := _rows[grips.held_index()]
			why = "Change %s" % str(size["key"]).replace("_", " ")
			ops.append({"op": "set", "at": ids[0], "key": size["key"], "value": _number_value(ids[0], size)})
		_:
			var spaces: PackedFloat64Array = grips.things_now()
			why = ["Move", "Move", "Rotate", "Scale", "Scale"][kind]
			for index in ids.size():
				ops.append_array(_ops_to(ids[index], _space(spaces, index * 12), kind in [Grip.TURN, Grip.SCALE, Grip.EVEN]))
	grips.let_go()
	_change(ops, why)


## What the document has to hear so that a thing stands there. `whole`: its turn and
## size as well, else only its place.
func _ops_to(id: int, space: Transform3D, whole: bool) -> Array:
	var before: Dictionary = follower.builder.thing_of(id)["keys"]
	var now := Plaats.keys_of(space) if whole else {}
	now.erase("at")
	if not space.origin.is_equal_approx(Plaats.transform_of(before).origin):
		now["at"] = rounded(space.origin)
		if now["at"] == [0, 0, 0]:
			now.erase("at")
	elif before.has("at"):
		now["at"] = before["at"]
	var ops: Array = []
	for key in Plaats.KEYS:
		if before.has(key) and not now.has(key) and (whole or key == "at"):
			ops.append({"op": "set", "at": id, "key": key, "value": null})
	for key: String in now:
		if before.get(key) != now[key]:
			var value: Variant = now[key]
			ops.append({"op": "set", "at": id, "key": key, "value": Schrift.numbers(value) if value is Array else Schrift.tidy(value)})
	return ops


func change(ops: Array, why: String, done := Callable()) -> void:
	_change(ops, why, done)


## One change. What was pulled stays as it is in this view until the answer is there.
func _change(ops: Array, why: String, done := Callable()) -> void:
	if ops.is_empty():
		_put_back()
		_tell_grips()
		return
	_workshop.ask(JSON.stringify({"do": "change", "why": why, "ops": ops}), func(text: String) -> void:
		if not is_instance_valid(self):
			return
		var answer: Dictionary = JSON.parse_string(text)
		follow()
		if not _pulling:
			_put_back()
			_tell_grips()
		if not answer.get("ok", false):
			refused.emit(str(answer.get("why", "")))
		elif done.is_valid():
			done.call(answer))


## Everything that is chosen comes down, or up, to what it can stand on, each by itself.
## The lowest goes first, and what stood on it goes along. What the ground follows from has
## nothing under it, so it stays.
func drop() -> void:
	cancel()
	var ids := _movable()
	var feet := {}
	for id in ids:
		var node := follower.builder.node_of(id) as Node3D
		feet[id] = node.global_position
		if Maten.AROUND_THE_MIDDLE.has(follower.builder.thing_of(id)["kind"]):
			feet[id].y = (node.global_transform * Maten.bounds(node)).position.y
	var order := ids.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool: return feet[a].y < feet[b].y)
	var fell := {}
	for id in order:
		var node := follower.builder.node_of(id) as Node3D
		var rest := {} if Maten._lies(node) or node is Veld or node is Water else _rest(feet[id], node)
		fell[id] = float(rest["height"]) - feet[id].y + float(fell.get(rest["on"], 0.0)) if not rest.is_empty() else 0.0
	var spaces: PackedFloat64Array = grips.raised_by(PackedFloat64Array(ids.map(func(id: int) -> float: return fell[id])))
	var ops: Array = []
	for index in ids.size():
		if absf(fell[ids[index]]) > 0.0005:
			ops.append_array(_ops_to(ids[index], _space(spaces, index * 12), false))
	if not ops.is_empty():
		_change(ops, "Drop on the ground")


## How high the first thing under this place lies that is not `but` or in it, or null.
func rest_under(at: Vector3, but: Node = null) -> Variant:
	return _rest(at, but).get("height")


## The same with the thing it belongs to: {height, on}, or {}.
func _rest(at: Vector3, but: Node = null) -> Dictionary:
	var ground: Variant = follower.ground_at(at)
	var top := maxf(at.y, float(ground) if ground != null else at.y) + 0.3
	var hit := _solid(Vector3(at.x, top, at.z), Vector3(at.x, top - MOST_FAR, at.z), but)
	if hit.is_empty():
		return {"height": ground, "on": 0} if ground != null else {}
	var body := hit["collider"] as Node
	# The floor of a file without ground is a hair lower than 0.
	return {"height": 0.0 if _light.is_ancestor_of(body) else hit["position"].y, "on": follower.id_of(body) if follower.root.is_ancestor_of(body) else 0}


## The first solid thing on the way that one can also see.
func _solid(from: Vector3, to: Vector3, but: Node = null) -> Dictionary:
	var way := (to - from).normalized()
	for _try in 24:
		var hit := _ctx.physics.ray(from, to)
		if hit.is_empty():
			return {}
		var body := hit["collider"] as Node
		var id := follower.id_of(body) if follower.root != null and follower.root.is_ancestor_of(body) else 0
		var is_wall: bool = id != 0 and follower.builder.thing_of(id)["kind"] == "lichaam" and _chooser.marks.has(id)
		if not is_wall and (but == null or not (body == but or but.is_ancestor_of(body))):
			return hit
		from = (hit["position"] as Vector3) + way * 0.02
	return {}


func chosen_point() -> int:
	return _point


## Takes a point out of the line that is chosen. Two always stay.
func remove_point(index: int) -> void:
	var ids := _movable()
	if ids.size() != 1 or not _sizes.has_line(ids[0]):
		return
	var rows: Array = _sizes.line_of(ids[0]).map(func(row: Array) -> Array: return Schrift.numbers(row.slice(0, 3)))
	if index < 0 or index >= rows.size() or rows.size() < 3:
		refused.emit("A line needs two points")
		return
	rows.remove_at(index)
	var keys := _with_bends(ids[0], rows, -1, index)
	_point = -1
	for key: String in keys:
		_change([{"op": "set", "at": ids[0], "key": key, "value": keys[key]}], "Remove a point")


# --- the brush and what is new ---------------------------------------------

## A stroke over the ground for a note. It goes on until `hand()` or Esc.
func brush() -> void:
	_take(Tool.BRUSH)


## A stroke that sets out copies of this: `apart` metres from each other, turned up to
## `turn` degrees between the furthest two, and `spread` larger or smaller.
func set_out(kind: String, keys: Dictionary, apart := 3.0, turn := 360.0, spread := 0.15) -> void:
	_take(Tool.SET_OUT)
	_new.begin_setting_out(kind, keys, apart, turn, spread)


## Something new hangs on the pointer: a click puts it down. What is in no place, or
## follows the line that is chosen, is there at once.
func place(kind: String, keys := {}) -> void:
	_take(Tool.HAND)
	if _new.begin(kind, keys):
		_take(Tool.PLACE)


func hand() -> void:
	_take(Tool.HAND)


## Shows this stroke, [[x, y, z, r], ...], until another one comes; [] for none.
func sketch(stroke: Array) -> void:
	_sketch = null
	if not stroke.is_empty():
		_sketch = Streek.new(follower.ground_at, stroke.map(func(row: Array) -> Vector4: return Vector4(row[0], row[1], row[2], row[3])))


func _take(what: Tool) -> void:
	cancel()
	if what != Tool.PLACE:
		_new.stop()
	if tool != what:
		tool = what
		tool_changed.emit(tool)


## Paints on from here. `_process` calls it with the pointer.
func paint(at: Vector3) -> void:
	_new.paint(at, radius)


func end_stroke() -> void:
	if not _new.is_painting:
		return
	if tool == Tool.SET_OUT:
		_new.set_out()
		return
	var rows := _new.lift()
	if not rows.is_empty():
		painted.emit(rows)


## A click with something on the pointer. `twice`: the second of a double click.
func _put(twice: bool) -> void:
	if _new.is_line:
		if twice:
			_end_line()
		else:
			_new.add_point()
	elif not twice or _shift:
		_new.put()
		if not _shift:
			hand()


func _end_line() -> void:
	if _new.end_line() and not _shift:
		hand()


## Where the pointer meets the ground or what stands on it, or null.
func ground_under(at: Vector2) -> Variant:
	var from := eye.global_position
	var way := eye.towards(at)
	var hit := _solid(from, from + way * MOST_FAR)
	if not hit.is_empty():
		return hit["position"]
	return Plane(Vector3.UP, 0.0).intersects_ray(from, way)


# --- input -----------------------------------------------------------------

## Before the panels: what is in the hand goes on over them, and a hand that holds
## something lets go first.
func _input(event: InputEvent) -> void:
	_read_keys(event)
	if event is InputEventMouse and not eye.flying:
		_pointer = (event as InputEventMouse).position
	if not is_visible_in_tree() or follower.root == null:
		return
	var button := event as InputEventMouseButton
	if button != null and not button.pressed:
		if button.button_index == MOUSE_BUTTON_RIGHT and eye.held:
			_let_go_right(button.position)
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_LEFT and (_pulling or _boxing or _new.is_painting):
			_release(button.position)
			get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE and is_busy():
		if _pulling or _boxing or _new.is_painting:
			cancel()
		else:
			hand()
		get_viewport().set_input_as_handled()


func _read_keys(event: InputEvent) -> void:
	var with := event as InputEventWithModifiers
	if with == null:
		return
	_ctrl = with.ctrl_pressed or with.meta_pressed
	_shift = with.shift_pressed
	var key := event as InputEventKey
	if key != null and key.keycode in [KEY_CTRL, KEY_META]:
		_ctrl = key.pressed
	elif key != null and key.keycode == KEY_SHIFT:
		_shift = key.pressed


func _unhandled_input(event: InputEvent) -> void:
	if follower.root == null or not is_visible_in_tree():
		return
	if event is InputEventKey:
		_key(event as InputEventKey)
		return
	var button := event as InputEventMouseButton
	var wheel := 0
	if button != null and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		wheel = 1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1
	if wheel != 0 and not eye.held and (tool == Tool.PLACE and not _new.is_line or _shift and tool in [Tool.BRUSH, Tool.SET_OUT]):
		if button.pressed and tool == Tool.PLACE:
			_new.turn_by(wheel, _is_free(true))
		elif button.pressed:
			radius = clampf(radius * pow(1.15, wheel), 0.25, 40.0)
		get_viewport().set_input_as_handled()
		return
	if button != null and button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
		cancel()
	if button != null and button.pressed and (button.button_index == MOUSE_BUTTON_MIDDLE or button.button_index == MOUSE_BUTTON_LEFT and button.alt_pressed):
		_aim()
	if event is InputEventGesture:
		if Time.get_ticks_msec() - _gesture > GESTURE:
			_aim()
		_gesture = Time.get_ticks_msec()
	if eye.take(event, _far_under(_pointer) if wheel != 0 or event is InputEventGesture else Vector3.ZERO):
		get_viewport().set_input_as_handled()
		return
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return
	get_viewport().set_input_as_handled()
	if button.pressed:
		_press(button.position, button.double_click)
	else:
		_release(button.position)


func _key(key: InputEventKey) -> void:
	if not key.pressed or key.echo or eye.held or key.is_command_or_control_pressed() or key.alt_pressed:
		return
	if tool == Tool.PLACE:
		match key.keycode:
			KEY_R when not _new.is_line: _new.turn_by(-1.0 if key.shift_pressed else 1.0, false)
			KEY_ENTER, KEY_KP_ENTER when _new.is_line: _end_line()
			KEY_BACKSPACE, KEY_DELETE when _new.is_line: _new.remove_point()
			_: return
		get_viewport().set_input_as_handled()
		return
	match key.keycode:
		KEY_W: set_mode(Mode.MOVE)
		KEY_E: set_mode(Mode.TURN)
		KEY_R: set_mode(Mode.SCALE)
		KEY_F: frame()
		KEY_G: drop()
		KEY_DELETE, KEY_BACKSPACE:
			if _point < 0:
				return
			remove_point(_point)
		_: return
	get_viewport().set_input_as_handled()


## The right button came up. Was it for looking around, then that is over; else it stops
## what is on the pointer, or asks for a menu of what lies there.
func _let_go_right(at: Vector2) -> void:
	var looked := eye.flying
	eye.stop()
	if looked:
		return
	if tool != Tool.HAND:
		hand()
		return
	var met := under(at)
	if met.is_empty():
		choose([])
	elif not met.any(func(id: int) -> bool: return _chosen.has(id)):
		choose([met[0]])
	menu_wanted.emit(_chosen.duplicate(), at)


## What the eye turns around: what is chosen, when it is in sight, else what lies in the
## middle of the view.
func _aim() -> void:
	if not _chosen.is_empty():
		var at := _sizes.heart(_chosen[-1])
		# Only when it is near the middle: else the view would jump.
		if (at - eye.global_position).normalized().dot(-eye.global_basis.z) > 0.85:
			eye.aim(eye.global_position.distance_to(at))
			return
	var hit := _solid(eye.global_position, eye.global_position - eye.global_basis.z * 400.0)
	if not hit.is_empty():
		eye.aim(eye.global_position.distance_to(hit["position"]))


## What the eye goes to: what lies under the pointer. Over the edge of the world that is
## as far as what it looks at.
func _far_under(at: Vector2) -> Vector3:
	var from := eye.global_position
	var way := eye.towards(at)
	var hit := _solid(from, from + way * 400.0)
	return hit["position"] if not hit.is_empty() else from + way * clampf(from.distance_to(eye.around), 2.0, 100.0)


func _press(at: Vector2, twice: bool) -> void:
	_press_at = at
	match tool:
		Tool.BRUSH, Tool.SET_OUT:
			var here: Variant = ground_under(at)
			if here != null:
				paint(here)
		Tool.PLACE:
			_pointer = at
			_new.hover(ground_under(at))
			_put(twice)
		_:
			if twice and _chosen.size() == 1:
				var file := follower.file_of(follower.builder.thing_of(_chosen[0])["kind"])
				if file != "":
					open_wanted.emit(file)
					return
			_look()
			if grips.grab(eye.global_position, eye.towards(at), _slack()) >= 0:
				_pulling = true
				_began = false
				_last = []
				if grips.held_kind() == Grip.POINT:
					_point = grips.held_index()
			else:
				_pressed = true


func _release(at: Vector2) -> void:
	_pointer = at
	if _pulling:
		_pull(at, _is_free(grips.held_kind() == Grip.TURN), _shift)
		_let_go()
	elif _new.is_painting:
		end_stroke()
	elif _boxing:
		_choose_box(_shift or _ctrl)
	elif _pressed:
		_click(at, _shift or _ctrl)
	_pressed = false
	_boxing = false


# --- every frame -----------------------------------------------------------

func _process(_delta: float) -> void:
	if follower.root == null:
		_drawing.visible = false
		return
	_drawing.visible = true
	if _late > 0:        # some pieces make what you see of them a frame later
		_late -= 1
		if _late == 0:
			_count_marks()
			_outlines.clear()
	if _pulling:
		var now := [_pointer, _is_free(grips.held_kind() == Grip.TURN), _shift]
		if now != _last:
			_last = now
			_pull(_pointer, now[1], now[2])
	elif _pressed and _pointer.distance_to(_press_at) > SHAKE:
		_boxing = true
	var here: Variant = null
	if tool != Tool.HAND and not eye.flying:
		here = ground_under(_pointer)
		if _new.is_painting and here != null:
			paint(here)
	if tool == Tool.PLACE:
		_new.hover(here)
	_look()
	_draw_all(_pointer, here)
	if _together != null:
		_together.mine = [follower.path, eye.global_position, -eye.global_basis.z, _chosen.duplicate()]


func _look() -> void:
	# An arrow is as long on the screen from near as from far.
	grips.look_from(eye.global_position, 0.17)


func _outline(id: int) -> Array:
	if not _outlines.has(id):
		_outlines[id] = _sizes.outline(id, null, {}, _chosen.size() > FEW)
	return _outlines[id]


func _draw_all(at: Vector2, here: Variant) -> void:
	var on := _drawing
	on.outlines = []
	on.people = []
	if _together != null:
		for person: Dictionary in _together.others():
			if person["file"] != follower.path:
				continue
			on.people.append(person)
			for id: int in person["chosen"]:
				if follower.builder.node_of(id) is Node3D:
					on.outlines.append([_outline(id), (person["colour"] as Color).lightened(0.25), 1.5])
	for id in _chosen:
		on.outlines.append([_outline(id), Tekening.CHOSEN, 2.0])
	on.signs = _chooser.signs(eye, _chosen)
	on.dots = _new.points
	if tool == Tool.PLACE:
		on.outlines.append([_new.plan(), Tekening.CHOSEN, 2.0])
		_sign_new(on)
	on.box = _box() if _boxing else null
	on.grid = _grid()
	on.chosen = _chosen
	on.point = _point
	on.said = ""
	on.pointer = at
	if tool == Tool.HAND:
		_handles = _shown_handles()
		on.handles = _handles
		if not _pulling and not _boxing:
			on.pointed = grips.handle_at(eye.global_position, eye.towards(at), _slack()) if not eye.flying else -1
	else:
		on.handles = PackedFloat64Array()
		on.pointed = -1
	if _pulling and _began:
		on.said = _said()
	on.strokes = _strokes.duplicate()
	if _new.is_painting:
		on.strokes.append([_new.shape, Colours.KOI, ""])
	elif _sketch != null:
		on.strokes.append([_sketch, Colours.KOI, ""])
	on.brush = Vector4(here.x, here.y, here.z, radius) if here != null and tool in [Tool.BRUSH, Tool.SET_OUT] else null
	on.queue_redraw()


## What hangs on the pointer gets the sign that it will have.
func _sign_new(on: Tekening) -> void:
	var node := _new.bare()
	if _new.at == null or node == null or not _chooser.has_sign(_new.kind, node) or eye.is_position_behind(_new.at):
		return
	on.signs[0] = [eye.unproject_position(_new.at), _chooser.look_of(_new.kind, node), 1.0]


## The lines of the steps on the ground, around what moves over it, and only then.
func _grid() -> Array:
	var at: Variant = null
	if tool == Tool.PLACE:
		at = _new.at
	elif _pulling and _began and grips.held_kind() in [Grip.GROUND, Grip.AXIS]:
		var node := follower.builder.node_of(_movable()[0]) as Node3D
		at = _around(node) * _space(grips.things_now(), 0).origin
	elif _pulling and _began and grips.held_kind() in [Grip.POINT, Grip.BETWEEN]:
		at = _held_point()
	if at == null or _is_free():
		_grid_at = []
		return []
	# Wider than the steps when those are too fine to see.
	var step := steps.x * maxf(ceilf(GRID_LEAST / steps.x), 1.0)
	var middle := Vector2(snappedf(at.x, step), snappedf(at.z, step))
	if _grid_at.size() == 3 and _grid_at[0] == middle and _grid_at[1] == step:
		return _grid_at[2]
	var lines: Array = []
	var reach := GRID_REACH * step
	for across in 2:
		for number in range(-GRID_REACH, GRID_REACH + 1):
			var line := PackedVector3Array()
			var colours := PackedColorArray()
			for part in range(-GRID_REACH, GRID_REACH + 1, 2):
				var off := Vector2(number, part) * step if across == 0 else Vector2(part, number) * step
				var there := Vector3(middle.x + off.x, 0.0, middle.y + off.y)
				var ground: Variant = follower.ground_at(there)
				there.y = (float(ground) if ground != null else 0.0) + 0.03
				line.append(there)
				colours.append(Color(Colours.INK, 0.3 * clampf(1.0 - off.length() / reach, 0.0, 1.0)))
			lines.append([line, colours])
	_grid_at = [middle, step, lines]
	return lines


## The point of the line that is in the hand, in the world.
func _held_point() -> Vector3:
	var node := follower.builder.node_of(_movable()[0]) as Node3D
	return node.global_transform * Kern.vector(grips.line_now(), (grips.held_index() + (1 if grips.held_kind() == Grip.BETWEEN else 0)) * 3)


## The handles, with what is in the hand where it is now, and no more than that.
func _shown_handles() -> PackedFloat64Array:
	var all: PackedFloat64Array = grips.handles()
	if not _pulling:
		return all
	var kind: int = grips.held_kind()
	var index: int = grips.held_index()
	var shown := PackedFloat64Array()
	for at in range(0, all.size(), 9):
		if int(all[at]) != kind or int(all[at + 1]) != index:
			continue
		var row := all.slice(at, at + 9)
		var to := Kern.vector(row, 2)
		if kind in [Grip.GROUND, Grip.AXIS]:
			var node := follower.builder.node_of(_movable()[0]) as Node3D
			var space := _space(grips.things_now(), 0)
			to += _around(node) * space.origin - _around(node) * Plaats.transform_of(follower.builder.thing_of(_movable()[0])["keys"]).origin
		elif kind in [Grip.POINT, Grip.BETWEEN]:
			to = _held_point()
			row[0] = Grip.POINT
		elif kind == Grip.NUMBER:
			to += _rows[index]["way"] * (grips.number_now() - float(_rows[index]["value"])) / float(_rows[index]["per"])
		row[2] = to.x
		row[3] = to.y
		row[4] = to.z
		shown.append_array(row)
	_drawing.pointed = 0
	return shown


## What the pull comes to, in words beside the pointer.
func _said() -> String:
	var now: float = grips.number_now()
	match int(grips.held_kind()):
		Grip.TURN:
			return "%s°" % Schrift.tidy(snappedf(rad_to_deg(now), 0.1))
		Grip.SCALE, Grip.EVEN:
			return "× %s" % Schrift.tidy(snappedf(now, 0.01))
		Grip.NUMBER:
			var size := _rows[grips.held_index()]
			return "%s %s" % [str(size["key"]).replace("_", " ").capitalize(), Schrift.tidy(snappedf(now, 0.01))]
		Grip.GROUND, Grip.AXIS:
			var at := _space(grips.things_now(), 0).origin
			if _movable().size() > 1:      # of many it says how far they went
				at -= Plaats.transform_of(follower.builder.thing_of(_movable()[0])["keys"]).origin
			return "%s, %s, %s" % rounded(at)
		_:
			var rows: Array = _line_keys(_movable()[0]).values()[0]
			var at: Array = rows[grips.held_index() + (1 if grips.held_kind() == Grip.BETWEEN else 0)]
			return "%s, %s, %s" % at.slice(0, 3)


# --- the notes -------------------------------------------------------------

func _read_notes() -> void:
	if follower.path == "":
		return
	_workshop.ask(JSON.stringify({"do": "notes", "state": "open"}), func(text: String) -> void:
		var answer: Variant = JSON.parse_string(text)
		if not answer is Dictionary:
			return
		var said := hash([follower.path, answer.get("notes")])
		if said == _notes:
			return
		_notes = said
		_strokes.clear()
		for note: Dictionary in answer.get("notes", []):
			if note.get("strokes") is Array and str(note.get("at", "")).get_slice(":", 0) == follower.path:
				var points: Array = (note["strokes"] as Array).map(func(row: Array) -> Vector4: return Vector4(row[0], row[1], row[2], row[3]))
				_strokes.append([Streek.new(follower.ground_at, points), Colours.SOFT, str(int(note["note"]))]))
