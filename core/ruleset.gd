extends RefCounted
## A ruleset is a JSON list of modules and their settings. A match loads one.
## Trying a different game means writing a different ruleset.


static func load_ruleset(ruleset_name: String) -> Dictionary:
	var path := ruleset_name
	if not path.begins_with("res://"):
		path = "res://rulesets/%s.json" % ruleset_name
	if not FileAccess.file_exists(path):
		push_error("[ruleset] not found: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("[ruleset] %s is not a JSON object" % path)
		return {}
	return parsed


## Adds modules given as "name:res://path/to/module.gd" (the --with argument).
static func with_extra(ruleset: Dictionary, extras: Array) -> Dictionary:
	if extras.is_empty():
		return ruleset
	var out := ruleset.duplicate(true)
	var modules: Array = out.get("modules", [])
	for extra: Variant in extras:
		var text := str(extra)
		var split := text.find(":")
		if split <= 0:
			push_error("[ruleset] --with expects name:res://script.gd, got '%s'" % text)
			continue
		modules.append({"name": text.substr(0, split), "script": text.substr(split + 1)})
	out["modules"] = modules
	return out
