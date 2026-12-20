extends Control
## The progression book. Left page "Jij": level, points and the player's
## growth web, laid out as its nodes say. Right page "Het gilde": the team's
## points and the guild's tree, laid out from `requires` (roots side by side,
## each node under the one it needs). Both pages are a Webkaart: what you
## hold is gold, what you can take now glows, the rest is grey, and each
## class's start is in its colour. It reads the progress service while open
## and asks it to spend points when a node is clicked.

const Dienst = preload("res://modules/scherm/dienst.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

## Seconds between reading the progress service while the book is open.
@export var refresh_seconds := 0.25
## The guild's tree: pixels between two nodes side by side, and between a
## node and the ones under it.
@export var tree_column := 150.0
@export var tree_row := 150.0
## A start node of a class the classes service does not know.
@export var unknown_class_colour := Color(0.6, 0.55, 0.48)

var ctx: RefCounted
var scherm: Node

var _elapsed := 0.0
var _web_states: Dictionary = {}   # id -> state, as last shown
var _tree_states: Dictionary = {}

@onready var _who: Label = %Wie
@onready var _experience: ProgressBar = %Ervaring
@onready var _points: Label = %Punten
@onready var _web: Control = %Web
@onready var _team_points: Label = %Gildepunten
@onready var _tree: Control = %Boom
@onready var _empty_left: Label = %GeenWeb
@onready var _empty_right: Label = %GeenGilde


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	set_process(false)
	ctx.bus.on(&"progress.changed", _on_changed)
	_web.connect(&"picked", _on_take)
	_tree.connect(&"picked", _on_buy)
	_tree.set(&"legend", [["held", "Gekocht"], ["open", "Te koop"], ["closed", "Nog niet te koop"]])


func open_screen() -> void:
	_refresh()
	visible = true
	set_process(true)
	modulate.a = 0.0
	position.y = 24.0
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, 0.15)
	tween.tween_property(self, "position:y", 0.0, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	# The pages have their size once the containers have laid them out.
	_web.call_deferred(&"fit")
	_tree.call_deferred(&"fit")
	# So the arrow keys walk the web and Enter takes a node at once.
	_web.call_deferred(&"grab_focus")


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
	var has_progress := Dienst.has(ctx, &"progress", &"web_nodes")
	var kind := str(Dienst.ask(ctx, &"classes", &"class_of", [me], ""))
	var info: Dictionary = scherm.call(&"find_class", kind)
	var class_label := str(info.get("label", kind.capitalize())) if kind != "" else "Zonder ambacht"
	var level := int(Dienst.ask(ctx, &"progress", &"level", [me], 1))
	_who.text = "%s  ·  niveau %d" % [class_label, level] if has_progress else class_label
	_experience.visible = has_progress
	_experience.value = clampf(float(Dienst.ask(ctx, &"progress", &"level_progress", [me], 0.0)), 0.0, 1.0)
	var points := int(Dienst.ask(ctx, &"progress", &"points", [me], 0))
	if kind == "":
		_points.text = "Kies eerst een ambacht (C): daar begint je web."
	elif points > 0:
		_points.text = "Je hebt %s te besteden." % Dienst.count(points, "punt", "punten")
	else:
		_points.text = "Geen punten. Een nieuw niveau geeft er een."
	_points.visible = has_progress
	_show_web(me, kind, points)
	_show_tree()


# --- the player's web --------------------------------------------------------

func _show_web(me: int, kind: String, points: int) -> void:
	var nodes: Variant = Dienst.ask(ctx, &"progress", &"web_nodes", [me], [])
	if not (nodes is Array):
		nodes = []
	var held := {}
	var links := {}
	for node: Variant in nodes:
		if not (node is Dictionary):
			continue
		var id := str(node.get("id", ""))
		if bool(node.get("taken", false)):
			held[id] = true
		for other: Variant in node.get("links", []):
			links[id] = links.get(id, []) + [str(other)]
			links[str(other)] = links.get(str(other), []) + [id]
	var entries: Array[Dictionary] = []
	_web_states.clear()
	for node: Variant in nodes:
		if not (node is Dictionary):
			continue
		var id := str(node.get("id", ""))
		var state := "held" if held.has(id) else ("open" if bool(node.get("available", false)) else "closed")
		var starts_for := str(node.get("start_for", ""))
		if state == "closed" and starts_for == "" \
				and (links.get(id, []) as Array).any(func(other: String) -> bool: return held.has(other)):
			state = "next"
		_web_states[id] = state
		var entry := {
			"id": id, "label": str(node.get("label", id)), "description": str(node.get("description", "")),
			"pos": node.get("pos", Vector2.ZERO), "links": node.get("links", []), "state": state,
			"size": str(node.get("size", "klein")),
		}
		if starts_for != "":
			var owner_class: Dictionary = scherm.call(&"find_class", starts_for)
			var owner_label := str(owner_class.get("label", starts_for.capitalize()))
			entry["tint"] = Dienst.colour(owner_class.get("color"), unknown_class_colour)
			entry["caption"] = owner_label
			entry["note"] = "Hier begin jij, gratis." if starts_for == kind else \
					"Hier begint de %s. Een begin neem je niet, het hoort bij een ambacht." % owner_label
		elif state == "held":
			entry["note"] = "Genomen."
		elif state == "open":
			entry["note"] = "Klik om te nemen  ·  1 punt"
		elif state == "next":
			entry["note"] = "Grenst aan wat je hebt, maar je hebt geen punt over."
		elif kind == "":
			entry["note"] = "Kies eerst een ambacht (C)."
		else:
			entry["note"] = "Nog buiten bereik: neem eerst een knoop ernaast."
		entries.append(entry)
	_empty_left.visible = entries.is_empty()
	_web.visible = not entries.is_empty()
	var mine: Dictionary = scherm.call(&"find_class", kind)
	var legend: Array = []
	if kind != "":
		legend.append(["start", "Jouw begin", Dienst.colour(mine.get("color"), unknown_class_colour)])
	legend.append_array([["held", "Genomen"], ["open", "Nu te nemen"] if points > 0 else ["next", "Te nemen met een punt"], ["closed", "Buiten bereik"]])
	_web.set(&"legend", legend)
	_web.call(&"show_nodes", entries)


func _on_take(id: String) -> void:
	if _web_states.get(id, "") != "open":
		scherm.call(&"sound", "fout")
		return
	Dienst.ask(ctx, &"progress", &"request_web_node", [id])
	scherm.call(&"sound", "klik")


# --- the guild's tree --------------------------------------------------------

func _show_tree() -> void:
	var team := int(Dienst.ask(ctx, &"progress", &"team_points", [], 0))
	_team_points.text = Dienst.count(team, "gildepunt", "gildepunten")
	var nodes: Variant = Dienst.ask(ctx, &"progress", &"team_nodes", [], [])
	if not (nodes is Array):
		nodes = []
	var by_id := {}
	for node: Variant in nodes:
		if node is Dictionary:
			by_id[str(node.get("id", ""))] = node
	var places := _tree_places(nodes, by_id)
	var entries: Array[Dictionary] = []
	_tree_states.clear()
	for id: String in by_id:
		var node: Dictionary = by_id[id]
		var needs := str(node.get("requires", ""))
		var cost := int(node.get("cost", 0))
		var bought := bool(node.get("bought", false))
		var state := "held" if bought else ("open" if bool(node.get("available", false)) else "closed")
		_tree_states[id] = state
		var unlocks := str(node.get("unlocks", ""))
		var icon: Texture2D = Plaatje.find(null, [unlocks]) if unlocks != "" else null
		var note := "Gekocht."
		if state == "open":
			note = "Klik om te kopen  ·  %s" % Dienst.count(cost, "gildepunt", "gildepunten")
		elif not bought and by_id.has(needs) and not bool(by_id[needs].get("bought", false)):
			note = "Eerst: %s." % str(by_id[needs].get("label", needs))
		elif not bought:
			note = "Kost %s; het gilde heeft er %d." % [Dienst.count(cost, "gildepunt", "gildepunten"), team]
		entries.append({
			"id": id, "label": str(node.get("label", id)), "description": str(node.get("description", "")),
			"pos": places.get(id, Vector2.ZERO), "links": [needs] if by_id.has(needs) else [],
			"state": state, "size": "groot" if unlocks != "" else "klein", "cost": cost,
			"icon": icon, "glyph": unlocks.substr(0, 1).to_upper() if unlocks != "" and icon == null else "",
			"name_always": true, "note": note,
		})
	_empty_right.visible = entries.is_empty()
	_tree.visible = not entries.is_empty()
	_tree.call(&"show_nodes", entries)


## Where each guild node stands: every root in its own column, side by side
## in list order, and every node centred over the nodes that need it.
func _tree_places(nodes: Array, by_id: Dictionary) -> Dictionary:
	var children := {}  # id -> [ids], in list order
	var roots: Array[String] = []
	for node: Variant in nodes:
		if not (node is Dictionary):
			continue
		var id := str(node.get("id", ""))
		var parent := str(node.get("requires", ""))
		if by_id.has(parent) and parent != id:
			children[parent] = children.get(parent, []) + [id]
		else:
			roots.append(id)
	var places := {}
	var column := [0.0]
	for root in roots:
		_place(root, 0, children, places, column)
	return places


func _place(id: String, depth: int, children: Dictionary, places: Dictionary, column: Array) -> float:
	var kids: Array = children.get(id, [])
	var x := 0.0
	if kids.is_empty() or depth > 8:
		x = column[0]
		column[0] += 1.0
	else:
		var first := _place(kids[0], depth + 1, children, places, column)
		var last := first
		for index in range(1, kids.size()):
			last = _place(kids[index], depth + 1, children, places, column)
		x = (first + last) * 0.5
	places[id] = Vector2(x * tree_column, depth * tree_row)
	return x


func _on_buy(id: String) -> void:
	if _tree_states.get(id, "") != "open":
		scherm.call(&"sound", "fout")
		return
	Dienst.ask(ctx, &"progress", &"request_team_node", [id])
	scherm.call(&"sound", "klik")
