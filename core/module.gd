extends Node3D
## Base class of every gameplay module. One module is one replaceable system:
## a scene in modules/<name>/ whose root extends this script, placed as a
## child of a ruleset scene.
##
## Rules of the seam:
##  1. Never refer to another module's scripts or nodes. Use ctx.bus events
##     and ctx.service(name); a missing service is a normal case.
##  2. Never declare RPCs. Register events, streams and sets on ctx.net.
##  3. Numbers are exported properties, not constants. A ruleset overrides
##     them in the inspector, and the editor can change them while the game
##     runs.

const Context = preload("res://core/context.gd")

## Set by the match before the module enters the tree.
var ctx: Context


## Phase 1, on every peer: register services, net events, streams, sets, input.
func _module_setup() -> void:
	pass


## Phase 2, on every peer, in tree order: all modules are set up; begin.
func _module_start() -> void:
	pass


## Called in reverse order when the match ends.
func _module_teardown() -> void:
	pass
