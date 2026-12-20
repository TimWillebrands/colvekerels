extends Control
## The progression book. Left page "Jij": level, points and the three paths.
## Right page "Het gilde": the team's points and what the guild can buy.
## It reads the progress service while open and asks it to spend points.

const Dienst = preload("res://modules/scherm/dienst.gd")

const PADRIJ := preload("res://modules/scherm/padrij.tscn")
const GILDEKNOOP := preload("res://modules/scherm/gildeknoop.tscn")

## Seconds between reading the progress service while the book is open.
@export var refresh_seconds := 0.25

var ctx: RefCounted
var scherm: Node

var _elapsed := 0.0

@onready var _who: Label = %Wie
@onready var _experience: ProgressBar = %Ervaring
@onready var _points: Label = %Punten
@onready var _paths: VBoxContainer = %Paden
@onready var _team_points: Label = %Gildepunten
@onready var _nodes: VBoxContainer = %Knopen
@onready var _empty_left: Label = %GeenPaden
@onready var _empty_right: Label = %GeenGilde


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	set_process(false)
	ctx.bus.on(&"progress.changed", _on_changed)


func open_screen() -> void:
	_refresh()
	visible = true
	set_process(true)
	modulate.a = 0.0
	position.y = 24.0
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, 0.15)
	tween.tween_property(self, "position:y", 0.0, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func close_screen() -> void:
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= refresh_seconds:
		_elapsed = 0.0
		_refresh()


func _on_changed(_data: Dictionary) -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	var me := Dienst.local_id(ctx)
	var has_progress := Dienst.has(ctx, &"progress", &"paths")
	# The left page.
	var kind := str(Dienst.ask(ctx, &"classes", &"class_of", [me], ""))
	var info: Dictionary = scherm.call(&"find_class", kind)
	var class_label := str(info.get("label", kind.capitalize())) if kind != "" else "Zonder ambacht"
	var level := int(Dienst.ask(ctx, &"progress", &"level", [me], 1))
	_who.text = "%s  ·  niveau %d" % [class_label, level] if has_progress else class_label
	_experience.visible = has_progress
	_experience.value = clampf(float(Dienst.ask(ctx, &"progress", &"level_progress", [me], 0.0)), 0.0, 1.0)
	var points := int(Dienst.ask(ctx, &"progress", &"points", [me], 0))
	_points.text = ("Je hebt %s te besteden." % Dienst.count(points, "punt", "punten")) if points > 0 \
			else "Geen punten. Een nieuw niveau geeft er een."
	_points.visible = has_progress
	var paths: Variant = Dienst.ask(ctx, &"progress", &"paths", [], [])
	if not (paths is Array):
		paths = []
	_empty_left.visible = (paths as Array).is_empty()
	_sync_children(_paths, PADRIJ, (paths as Array).size(), &"step_requested", _on_step)
	for index in (paths as Array).size():
		var path: Dictionary = paths[index] if paths[index] is Dictionary else {}
		var taken := int(Dienst.ask(ctx, &"progress", &"step", [me, str(path.get("id", ""))], 0))
		_paths.get_child(index).call(&"show_path", path, taken, points)
	# The right page.
	var team := int(Dienst.ask(ctx, &"progress", &"team_points", [], 0))
	_team_points.text = Dienst.count(team, "gildepunt", "gildepunten")
	var nodes: Variant = Dienst.ask(ctx, &"progress", &"team_nodes", [], [])
	if not (nodes is Array):
		nodes = []
	var ordered := _tree_order(nodes)
	_empty_right.visible = ordered.is_empty()
	_sync_children(_nodes, GILDEKNOOP, ordered.size(), &"buy_requested", _on_buy)
	var labels: Dictionary = {}
	var bought: Dictionary = {}
	for node: Variant in nodes:
		if node is Dictionary:
			labels[str(node.get("id", ""))] = str(node.get("label", ""))
			bought[str(node.get("id", ""))] = bool(node.get("bought", false))
	for index in ordered.size():
		var entry: Dictionary = ordered[index]
		var node: Dictionary = entry["node"]
		var needs := str(node.get("requires", ""))
		var needs_label := "" if needs == "" or bool(bought.get(needs, true)) else str(labels.get(needs, needs))
		_nodes.get_child(index).call(&"show_node", node, entry["depth"], needs_label, team)


## Nodes in reading order: every node right under the one it requires.
func _tree_order(nodes: Array) -> Array[Dictionary]:
	var by_parent: Dictionary = {}  # requires -> [node]
	var ids: Dictionary = {}
	for node: Variant in nodes:
		if node is Dictionary:
			ids[str(node.get("id", ""))] = true
	for node: Variant in nodes:
		if not (node is Dictionary):
			continue
		var parent := str(node.get("requires", ""))
		if not ids.has(parent):
			parent = ""
		if not by_parent.has(parent):
			by_parent[parent] = []
		by_parent[parent].append(node)
	var ordered: Array[Dictionary] = []
	_walk(by_parent, "", 0, ordered)
	return ordered


func _walk(by_parent: Dictionary, parent: String, depth: int, ordered: Array[Dictionary]) -> void:
	if depth > 8:
		return
	for node: Dictionary in by_parent.get(parent, []):
		ordered.append({"node": node, "depth": depth})
		_walk(by_parent, str(node.get("id", "")), depth + 1, ordered)


func _sync_children(box: Container, scene: PackedScene, count: int, signal_name: StringName, handler: Callable) -> void:
	while box.get_child_count() < count:
		var row: Node = scene.instantiate()
		box.add_child(row)
		row.connect(signal_name, handler)
	while box.get_child_count() > count:
		box.get_child(box.get_child_count() - 1).free()


func _on_step(path: String) -> void:
	Dienst.ask(ctx, &"progress", &"request_step", [path])
	scherm.call(&"sound", "klik")


func _on_buy(node: String) -> void:
	Dienst.ask(ctx, &"progress", &"request_team_node", [node])
	scherm.call(&"sound", "klik")
