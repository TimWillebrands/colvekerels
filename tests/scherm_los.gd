extends RefCounted
## Runs the scherm module in a headless test. Without a window the module
## switches itself off, so this gives it a context that says there is one: the
## match's own net, bus and arguments, and a copy of its services that the test
## may replace. The screens then read, open and close as they do in a window;
## only nothing is drawn and the mouse is never captured.

const Context = preload("res://core/context.gd")
const SCHERM := preload("res://modules/scherm/scherm.tscn")

var ctx: Context
var scherm: Node


## Adds the module as a child of `parent`, named "scherm". `stand_ins`
## (service name -> object) go before the match's own services.
func _init(parent: Node, match_ctx: Context, stand_ins: Dictionary = {}) -> void:
	ctx = Context.new()
	ctx.net = match_ctx.net
	ctx.bus = match_ctx.bus
	ctx.args = match_ctx.args
	ctx.headless = false
	for service_name: StringName in match_ctx.service_names():
		ctx.provide(service_name, match_ctx.service(service_name))
	for service_name: StringName in stand_ins:
		ctx.provide(service_name, stand_ins[service_name])
	scherm = SCHERM.instantiate()
	scherm.name = "scherm"
	scherm.set(&"ctx", ctx)
	parent.add_child(scherm)
	scherm.call(&"_module_setup")


## The screen that is open: "Boek", "Kapstok", "Einde" or "".
func modal() -> String:
	var open: Variant = scherm.get(&"_open")
	return (open as Node).name if open is Node else ""


## A named part of the play HUD.
func part(part_name: String) -> Control:
	return scherm.get_node(^"%Speelbeeld").get_node("%" + part_name) as Control
