extends "res://core/module.gd"
## Checks that a kolver's doll takes shape as its player takes nodes and wears its
## player's hat (offline host):
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/oefenbaan.tscn \
##       --with=ambachten:res://modules/ambachten/ambachten.tscn \
##       --with=aanwas:res://modules/aanwas/aanwas.tscn \
##       --with=hoeden:res://modules/hoeden/hoeden.tscn \
##       --with=test:res://tests/pop_module.gd --hoeden-bestand=geen
##
## A new player's doll is a blank of bare wood with the first hat. Another hat
## and another face can be asked for, a hat that does not exist cannot. A
## class's figure keeps hat and face and brings its tool. A level gained
## changes nothing on the doll; a node taken of the web does, through the real
## progress service: how many decides what the figure's scene plans for it
## (parts, paint) and how far its build is its own, which ones decide its
## trimmings and accents. Every node shows something the doll knows and every
## big one a trimming no other node has; two branches make two looks, and a
## node of another class's arm brings something of that arm. Another class
## takes it all back, another figure of the same player shows it all at once.
## The same face makes the same doll and another face another. Nothing of it
## raises an engine error.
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
		# Jolt says this now and then on a busy machine, then waits and goes on.
		if function == "CreateJob":
			return
		heard.append("%s: %s" % [function, rationale if rationale != "" else code])


var _failed := false
var _ears := Ears.new()
var _me := 0
var _kolver: Node3D
var _changes: Array[Dictionary] = []
var _web: Groeiweb


func _module_setup() -> void:
	OS.add_logger(_ears)
	ctx.bus.on(&"hat.changed", func(data: Dictionary) -> void: _changes.append(data))


