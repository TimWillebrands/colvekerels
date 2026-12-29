class_name Kern
extends RefCounted
## The door to the core: the rules of the game in Slarp (slarp/, docs/kern.md),
## which Godot loads as the library in addons/slarp. A script makes the part of
## the core it needs, tells it the numbers from the editor in rows, and asks.


## A new part of the core, such as SlarpMobs. Null, with an error, when this
## system has no library.
static func make(part: StringName) -> RefCounted:
	if not ClassDB.class_exists(part):
		push_error("[kern] there is no %s: addons/slarp has no library for this system" % part)
		return null
	return ClassDB.instantiate(part)


## The names of the numbers in a row, as the core tells them: "(cell sand)".
static func names(told: String) -> PackedStringArray:
	return told.trim_prefix("(").trim_suffix(")").split(" ")


## A row for the core: the properties of an Object, or the values of a
## Dictionary, with these names.
static func row(from: Variant, wanted: PackedStringArray) -> PackedFloat64Array:
	var numbers := PackedFloat64Array()
	for key in wanted:
		numbers.append(float(from[key]))
	return numbers
