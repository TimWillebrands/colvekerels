extends Node3D
## Base class of every gameplay module. One module is one replaceable system.
##
## Rules of the seam:
##  1. Never refer to another module's scripts. Use ctx.bus events and
##     ctx.service(name); a missing service is a normal case.
##  2. Never declare RPCs. Register events, streams and sets on ctx.net.
##  3. Read numbers from cfg, not from constants.

const Context = preload("res://core/context.gd")
const Tuning = preload("res://core/tuning.gd")

var ctx: Context
var cfg: Tuning.Section


## Phase 1, on every peer: register services, net events, streams, sets, input.
func _module_setup() -> void:
	pass


## Phase 2, on every peer: all modules are set up; look up services, spawn.
func _module_start() -> void:
	pass


## Called in reverse order when the match ends.
func _module_teardown() -> void:
	pass
