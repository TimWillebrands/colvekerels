extends Node3D
## One running match: the modules of a ruleset, set up in two phases.

const Context = preload("res://core/context.gd")
const GameModule = preload("res://core/module.gd")

var ctx: Context
var modules: Array[GameModule] = []


func start(context: Context, ruleset: Dictionary) -> bool:
	ctx = context
	var entries: Array = ruleset.get("modules", [])
	for entry: Dictionary in entries:
		var path := str(entry.get("script", ""))
		var script := load(path) as GDScript
		if script == null:
			push_error("[match] cannot load module script '%s'" % path)
			continue
		var instance: Variant = script.new()
		if not (instance is GameModule):
			push_error("[match] '%s' does not extend core/module.gd" % path)
			continue
		var module: GameModule = instance
		var module_name := str(entry.get("name", path.get_file().get_basename()))
		var settings: Dictionary = entry.get("settings", {})
		module.name = module_name
		module.ctx = ctx
		module.cfg = ctx.tuning.section(module_name, path.get_base_dir().path_join("tuning.json"), settings)
		modules.append(module)
		add_child(module)
	for module in modules:
		module._module_setup()
	for module in modules:
		module._module_start()
	return not modules.is_empty()


func stop() -> void:
	for index in range(modules.size() - 1, -1, -1):
		modules[index]._module_teardown()
	modules.clear()
	ctx.bus.clear()
	ctx.net.clear_registrations()
	ctx.tuning.clear()
	queue_free()
