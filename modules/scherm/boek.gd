extends Control
## The progression book. It has two spreads, with a bookmark each: "Jij", the
## player's growth web, and "Het gilde", the guild's tree, which the whole team
## buys from. Both are a Webkaart, laid out as their nodes say: what you hold
## is gold, what you can take now glows, the rest is grey, and what another
## choice closed is struck through. It opens at the spread with points to
## spend. It reads the progress service while open and asks it to spend points
## when a node is clicked.
##
## A guild node that needs several others (`needs`) shows how many of them are
## there, "1/2", and its text names the ones that are missing.
##
## The guild's nodes stand at their `pos`, in units of `tree_column` and
## `tree_row`. When none has one, they are laid out from `requires`: roots side
## by side, each node under the one it needs.
##
## The web has two modes. Grow: as above. Choose: a class is picked by taking
## its start node. Only the starts can be taken, the rest of the web stays
## grey so the player sees where each start leads, and a page beside it shows
## the class of the start pointed at. The book chooses
## while the player has no class, and after choose() (key C) until it closes.
## Changing class gives the web's points back and drops the nodes taken, so
## when there are any, taking a start asks once more before it happens.

const Pad = preload("res://core/pad.gd")
const Dienst = preload("res://modules/scherm/dienst.gd")
const Toetsregel = preload("res://sfeer/papier/toetsregel.gd")
const Toets = preload("res://sfeer/papier/toets.gd")
const Plaatje = preload("res://modules/scherm/plaatje.gd")

## Seconds between reading the progress service while the book is open.
@export var refresh_seconds := 0.25
## The guild's tree: pixels between two nodes side by side, and between a
## node and the ones under it.
@export var tree_column := 150.0
@export var tree_row := 150.0
## The words over each part of the guild's tree, by the `keten` of its nodes.
@export var chain_words: Dictionary[String, String] = {
	"geschut": "Geschut", "aanvoer": "Aanvoer", "wegen": "Wegen",
}
## Rows above its highest node where they stand.
@export var chain_words_up := 0.62
## Laid over the bookmark of the spread that is not open.
@export var mark_shut := Color(0.72, 0.66, 0.58)
## A start node of a class the classes service does not know.
@export var unknown_class_colour := Color(0.6, 0.55, 0.48)

## The keys at the bottom while a class is chosen.
@export var choose_hint := "{kiezen} kiezen  ·  {ui_accept} nemen  ·  {ui_cancel} sluiten"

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
var _guild := false      # the guild's spread is open, not the player's

@onready var _who: Label = %Wie
@onready var _experience: ProgressBar = %Ervaring
@onready var _points: Label = %Punten
@onready var _web: Control = %Web
@onready var _team_points: Label = %Gildepunten
@onready var _tree: Control = %Boom
@onready var _empty_left: Label = %GeenWeb
@onready var _empty_right: Label = %GeenGilde
@onready var _guild_page: Control = %Gilde
@onready var _own_page: Control = %Jij
@onready var _marks: Control = %Bladwijzers
@onready var _own_mark: Button = %BladJij
@onready var _guild_mark: Button = %BladGilde
@onready var _choice_page: Control = %Keuze
@onready var _choice_picture: Plaatje = %Plaatje
@onready var _choice_name: Label = %Ambachtnaam
@onready var _choice_text: Label = %Ambachtuitleg
@onready var _choice_start: Label = %Begin
@onready var _choice_cost: Label = %Kosten
@onready var _choice_button: Button = %Kies
@onready var _hint: Toetsregel = %Hint
@onready var _grow_hint := _hint.text
@onready var _grow_hint_pad := _hint.pad_text


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	set_process(false)
	ctx.bus.on(&"progress.changed", _on_changed)
	_web.connect(&"picked", _on_take)
	_web.connect(&"pointed", _on_pointed)
	_tree.connect(&"picked", _on_buy)
	Toets.on_button(_own_mark, &"links", true)
	Toets.on_button(_guild_mark, &"rechts", true)
	Toets.on_button(_choice_button, &"ui_accept")
	_choice_button.pressed.connect(func() -> void: _on_take(_shown_start()))
	_own_mark.pressed.connect(turn_to.bind(false))
	_guild_mark.pressed.connect(turn_to.bind(true))
	_tree.set(&"legend", [["held", "Gekocht"], ["open", "Te koop"], ["closed", "Nog niet"], ["shut", "Vervallen"]])


