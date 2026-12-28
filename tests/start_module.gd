extends "res://core/module.gd"
## The debugger can deliver mouse motion while the match is still setting
## up input actions. Only a running match should receive it.

var _motions := 0


func _ready() -> void:
	get_viewport().push_input(InputEventMouseMotion.new())


func _module_setup() -> void:
	get_viewport().push_input(InputEventMouseMotion.new())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_motions += 1


func _module_start() -> void:
	await get_tree().process_frame
	var early := _motions
	get_viewport().push_input(InputEventMouseMotion.new())
	var received := _motions - early
	# All spawn points must belong to the level opened by the arena.
	var spots := get_tree().get_nodes_in_group(&"startplek").size()
	var active: int = ctx.service(&"arena").markers(&"startplek").size()
	var ok := early == 0 and received == 1 and spots == active and active > 0
	print("[start] motion during setup %d, after start %d, active spawn points %d/%d" % [
		early, received, active, spots])
	print("START PASS" if ok else "START FAIL")
	if ok:
		ctx.leave()
	else:
		get_tree().quit(1)
