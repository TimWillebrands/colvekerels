extends RefCounted
## How the tools write a value in a file of wereld/. Everything here is static.


## A number with as few decimals as say the same. A `real` one always has a point.
static func number(value: float, real := false, slack := 0.0) -> String:
	var near := maxf(slack, absf(value) * 0.0000001 + 0.0000004)
	var text := ""
	for places in 8:
		text = "%.*f" % [places, value]
		if absf(text.to_float() - value) <= near:
			break
	if text.to_float() == 0.0:
		text = text.trim_prefix("-")
	return text + ".0" if real and not text.contains(".") else text


static func quoted(text: String) -> String:
	return "\"%s\"" % text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t")


## A row of numbers, a row of rows, or texts.
static func list(values: Array, slack := 0.0) -> String:
	return "[%s]" % " ".join(values.map(func(value: Variant) -> String: return any(value, slack)))


static func any(value: Variant, slack := 0.0) -> String:
	if value is Array or value is PackedStringArray:
		return list(Array(value), slack)
	if value is bool:
		return "true" if value else "false"
	if value is int or value is float:
		return number(value, false, slack)
	return quoted(str(value))


## The value of a property as a number of this sort is written; "" when no word says it.
static func value(value: Variant, param: Dictionary) -> String:
	var keys: Dictionary = param["keys"]
	match str(param["sort"]):
		"number":
			return number(value, keys.get("whole") != true)
		"switch":
			return "true" if value else "false"
		"text":
			return quoted(str(value))
		"ref":
			return word(value)
		"choice":
			return str(value) if value is String or value is StringName else str(keys["of"][value])
	if value is Color:
		var parts := [value.r, value.g, value.b]
		if value.a != 1.0:
			parts.append(value.a)
		return list(parts, 0.00005)
	if value is Vector2 or value is Vector2i:
		return list([value.x, value.y])
	if value is Vector3:
		return list([value.x, value.y, value.z])
	if value is Dictionary:
		var pairs := []
		for key: Variant in value:
			pairs.append([key, value[key]])
		return list(pairs)
	var rows := []
	for entry: Variant in value:
		if entry is Rect2:
			rows.append([entry.position.x, entry.position.y, entry.size.x, entry.size.y])
		elif entry is Vector3:
			rows.append([entry.x, entry.y, entry.z])
		else:
			rows.append(entry)
	return list(rows)


## The name of a model, a scene or a font; or the word itself.
static func word(value: Variant) -> String:
	if value is Resource:
		return (value as Resource).resource_path.get_file().get_basename()
	return "" if value == null else str(value)
