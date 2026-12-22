extends Control
## The progression book. Left page "Jij": level, points and the player's
## growth web, laid out as its nodes say. Right page "Het gilde": the team's
## points and the guild's tree, laid out from `requires` (roots side by side,
## each node under the one it needs). Both pages are a Webkaart: what you
## hold is gold, what you can take now glows, the rest is grey, and each
## class's start is in its colour. It reads the progress service while open
## and asks it to spend points when a node is clicked.
##
## The web has two modes. Grow: as above. Choose: a class is picked by taking
## its start node. Only the starts can be taken, the rest of the web stays
## grey so the player sees where each start leads, and the right page shows
## the class of the start pointed at instead of the guild. The book chooses
## while the player has no class, and after choose() (key C) until it closes.
## Changing class gives the web's points back and drops the nodes taken, so
## when there are any, taking a start asks once more before it happens.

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
var _changing := false   # choose() was asked: pick another class
var _armed := ""         # the start the next take confirms
var _pointed := ""       # the web node under the pointer or keyboard focus
var _starts: Array[Dictionary] = []  # [{kind, node}] in the order of classes.kinds()
var _taken := 0          # web nodes the player took, the start not counted

@onready var _who: Label = %Wie
@onready var _experience: ProgressBar = %Ervaring
@onready var _points: Label = %Punten
@onready var _web: Control = %Web
@onready var _team_points: Label = %Gildepunten
@onready var _tree: Control = %Boom
@onready var _empty_left: Label = %GeenWeb
@onready var _empty_right: Label = %GeenGilde
@onready var _guild_page: Control = %Gilde
@onready var _choice_page: Control = %Keuze
@onready var _choice_picture: Plaatje = %Plaatje
@onready var _choice_name: Label = %Ambachtnaam
@onready var _choice_motto: Label = %Motto
@onready var _choice_text: Label = %Ambachtuitleg
@onready var _choice_start: Label = %Begin
@onready var _choice_cost: Label = %Kosten
@onready var _choice_button: Button = %Kies
@onready var _hint: Label = %Hint
@onready var _grow_hint := _hint.text


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	set_process(false)
	ctx.bus.on(&"progress.changed", _on_changed)
	_web.connect(&"picked", _on_take)
	_web.connect(&"pointed", _on_pointed)
	_tree.connect(&"picked", _on_buy)
	_choice_button.pressed.connect(func() -> void: _on_take(_shown_start()))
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
	if is_choosing():
		_web.call_deferred(&"focus_node", _shown_start())


func close_screen() -> void:
	visible = false
	set_process(false)
	_changing = false
	_armed = ""


## Switches the web to choose mode, to change class. Stays until the book
## closes.
func choose() -> void:
	_changing = true
	_armed = ""
	if visible:
		_refresh()
		_web.grab_focus()
		_web.call(&"focus_node", _shown_start())


func is_choosing() -> bool:
	return _changing or _my_class() == ""


## In choose mode the number keys take the starts, in the order of the
## classes. Returns true when the key was used.
func key_pressed(event: InputEventKey) -> bool:
	var index := event.physical_keycode - KEY_1
	if not is_choosing() or index < 0 or index >= _starts.size():
		return false
	var id := str(_starts[index]["node"])
	_web.call(&"focus_node", id)
	_on_take(id)
	return true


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
	var kind := _my_class()
	var choosing := is_choosing()
	var info: Dictionary = scherm.call(&"find_class", kind)
	var class_label := str(info.get("label", kind.capitalize())) if kind != "" else "Zonder ambacht"
	var level := int(Dienst.ask(ctx, &"progress", &"level", [me], 1))
	var points := int(Dienst.ask(ctx, &"progress", &"points", [me], 0))
	_show_web(me, kind, points, choosing)
	_experience.visible = has_progress and not choosing
	_experience.value = clampf(float(Dienst.ask(ctx, &"progress", &"level_progress", [me], 0.0)), 0.0, 1.0)
	_points.visible = has_progress or choosing
	if choosing:
		var names: Array[String] = []
		var keys: Array[String] = []  # of the starts that can be taken
		for start in _starts:
			names.append(str((scherm.call(&"find_class", start["kind"]) as Dictionary).get("label", start["kind"])))
			if start["kind"] != kind:
				keys.append(str(_start_key(start["node"])))
		if kind == "":
			_who.text = "Kies waar je begint"
			_points.text = "Elk ambacht begint op een eigen plek in dit web: %s. Klik er een, of druk op %s." % [
					_or_list(names), _or_list(keys)]
		else:
			_who.text = "Ander ambacht kiezen"
			_points.text = "Je bent nu %s. Klik een ander begin, of druk op %s." % [class_label, _or_list(keys)]
		_hint.text = "Klik een begin of druk op %s  ·  pijltjes en Enter kan ook  ·  Esc sluit" % _or_list(keys)
	else:
		_who.text = "%s  ·  niveau %d" % [class_label, level] if has_progress else class_label
		if points > 0:
			_points.text = "Je hebt %s te besteden." % Dienst.count(points, "punt", "punten")
		else:
			_points.text = "Geen punten. Een nieuw niveau geeft er een."
		_hint.text = _grow_hint
	_guild_page.visible = not choosing
	_choice_page.visible = choosing
	if choosing:
		_show_choice()
	else:
		_show_tree()