func open_screen() -> void:
	var own := int(Dienst.ask(ctx, &"progress", &"points", [Dienst.local_id(ctx)], 0))
	var team := int(Dienst.ask(ctx, &"progress", &"team_points", [], 0))
	if own > 0 or team > 0:
		_guild = own <= 0
	if is_choosing():
		_guild = false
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
	(_tree if _guild else _web).call_deferred(&"grab_focus")
	if is_choosing():
		_web.call_deferred(&"focus_node", _shown_start())
	elif Pad.active:
		(_tree if _guild else _web).call_deferred(&"begin_walk")


func close_screen() -> void:
	visible = false
	set_process(false)
	_changing = false
	_armed = ""


## Switches the web to choose mode, to change class. Stays until the book
## closes.
func choose() -> void:
	_changing = true
	_guild = false
	_armed = ""
	if visible:
		_refresh()
		_web.grab_focus()
		_web.call(&"focus_node", _shown_start())


## To the guild's spread, or to the player's own.
func turn_to(guild: bool) -> void:
	if is_choosing() or _guild == guild:
		return
	_guild = guild
	scherm.call(&"sound", "klik")
	_refresh()
	var map := _tree if _guild else _web
	# Its size is known once the containers have laid it out.
	map.call_deferred(&"fit")
	map.call_deferred(&"grab_focus")
	if Pad.active:
		map.call_deferred(&"begin_walk")


func is_choosing() -> bool:
	return _changing or _my_class() == ""


## In choose mode the number keys take the starts, in the order of the
## classes; else 1 and 2 turn to a spread. Returns true when the key was used.
func key_pressed(event: InputEventKey) -> bool:
	var index := event.physical_keycode - KEY_1
	if not is_choosing() and index in [0, 1]:
		turn_to(index == 1)
		return true
	if not is_choosing() or index < 0 or index >= _starts.size():
		return false
	var id := str(_starts[index]["node"])
	_web.call(&"focus_node", id)
	_on_take(id)
	return true


## On a controller the shoulders turn to the player's spread and to the
## guild's, and Y asks for another class. Returns true when the button was used.
func pad_pressed(event: InputEventJoypadButton) -> bool:
	match event.button_index:
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			turn_to(event.button_index == JOY_BUTTON_RIGHT_SHOULDER)
		JOY_BUTTON_Y:
			scherm.call(&"toggle_choice")
		_:
			return false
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
	_points.visible = has_progress and not choosing
	if choosing:
		_who.text = "Kies een ambacht" if kind == "" else "Ander ambacht kiezen"
		_hint.text = choose_hint
		_hint.pad_text = ""
	else:
		_who.text = "%s  ·  niveau %d" % [class_label, level] if has_progress else class_label
		_points.text = Dienst.count(points, "punt", "punten")
		_hint.text = _grow_hint
		_hint.pad_text = _grow_hint_pad
	_own_page.visible = choosing or not _guild
	_guild_page.visible = not choosing and _guild
	_choice_page.visible = choosing
	_marks.visible = not choosing
	if choosing:
		_show_choice()
		return
	var team := int(Dienst.ask(ctx, &"progress", &"team_points", [], 0))
	_own_mark.text = _mark_text("Jij", points)
	_guild_mark.text = _mark_text("Het gilde", team)
	_own_mark.modulate = mark_shut if _guild else Color.WHITE
	_guild_mark.modulate = Color.WHITE if _guild else mark_shut
	_show_tree()


