extends SceneTree
## What bouwer.gd makes of wereld/: the campaign against the resource that the game reads,
## and the builder's own changes, one key, a move, a new thing and one that goes, against a
## level built anew.
## Prints WERELD_SCENES PASS or FAIL: why.
##
##   godot --headless --path . --script res://tests/wereld_scenes.gd

const Lezer = preload("res://tests/wereld_lezer.gd")
const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Vergelijk = preload("res://tests/wereld_vergelijk.gd")

const RULESETS: PackedStringArray = ["duinen", "korpshuis", "muziekkamer", "proefbaan", "stroe", "wiron"]

var _reader := Lezer.new()
var _problems: PackedStringArray = []
var _kinds: Array


func _initialize() -> void:
	_kinds = json(_reader.read_kinds("res://wereld/soorten.slarp"))
	_reader.read_folder("res://wereld")
	_problems.append_array(_reader.problems)
	_check_campaign()
	_check_changes()
	_check_prefab()
	print("WERELD_SCENES PASS" if _problems.is_empty() else "WERELD_SCENES FAIL: " + "; ".join(_problems.slice(0, 12)))
	quit(0 if _problems.is_empty() else 1)


## As it comes in from SlarpWorkshop: only what JSON has.
static func json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", false, true))


static func part_of(thing: Dictionary, kind: String) -> Dictionary:
	for part: Dictionary in thing["parts"]:
		if part["kind"] == kind:
			return part
	return {}


func _check_campaign() -> void:
	var levels := {}
	for name in RULESETS:
		levels[name] = json(_reader.level(name))
	var made := Bouwer.new(_kinds).campaign(json(_reader.made("veldtochten/wiron/veldtocht")), levels)
	var there := load("res://veldtochten/wiron.tres")
	# In the document a level has a name; the scene of its ruleset goes.
	made.set(&"hub", "res://rulesets/%s.tscn" % made.get(&"hub"))
	for chapter: Resource in made.get(&"chapters"):
		chapter.set(&"ruleset", "res://rulesets/%s.tscn" % chapter.get(&"ruleset"))
	var check := Vergelijk.new()
	check.except["veldtocht.resource_path"] = true
	check.except["veldtocht.resource_scene_unique_id"] = true
	check.objects(there, made, "veldtocht")
	_problems.append_array(check.problems)
	print("[wereld] campaign: %d values, greatest difference %.6f, %d wrong" % [check.values, check.worst, check.problems.size()])


## What the builder changes one by one is the same as what it builds at once.
func _check_changes() -> void:
	var level: Dictionary = json(_reader.level("stroe"))
	var builder := Bouwer.new(_kinds)
	var place := builder.build(part_of(level, "place")) as Node
	var land := place.get_node("Land")
	var hill := land.get_node("Westdonk")
	var id := builder.id_of(hill)
	_expect(id > 0 and builder.node_of(id) == hill, "the ids and the nodes do not find each other")
	builder.set_key(id, "radius", 9)
	builder.set_key(id, "yaw", 30)
	_expect(hill.get(&"radius") == 9.0 and absf((hill as Node3D).rotation_degrees.y - 30.0) < 0.001, "a key does not change")
	builder.set_key(id, "radius", null)
	_expect(hill.get(&"radius") == 12.0, "null does not give the default back")
	builder.set_key(id, "radius", 12.5)
	builder.set_key(id, "yaw", null)
	builder.rename(id, "Elders")
	_expect(hill.name == &"Elders", "a name does not change")
	builder.rename(id, "Westdonk")
	var roads := builder.id_of(place.get_node("Wegen"))
	var was := hill.get_index()
	builder.move(id, roads, 1)
	_expect(hill.get_parent().name == &"Wegen" and hill.get_index() == 1 and hill.owner == place, "a thing does not move")
	builder.move(id, builder.id_of(land), was)
	var made := builder.build({"id": 900001, "kind": "heuvel", "name": "Nieuw", "keys": {"at": [1.0, 2.0, 3.0]}, "parts": []}, land, 2) as Node
	_expect(made.get_index() == 2 and made.owner == place, "a new thing does not stand where it should")
	builder.remove(900001)
	_expect(builder.node_of(900001) == null and land.get_node_or_null("Nieuw") == null, "a thing does not go")
	var rules := builder.build(part_of(level, "rules")) as Node
	var waves := rules.get_node("golven")
	var wave := (waves.get(&"waves") as Array)[1] as Resource
	var wave_id := builder.id_of(wave)
	builder.set_key(wave_id, "hp_scale", 7.5)
	_expect(wave.get(&"hp_scale") == 7.5, "a number of a wave does not change")
	builder.move(wave_id, builder.id_of(waves), 0)
	_expect((waves.get(&"waves") as Array)[0] == wave, "a wave does not move")
	builder.remove(wave_id)
	_expect((waves.get(&"waves") as Array).size() == 5, "a wave does not go")
	rules.free()
	var again := Bouwer.new(_kinds).build(part_of(json(_reader.level("stroe")), "place")) as Node
	var check := Vergelijk.new()
	check.trees(again, place)
	for problem in check.problems:
		_problems.append("after changes and back: " + problem)
	print("[wereld] changes and back: %d nodes, %d wrong" % [check.nodes, check.problems.size()])
	again.free()
	place.free()


## A prefab in a prefab, with a number that goes through both.
func _check_prefab() -> void:
	var reader := Lezer.new()
	reader.files["kist/duo"] = reader.read_text("(prefab duo [high 3.0]\n  (heuvel \"Een\"  height high)  ; a hill\n  (heuvel \"Twee\"  at [4 0 0]  height 2.0))")[0]
	reader.files["kist/vier"] = reader.read_text("(prefab vier [top 5.0]\n  (duo \"Links\"  high top)\n  (duo \"Rechts\"  at [0 0 9]  yaw 90))")[0]
	reader.files["plek"] = reader.read_text("(prefab plek\n  (vier \"A\"  at [10 0 0]  top 6.5)\n  (vier \"B\"))")[0]
	var thing: Dictionary = json(reader.made("plek"))
	thing["kind"] = "map"
	var built := Bouwer.new(_kinds).build(thing) as Node3D
	_expect(reader.problems.is_empty(), str(reader.problems))
	_expect(built.get_node("A/Links/Een").get(&"height") == 6.5 and built.get_node("B/Links/Een").get(&"height") == 5.0
			and built.get_node("A/Rechts/Een").get(&"height") == 3.0, "the numbers of a prefab do not go through")
	var twee := built.get_node("A/Rechts/Twee") as Node3D
	var at := (built.get_node("A") as Node3D).transform * (built.get_node("A/Rechts") as Node3D).transform * twee.position
	_expect(at.is_equal_approx(Vector3(10, 0, 5)), "a part of a prefab stands at %s" % at)
	reader.files["plek"] = reader.read_text("(prefab plek (plek))")[0]
	reader.made("plek")
	_expect(not reader.problems.is_empty(), "a prefab may hold itself")
	built.free()


func _expect(good: bool, problem: String) -> void:
	if not good:
		_problems.append(problem)