# --- the player's web --------------------------------------------------------

func _show_web(me: int, kind: String, points: int, choosing: bool) -> void:
	var nodes: Variant = Dienst.ask(ctx, &"progress", &"web_nodes", [me], [])
	if not (nodes is Array):
		nodes = []
	var held := {}
	var links := {}
	var start_of := {}  # class id -> its start node
	_taken = 0
	for node: Variant in nodes:
		if not (node is Dictionary):
			continue
		var id := str(node.get("id", ""))
		if bool(node.get("taken", false)):
			held[id] = true
			if str(node.get("start_for", "")) == "":
				_taken += 1
		if str(node.get("start_for", "")) != "":
			start_of[str(node["start_for"])] = id
		for other: Variant in node.get("links", []):
			links[id] = links.get(id, []) + [str(other)]
			links[str(other)] = links.get(str(other), []) + [id]
	_starts.clear()
	var kinds: Variant = Dienst.ask(ctx, &"classes", &"kinds", [], [])
	for info: Variant in (kinds if kinds is Array else []):
		var class_id := str((info as Dictionary).get("id", "")) if info is Dictionary else ""
		if start_of.has(class_id):
			_starts.append({"kind": class_id, "node": start_of[class_id]})
	var entries: Array[Dictionary] = []
	_web_states.clear()
	for node: Variant in nodes:
		if not (node is Dictionary):
			continue
		var id := str(node.get("id", ""))
		var starts_for := str(node.get("start_for", ""))
		var state := "held" if held.has(id) else ("open" if bool(node.get("available", false)) else "closed")
		if choosing:
			state = "held" if held.has(id) else ("open" if _start_key(id) > 0 else "closed")
		elif state == "closed" and starts_for == "" \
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
			if choosing and _start_key(id) > 0:
				entry["glyph"] = str(_start_key(id))
				# The right page tells it all; a box here would hide another start.
				entry["no_tip"] = true
			entry["note"] = _start_note(id, starts_for, owner_label, kind, choosing)
		elif choosing:
			entry["note"] = "Genomen. Een ander ambacht laat hem vallen." if state == "held" else \
					"Nu kies je alleen waar je begint. Dit neem je later, met punten."
		elif state == "held":
			entry["note"] = "Genomen."
		elif state == "open":
			entry["note"] = "Klik om te nemen  ·  1 punt"
		elif state == "next":
			entry["note"] = "Grenst aan wat je hebt, maar je hebt geen punt over."
		else:
			entry["note"] = "Nog buiten bereik: neem eerst een knoop ernaast."
		entries.append(entry)
	_empty_left.visible = entries.is_empty()
	_web.visible = not entries.is_empty()
	var mine: Dictionary = scherm.call(&"find_class", kind)
	var legend: Array = []
	if choosing:
		legend.append(["open", "Hier kun je beginnen"])
		if _taken > 0:
			legend.append(["held", "Genomen, valt weg bij wisselen"])
		legend.append(["closed", "Later te nemen, met punten"])
	else:
		legend.append(["start", "Jouw begin", Dienst.colour(mine.get("color"), unknown_class_colour)])
		legend.append_array([["held", "Genomen"], ["open", "Nu te nemen"] if points > 0 else ["next", "Te nemen met een punt"], ["closed", "Buiten bereik"]])
	_web.set(&"legend", legend)
	_web.set(&"walk_open_only", choosing)
	_web.call(&"show_nodes", entries)


