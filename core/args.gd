extends RefCounted
## Command-line arguments after "--": `--flag`, `--key=value`.
## A key given more than once collects its values into an Array.


static func parse(tokens: PackedStringArray) -> Dictionary:
	var out := {}
	for token in tokens:
		if not token.begins_with("--"):
			continue
		var body := token.substr(2)
		var eq := body.find("=")
		var key := body if eq < 0 else body.substr(0, eq)
		var value: Variant = true
		if eq >= 0:
			value = body.substr(eq + 1)
		if not out.has(key):
			out[key] = value
		elif out[key] is Array:
			out[key].append(value)
		else:
			out[key] = [out[key], value]
	return out


static func list(args: Dictionary, key: String) -> Array:
	if not args.has(key):
		return []
	var found: Variant = args[key]
	if found is Array:
		return found
	return [found]
