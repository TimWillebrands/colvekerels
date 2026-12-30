extends RefCounted
## Writes a new thing as it stands in a file (docs/werkplaats.md, "How a file is
## written"), for the request `add`. Everything here is static.

## {"kind", "name", "keys"} as `(model  model den  at [1 0 2])`. `params` are those of
## bouwer_soorten.gd: they tell a word from a text.
static func thing(what: Dictionary, params: Dictionary) -> String:
	var out := "(%s" % what["kind"]
	if str(what.get("name", "")) != "":
		out += " " + JSON.stringify(str(what["name"]))
	var keys: Dictionary = what.get("keys", {})
	for key: String in keys:
		out += "  %s %s" % [key, value(keys[key], params.get(key, {}).get("sort", "") in ["ref", "choice"])]
	return out + ")"


static func value(what: Variant, word := false) -> String:
	if what is Array:
		return "[%s]" % " ".join((what as Array).map(func(one: Variant) -> String: return value(one, word)))
	if what is String:
		return what if word else JSON.stringify(what)
	if what is bool:
		return "true" if what else "false"
	return str(tidy(what))


## No more decimals than somebody would write.
static func tidy(number: float) -> Variant:
	# By way of its text: a multiple of 0.0001 may still end in ...00000004.
	var near := String.num(number, 4).to_float()
	return int(near) if near == floorf(near) and absf(near) < 1e9 else near


static func numbers(from: Array) -> Array:
	return from.map(func(one: float) -> Variant: return tidy(one))