func _start_note(id: String, starts_for: String, owner_label: String, kind: String, choosing: bool) -> String:
	if starts_for == kind:
		return "Hier begin jij, gratis."
	if not choosing:
		var where := "aan de gildetafel, " if scherm.call(&"has_table") else ""
		return "Hier begint de %s. Een ander ambacht kies je met C, %stussen de golven." % [owner_label, where]
	if kind == "" or _taken == 0:
		return "Klik of druk op %d: word %s." % [_start_key(id), owner_label]
	if _armed == id:
		return "Nog een keer klikken of %d: dan word je %s." % [_start_key(id), owner_label]
	return "Klik of druk op %d om %s te worden." % [_start_key(id), owner_label]


func _on_take(id: String) -> void:
	if _web_states.get(id, "") != "open":
		scherm.call(&"sound", "fout")
		return
	if is_choosing():
		_take_start(id)
		return
	Dienst.ask(ctx, &"progress", &"request_web_node", [id])
	scherm.call(&"sound", "klik")


## Choose mode: a start was taken. Becomes its class at once when nothing is
## lost by it, else on the second take of the same start.
func _take_start(id: String) -> void:
	var kind := _class_at(id)
	if _my_class() != "" and _taken > 0 and _armed != id:
		_armed = id
		scherm.call(&"sound", "klik")
		_refresh()
		return
	Dienst.ask(ctx, &"classes", &"request_class", [kind])
	scherm.call(&"sound", "klik")
	scherm.call(&"close_screen")


func _on_pointed(id: String) -> void:
	_pointed = id
	if visible and is_choosing():
		_show_choice()


# --- choose mode: the class of the start pointed at --------------------------

## The start the right page is about: the one pointed at, else the one asked
## to confirm, else the player's own, else the first.
func _shown_start() -> String:
	for id in [_pointed, _armed]:
		if _start_key(id) > 0:
			return id
	for start in _starts:
		if start["kind"] == _my_class():
			return start["node"]
	return _starts[0]["node"] if not _starts.is_empty() else ""


func _show_choice() -> void:
	var id := _shown_start()
	var kind := _class_at(id)
	var info: Dictionary = scherm.call(&"find_class", kind)
	var label := str(info.get("label", kind.capitalize()))
	var tint := Dienst.colour(info.get("color"), unknown_class_colour)
	_choice_picture.show_for(info.get("icon"), ["kolver_" + kind], label, tint)
	_choice_name.text = label
	_choice_name.add_theme_color_override(&"font_color", tint.darkened(0.35))
	_choice_motto.text = str(info.get("motto", ""))
	_choice_motto.visible = _choice_motto.text != ""
	_choice_text.text = str(info.get("description", ""))
	var start: Dictionary = {}
	for node: Variant in Dienst.ask(ctx, &"progress", &"web_nodes", [Dienst.local_id(ctx)], []):
		if node is Dictionary and str(node.get("id", "")) == id:
			start = node
	_choice_start.text = str(start.get("description", ""))
	_choice_start.visible = not start.is_empty()
	var mine := _my_class()
	var costly := mine != "" and kind != mine and _taken > 0
	_choice_cost.visible = costly
	_choice_cost.text = "Wissel je, dan vallen je %s weg. De punten ervoor krijg je terug." % \
			Dienst.count(_taken, "genomen knoop", "genomen knopen")
	_choice_button.disabled = kind == mine or kind == ""
	if kind == mine:
		_choice_button.text = "Dit ben je al"
	elif costly and _armed == id:
		_choice_button.text = "Ja, word %s  (%d)" % [label.to_lower(), _start_key(id)]
	else:
		_choice_button.text = "Word %s  (%d)" % [label.to_lower(), _start_key(id)]


# --- helpers -----------------------------------------------------------------

func _my_class() -> String:
	return str(Dienst.ask(ctx, &"classes", &"class_of", [Dienst.local_id(ctx)], ""))


## 1, 2, 3 ... for a start node in the order of the classes; 0 for any other.
func _start_key(id: String) -> int:
	for index in _starts.size():
		if _starts[index]["node"] == id:
			return index + 1
	return 0


func _class_at(id: String) -> String:
	for start in _starts:
		if start["node"] == id:
			return start["kind"]
	return ""


## "a", "a of b", "a, b of c" ...
func _or_list(words: Array[String]) -> String:
	if words.size() < 2:
		return "".join(words)
	return "%s of %s" % [", ".join(words.slice(0, words.size() - 1)), words[-1]]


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
