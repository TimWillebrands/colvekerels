extends "res://core/module.gd"
## The world of the workshop on Stroe: that it follows every change of anybody, that a ray
## chooses the right thing, that a drag is one request, and that after 200 random changes it
## is what it would be if it were built anew. Run by tests/werkbank_wereld.slarp.

const World = preload("res://modules/werkplaats/wereld.gd")
const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Kit = preload("res://bouwdoos/kit.gd")

const FILE := "veldtochten/wiron/stroe"
const PLACE := FILE + ":place"
const HILL := PLACE + "/Land/Westdonk"
const PREFAB := "kist/toetshoek"
const CHANGES := 200

var _workshop: Object
var _world: World
var _failed := 0
var _refusals: Array = []
var _chance := RandomNumberGenerator.new()
var _hand_at := Vector2.ZERO
var _shift := false
var _ctrl := false


func _module_start() -> void:
	Kit.workshop = true
	_workshop = ctx.service(&"workshop")
	_run()


func _module_teardown() -> void:
	Kit.workshop = false


func _run() -> void:
	while not _workshop.is_open():
		await get_tree().process_frame
	_must([{"op": "file", "path": PREFAB, "text": "(prefab toetshoek [high 2.0]\n  (blok \"Muur\"  at [0 1 0]  size [4 high 1])\n  (blok \"Hoek\"  at [3 1 0]  size [1 high 1]))\n"}])
	_world = World.new(ctx, _workshop)
	add_child(_world)
	ctx.bus.on(&"workshop.changed", func(_data: Dictionary) -> void: _world.follow())
	_world.refused.connect(func(why: String) -> void: _refusals.append(why))
	var began := Time.get_ticks_usec()
	_expect(_world.open(FILE), "Stroe opens")
	var built := Time.get_ticks_usec()
	await _settle()
	print("[werkbank] open: %.0f ms to build, %.0f ms with the first frames" % [(built - began) / 1000.0, (Time.get_ticks_usec() - began) / 1000.0])
	await _others_change()
	await _choosing()
	await _pulling()
	await _lines()
	await _brushes()
	await _free_middle()
	await _many_at_once()
	await _steps()
	await _placing()
	await _menu()
	await _around()
	await _somebody_else()
	await _pictures()
	await _many_changes()
	await _ground_of_a_match()
	print("WERKBANK %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	get_tree().quit(0 if _failed == 0 else 1)


# --- what somebody else does -----------------------------------------------

func _others_change() -> void:
	# A place in the bog where no donk is, and one on the Westdonk.
	var to := Vector2(-44.0, -44.0)
	var was := _ray(to)
	var hill_was := Vector3(-46.0, 0.0, -9.0)
	var on_hill: float = _world.follower.ground_at(hill_was)
	_must([{"op": "set", "at": HILL, "key": "at", "value": [to.x, 0, to.y]}])
	await _settle()
	var now := _ray(to)
	print("[werkbank] hill: %.2f -> %.2f where it went, %.2f -> %.2f where it was" % [was, now, on_hill, _world.follower.ground_at(hill_was)])
	_expect(now > was + 1.0, "the ground is higher where the hill went")
	_expect(absf(now - float(_world.follower.ground_at(Vector3(to.x, 0.0, to.y)))) < 0.05, "a ray finds the ground there")
	_expect(_world.follower.anew == 0, "nothing was built anew")
	_must_undo()
	await _settle()
	_expect(is_equal_approx(_ray(to), was), "undo brings the ground back: %.3f, %.3f" % [_ray(to), was])
	# Something solid.
	var made := _must([{"op": "add", "in": PLACE, "text": "(blok \"Toetsblok\"  at [-44 10 -44]  size [2 2 2])"}])
	await _settle()
	_expect(absf(_ray(to) - 11.0) < 0.01, "a ray meets a new block: %.3f" % _ray(to))
	_must([{"op": "set", "at": int(made["ids"][0]), "key": "at", "value": [-40, 10, -44]}])
	await _settle()
	_expect(absf(_ray(to) - was) < 0.01 and absf(_ray(Vector2(-40.0, -44.0)) - 11.0) < 0.01, "and finds it where it moved to")
	_must([{"op": "remove", "at": int(made["ids"][0])}])
	await _settle()
	_expect(_ray(Vector2(-40.0, -44.0)) < 3.0, "and not when it is gone")
	# A road and a ditch.
	var before := _heights()
	_must([{"op": "remove", "at": PLACE + "/Grond/Zwarte"}])
	await _settle()
	print("[werkbank] ditch gone: %d of %d heights are other, bed %.2f -> %.2f" % [_other(before, _heights()), before.size(), before[0], _ray(Vector2(-50.0, 14.0))])
	_expect(_other(before, _heights()) > 0, "the ground closes where a ditch was")
	_must_undo()
	await _settle()
	_expect(_other(before, _heights()) == 0, "and opens again after undo")
	var paint := _paint()
	_must([{"op": "remove", "at": PLACE + "/Wegen/WegDijk"}])
	await _settle()
	_expect(_paint() != paint, "the ground is other when a road is gone")
	_must_undo()
	await _settle()
	_expect(_paint() == paint, "and as it was after undo")


# --- choosing --------------------------------------------------------------

func _choosing() -> void:
	var kinds := ["(blok \"Kies\"  at [-44 12 -44]  size [2 2 2])", "(model  model den  at [-44 12 -44])", "(heuvel \"Kies\"  at [-44 0 -44]  radius 4.0)",
			"(pad \"Kies\"  way [[-48 0 -44] [-40 0 -44]])", "(startplek  at [-44 12 -44])", "(toetshoek \"Kies\"  at [-44 12 -44])", "(lichaam \"Kies\"  at [-44 12 -44] (vorm  size [1 1 1]))"]
	if _world.follower.builder.kinds.has("lamp"):
		kinds.append("(lamp \"Kies\"  at [-44 12 -44])")
	var right := 0
	for text: String in kinds:
		var id := int(_must([{"op": "add", "in": PLACE, "text": text}])["ids"][0])
		await _settle()
		var at: Vector3 = _world._sizes.heart(id)
		_world.eye.look(at + Vector3(3.0, 5.0, 6.0), at)
		var met := _world.under(_world.eye.unproject_position(at))
		_expect(not met.is_empty() and met[0] == id, "a ray chooses %s: %s of %d" % [text, met, id])
		right += 1 if not met.is_empty() and met[0] == id else 0
		_must_undo()
		await _settle()
	print("[werkbank] chosen by a ray: %d of %d sorts" % [right, kinds.size()])
	# What lies behind, with a second click on the same place, through the real input.
	var front := int(_must([{"op": "add", "in": PLACE, "text": "(blok \"Voor\"  at [-44 12 -40]  size [2 2 0.5])"}])["ids"][0])
	var back := int(_must([{"op": "add", "in": PLACE, "text": "(blok \"Achter\"  at [-44 12 -44]  size [2 2 0.5])"}])["ids"][0])
	await _settle()
	_world.eye.look(Vector3(-44.0, 12.0, -30.0), Vector3(-44.0, 12.0, -40.0))
	# Beside the middle, where the handles of what is chosen are.
	var at := _world.eye.unproject_position(Vector3(-43.3, 11.4, -39.75))
	await _click(at)
	_expect(_world.chosen() == [front], "a click chooses what is in front: %s, not %s; met %s" % [front, _world.chosen(), _world.under(at)])
	await _click(at)
	_expect(_world.chosen() == [back], "a second one what is behind: %s" % [_world.chosen()])
	_must_undo()
	_must_undo()
	await _settle()
	_expect(_world.chosen().is_empty(), "what is gone is not chosen")
	# A double click on a prefab.
	var use := int(_must([{"op": "add", "in": PLACE, "text": "(toetshoek  at [-44 12 -44])"}])["ids"][0])
	await _settle()
	var wanted: Array = []
	_world.open_wanted.connect(wanted.append, CONNECT_ONE_SHOT)
	_world.eye.look(Vector3(-44.0, 14.0, -30.0), Vector3(-44.0, 13.0, -44.0))
	at = _world.eye.unproject_position(Vector3(-42.7, 13.7, -43.5))
	await _click(at)
	_expect(_world.chosen() == [use], "inside a prefab you choose the prefab")
	await _click(at, true)
	_expect(wanted == [PREFAB], "a double click wants its file: %s" % [wanted])
	_must_undo()
	await _settle()


# --- a drag ----------------------------------------------------------------

func _pulling() -> void:
	var id := _id(HILL)
	var before: Array = _keys(HILL)["at"]
	_world.choose([id])
	var heart: Vector3 = _world._sizes.heart(id)
	_world.eye.look(heart + Vector3(0.0, 30.0, 30.0), heart)
	await _settle()
	var revision: int = _workshop.revision()
	var from := _world.eye.unproject_position(heart)
	var to := _world.eye.unproject_position(heart + Vector3(3.0, 0.0, 2.0))
	await _drag(from, to)
	var now: Array = _keys(HILL)["at"]
	print("[werkbank] drag: %s -> %s in %d request" % [before, now, _workshop.revision() - revision])
	_expect(_workshop.revision() == revision + 1, "a drag is one request")
	_expect(now == [before[0] + 3.0, 0.0, before[2] + 2.0], "with the right numbers: %s" % [now])
	_must_undo("")
	await _settle()
	_expect(_keys(HILL)["at"] == before, "undo brings it back")
	_expect(_world.follower.builder.node_of(id).position.is_equal_approx(Vector3(before[0], before[1], before[2])), "in the world too")
	# Esc lets go.
	revision = _workshop.revision()
	from = _world.eye.unproject_position(_world._sizes.heart(id))
	await _move(from)
	await _button(from, true)
	await _move(to)
	_expect(_world.is_busy(), "a hand is on it")
	await _press_key(KEY_ESCAPE)
	await _button(to, false)
	_expect(_workshop.revision() == revision and not _world.is_busy(), "Esc lets go without a change")
	# Two solid things at once, and one that is refused.
	var made := _must([{"op": "add", "in": PLACE, "text": "(blok \"A\"  at [-44 12 -44])"}, {"op": "add", "in": PLACE, "text": "(blok \"B\"  at [-40 12 -44])"}])
	await _settle()
	var ids: Array = (made["ids"] as Array).map(func(one: float) -> int: return int(one))
	_world.choose(ids)
	_world.eye.look(Vector3(-42.0, 22.0, -34.0), Vector3(-42.0, 12.0, -44.0))
	await _settle()
	revision = _workshop.revision()
	var middle := Vector3(-42.0, 12.0, -44.0)
	await _drag(_world.eye.unproject_position(middle), _world.eye.unproject_position(middle + Vector3(1.0, 0.0, 1.0)))
	_expect(_workshop.revision() == revision + 1, "two things go in one request")
	_expect(_keys(PLACE + "/A")["at"] == [-43.0, 12.0, -43.0] and _keys(PLACE + "/B")["at"] == [-39.0, 12.0, -43.0], "both: %s %s" % [_keys(PLACE + "/A"), _keys(PLACE + "/B")])
	# A drop.
	_world.drop()
	await _settle()
	var ground: float = _world.follower.ground_at(Vector3(-43.0, 0.0, -43.0))
	var node := _world.follower.builder.node_of(ids[0]) as Node3D
	_expect(absf(node.position.y - ground) < 0.6 and node.position.y > ground, "it drops on the ground: %.2f on %.2f" % [node.position.y, ground])
	_refusals.clear()
	_world._change([{"op": "set", "at": ids[0], "key": "size", "value": "no size"}], "Wrong")
	await _settle()
	_expect(_refusals.size() == 1, "a refusal comes with a reason: %s" % [_refusals])
	_must([{"op": "remove", "at": ids[0]}, {"op": "remove", "at": ids[1]}])
	await _settle()
	# A number of the kind.
	_world.choose([id])
	await _settle()
	var row := -1
	for index in _world._rows.size():
		row = index if _world._rows[index]["key"] == "radius" else row
	var size: Dictionary = _world._rows[row]
	var knob: Vector3 = size["foot"] + size["way"] * float(size["value"]) / float(size["per"])
	_world.eye.look(knob + Vector3(0.0, 12.0, 12.0), knob)
	var radius: float = _keys(HILL)["radius"]
	await _drag(_world.eye.unproject_position(knob), _world.eye.unproject_position(knob + size["way"] * 2.0))
	_expect(absf(float(_keys(HILL)["radius"]) - radius - 2.0) < 0.11, "a pull on the radius: %s -> %s" % [radius, _keys(HILL)["radius"]])
	_must_undo("")
	await _settle()


# --- the points of a line --------------------------------------------------

func _lines() -> void:
	var at := PLACE + "/Wegen/WegZuid"
	var before: Array = _keys(at)["way"]
	var id := _id(at)
	_world.choose([id])
	# The points show on the ground, though they are at 0.
	var point: Vector3 = _on_ground(before[2])
	_world.eye.look(point + Vector3(0.0, 25.0, 18.0), point)
	await _settle()
	await _drag(_world.eye.unproject_position(point), _world.eye.unproject_position(point + Vector3(2.0, 0.0, -3.0)))
	var now: Array = _keys(at)["way"]
	_expect(now[2] == [18.0, 0.0, 47.0] and now.size() == before.size(), "a point was pulled: %s" % [now[2]])
	_must_undo("")
	await _settle()
	var next: Vector3 = _on_ground(before[3])
	var between := point.lerp(next, 0.5)
	_world.eye.look(between + Vector3(0.0, 25.0, 18.0), between)
	await _drag(_world.eye.unproject_position(between), _world.eye.unproject_position(between + Vector3(0.0, 0.0, 3.0)))
	now = _keys(at)["way"]
	_expect(now.size() == before.size() + 1 and now[4] == before[3], "one was added between two: %s" % [now])
	_expect(_world.chosen_point() == 3, "and it is the chosen one")
	await _press_key(KEY_DELETE)
	await _settle()
	_expect(_keys(at)["way"] == before, "Delete takes it out: %s" % [_keys(at)["way"]])


# --- the brush, setting out, something new ---------------------------------

func _brushes() -> void:
	_world.choose([_id(PLACE + "/Land")])
	var got: Array = []
	_world.painted.connect(got.append, CONNECT_ONE_SHOT)
	_world.eye.look(Vector3(-46.0, 25.0, 10.0), Vector3(-46.0, 0.0, -9.0))
	_world.brush()
	await _drag(_world.eye.unproject_position(Vector3(-52.0, 1.7, -9.0)), _world.eye.unproject_position(Vector3(-40.0, 1.7, -9.0)))
	_expect(got.size() == 1 and (got[0] as Array).size() >= 4 and (got[0][0] as Array).size() == 4, "a stroke has points with a radius: %s" % [got])
	var note := _ask({"do": "note", "at": HILL, "text": "too bare", "strokes": got[0]})
	_expect(note.get("ok", false), "that a note takes: %s" % note.get("why", ""))
	_world.follow()
	_expect(_world._strokes.size() == 1 and _world._strokes[0][2] == str(int(note["note"])), "and the world shows it")
	var revision: int = _workshop.revision()
	var count := (_look(PLACE + "/Land")["parts"] as Array).size()
	_world.set_out("model", {"model": "den"}, 3.0)
	await _drag(_world.eye.unproject_position(Vector3(-52.0, 1.7, -9.0)), _world.eye.unproject_position(Vector3(-40.0, 1.7, -9.0)))
	var parts: Array = _look(PLACE + "/Land")["parts"]
	print("[werkbank] set out %d in %d request" % [parts.size() - count, _workshop.revision() - revision])
	_expect(_workshop.revision() == revision + 1 and parts.size() - count >= 3, "copies are set out in one request")
	var last: Array = parts[-1]["keys"]["at"]
	_expect(absf(float(last[1]) - float(_world.follower.ground_at(Vector3(last[0], 0.0, last[2])))) < 0.1, "on the ground: %s" % [last])
	_must_undo("")
	revision = _workshop.revision()
	_world.place("blok", {"size": [1, 1, 1]})
	var at := _world.eye.unproject_position(Vector3(-46.0, 1.7, -9.0))
	await _move(at)
	await _settle()
	await _button(at, true)
	await _button(at, false)
	await _settle()
	_expect(_workshop.revision() == revision + 1 and _world.chosen().size() == 1, "a click puts something new down")
	await _press_key(KEY_ESCAPE)
	_expect(not _world.is_busy(), "Esc puts the hand back")
	_must_undo("")
	await _settle()


# --- the free middle -------------------------------------------------------

func _free_middle() -> void:
	var id := (await _blocks([[-44, 12, -44]]))[0]
	var free := Rect2(330.0, 60.0, 500.0, 420.0)
	_world.set_middle(free)
	_world.choose([id])
	_world.frame()
	await _settle()
	var at := _world.eye.unproject_position(Vector3(-44.0, 12.0, -44.0))
	_expect(at.distance_to(free.get_center()) < 1.0, "what is framed is in the middle of the free part: %s of %s" % [at, free.get_center()])
	var corner := _world.eye.unproject_position(Vector3(-43.0, 13.0, -43.0))
	_expect(free.has_point(corner), "and fits in it: %s" % corner)
	_world.choose([])
	# Just beside the edge of the block, on both sides of it.
	var side := _world.eye.unproject_position(Vector3(-43.0, 12.0, -43.0))
	var inside := side.lerp(at, 0.03)
	_expect(_first(inside) == id and _first(side + (side - at).normalized() * 3.0) != id, "a pixel still is the place that it shows: %s of %d, %s" % [_world.under(inside), id, _world.under(side + (side - at).normalized() * 3.0)])
	await _click(inside)
	_expect(_world.chosen() == [id], "a click there too")
	_world.set_middle(Rect2())
	_must_undo()
	await _settle()


# --- many at once ----------------------------------------------------------

func _many_at_once() -> void:
	var ids := await _blocks([[-48, 12, -44], [-44, 12, -44], [-40, 12, -44]])
	_world.choose([])
	_world.eye.look(Vector3(-44.0, 24.0, -34.0), Vector3(-44.0, 12.0, -44.0))
	await _settle()
	var a := _seen(Vector3(-48.0, 12.0, -44.0))
	var b := _seen(Vector3(-44.0, 12.0, -44.0))
	var c := _seen(Vector3(-40.0, 12.0, -44.0))
	await _drag(a + Vector2(-60, -60), b + Vector2(60, 60))
	_expect(_world.chosen() == [ids[0], ids[1]], "a box chooses what is in it: %s of %s" % [_world.chosen(), ids])
	_shift = true
	await _drag(c + Vector2(-50, 60), c + Vector2(60, -60))
	_expect(_world.chosen() == ids, "with Shift it adds: %s" % [_world.chosen()])
	await _drag(c + Vector2(-50, 60), c + Vector2(60, -60))
	_expect(_world.chosen() == [ids[0], ids[1]], "and takes away what was chosen: %s" % [_world.chosen()])
	await _click(c)
	_expect(_world.chosen() == ids, "a click with Shift adds")
	await _click(c)
	_expect(_world.chosen() == [ids[0], ids[1]], "and takes away")
	_shift = false
	await _button(a + Vector2(-60, -60), true)
	await _move(b)
	_expect(_world.is_busy() and _world._drawing.box != null, "the box shows")
	await _press_key(KEY_ESCAPE)
	await _button(b, false)
	_expect(_world.chosen() == [ids[0], ids[1]], "Esc lets the box go")
	# Turned a quarter around their middle, x = -46.
	_world.set_mode(World.Mode.TURN)
	await _settle()
	var revision: int = _workshop.revision()
	var pivot := Vector3(-46.0, 12.0, -44.0)
	var ring := _handle(World.Grip.TURN, 1)
	var from := pivot + Vector3(0.0, 0.0, ring[8]).rotated(Vector3.UP, 0.4)
	var track := PackedVector2Array()
	for step in 9:
		track.append(_seen(pivot + (from - pivot).rotated(Vector3.UP, deg_to_rad(90.0) * step / 8.0)))
	await _pull_along(track)
	_expect(_workshop.revision() == revision + 1, "a turn of two is one request")
	_expect(_at(ids[0]) == [-46.0, 12.0, -42.0] and _at(ids[1]) == [-46.0, 12.0, -46.0], "around their middle: %s %s" % [_at(ids[0]), _at(ids[1])])
	_expect(absf(absf(float(_thing(ids[0])["keys"].get("yaw", 0.0))) - 90.0) < 0.01, "and each turned itself: %s" % [_thing(ids[0])["keys"]])
	_must_undo("")
	await _settle()
	# Twice as large, and twice as far from each other.
	_world.set_mode(World.Mode.SCALE)
	await _settle()
	var knob := _handle(World.Grip.EVEN, 0)
	_expect(not knob.is_empty() and _handle(World.Grip.SCALE, 0).is_empty(), "many scale evenly")
	var start := _seen(Vector3(knob[2], knob[3], knob[4]))
	var step_at := start
	await _move(start)
	await _button(start, true)
	for _try in 200:
		step_at += Vector2(4, -4)
		await _move(step_at)
		if _world._drawing.said == "× 2":
			break
	await _button(step_at, false)
	await _settle()
	_expect(_at(ids[0]) == [-50.0, 12.0, -44.0] and _at(ids[1]) == [-42.0, 12.0, -44.0] and float(_thing(ids[0])["keys"].get("scale", 1.0)) == 2.0,
			"scaled around their middle: %s %s" % [_thing(ids[0])["keys"], _thing(ids[1])["keys"]])
	_must_undo("")
	await _settle()
	_world.set_mode(World.Mode.MOVE)
	_must_undo()
	# A folder and what is in it, both chosen.
	var made := _must([{"op": "add", "in": PLACE, "text": "(map \"Doos\"  at [-44 12 -44] (blok \"In\"  at [2 0 0]))"}])
	await _settle()
	var folder := int(made["ids"][0])
	var within := _id(PLACE + "/Doos/In")
	_world.choose([folder, within])
	await _settle()
	var ground := _handle(World.Grip.GROUND, 0)
	var foot := Vector3(ground[2], ground[3], ground[4])
	await _drag(_seen(foot), _seen(foot + Vector3(1.0, 0.0, 1.0)))
	_expect(_at(folder) == [-43.0, 12.0, -43.0] and _at(within) == [2.0, 0.0, 0.0], "what is in a chosen folder moves once: %s %s" % [_at(folder), _at(within)])
	_must([{"op": "remove", "at": folder}])
	# One above the other: both fall, and the upper one stays on the lower one.
	ids = await _blocks([[-44, 12, -44], [-44, 16, -44], [-38, 9, -44]])
	_world.choose(ids)
	revision = _workshop.revision()
	await _press_key(KEY_G)
	await _settle()
	var low: float = _world.follower.ground_at(Vector3(-44.0, 0.0, -44.0))
	_expect(_workshop.revision() == revision + 1 and absf(float(_at(ids[0])[1]) - low - 1.0) < 0.01 and absf(float(_at(ids[1])[1]) - low - 3.0) < 0.01,
			"each drops by itself: %s %s on %.2f" % [_at(ids[0]), _at(ids[1]), low])
	_expect(absf(float(_at(ids[2])[1]) - 1.0 - float(_world.follower.ground_at(Vector3(-38.0, 0.0, -44.0)))) < 0.01, "the third on its own ground: %s" % [_at(ids[2])])
	_must_undo("")
	_must_undo()
	await _settle()


# --- the steps -------------------------------------------------------------

func _steps() -> void:
	var id := (await _blocks([[-44, 12, -44]]))[0]
	_world.choose([id])
	_world.eye.look(Vector3(-44.0, 24.0, -34.0), Vector3(-44.0, 12.0, -44.0))
	var by := Vector3(1.37, 0.0, 1.61)
	_world.set_grid(1.0, 15.0)
	await _settle()
	_expect(_world._drawing.grid.is_empty(), "no grid while nothing moves")
	var moved: Array = await _moved(id, by)
	_expect(moved[0] == [-43.0, 12.0, -42.0] and moved[1], "it moves in steps, with a grid: %s" % [moved])
	_ctrl = true
	moved = await _moved(id, by)
	_expect(moved[0][0] != roundf(moved[0][0]) and not moved[1], "Ctrl takes the steps away: %s" % [moved])
	_ctrl = false
	_world.set_grid(0.0, 0.0)
	moved = await _moved(id, by)
	_expect(moved[0][0] != roundf(moved[0][0]) and not moved[1], "without steps it goes freely: %s" % [moved])
	var text := JSON.stringify(moved[0])
	_expect(text.length() < 30, "with short numbers: %s" % text)
	_ctrl = true
	moved = await _moved(id, by)
	_expect(moved[0] == [-43.0, 12.0, -42.0] and moved[1], "and Ctrl brings them back: %s" % [moved])
	_ctrl = false
	_world.set_grid(0.1, 15.0)
	moved = await _moved(id, by)
	_expect(JSON.stringify(moved[0]).length() < 26, "tenths stay tenths: %s" % JSON.stringify(moved[0]))
	_world.set_grid(0.25, 15.0)
	_must_undo()
	await _settle()


## Where a pull along the ground brings this thing, and whether there was a grid.
func _moved(id: int, by: Vector3) -> Array:
	var foot := Vector3(-44.0, 12.0, -44.0)
	await _move(_seen(foot))
	await _button(_seen(foot), true)
	for step in 5:
		await _move(_seen(foot + by * (step + 1) / 5.0))
	var grid: bool = not _world._drawing.grid.is_empty()
	await _button(_seen(foot + by), false)
	await _settle()
	var at: Array = _at(id)
	_must_undo("")
	await _settle()
	return [at, grid]


# --- something new on the pointer ------------------------------------------

func _placing() -> void:
	_world.choose([_id(PLACE + "/Land")])
	_world.eye.look(Vector3(-44.0, 25.0, -34.0), Vector3(-44.0, 0.0, -44.0))
	await _settle()
	var spot := Vector3(-44.0, 0.0, -44.0)
	spot.y = _world.follower.ground_at(spot)
	_world.place("model", {"model": "den"})
	await _move(_seen(spot))
	await _settle()
	var ghost: Node3D = _world._new._ghost
	var ground: float = spot.y
	_expect(ghost != null and ghost.visible and absf(ghost.position.y - ground) < 0.05, "the example stands on the ground: %s on %.2f" % [ghost.position, ground])
	_expect(_wears_glass(ghost), "and one sees through it")
	await _button(_seen(spot), true, false, MOUSE_BUTTON_WHEEL_UP)
	await _button(_seen(spot), false, false, MOUSE_BUTTON_WHEEL_UP)
	await _press_key(KEY_R)
	_shift = true
	await _click(_seen(spot))
	await _settle()
	_expect(_world.chosen().size() == 1 and _thing(_world.chosen()[0])["keys"].get("model") == "den", "it is chosen: %s" % [_world.chosen()])
	var first: Dictionary = _thing(_world.chosen()[0])["keys"]
	_expect(absf(float(first.get("yaw", 0.0))) == 30.0, "turned with the wheel and R: %s" % [first])
	_expect(_world.tool == World.Tool.PLACE, "with Shift there is another one")
	_shift = false
	await _click(_seen(spot + Vector3(4.0, 0.0, 0.0)))
	await _settle()
	_expect(_world.tool == World.Tool.HAND and _world.chosen().size() == 1, "without it the hand is back")
	_must_undo("")
	_must_undo("")
	await _settle()
	var revision: int = _workshop.revision()
	_world.place("model", {"model": "den"})
	await _move(_seen(spot))
	await _button(_seen(spot), true, false, MOUSE_BUTTON_RIGHT)
	await _button(_seen(spot), false, false, MOUSE_BUTTON_RIGHT)
	_expect(_world.tool == World.Tool.HAND and _workshop.revision() == revision, "the right button stops it")
	# A line, point by point.
	_world.place("pad", {"width": 2.0})
	for x: float in [-52.0, -46.0]:
		await _click(_seen(Vector3(x, 1.7, -9.0)))
	await _click(_seen(Vector3(-40.0, 1.7, -5.0)))
	await _press_key(KEY_BACKSPACE)
	_expect(_world._new.points.size() == 2, "Backspace takes the last point back")
	await _click(_seen(Vector3(-40.0, 1.7, -9.0)))
	await _click(_seen(Vector3(-40.0, 1.7, -9.0)), true)
	await _settle()
	var road: Dictionary = _thing(_world.chosen()[0]) if _world.chosen().size() == 1 else {}
	_expect(road.get("kind") == "pad" and (road["keys"]["way"] as Array).size() == 3 and road["keys"]["way"][1][1] == 0.0, "a double click ends the line: %s" % [road.get("keys")])
	_expect(_workshop.revision() == revision + 1 and _world.tool == World.Tool.HAND, "in one request")
	_must_undo("")
	await _settle()
	_world.place("geestenbron")
	_expect(_world._new.is_line or _world._new._ghost != null, "the gate of the spirits hangs on the pointer")
	await _press_key(KEY_ESCAPE)
	_world.place("lijn")
	await _click(_seen(Vector3(-52.0, 1.7, -9.0)))
	await _click(_seen(Vector3(-46.0, 1.7, -9.0)))
	await _press_key(KEY_ENTER)
	await _settle()
	road = _thing(_world.chosen()[0]) if _world.chosen().size() == 1 else {}
	_expect(road.get("kind") == "lijn" and (road["keys"]["way"] as Array).size() == 2, "Enter ends a path: %s" % [road.get("keys")])
	_must_undo("")
	await _settle()
	# A light hangs above the ground.
	_world.place("vuurlicht")
	await _click(_seen(spot))
	await _settle()
	_expect(absf(float(_at(_world.chosen()[0])[1]) - 2.0 - float(_world.follower.ground_at(spot))) < 0.3, "a light hangs above the ground: %s" % [_at(_world.chosen()[0])])
	_must_undo("")
	# In a prefab, which has no ground.
	_expect(_world.open(PREFAB), "a prefab opens")
	_world.eye.look(Vector3(0.0, 9.0, 12.0), Vector3(0.0, 0.0, 0.0))
	await _settle()
	_world.place("blok", {"size": [1, 1, 1]})
	await _click(_seen(Vector3(-3.0, 0.0, 2.0)))
	await _settle()
	_expect(_world.chosen().size() == 1 and _at(_world.chosen()[0]) == [-3.0, 0.5, 2.0], "there too it stands on the floor: %s" % [_at(_world.chosen()[0]) if _world.chosen().size() == 1 else []])
	_must_undo("")
	_world.open(FILE)
	await _settle()


func _wears_glass(node: Node) -> bool:
	if node is MeshInstance3D and (node as MeshInstance3D).material_override == null:
		return false
	return node.get_children(true).all(_wears_glass)


# --- the right button ------------------------------------------------------

func _menu() -> void:
	var ids := await _blocks([[-46, 12, -44], [-42, 12, -44]])
	_world.choose([])
	_world.eye.look(Vector3(-44.0, 20.0, -34.0), Vector3(-44.0, 12.0, -44.0))
	await _settle()
	var asked: Array = []
	var hear := func(chosen: Array, at: Vector2) -> void: asked.append([chosen, at])
	_world.menu_wanted.connect(hear)
	var a := _seen(Vector3(-46.0, 12.0, -44.0))
	await _right(a, a)
	_expect(asked == [[[ids[0]], a]] and _world.chosen() == [ids[0]], "the right button asks for a menu: %s" % [asked])
	_world.choose(ids)
	await _right(a, a)
	_expect(asked.size() == 2 and asked[1][0] == ids, "of all that is chosen when that lies there: %s" % [asked])
	var before := _world.eye.rotation
	await _right(a, a + Vector2(60, 20))
	_expect(asked.size() == 2 and not _world.eye.rotation.is_equal_approx(before) and not _world.eye.held, "with moving it looks around")
	_world.eye.look(Vector3(-44.0, 40.0, -34.0), Vector3(-44.0, 70.0, -84.0))
	await _right(Vector2(400, 200), Vector2(400, 200))
	_expect(asked.size() == 3 and asked[2][0] == [] and _world.chosen().is_empty(), "on nothing it asks for nothing: %s" % [asked[-1]])
	_world.menu_wanted.disconnect(hear)
	_must_undo()
	await _settle()


func _right(from: Vector2, to: Vector2) -> void:
	await _move(from)
	await _button(from, true, false, MOUSE_BUTTON_RIGHT)
	if from != to:
		for step in 4:
			await _move(from.lerp(to, (step + 1) / 4.0))
	await _button(to, false, false, MOUSE_BUTTON_RIGHT)


# --- looking around --------------------------------------------------------

func _around() -> void:
	_world.choose([])
	_world.eye.look(Vector3(-46.0, 25.0, 10.0), Vector3(-46.0, 0.0, -9.0))
	await _settle()
	var spot := Vector3(-40.0, 0.0, -12.0)
	spot.y = _world.follower.ground_at(spot)
	var at := _seen(spot)
	await _move(at)
	var far := _world.eye.position.distance_to(spot)
	for notch in 5:
		await _button(at, true, false, MOUSE_BUTTON_WHEEL_UP)
		await _button(at, false, false, MOUSE_BUTTON_WHEEL_UP)
	_expect(_seen(spot).distance_to(at) < 2.0 and _world.eye.position.distance_to(spot) < far * 0.6, "the wheel goes to what is under the pointer: %s, %.1f of %.1f m" % [_seen(spot) - at, _world.eye.position.distance_to(spot), far])
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = at
	pinch.factor = 0.8
	far = _world.eye.position.distance_to(spot)
	await _send(pinch)
	_expect(_seen(spot).distance_to(at) < 2.0 and absf(_world.eye.position.distance_to(spot) / far - 1.25) < 0.02, "a pinch too: %.1f of %.1f m" % [_world.eye.position.distance_to(spot), far])
	var two := InputEventPanGesture.new()
	two.position = at
	two.delta = Vector2(2.0, 0.0)
	var before := _world.eye.rotation.y
	await _send(two)
	var turned := _world.eye.around
	_expect(not is_equal_approx(before, _world.eye.rotation.y) and _seen(turned).distance_to(_world.eye.middle()) < 2.0, "two fingers turn around what is in the middle")
	two.shift_pressed = true
	var was := _world.eye.rotation
	await _send(two)
	_expect(_world.eye.rotation.is_equal_approx(was) and not _world.eye.around.is_equal_approx(turned), "with Shift they shift")
	# The middle button.
	at = _world.eye.middle()
	var id := (await _blocks([[-44, 12, -44]]))[0]
	_world.choose([id])
	_world.frame()
	await _settle()
	await _move(at)
	await _button(at, true, false, MOUSE_BUTTON_MIDDLE)
	await _move(at + Vector2(140, 30))
	await _button(at + Vector2(140, 30), false, false, MOUSE_BUTTON_MIDDLE)
	_expect(_seen(Vector3(-44.0, 12.0, -44.0)).distance_to(_world.eye.middle()) < 2.0, "the middle button turns around what is chosen")
	_must_undo()
	await _settle()


# --- somebody else ---------------------------------------------------------

func _somebody_else() -> void:
	var ids := await _blocks([[-46, 12, -44], [-42, 12, -44]])
	_world.choose(ids)
	_world.eye.look(Vector3(-44.0, 24.0, -34.0), Vector3(-44.0, 12.0, -44.0))
	await _settle()
	var foot := Vector3(-44.0, 12.0, -44.0)
	await _move(_seen(foot))
	await _button(_seen(foot), true)
	await _move(_seen(foot + Vector3(2.0, 0.0, 0.0)))
	_expect(_world._pulling, "two are in the hand")
	_must([{"op": "remove", "at": ids[0]}])
	var revision: int = _workshop.revision()
	await _move(_seen(foot + Vector3(3.0, 0.0, 0.0)))
	await _button(_seen(foot + Vector3(3.0, 0.0, 0.0)), false)
	await _settle()
	var node := _world.follower.builder.node_of(ids[1]) as Node3D
	_expect(_workshop.revision() == revision and _world.chosen() == [ids[1]] and node.position == Vector3(-42.0, 12.0, -44.0), "somebody takes one away while it is pulled: the other is where it was")
	_must([{"op": "remove", "at": ids[1]}])
	await _settle()


# --- small pictures --------------------------------------------------------

## Without a screen there is no picture, but the way to it is the same.
func _pictures() -> void:
	var made: Array = []
	_world.pictures.ready_to_show.connect(made.append)
	for asked: Array in [["heuvel", {}], ["veennacht", {}], ["startplek", {}], ["agenda", {}]]:
		_expect(_world.pictures.picture(asked[0], asked[1]) == null, "no picture of %s" % asked[0])
	await _settle()
	_expect(made.is_empty() and not _world.pictures._at_it and _world.pictures._view == null, "and nothing goes on")


# --- many changes ----------------------------------------------------------

func _many_changes() -> void:
	_chance.seed = 20
	_world.choose([])
	var spent := 0.0
	var worst := 0.0
	var refused := 0
	var done := 0
	var anew: int = _world.follower.anew
	while done < CHANGES:
		var ops := _random_ops()
		var answer := _ask({"do": "undo"} if ops.is_empty() else {"do": "change", "ops": ops}, "iemand")
		if not answer.get("ok", false):
			refused += 1
			if refused > 400:
				break
			continue
		done += 1
		spent += _world.follower.spent_ms
		worst = maxf(worst, _world.follower.spent_ms)
		if done % 3 == 0:
			await get_tree().process_frame
	_expect(done == CHANGES, "%d changes, %d refused" % [done, refused])
	await _settle()
	print("[werkbank] %d changes, %d refused, %.2f ms each to follow (most %.1f), %d times anew" % [done, refused, spent / CHANGES, worst, _world.follower.anew - anew])
	_expect(_world.follower.anew == anew, "none of them built the file anew")
	var followed := _state()
	_world.open(FILE)
	await _settle()
	var fresh := _state()
	_expect(followed.size() == fresh.size(), "as many nodes and places: %d, anew %d" % [followed.size(), fresh.size()])
	var wrong := 0
	for index in mini(followed.size(), fresh.size()):
		if followed[index] != fresh[index]:
			wrong += 1
			if wrong <= 8:
				print("[werkbank]   followed %s\n[werkbank]   anew     %s" % [followed[index], fresh[index]])
	print("[werkbank] compared with one built anew: %d rows, %d other" % [fresh.size(), wrong])
	_expect(wrong == 0, "the world is what it would be if it were built anew")


## The workshop makes the ground its own way: it has to be the ground that a match gets.
func _ground_of_a_match() -> void:
	var fields := _world.follower.fields().map(_meshes)
	var hits := _across()
	var kinds := _world.follower.kinds()
	var made := _world.follower._made()
	_world.close()
	var plain := Bouwer.new(kinds).build(made) as Node3D
	add_child(plain)
	for _frame in 6:
		await get_tree().physics_frame
	var others := plain.find_children("*", "Veld", true, false).map(_meshes)
	_expect(fields == others and not fields.is_empty(), "the meshes of %d fields are those of a match" % others.size())
	var wanted := _across()
	var most := 0.0
	for index in hits.size():
		most = maxf(most, absf(hits[index] - wanted[index]))
	_expect(most < 0.002, "and so is what is solid: %.4f m at most in %d places" % [most, hits.size()])
	plain.queue_free()


## Straight over the seams between the solid pieces of the workshop, and along one.
func _across() -> PackedFloat64Array:
	var all := PackedFloat64Array()
	for step in 300:
		all.append(_ground_ray(Vector2(-60.0 + step * 0.4, 13.3)))
		all.append(_ground_ray(Vector2(7.7, -52.0 + step * 0.35)))
		all.append(_ground_ray(Vector2(3.5, -52.0 + step * 0.35)))
	return all


func _meshes(field: Node) -> Array:
	var all: Array = []
	for child in field.get_children(true):
		if child is MeshInstance3D and child.name != &"Veennevel":
			all.append(_mesh_hash((child as MeshInstance3D).mesh))
	return all


## How high the ground itself is hit from above, whatever stands on it.
func _ground_ray(at: Vector2) -> float:
	var from := Vector3(at.x, 60.0, at.y)
	for _try in 20:
		var hit: Dictionary = ctx.physics.ray(from, Vector3(at.x, -20.0, at.y))
		if hit.is_empty():
			return -99.0
		if hit["collider"] is Veld or (hit["collider"] as Node).get_parent() is Veld:
			return hit["position"].y
		from = hit["position"] + Vector3.DOWN * 0.01
	return -99.0


func _random_ops() -> Array:
	var all: Array = []
	var place := _look(PLACE)
	_gather(place, all)
	var folders := all.filter(func(thing: Dictionary) -> bool: return thing["kind"] in ["map", "place"])
	var hills := all.filter(func(thing: Dictionary) -> bool: return thing["kind"] == "heuvel" and thing["keys"].has("at"))
	var lines := all.filter(func(thing: Dictionary) -> bool: return thing["keys"].has("way"))
	var stood := all.filter(func(thing: Dictionary) -> bool: return thing["keys"].has("at"))
	var any: Dictionary = stood[_chance.randi() % stood.size()]
	var hill: Dictionary = hills[_chance.randi() % hills.size()]
	var into: Dictionary = folders[_chance.randi() % folders.size()]
	var spot := [snappedf(_chance.randf_range(-55, 55), 0.25), 0, snappedf(_chance.randf_range(-50, 50), 0.25)]
	match _chance.randi() % 13:
		0: return [{"op": "set", "at": int(any["id"]), "key": "at", "value": [spot[0], any["keys"]["at"][1], spot[2]]}]
		1: return [{"op": "set", "at": int(hill["id"]), "key": "at", "value": spot}]
		2: return [{"op": "set", "at": int(hill["id"]), "key": "radius", "value": snappedf(_chance.randf_range(8, 16), 0.1)}, {"op": "set", "at": int(hill["id"]), "key": "height", "value": 1.0 + _chance.randi() % 4}]
		3:
			var line: Dictionary = lines[_chance.randi() % lines.size()]
			var way: Array = (line["keys"]["way"] as Array).duplicate(true)
			var index := _chance.randi() % way.size()
			way[index][0] += float(_chance.randi() % 7 - 3)
			way[index][2] += float(_chance.randi() % 7 - 3)
			return [{"op": "set", "at": int(line["id"]), "key": "way", "value": way}]
		4: return [{"op": "add", "in": int(into["id"]), "text": "(model  model den  at [%s 1 %s]  yaw %d)" % [spot[0], spot[2], _chance.randi() % 180]}]
		5: return [{"op": "add", "in": int(into["id"]), "index": 0, "text": "(heuvel  at [%s 0 %s]  radius 9.0  height 1.5)" % [spot[0], spot[2]]}]
		6: return [{"op": "add", "in": int(into["id"]), "text": "(toetshoek  at [%s 2 %s]  high %s)" % [spot[0], spot[2], 1.0 + _chance.randi() % 3]}]
		7: return [{"op": "remove", "at": int(any["id"])}]
		8: return [{"op": "move", "at": int(any["id"]), "in": int(into["id"])}]
		9: return [{"op": "name", "at": int(any["id"]), "name": "N%d" % _chance.randi()}]
		10: return [{"op": "set", "at": int(any["id"]), "key": "yaw", "value": _chance.randi() % 170}]
		11: return [{"op": "file", "path": PREFAB, "text": "(prefab toetshoek [high 2.0]\n  (blok \"Muur\"  at [0 1 0]  size [%d high 1])\n  (blok \"Hoek\"  at [3 1 0]  size [1 high 1]))\n" % (2 + _chance.randi() % 5)}]
	return []


func _gather(thing: Dictionary, into: Array) -> void:
	into.append(thing)
	for part: Dictionary in thing["parts"]:
		if not part["kind"] in ["vorm", "veennacht"]:
			_gather(part, into)


## All that is there, a row for each node, and what a ray and the ground say.
func _state() -> PackedStringArray:
	var rows := PackedStringArray()
	_rows_of(_world.follower.root, "", rows)
	for x in range(-60, 61, 4):
		for z in range(-56, 57, 4):
			rows.append("%d %d ground %.4f solid %.4f" % [x, z, _world.follower.ground_at(Vector3(x, 0.0, z)), _ray(Vector2(x, z))])
	return rows


func _rows_of(node: Node, path: String, rows: PackedStringArray) -> void:
	# What has no name of its own gets a number behind that of its kind, in the order in
	# which they came: that may differ.
	var here := "%s/%s" % [path, str(node.name).rstrip("0123456789") if not str(node.name).begins_with("@") else node.get_class()]
	var row := "%s %s" % [here, node.get_class()]
	if node is Node3D:
		row += " %s %s" % [(node as Node3D).transform, (node as Node3D).visible]
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		row += " mesh %d" % _mesh_hash((node as MeshInstance3D).mesh)
	if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		row += " many %d %d" % [(node as MultiMeshInstance3D).multimesh.instance_count, hash((node as MultiMeshInstance3D).multimesh.buffer)]
	if node is CollisionShape3D and (node as CollisionShape3D).shape != null:
		row += " shape %d" % hash(_values((node as CollisionShape3D).shape))
	if node is Path3D and (node as Path3D).curve != null:
		row += " curve %d" % hash((node as Path3D).curve.get_baked_points())
	if node.get_script() != null and not node is Light3D:      # a fire flickers
		row += " keys %d" % hash(_values(node))
	rows.append(row)
	for child in node.get_children(true):
		_rows_of(child, here, rows)


func _values(of: Object) -> String:
	var said := ""
	for property in of.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_STORAGE and not property["type"] in [TYPE_OBJECT, TYPE_ARRAY, TYPE_NODE_PATH] and property["name"] != "name":
			said += "%s %s\n" % [property["name"], of.get(property["name"])]
	return said


static func _mesh_hash(mesh: Mesh) -> int:
	var all: Array = []
	for surface in mesh.get_surface_count():
		all.append(mesh.surface_get_arrays(surface))
	return hash(all)


func _on_ground(point: Array) -> Vector3:
	return Vector3(point[0], maxf(float(point[1]), _world.follower.ground_at(Vector3(point[0], 0.0, point[2]))), point[2])


# --- helpers ---------------------------------------------------------------

## Blocks of 2 metres at these places, by the friend.
func _blocks(places: Array) -> Array[int]:
	var made := _must(places.map(func(at: Array) -> Dictionary:
		return {"op": "add", "in": PLACE, "text": "(blok  at [%s %s %s]  size [2 2 2])" % at}))
	await _settle()
	var ids: Array[int] = []
	ids.assign((made["ids"] as Array).map(func(one: float) -> int: return int(one)))
	return ids


func _thing(id: int) -> Dictionary:
	return _world.follower.builder.thing_of(id)


func _at(id: int) -> Array:
	return _thing(id)["keys"].get("at", [0.0, 0.0, 0.0])


func _seen(at: Vector3) -> Vector2:
	return _world.eye.unproject_position(at)


func _first(at: Vector2) -> int:
	var met := _world.under(at)
	return met[0] if not met.is_empty() else 0


## The nine numbers of a handle, or none.
func _handle(kind: int, index: int) -> PackedFloat64Array:
	var all: PackedFloat64Array = _world.grips.handles()
	for at in range(0, all.size(), 9):
		if int(all[at]) == kind and int(all[at + 1]) == index:
			return all.slice(at, at + 9)
	return PackedFloat64Array()



func _expect(good: bool, what: String) -> void:
	if not good:
		_failed += 1
	print("[werkbank] %s %s" % ["ok  " if good else "FAIL", what])


func _ask(request: Dictionary, who := "vriend") -> Dictionary:
	var got: Array = []
	_workshop.ask(JSON.stringify(request), func(text: String) -> void: got.append(JSON.parse_string(text)), who)
	return got[0] if not got.is_empty() else {}


func _must(ops: Array) -> Dictionary:
	var answer := _ask({"do": "change", "ops": ops})
	_expect(answer.get("ok", false), "change %s%s" % [str(ops).left(90), " : " + str(answer["why"]) if answer.has("why") else ""])
	return answer


## Everybody takes back what they did themselves: "" for what the hand in this test did.
func _must_undo(who := "vriend") -> void:
	var answer := _ask({"do": "undo"}, who)
	if not answer.get("ok", false):
		_expect(false, "undo: %s" % answer.get("why", ""))


func _look(at: String) -> Dictionary:
	return _ask({"do": "look", "at": at}).get("thing", {})


func _keys(at: String) -> Dictionary:
	return _look(at).get("keys", {})


func _id(at: String) -> int:
	return int(_look(at).get("id", 0))


## Until the ground, and what lies on it, is as the document says.
func _settle() -> void:
	for _frame in 4:
		await get_tree().process_frame
		await get_tree().physics_frame
	while _world.follower.root != null and not _world.follower.is_settled():
		await get_tree().process_frame
	await get_tree().physics_frame


## How high the first solid thing lies, seen from above.
func _ray(at: Vector2) -> float:
	var hit: Dictionary = ctx.physics.ray(Vector3(at.x, 60.0, at.y), Vector3(at.x, -20.0, at.y))
	return hit["position"].y if not hit.is_empty() else -99.0


func _heights() -> PackedFloat64Array:
	var all := PackedFloat64Array([_ray(Vector2(-50.0, 14.0))])
	for x in range(-60, 61, 5):
		for z in range(-55, 56, 5):
			all.append(_ray(Vector2(x, z)))
	return all


static func _other(a: PackedFloat64Array, b: PackedFloat64Array) -> int:
	var count := 0
	for index in a.size():
		count += 1 if absf(a[index] - b[index]) > 0.001 else 0
	return count


## What the meshes of the ground are, with their paint.
func _paint() -> int:
	var all: Array = []
	for field in _world.follower.fields():
		for child in field.get_children(true):
			if child is MeshInstance3D:
				all.append(_mesh_hash((child as MeshInstance3D).mesh))
	return hash(all)


# --- a hand on the mouse ---------------------------------------------------

func _send(event: InputEvent) -> void:
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = at - _hand_at
	event.shift_pressed = _shift
	event.ctrl_pressed = _ctrl
	_hand_at = at
	await _send(event)


func _button(at: Vector2, pressed: bool, twice := false, which := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = which
	event.pressed = pressed
	event.double_click = twice
	event.shift_pressed = _shift
	event.ctrl_pressed = _ctrl
	await _send(event)


func _click(at: Vector2, twice := false) -> void:
	await _move(at)
	await _button(at, true, twice)
	await _button(at, false)


func _drag(from: Vector2, to: Vector2) -> void:
	var track := PackedVector2Array()
	for step in 7:
		track.append(from.lerp(to, step / 6.0))
	await _pull_along(track)


func _pull_along(track: PackedVector2Array) -> void:
	await _move(track[0])
	await _button(track[0], true)
	for at in track:
		await _move(at)
	await _button(track[-1], false)
	await _settle()


func _press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	await _send(event)