func _module_start() -> void:
	var kolvers := ctx.service(&"kolvers")
	var hats := ctx.service(&"hats")
	var classes := ctx.service(&"classes")
	var progress := ctx.service(&"progress")
	_web = progress.get(&"web")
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
	_check(int(look["taken"]) == 0, "a new doll shows no nodes (%d)" % int(look["taken"]))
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

	# A class's figure keeps hat and face, and brings its tool.
	var blank := _figure()
	_check(_has_any(_look(), ["Mokerkop"]), "the Mepper's doll holds a hammer")
	classes.request_class("bouwkundige")
	await _wait(0.3)
	_check(_figure() != blank, "another class brings its own figure")
	look = _look()
	_check(int(look["face"]) == 4242 and _hat_on_head() == second, "which keeps face and hat (%d, %s)" % [int(look["face"]), _hat_on_head()])
	_check(_has_any(look, ["Blad"]) and not _has_any(look, ["Mokerkop", "Kolfkop"]), "and has the kit of its class only (%s)" % [look["parts"]])

	# Levels gained and not spent change nothing.
	var before := _state()
	await _grow_to(20, progress)
	_check(_state() == before, "twenty levels gained and no point spent leave the doll alone")
	_check(int(progress.points(_me)) >= 19, "while there are points to spend (%d)" % int(progress.points(_me)))

	# The first node taken shows, popping in.
	classes.request_class("mepper")
	await _wait(0.3)
	_check(int(_look()["taken"]) == 0, "the start of a class is given, not taken")
	progress.request_web_node("vaste_hand")
	await _wait(0.1)
	var midway := float((_look()["accent"] as Dictionary)["BovenL"])
	await _wait(1.0)
	look = _look()
	_check(int(look["taken"]) == 1 and _has_any(look, ["Neus"]) and (look["painted"] as Array).has("huid"), "the first node taken gives it a nose and a skin (%s, %s)" % [look["parts"], look["painted"]])
	_check(midway < 1.08 and is_equal_approx(float((look["accent"] as Dictionary)["BovenL"]), 1.08), "its arms flow thicker (%.3f, then %.3f)" % [midway, float((look["accent"] as Dictionary)["BovenL"])])
	_check(_not_as_planned(look).is_empty(), "it shows what its scene and its nodes say, no more (%s)" % [_not_as_planned(look)])
	_check(float(look["own"]) > 0.0 and float(look["own"]) < 1.0, "its build is on its way (%.2f)" % float(look["own"]))

	# Two branches of one class: as many nodes, two looks.
	await _take(_web.route("mepper", "drieling"), progress)
	var one := _look()
	_check(_has_any(one, ["Kogelrek"]) and not _has_any(one, ["Ketel"]), "one way out ends in a rack of cannonballs on the back (%s)" % [one["parts"]])
	_check(_not_as_planned(one).is_empty(), "and shows what it should (%s)" % [_not_as_planned(one)])

	# Another class gives every point back, and the doll goes back with it.
	classes.request_class("bouwkundige")
	await _wait(0.5)
	look = _look()
	_check(int(look["taken"]) == 0 and not _has_any(look, ["Kogelrek", "Neus"]) and (look["painted"] as Array).is_empty() and is_zero_approx(float(look["own"])), "another class makes it a blank again (%s)" % [look["parts"]])
	_check(is_equal_approx(float((look["accent"] as Dictionary)["BovenL"]), 1.0), "with a blank's arms")
	_check(int(look["face"]) == 4242 and _hat_on_head() == second, "hat and face stay (%d, %s)" % [int(look["face"]), _hat_on_head()])
	classes.request_class("mepper")
	await _wait(0.3)
	# As many nodes another way: all of it, and the beginning of a third.
	var other_way: Array[String] = _web.route("mepper", "stoommoker")
	for id in _web.route("mepper", "koopmansgeest"):
		if other_way.size() < int(one["taken"]) and not other_way.has(id):
			other_way.append(id)
	await _take(other_way, progress)
	var two := _look()
	_check(int(one["taken"]) == int(two["taken"]) and one["painted"] == two["painted"] and is_equal_approx(float(one["own"]), float(two["own"])), "another branch as long shapes the doll as far")
	_check(_has_any(two, ["Ketel"]) and not _has_any(two, ["Kogelrek"]), "but dresses it otherwise (%s)" % [two["parts"]])
	_check(one["accent"] != two["accent"], "and builds it otherwise")

	# Over the bridge into another arm.
	await _take(_web.route("mepper", "koopmansgeest"), progress)
	look = _look()
	_check(_has_any(look, ["Buidel"]) and _has_any(look, ["Ketel"]) and _has_any(look, ["Mokerkop"]), "a Mepper who crosses into the Bouwkundige's part gets a purse and keeps the rest (%s)" % [look["parts"]])
	var mouths := 0
	for mouth in MOUTHS:
		mouths += 1 if _has_any(look, [mouth]) else 0
	_check(mouths == 1, "a doll has one mouth (%d)" % mouths)
	var whole := int(_figure().get(&"own_shape_at"))
	_check(int(look["taken"]) >= whole and is_equal_approx(float(look["own"]), 1.0), "with %d nodes its build is its own (%.2f)" % [int(look["taken"]), float(look["own"])])
	_check(_not_as_planned(look).is_empty(), "and it shows what it should (%s)" % [_not_as_planned(look)])
	_check(_hat_on_head() == second, "the hat stays on while it grows")

	# The match gives this kolver another figure: it shows all of it at once.
	var kept := _state()
	kolvers.set_look(_me, load("res://modules/kolvers/figuren/mepper.tscn"))
	_check(_state() == kept, "a new figure of the same player shows the same at once")

	# Every node of the web.
	var unknown: Array[String] = []
	var plain: Array[String] = []
	var trimmings: Dictionary = _figure().get(&"trimmings")
	var accents: Dictionary = _figure().get(&"accents")
	for knoop in _web.nodes:
		if knoop.size == "start":
			continue
		if knoop.shows.is_empty():
			plain.append(knoop.id)
		for dress: String in knoop.shows:
			if not trimmings.has(dress) and not accents.has(dress):
				unknown.append("%s: %s" % [knoop.id, dress])
		if knoop.size == "groot":
			var own := knoop.shows.keys().filter(func(dress: String) -> bool:
				return trimmings.has(dress) and _web.nodes.all(func(other: Webknoop) -> bool: return other == knoop or not other.shows.has(dress)))
			if own.is_empty():
				plain.append(knoop.id)
	_check(unknown.is_empty(), "the doll knows everything the web can show (%s)" % [unknown])
	_check(plain.is_empty(), "every node shows something, a big one something of its own (%s)" % [plain])
	var missing: Array[String] = []
	for dress: String in trimmings:
		for part: String in trimmings[dress]:
			if _figure().find_child(part, true, false) == null:
				missing.append(part)
	_check(missing.is_empty(), "the model has every trimming (%s)" % [missing])
	_check(_ears.heard.is_empty(), "growing raises no error (%s)" % [_ears.heard])

	# The same face makes the same doll, another face another.
	var twin := await _doll({"taken": whole, "face": 4242})
	var other := await _doll({"taken": whole, "face": 4243})
	var blank_doll := await _doll({"taken": 0, "face": 4242})
	_check(_same(twin, _figure()), "the same face makes the same doll")
	_check(not _same(twin, other), "another face makes another doll")
	_check(not _same(twin, blank_doll), "a doll's own build is not the blank's")
	var blank_other := await _doll({"taken": 0, "face": 4243})
	_check(_same(blank_doll, blank_other), "every blank has the same build")
	for doll: Node in [twin, other, blank_doll, blank_other]:
		doll.queue_free()

	# A new match: a blank again, with the hat.
	ctx.bus.emit(&"match.reset", {})
	await _wait(0.5)
	look = _look()
	_check(int(look["taken"]) == 0 and not _has_any(look, ["Neus", "Buidel", "EpauletL"]) and (look["painted"] as Array).is_empty(), "match.reset makes it a blank again (%d nodes, %s)" % [int(look["taken"]), look["parts"]])
	_check(hats.hat_of(_me) == second and _hat_on_head() == second, "with its hat on (%s)" % _hat_on_head())
	_check(_ears.heard.is_empty(), "none of it raised an error (%s)" % [_ears.heard])
	_finish()


