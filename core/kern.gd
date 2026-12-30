class_name Kern
extends RefCounted
## The door to the core: the rules of the game in Slarp (slarp/, docs/kern.md),
## which Godot loads as the library in addons/slarp. A script makes the part of
## the core it needs, tells it the numbers from the editor in rows, and asks.

static var _names: Dictionary[String, PackedStringArray] = {}   # what `names` split before


## A new part of the core, such as SlarpMobs. Null, with an error, when this
## system has no library.
static func make(part: StringName) -> RefCounted:
	if not ClassDB.class_exists(part):
		push_error("[kern] there is no %s: addons/slarp has no library for this system" % part)
		return null
	return ClassDB.instantiate(part)


## The names in a text of the core: "(cell sand)".
static func names(told: String) -> PackedStringArray:
	if not _names.has(told):
		_names[told] = told.trim_prefix("(").trim_suffix(")").split(" ")
	return _names[told]


## A row for the core: the properties of an Object, or the values of a
## Dictionary, that the core names in `told`.
static func row(from: Variant, told: String) -> PackedFloat64Array:
	var numbers := PackedFloat64Array()
	for key in names(told):
		numbers.append(float(from[key]))
	return numbers


## Three numbers of a row, from `at`, as a place or a direction.
static func vector(given: PackedFloat64Array, at: int) -> Vector3:
	return Vector3(given[at], given[at + 1], given[at + 2])


## The other way round: what the core gave, by the names it has for that. They begin
## at number `from` of the row. {} when it gave nothing.
static func read(told: String, given: PackedFloat64Array, from: int = 0) -> Dictionary:
	var values := {}
	if given.is_empty():
		return values
	for key in names(told):
		values[key] = given[from + values.size()]
	return values
