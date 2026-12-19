extends RefCounted
## Everything a module may touch outside its own folder.
## Modules receive one of these; they never reach for globals or each other.

const Net = preload("res://core/net/net.gd")
const Bus = preload("res://core/bus.gd")
const Tuning = preload("res://core/tuning.gd")

var net: Net
var bus: Bus
var tuning: Tuning
var args: Dictionary = {}
var headless: bool = false

var _services: Dictionary = {}  # StringName -> Object


## Offer an object under a name. Other modules look it up and duck-type it.
func provide(service_name: StringName, provider: Object) -> void:
	_services[service_name] = provider


func withdraw(service_name: StringName) -> void:
	_services.erase(service_name)


## Returns null when no module provides the service. Callers must cope.
func service(service_name: StringName) -> Object:
	var found: Variant = _services.get(service_name)
	if found == null or not is_instance_valid(found):
		return null
	return found


func service_names() -> Array:
	return _services.keys()
