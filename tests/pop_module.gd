extends "res://core/module.gd"
## Checks that a kolver's doll takes shape as its player grows and wears its
## player's hat (offline host):
##
##   godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
##       --level=res://tests/kaasmarkt_baan.tscn \
##       --with=ambachten:res://modules/ambachten/ambachten.tscn \
##       --with=aanwas:res://modules/aanwas/aanwas.tscn \
##       --with=hoeden:res://modules/hoeden/hoeden.tscn \
##       --with=test:res://tests/pop_module.gd --hoeden-bestand=geen
##
## A new player's doll is a blank of bare wood with the first hat. Another hat
## and another face can be asked for, a hat that does not exist cannot. A
## class's figure keeps hat and face and brings its kit. Levels bring what
## the figure's scene plans for them (parts, paint) and the doll's own build,
## whole at its `own_shape_level`; the same face makes the same
## doll and another face another. Nothing of it raises an engine error.
## match.reset makes it a blank again, hat on.
## tests/hoeden_net.sh checks hats between players and the file that keeps a
## player's choice.
## Prints POP PASS or POP FAIL and exits 0 or 1.

const FIGURE := "Rig/Lijf/Figuur"
const DOLL := "res://modules/kolvers/figuren/pop.tscn"
const HEAD := "Kolver/Heup/Rug/Nek/Kop"
const NOSE := "Kolver/Heup/Rug/Nek/Kop/Neus"
const MOUTHS: Array[String] = ["Mond1", "Mond2", "Mond3", "Mond4"]

