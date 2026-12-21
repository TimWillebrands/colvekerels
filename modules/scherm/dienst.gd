extends RefCounted
## Small helpers for reading other modules' services duck-typed. Every service
## may be missing and every method may be missing; then the fallback comes back.


## service.method(args) or `fallback` when the service or method is not there.
static func ask(ctx: RefCounted, service_name: StringName, method: StringName, args: Array = [], fallback: Variant = null) -> Variant:
	if ctx == null:
		return fallback
	var provider: Object = ctx.service(service_name)
	if provider == null or not provider.has_method(method):
		return fallback
	var result: Variant = provider.callv(method, args)
	return fallback if result == null and fallback != null else result


static func has(ctx: RefCounted, service_name: StringName, method: StringName = &"") -> bool:
	if ctx == null:
		return false
	var provider: Object = ctx.service(service_name)
	if provider == null:
		return false
	return method == &"" or provider.has_method(method)


static func local_id(ctx: RefCounted) -> int:
	if ctx == null or ctx.net == null:
		return 1
	return ctx.net.local_id()


## A colour from a Color, an html string such as "#b5482f", or the fallback.
static func colour(value: Variant, fallback: Color) -> Color:
	if value is Color:
		return value
	if value is String or value is StringName:
		var text := str(value)
		if Color.html_is_valid(text):
			return Color.html(text)
	return fallback


## "1 punt", "3 punten" and the like.
static func count(amount: int, one: String, many: String) -> String:
	return "%d %s" % [amount, one if amount == 1 else many]


## How the team unlocks this tower or piece, short enough for a build slot.
static func unlock_text(ctx: RefCounted, kind: String) -> String:
	var nodes: Variant = ask(ctx, &"progress", &"team_nodes", [], [])
	if nodes is Array:
		for node: Variant in nodes:
			if node is Dictionary and str(node.get("unlocks", "")) == kind:
				return "Gilde, %s" % count(int(node.get("cost", 0)), "punt", "punten")
	return "Op slot"
