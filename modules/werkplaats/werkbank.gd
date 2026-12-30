extends "res://core/module.gd"
## What one person sees of the workshop: the panels (scherm.gd) around the world
## (wereld.gd), joined to the session (service "workshop"). Nothing is decided here: the
## panels ask, the document answers, and what somebody else does comes in as news.
##
## A headless peer has none of this: it only keeps the document, and passes on where
## everybody looks.
##
## Service "workshop_view", only with a window: what this person sees.
##   open_path() -> String     the file that is open
##   open_file(path)
##   world, sheet              the nodes in the middle

const Scherm = preload("res://modules/werkplaats/scherm.gd")
const World = preload("res://modules/werkplaats/wereld.gd")
const Sheet = preload("res://modules/werkplaats/muziekblad.gd")
const Blikken = preload("res://modules/werkplaats/wereld_samen.gd")
const Kit = preload("res://bouwdoos/kit.gd")

## In `ctx.session`: the file that was open, for who comes back from trying it.
const OPEN := "werkplaats_open"
## The colour that each next person has, by the name it has in the palette.
const COLOURS: PackedStringArray = ["one", "two", "three", "four", "five", "six"]

## The file that is open at the start.
@export var first_file := "thuis/proefbaan"

var screen: Scherm
var world: World
var sheet: Sheet
var _workshop: Object
var _together: Blikken  # without a window too: a host passes on where the others look
var _seen := 0        # up to which change this person has the news
var _open := ""
var _telling := false # the panels tell the world something: what it answers is no news to them


func _module_setup() -> void:
	ctx.bus.on(&"workshop.opened", _on_opened)
	ctx.bus.on(&"workshop.changed", _on_changed)
	ctx.bus.on(&"workshop.people", _on_people)
	ctx.bus.on(&"workshop.talk", _on_talk)


func _module_start() -> void:
	_workshop = ctx.service(&"workshop")
	_together = Blikken.new(ctx, _workshop)
	if ctx.headless and not ctx.args.has("werkbank"):
		return
	Kit.workshop = true
	var over := CanvasLayer.new()
	over.name = "Panelen"
	add_child(over)
	screen = Scherm.new()
	screen.ask = _carry
	screen.wish = _on_wish
	screen.point_chosen = func() -> bool: return world != null and world.chosen_point() >= 0
	over.add_child(screen)
	# After the panels: the mouse and Esc come here first.
	world = World.new(ctx, _workshop, _together)
	world.chosen_changed.connect(func(ids: Array) -> void:
		if not _telling:
			screen.choose(ids))
	world.mode_changed.connect(screen.mode)
	world.menu_wanted.connect(screen.menu)
	world.open_wanted.connect(open_file)
	world.refused.connect(func(why: String) -> void: screen.say(why, true))
	world.closed.connect(func(why: String) -> void: screen.say(why, true))
	world.painted.connect(_on_painted)
	add_child(world)
	world.pictures.ready_to_show.connect(func(_key: String) -> void: screen.queue_redraw())
	screen.pictures(world.pictures.picture)
	sheet = Sheet.new(ctx, _workshop)
	sheet.chosen_changed.connect(func(ids: Array) -> void:
		if not _telling:
			screen.choose(ids))
	sheet.menu_wanted.connect(screen.menu)
	sheet.area_wanted.connect(func(bars: Array, parts: Array) -> void: screen.about({"bars": bars, "parts": parts}))
	sheet.refused.connect(func(why: String) -> void: screen.say(why, true))
	over.add_child(sheet)
	over.move_child(sheet, 0)   # the panels lie over it
	ctx.provide(&"workshop_view", self)
	if _workshop.is_open():
		_on_opened({})


func _module_teardown() -> void:
	Kit.workshop = false
	if _open != "":
		ctx.session[OPEN] = _open


func open_path() -> String:
	return _open


func open_file(path: String) -> void:
	_open = path
	if screen != null:
		screen.open(path)


func _on_opened(_data: Dictionary) -> void:
	if screen == null:
		return
	_seen = _workshop.revision()
	screen.offer(_workshop.names())
	open_file(str(ctx.session.get(OPEN, ctx.args.get("bestand", first_file))))
	_on_people({})
	_on_talk({})


func _carry(number: int, request: String) -> void:
	_workshop.ask(request, func(answer: String) -> void:
		if is_instance_valid(screen):
			screen.answer(number, answer))


func _on_changed(_data: Dictionary) -> void:
	if screen == null:
		return
	world.follow()
	sheet.follow()
	_workshop.ask(JSON.stringify({"do": "since", "rev": _seen}), func(answer: String) -> void: screen.news(answer))
	_seen = _workshop.revision()


func _on_people(_data: Dictionary) -> void:
	if screen == null:
		return
	var here: Array = []
	for person: Dictionary in _workshop.people():
		var me: bool = person["peer"] == ctx.net.local_id()
		var agent: bool = person.get("agent", false)
		here.append({"name": person["name"], "colour": COLOURS[here.size() % COLOURS.size()], "peer": person["peer"],
				"tag": "You" if me else "Agent" if agent else "", "out": ctx.net.is_host() and not me and not agent})
	screen.people(here, _workshop.can_invite(), _workshop.agents(), _workshop.agent_lacks())


func _on_talk(_data: Dictionary) -> void:
	if screen != null and _workshop.conversation() != null:
		screen.talk(_workshop.conversation().rows())


## One stroke is one area: the hand is free again after it.
func _on_painted(stroke: Array) -> void:
	world.hand()
	screen.about({"strokes": stroke})


func _on_wish(what: Dictionary) -> void:
	match what["wish"]:
		"choose":
			# A wave or a rule is in no place: then nothing is chosen in the world.
			_telling = true
			var ids: Array = (what["ids"] as Array).map(func(id: float) -> int: return int(id))
			world.choose(ids)
			sheet.choose(ids)
			_telling = false
		"place":
			world.place(what["kind"], what["keys"])
		"mode":
			world.set_mode(int(what["mode"]))
		"grid":
			world.set_grid(what["metres"], what["degrees"])
		"middle":
			var box: Array = what["box"]
			world.set_middle(Rect2(box[0], box[1], box[2], box[3]))
			sheet.set_middle(Rect2(box[0], box[1], box[2], box[3]))
		"brush":
			world.brush()
		"area":
			world.sketch(what["strokes"])
		"invite":
			_workshop.invite(func(words: String, good: bool) -> void: screen.say(words, not good))
		"agents":
			_workshop.let_agents(what["on"])
		"say":
			_workshop.ask_agent(what["text"], what["about"])
		"halt":
			_workshop.conversation().halt()
		"new_chat":
			_workshop.conversation().new_chat()
		"out":
			_workshop.put_out(int(what["peer"]))
		"try":
			_workshop.try_file(_open, func(why: String) -> void:
				if why != "":
					screen.say(why, true))
		"open":
			_open = str(what.get("path", _open))
			_telling = true
			if sheet.open(_open):
				world.close()
			else:
				sheet.close()
				world.open(_open)
			_telling = false