## Hears what the engine complains of, so a doll that errs fails the test.
class Ears extends Logger:
	var heard: Array[String] = []

	func _log_error(function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		heard.append("%s: %s" % [function, rationale if rationale != "" else code])


var _failed := false
var _ears := Ears.new()
var _me := 0
var _kolver: Node3D
var _changes: Array[Dictionary] = []


func _module_setup() -> void:
	OS.add_logger(_ears)
	ctx.bus.on(&"hat.changed", func(data: Dictionary) -> void: _changes.append(data))


func _module_start() -> void:
	var kolvers := ctx.service(&"kolvers")
	var hats := ctx.service(&"hats")
	var classes := ctx.service(&"classes")
	var progress := ctx.service(&"progress")
	_me = ctx.net.local_id()
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_kolver = kolvers.local_kolver()
	await _wait(0.2)

	# A blank with the first hat.
	var kinds: Array = hats.kinds()
	_check(kinds.size() >= 6, "there is a hat for each of six players (%d)" % kinds.size())
	var first := str(kinds[0]["id"])
	var second := str(kinds[1]["id"])
	_check(_figure() != null and _figure().has_method(&"look"), "the kolver's figure is a doll")
	if _figure() == null:
		return _finish()
	var look := _look()
	_check(int(look["level"]) == 1, "a new doll is of level 1 (%d)" % int(look["level"]))
	_check(not _has_any(look, ["Neus", "OogL", "OogR", "Haar", "Knopen"] + MOUTHS), "a blank has no face (%s)" % [look["parts"]])
	_check((look["painted"] as Array).is_empty(), "a blank is bare wood (%s)" % [look["painted"]])
	_check(is_zero_approx(float(look["own"])), "a blank has the build of every blank (%.2f)" % float(look["own"]))
	_check(hats.hat_of(_me) == first, "a new player gets the first hat (%s)" % hats.hat_of(_me))
	_check(_hat_on_head() == first, "the doll wears it (%s)" % _hat_on_head())
	_check(hats.face_of(_me) != 0, "a new player gets a face")
	_check(_worn_by(first) == _me, "the hat rack knows who wears it")

	# Another hat, a hat there is not, another face.
	hats.request_hat(second)
	await _wait(0.2)
	_check(hats.hat_of(_me) == second, "another hat is given when asked (%s)" % hats.hat_of(_me))
	_check(_hat_on_head() == second and _hats_on_head() == 1, "the doll wears the new one, and only that (%s, %d)" % [_hat_on_head(), _hats_on_head()])
	_check(_worn_by(first) == 0, "the old hat is free again")
	hats.request_hat("geen_hoed")
	await _wait(0.2)
	_check(hats.hat_of(_me) == second, "a hat there is not changes nothing (%s)" % hats.hat_of(_me))
	hats.request_face(4242)
	await _wait(0.2)
	_check(hats.face_of(_me) == 4242 and int(_look()["face"]) == 4242, "another face is given when asked (%d, doll %d)" % [hats.face_of(_me), int(_look()["face"])])
	hats.request_face(0)
	await _wait(0.2)
	_check(hats.face_of(_me) == 4242, "no face is not a face")
	var last: Dictionary = _changes.back() if not _changes.is_empty() else {}
	_check(last.get("peer") == _me and last.get("hat") == second and last.get("face") == 4242, "hat.changed tells it (%s)" % [last])

	# A class's figure keeps hat and face, and brings its kit.
	var blank := _figure()
	_check(_has_any(_look(), ["Mokerkop"]), "the Mepper's doll holds a hammer")
	classes.request_class("bouwkundige")
	await _wait(0.3)
	_check(_figure() != blank, "another class brings its own figure")
	look = _look()
	_check(int(look["face"]) == 4242 and _hat_on_head() == second, "which keeps face and hat (%d, %s)" % [int(look["face"]), _hat_on_head()])
	_check(_has_any(look, ["Blad"]) and not _has_any(look, ["Mokerkop", "Kolfkop"]), "and has the kit of its class only (%s)" % [look["parts"]])

	# The first level gained shows already.
	var shown_before := (look["parts"] as Array).size() + (look["painted"] as Array).size()
	await _grow_to(2, progress)
	look = _look()
	_check(int(look["level"]) == 2, "the doll follows its player's level (%d)" % int(look["level"]))
	_check((look["parts"] as Array).size() + (look["painted"] as Array).size() > shown_before, "the first level gained brings something (%s, %s)" % [look["parts"], look["painted"]])
	_check(_not_as_planned(look).is_empty(), "at level 2 it shows what its scene says, no more (%s)" % [_not_as_planned(look)])
	_check(float(look["own"]) > 0.0 and float(look["own"]) < 1.0, "its build is on its way (%.2f)" % float(look["own"]))

	# At the level of its own shape: its own doll.
	var grown := int(_figure().get(&"own_shape_level"))
	await _grow_to(grown, progress)
	look = _look()
	var mouths := 0
	for mouth in MOUTHS:
		mouths += 1 if _has_any(look, [mouth]) else 0
	_check(mouths == 1, "a doll has one mouth (%d)" % mouths)
	_check(_has_any(look, ["Neus"]) and _has_any(look, ["OogL"]) and (look["painted"] as Array).has("jas"), "at level %d it has a face and a painted coat (%s, %s)" % [grown, look["parts"], look["painted"]])
	_check(_not_as_planned(look).is_empty(), "and shows what its scene says, no more (%s)" % [_not_as_planned(look)])
	_check(is_equal_approx(float(look["own"]), 1.0), "its build is its own (%.2f)" % float(look["own"]))
	_check(_hat_on_head() == second, "the hat stays on while it grows")

	# Past everything the scene plans: levels that bring nothing new.
	var done := grown
	for plan: Dictionary in [_figure().get(&"appears_at"), _figure().get(&"kit"), _figure().get(&"painted_at")]:
		for at: int in plan.values():
			done = maxi(done, at)
	await _grow_to(done + 1, progress)
	look = _look()
	_check(_not_as_planned(look).is_empty(), "at level %d it is all there (%s)" % [done + 1, _not_as_planned(look)])
	_check(_ears.heard.is_empty(), "growing raises no error, also when a level brings nothing (%s)" % [_ears.heard])

	# The same face makes the same doll, another face another.
	var twin := await _doll({"level": grown, "face": 4242})
	var other := await _doll({"level": grown, "face": 4243})
	var blank_doll := await _doll({"level": 1, "face": 4242})
	_check(_same(twin, _figure()), "the same face makes the same doll")
	_check(not _same(twin, other), "another face makes another doll")
	_check(not _same(twin, blank_doll), "a doll's own build is not the blank's")
	var blank_other := await _doll({"level": 1, "face": 4243})
	_check(_same(blank_doll, blank_other), "every blank has the same build")
	for doll: Node in [twin, other, blank_doll, blank_other]:
		doll.queue_free()

	# A new match: a blank again, with the hat.
	ctx.bus.emit(&"match.reset", {})
	await _wait(0.5)
	look = _look()
	_check(int(look["level"]) == 1 and not _has_any(look, ["Neus"]) and (look["painted"] as Array).is_empty(), "match.reset makes it a blank again (level %d, %s)" % [int(look["level"]), look["parts"]])
	_check(hats.hat_of(_me) == second and _hat_on_head() == second, "with its hat on (%s)" % _hat_on_head())
	_finish()


## Experience until the player is of `level`, then time for the doll to change.
func _grow_to(level: int, progress: Object) -> void:
	for attempt in 1200:
		if int(progress.level(_me)) >= level:
			break
		ctx.bus.emit(&"tower.built", {"by": _me, "pos": Vector3.ZERO})
		if attempt % 4 == 3:
			await _wait(0.3)
	await _wait(1.2)
	_check(int(progress.level(_me)) == level, "the player reaches level %d (%d)" % [level, int(progress.level(_me))])


## A doll of its own, beside the match, told `traits`.
func _doll(traits: Dictionary) -> Node3D:
	var doll := (load(DOLL) as PackedScene).instantiate() as Node3D
	add_child(doll)
	doll.call(&"show_traits", traits)
	await get_tree().process_frame
	return doll


## Whether two dolls have the same head and the same nose.
func _same(a: Node3D, b: Node3D) -> bool:
	for path: String in [HEAD, NOSE]:
		var one := a.get_node(path) as Node3D
		var two := b.get_node(path) as Node3D
		if not one.transform.is_equal_approx(two.transform):
			return false
	return true


## What the doll shows that its scene does not plan for its level, and what
## it plans that the doll does not show: `appears_at`, `kit` and `painted_at`
## of pop.gd. The mouth and the moustache depend on the face and are left out.
func _not_as_planned(look: Dictionary) -> Array[String]:
	var figure := _figure()
	var level := int(look["level"])
	var plan: Dictionary = (figure.get(&"appears_at") as Dictionary).duplicate()
	plan.merge(figure.get(&"kit") as Dictionary, true)
	var wrong: Array[String] = []
	for part: String in plan:
		if part == "Mond" or part == "Snor":
			continue
		var planned := int(plan[part]) > 0 and level >= int(plan[part])
		if planned != (look["parts"] as Array).has(part):
			wrong.append(part)
	var paint_plan: Dictionary = figure.get(&"painted_at")
	for paint: String in paint_plan:
		if (level >= int(paint_plan[paint])) != (look["painted"] as Array).has(paint):
			wrong.append(paint)
	return wrong


func _figure() -> Node3D:
	return _kolver.get_node_or_null(FIGURE) as Node3D


func _look() -> Dictionary:
	return _figure().call(&"look")


func _has_any(look: Dictionary, parts: Array) -> bool:
	for part: String in parts:
		if (look["parts"] as Array).has(part):
			return true
	return false


## The id of the hat the doll wears, from the model it is made of, or "".
func _hat_on_head() -> String:
	var hat := _look().get("hat") as Node
	if hat == null:
		return ""
	return hat.scene_file_path.get_file().get_basename().trim_prefix("hoed_")


func _hats_on_head() -> int:
	var count := 0
	for node in _figure().find_children("Hoed*", "Node3D", true, false):
		count += 1 if not node.is_queued_for_deletion() and node.get_parent().name == "Nek" else 0
	return count


func _worn_by(hat: String) -> int:
	for kind: Dictionary in ctx.service(&"hats").kinds():
		if kind["id"] == hat:
			return int(kind["worn_by"])
	return -1


func _check(ok: bool, what: String) -> void:
	print("[pop] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed = true


func _finish() -> void:
	OS.remove_logger(_ears)
	print("POP FAIL" if _failed else "POP PASS")
	get_tree().quit(1 if _failed else 0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
