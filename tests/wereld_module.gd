extends "res://core/module.gd"
## Plays a level twice in the same match: first as the scene in levels/, then as
## bouwer.gd makes it from wereld/, in its place. Asks both for the height of the
## ground on a grid, and the physics for what is solid on that grid, from above and
## from two sides, and compares. Then the match goes on for some seconds on the new
## one. Prints WERELD PASS or WERELD FAIL: why.
##
##   --ruleset=res://tests/oefenkaal.tscn --level=res://levels/stroe.tscn
##   --with=wereld:res://tests/wereld_module.gd

const Lezer = preload("res://tests/wereld_lezer.gd")
const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Scenes = preload("res://tests/wereld_scenes.gd")

const STEP := 1.0
const SLACK := 0.001
const SECONDS := 5

## Of two nodes with one name side by side Godot loses the first when they enter the
## tree. So the quay wall in the south of Wiron is not in the game; the document
## calls the other one KadeZuid2, and has them both.
const LOST := {"wiron": ["Muren/KadeZuid", "Muren/KadeZuid2"]}

var _problems: PackedStringArray = []
var _seen := false


func _module_setup() -> void:
	ctx.bus.on(&"arena.loaded", _on_loaded)


func _on_loaded(data: Dictionary) -> void:
	if _seen:
		return
	_seen = true
	await _ticks(10)
	var name := str(data["path"]).get_file().get_basename()
	var arena := ctx.service(&"arena") as Node
	var there: Node = arena.get(&"_level")
	var before := _ask(there)
	# It stays until the end: a kolver may still stand on its bog.
	arena.remove_child(there)
	await _ticks(3)
	var empty: PackedFloat64Array = ctx.physics.rays(before["ways"])
	var left := 0
	for index in range(0, empty.size(), 7):
		left += 1 if empty[index] >= 0.0 else 0
	_expect(left == 0, "%d rays still meet something when the level is gone" % left)

	var reader := Lezer.new()
	var kinds: Array = Scenes.json(reader.read_kinds("res://wereld/soorten.slarp"))
	reader.read_folder("res://wereld")
	var level: Dictionary = Scenes.json(reader.level(name))
	var began := Time.get_ticks_msec()
	# `--wereld-zelfde`: the scene once more, to see what the test itself is worth.
	var built := (load(data["path"]) as PackedScene).instantiate() if ctx.args.has("wereld-zelfde") \
			else Bouwer.new(kinds).build(Scenes.part_of(level, "place")) as Node
	built.name = before["name"]
	arena.add_child(built)
	arena.set(&"_level", built)
	print("[wereld] %s built from wereld/ in %d ms" % [name, Time.get_ticks_msec() - began])
	ctx.bus.emit(&"arena.loaded", data)
	await _ticks(10)
	_compare(name, before, _ask(built))
	await _ticks(60 * SECONDS)
	there.free()
	print("WERELD PASS" if _problems.is_empty() else "WERELD FAIL: " + "; ".join(_problems.slice(0, 12)))
	get_tree().quit(0 if _problems.is_empty() else 1)


## What a level is like: the ground of each field, and what a lot of rays meet.
func _ask(level: Node) -> Dictionary:
	var fields := []
	var half := Vector2(20, 20)
	for field in get_tree().get_nodes_in_group(&"veld"):
		if level.is_ancestor_of(field):
			fields.append(field)
			if field.get(&"solid"):
				half = half.max(Vector2(field.get(&"size")) / 2.0)
	var heights := PackedFloat64Array()
	var ways := PackedFloat64Array()
	var x := -half.x + 0.37
	while x < half.x:
		var z := -half.y + 0.21
		while z < half.y:
			for field: Node in fields:
				heights.append(field.ground_at(Vector3(x, 0, z)))
			ways.append_array([x, 90.0, z, x, -30.0, z])
			ways.append_array([x, 2.6, z, x + 6.0, 1.9, z + 2.0])
			ways.append_array([x, 7.1, z, x - 2.0, 6.0, z + 6.0])
			z += STEP
		x += STEP
	var hits: PackedFloat64Array = ctx.physics.rays(ways)
	var bodies: PackedStringArray = []
	for index in range(0, hits.size(), 7):
		var body: Node = ctx.physics.body_of(int(hits[index])) if hits[index] >= 0.0 else null
		# What a piece makes itself has a number for a name.
		bodies.append("" if body == null else str(level.get_path_to(body)).rstrip("0123456789") if str(body.name).begins_with("@")
				else str(level.get_path_to(body)))
	var solids := 0
	for shape in level.find_children("*", "CollisionShape3D", true, false):
		solids += 0 if (shape as CollisionShape3D).disabled else 1
	var markers := {}
	for group: StringName in [&"startplek", &"ader", &"pad", &"have", &"bouwverbod", &"vaste_grond", &"nestplek", &"sloot", &"landvorm"]:
		markers[group] = get_tree().get_nodes_in_group(group).filter(func(node: Node) -> bool: return level.is_ancestor_of(node)).map(func(node: Node) -> String: return str(level.get_path_to(node)))
	return {"fields": fields.size(), "name": level.name, "heights": heights, "ways": ways, "hits": hits, "bodies": bodies, "solids": solids, "markers": markers}


func _compare(name: String, a: Dictionary, b: Dictionary) -> void:
	_expect(a["heights"].size() == b["heights"].size(), "other fields")
	_expect(a["solids"] == b["solids"], "%d solid shapes, not %d" % [b["solids"], a["solids"]])
	for group: StringName in a["markers"]:
		var here: Array = b["markers"][group]
		if LOST.has(name):
			here = here.filter(func(path: String) -> bool: return path != LOST[name][0] + "/Stukken").map(
					func(path: String) -> String: return LOST[name][0] if path == LOST[name][1] else path)
		if a["markers"][group] != here:
			_problems.append("%s: %s, not %s" % [group, b["markers"][group], a["markers"][group]])
	var worst := 0.0
	var worst_index := 0
	for index in mini(a["heights"].size(), b["heights"].size()):
		var off := absf(a["heights"][index] - b["heights"][index])
		if off > worst:
			worst = off
			worst_index = index
		_expect(off <= SLACK, "the ground is %.4f m off" % off)
	var way: int = worst_index / int(a["fields"]) * 18
	print("[wereld] the ground differs most at x %.2f, z %.2f" % [a["ways"][way], a["ways"][way + 2]])
	var met := 0
	var others := 0
	var furthest := 0.0
	for index in a["bodies"].size():
		if a["bodies"][index] != "":
			met += 1
		if a["bodies"][index] != b["bodies"][index]:
			others += 1
			if others <= 3:
				print("[wereld] ray %d meets '%s', not '%s'" % [index, b["bodies"][index], a["bodies"][index]])
			continue
		for axis in 3:
			furthest = maxf(furthest, absf(a["hits"][index * 7 + 1 + axis] - b["hits"][index * 7 + 1 + axis]))
	_expect(met > 1000, "only %d rays met something" % met)
	_expect(others == 0, "%d of %d rays meet something else" % [others, a["bodies"].size()])
	_expect(furthest <= 0.01, "a ray ends %.4f m off" % furthest)
	print("[wereld] %s: %d heights, at most %.6f m apart; %d rays of which %d met something, %d other, at most %.6f m apart; %d solid shapes" % [
			name, a["heights"].size(), worst, a["bodies"].size(), met, others, furthest, a["solids"]])


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(good: bool, problem: String) -> void:
	if not good:
		_problems.append(problem)
