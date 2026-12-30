extends Node3D
## A running match, and the root of every ruleset scene. The children that
## extend core/module.gd are the game: add, remove or swap one in the editor
## and the game is a different game.
##
## Run a ruleset scene on its own (F6) to play it offline.

const Context = preload("res://core/context.gd")
const GameModule = preload("res://core/module.gd")
const Natuur = preload("res://core/natuur.gd")

## What this ruleset is for. Shown nowhere yet; it is a note to ourselves.
@export_multiline var description := ""

var ctx: Context
var modules: Array[GameModule] = []
var _play_mode: ProcessMode


func _ready() -> void:
	if get_tree().current_scene == self:
		var boot: GDScript = load("res://core/boot.gd")
		boot.launch_from(self, {"solo": true, "ruleset": scene_file_path})


## Host: what a peer has to know before it can make this match, next to which ruleset it
## is. Most matches need nothing: every peer has the same scenes.
func newcomer(_context: Context) -> Dictionary:
	return {}


## Client: what `newcomer` said on the host, before attach().
func welcomed(_info: Dictionary) -> void:
	pass


## Before entering the tree: hand every module its context. `extras` are
## modules to add on this peer, as "name:res://module.gd" or "name:res://module.tscn".
## Returns false when one of the extra modules cannot be had.
func attach(context: Context, extras: Array = []) -> bool:
	# The debugger can dispatch input while a module is still registering
	# its actions. Keep the whole match idle until every module is set up.
	_play_mode = process_mode
	process_mode = Node.PROCESS_MODE_DISABLED
	ctx = context
	# First in the tree, so it sees everything solid come in.
	ctx.physics = Natuur.new()
	ctx.physics.is_host = ctx.net.is_host()
	add_child(ctx.physics)
	move_child(ctx.physics, 0)
	var complete := true
	for extra: Variant in extras:
		complete = _add_extra(str(extra)) and complete
	for child in get_children():
		if child is GameModule:
			var module: GameModule = child
			module.ctx = ctx
			modules.append(module)
	return complete


## After entering the tree. Returns false when there is nothing to run.
func start() -> bool:
	for module in modules:
		module._module_setup()
	process_mode = _play_mode
	for module in modules:
		module._module_start()
	return not modules.is_empty()


func stop() -> void:
	for index in range(modules.size() - 1, -1, -1):
		modules[index]._module_teardown()
	modules.clear()
	if ctx != null:
		ctx.bus.clear()
		ctx.net.end_match()
	# What is left of it until it is freed must not act in the next match.
	process_mode = Node.PROCESS_MODE_DISABLED
	queue_free()


## False when what was asked for is not there or does not compile.
func _add_extra(text: String) -> bool:
	var split := text.find(":")
	if split <= 0:
		push_error("[match] --with expects name:path, got '%s'" % text)
		return false
	var path := text.substr(split + 1)
	var loaded: Resource = load(path)
	var made: Variant = null
	if loaded is PackedScene:
		made = (loaded as PackedScene).instantiate()
	elif loaded is GDScript:
		made = (loaded as GDScript).new()
	if not (made is GameModule):
		push_error("[match] '%s' is not a module" % path)
		if made is Node:
			(made as Node).free()
		return false
	var module: GameModule = made
	module.name = text.substr(0, split)
	add_child(module)
	return true