## Takes these nodes the way the book asks for them, and gives the doll time.
func _take(ids: Array[String], progress: Object) -> void:
	for id in ids:
		progress.request_web_node(id)
		await _wait(0.1)
	await _wait(1.0)
	var held: Array[String] = []
	for node: Dictionary in progress.web_nodes(_me):
		if node["taken"]:
			held.append(node["id"])
	_check(ids.all(func(id: String) -> bool: return held.has(id)), "the player takes %s" % ", ".join(ids))


## Everything of the doll that could change: what look() says and where every
## part stands.
func _state() -> Dictionary:
	var state := _look()
	state.erase("hat")
	for part in _figure().find_children("*", "MeshInstance3D", true, false):
		state[str(part.name)] = [(part as Node3D).visible, (part as Node3D).transform]
	return state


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


## What the doll shows that is not planned for its player, and what is planned
## that it does not show: `appears_at` and `painted_at` of pop.gd for how many
## nodes they took, `trimmings` for which, and `kit`. The mouth and the
## moustache depend on the face and are left out.
func _not_as_planned(look: Dictionary) -> Array[String]:
	var figure := _figure()
	var held: Array[String] = []
	for node: Dictionary in ctx.service(&"progress").web_nodes(_me):
		if node["taken"] and node["size"] != "start":
			held.append(node["id"])
	var plan := {}
	var appears_at: Dictionary = figure.get(&"appears_at")
	for part: String in appears_at:
		plan[part] = int(appears_at[part]) > 0 and held.size() >= int(appears_at[part])
	var trimmings: Dictionary = figure.get(&"trimmings")
	for dress: String in trimmings:
		var lent := _web.nodes.any(func(knoop: Webknoop) -> bool: return held.has(knoop.id) and knoop.shows.has(dress))
		for part: String in trimmings[dress]:
			plan[part] = lent
	for part: String in figure.get(&"kit"):
		plan[part] = true
	var wrong: Array[String] = []
	for part: String in plan:
		if part != "Mond" and part != "Snor" and plan[part] != (look["parts"] as Array).has(part):
			wrong.append(part)
	var paint_plan: Dictionary = figure.get(&"painted_at")
	for paint: String in paint_plan:
		if (held.size() >= int(paint_plan[paint])) != (look["painted"] as Array).has(paint):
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