## "Jij  ·  3 vrij": a bookmark tells where points are waiting.
func _mark_text(label: String, points: int) -> String:
	return label + ("  ·  %d vrij" % points if points > 0 else "")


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
				entry["glyph"] = "" if Pad.active else str(_start_key(id))
				# The right page tells it all; a box here would hide another start.
				entry["no_tip"] = true
			elif starts_for == kind:
				entry["note"] = "Jouw startpunt"
			else:
				entry["note"] = "%s  ·  Wisselen tussen golven" % Toets.word_of(&"ander_ambacht") + (" bij de gildetafel" if scherm.call(&"has_table") else "")
		elif choosing:
			entry["note"] = "Vervalt bij wisselen" if state == "held" else "Kies eerst een ambacht"
		elif state == "held":
			entry["note"] = "Genomen"
		elif state == "open":
			entry["note"] = "Nemen  ·  1 punt"
		elif state == "next":
			entry["note"] = "1 punt nodig"
		else:
			entry["note"] = "Neem eerst een aangrenzende knoop"
		entries.append(entry)
	_empty_left.visible = entries.is_empty()
	_web.visible = not entries.is_empty()
	var mine: Dictionary = scherm.call(&"find_class", kind)
	var legend: Array = []
	if choosing:
		legend.append(["open", "Startpunt"])
		if _taken > 0:
			legend.append(["held", "Vervalt bij wisselen"])
		legend.append(["closed", "Later"])
	else:
		legend.append(["start", "Jouw begin", Dienst.colour(mine.get("color"), unknown_class_colour)])
		legend.append_array([["held", "Genomen"], ["open", "Beschikbaar"] if points > 0 else ["next", "1 punt nodig"], ["closed", "Buiten bereik"]])
	_web.set(&"legend", legend)
	_web.set(&"headings", Dienst.ask(ctx, &"progress", &"web_words", [], []))
	_web.set(&"walk_open_only", choosing)
	_web.call(&"show_nodes", entries)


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
	_choice_text.text = str(info.get("description", ""))
	var start: Dictionary = {}
	for node: Variant in Dienst.ask(ctx, &"progress", &"web_nodes", [Dienst.local_id(ctx)], []):
		if node is Dictionary and str(node.get("id", "")) == id:
			start = node
	_choice_start.text = str(start.get("description", ""))
	_choice_start.visible = _choice_start.text != ""
	var mine := _my_class()
	var costly := mine != "" and kind != mine and _taken > 0
	_choice_cost.visible = costly
	_choice_cost.text = "1 knoop vervalt. Je krijgt je punt terug." if _taken == 1 else \
			"%d knopen vervallen. Je krijgt je punten terug." % _taken
	_choice_button.disabled = kind == mine or kind == ""
	if kind == mine:
		_choice_button.text = "Huidig ambacht"
	elif costly and _armed == id:
		_choice_button.text = "Wissel bevestigen"
	else:
		_choice_button.text = "Word %s" % label.to_lower()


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
	var placed: bool = by_id.values().any(func(node: Dictionary) -> bool: return node.get("pos", Vector2.ZERO) != Vector2.ZERO)
	var places := {} if placed else _tree_places(nodes, by_id)
	var entries: Array[Dictionary] = []
	var chains := {}  # keten -> [lowest x, highest x, highest place]
	_tree_states.clear()
	for id: String in by_id:
		var node: Dictionary = by_id[id]
		var cost := int(node.get("cost", 0))
		var needs := _needs(node, by_id)
		var bought := bool(node.get("bought", false))
		var state := "held" if bought else ("open" if bool(node.get("available", false)) else "closed")
		if bool(node.get("closed", false)):
			state = "shut"
		_tree_states[id] = state
		var unlocks := str(node.get("unlocks", ""))
		var icon: Texture2D = Plaatje.find(null, [unlocks]) if unlocks != "" else null
		var lacks := int(node.get("lacks", 0))
		var note := "Gekocht"
		if state == "open":
			note = "Kopen  ·  %s" % Dienst.count(cost, "gildepunt", "gildepunten")
		elif state == "shut":
			note = "Vervallen  ·  het gilde koos %s" % _chosen_of(str(node.get("keuze", "")), by_id)
		elif not bought and lacks > 0:
			note = _missing(node, needs, by_id)
		elif not bought:
			note = "%s nodig  ·  %d beschikbaar" % [Dienst.count(cost, "gildepunt", "gildepunten"), team]
		var at: Vector2 = (node.get("pos", Vector2.ZERO) as Vector2) * Vector2(tree_column, tree_row) if placed \
				else places.get(id, Vector2.ZERO)
		var chain := str(node.get("keten", ""))
		if placed and chain_words.has(chain):
			var span: Array = chains.get(chain, [at.x, at.x, at.y])
			chains[chain] = [minf(span[0], at.x), maxf(span[1], at.x), minf(span[2], at.y)]
		entries.append({
			"id": id, "label": str(node.get("label", id)), "description": str(node.get("description", "")),
			"pos": at, "links": needs, "choice": str(node.get("keuze", "")),
			"state": state, "size": "groot" if unlocks != "" else "klein", "cost": cost,
			"tally": "%d/%d" % [int(node["needs"]) - lacks, node["needs"]] if lacks > 0 and int(node.get("needs", 1)) > 1 else "",
			"icon": icon, "glyph": unlocks.substr(0, 1).to_upper() if unlocks != "" and icon == null else "",
			"name_always": true, "note": note,
		})
	var words: Array = []
	for chain: String in chains:
		var span: Array = chains[chain]
		words.append([Vector2((span[0] + span[1]) * 0.5, span[2] - chain_words_up * tree_row), chain_words[chain]])
	_tree.set(&"headings", words)
	_empty_right.visible = entries.is_empty()
	_tree.visible = not entries.is_empty()
	_tree.call(&"show_nodes", entries)


