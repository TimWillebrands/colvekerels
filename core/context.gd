extends RefCounted
## Everything a module may touch outside its own scene.
## Modules receive one of these; they never reach for globals or each other.

const Net = preload("res://core/net/net.gd")
const Bus = preload("res://core/bus.gd")
const Natuur = preload("res://core/natuur.gd")

var net: Net
var bus: Bus
## What is solid and what moves; core/natuur.gd.
var physics: Natuur
var args: Dictionary = {}
var headless: bool = false
## The scene file of the ruleset this match was made from.
var ruleset := ""
## What this peer remembers from one match of a session to the next. The same
## Dictionary is handed to every match, and nothing in it crosses the network.
## Put your things under a key with your module's name.
var session: Dictionary = {}

## Set by the entry point; see travel().
var on_travel: Callable
## Set by the entry point; see leave().
var on_leave: Callable

var _services: Dictionary = {}  # StringName -> Object


## Host: end this match and play another ruleset with everyone in the session.
## `next_ruleset` is a name in rulesets/ or the path of a ruleset scene. False,
## and nothing changes, when it is missing or no ruleset, when a journey is
## already under way, and on a client. After true this match is played until
## the next physics tick, and then every module gets its teardown.
func travel(next_ruleset: String) -> bool:
	return on_travel.is_valid() and bool(on_travel.call(next_ruleset))


## This peer leaves the session and goes back to the start menu (a headless
## peer exits). On the host that ends the session for everyone in it. This
## match is played until the next physics tick, and then every module gets
## its teardown.
func leave() -> void:
	if on_leave.is_valid():
		on_leave.call()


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
