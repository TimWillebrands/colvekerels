extends "res://core/match.gd"
## A whole match out of wereld/: the modules of `rules` and the level of `place`,
## without a scene of rulesets/ or levels/. `--spel=stroe` says which.
##
##   --ruleset=res://tests/wereld_spel.tscn --spel=stroe --quit-after=10

const Lezer = preload("res://tests/wereld_lezer.gd")
const Bouwer = preload("res://modules/werkplaats/bouwer.gd")
const Scenes = preload("res://tests/wereld_scenes.gd")
const Arena = preload("res://tests/wereld_arena.gd")


func attach(context: Context, extras: Array = []) -> bool:
	var reader := Lezer.new()
	var kinds: Array = Scenes.json(reader.read_kinds("res://wereld/soorten.slarp"))
	reader.read_folder("res://wereld")
	var level: Dictionary = Scenes.json(reader.level(str(context.args.get("spel", "stroe"))))
	var rules := Bouwer.new(kinds).build(Scenes.part_of(level, "rules")) as Node
	for module in rules.get_children():
		rules.remove_child(module)
		module.owner = null
		if module.name == &"arena":
			module.set_script(Arena)
			module.set(&"place", Scenes.part_of(level, "place"))
			module.set(&"kinds", kinds)
		add_child(module)
	rules.free()
	print("[wereld] %d modules from wereld/" % get_child_count())
	return super(context, extras)