## The nodes that lead to this one.
func _needs(node: Dictionary, by_id: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for other: Variant in [node.get("requires", "")] + Array(node.get("requires_any", [])):
		if by_id.has(str(other)) and not out.has(str(other)):
			out.append(str(other))
	return out


## What has to be bought before this node opens. Nodes that exclude each other
## count as one way: "Stokersgilde en (Weerhaken of Snelle pezen)".
func _missing(node: Dictionary, needs: Array[String], by_id: Dictionary) -> String:
	var lacks := int(node["lacks"])
	var ways := {}  # a choice, or the id of a node without one -> the labels still to be had
	for id in needs:
		var other: Dictionary = by_id[id]
		if not bool(other.get("bought", false)) and not bool(other.get("closed", false)):
			var choice := str(other.get("keuze", ""))
			var way := "keuze " + choice if choice != "" else id
			ways[way] = ways.get(way, []) + [str(other.get("label", id))]
	var all := ways.size() <= lacks
	var words: Array[String] = []
	for labels: Array in ways.values():
		var either := " of ".join(labels)
		words.append("(%s)" % either if labels.size() > 1 and all and ways.size() > 1 else either)
	var told := "%d van %d nodig" % [node["needs"], needs.size()] if int(node.get("needs", 1)) > 1 else ""
	if all:
		return ("%s  ·  Nog %s" % [told, " en ".join(words)]) if told != "" else "Vereist %s" % " en ".join(words)
	if words.size() > 3:
		return told if told != "" else "Vereist een van de knopen hierboven"
	return ("%s  ·  Nog %s" % [told, " of ".join(words)]) if told != "" else "Vereist %s" % " of ".join(words)


## The label of the node that was bought of this choice.
func _chosen_of(choice: String, by_id: Dictionary) -> String:
	for node: Dictionary in by_id.values():
		if str(node.get("keuze", "")) == choice and bool(node.get("bought", false)):
			return str(node.get("label", ""))
	return "anders"


## Where each guild node stands when they do not say so: every root in its own column, side by side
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
