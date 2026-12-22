extends Control
## The build wheel on screen. It draws what the "buildmenu" service says is
## open: the groups as parts of a parchment disc around a wax seal (letting go
## there chooses nothing), the kinds of the group pointed at as cards fanned
## out beyond the disc, each with its name, its cost and its lock, a needle
## where the mouse has steered, and beside the wheel one block of text: the
## kind pointed at, its price, why it cannot be built if so, what it does, and
## what letting go of the wheel key does now. It takes no input and decides
## nothing: the bouwmenu module owns the pointer and what it points at, says
## what letting go does, and describes the wheel in units of its own size,
## which `radius` turns into pixels.
##
## The parts are in bouwwiel.tscn; a card is wielvak.tscn, a group's name on
## the disc wielgroep.tscn.

const Dienst = preload("res://modules/scherm/dienst.gd")
const Torenvak = preload("res://modules/scherm/torenvak.gd")

const VAK := preload("res://modules/scherm/wielvak.tscn")
const GROEP := preload("res://modules/scherm/wielgroep.tscn")

## How far out the disc's inked rim lies in its texture (beelden/wiel.png),
## and the seal's in its own (beelden/zegel.png).
const DISC_RIM := 0.948
const SEAL_RIM := 0.9

@export_group("Size")
## Pixels, at 1080p, from the middle to the ring of kinds: one unit of the
## service's wheel.
@export_range(120.0, 520.0, 5.0) var radius := 360.0
## Where a group's name stands between the seal (0) and the disc's rim (1).
@export_range(0.0, 1.0, 0.01) var group_at := 0.5
## How far short of the ring of kinds the needle stops, in pixels at 1080p,
## so that it never runs onto a card. It lies under the names of the groups.
@export_range(0.0, 200.0, 5.0) var needle_short := 120.0
## How clear the names of the groups not pointed at stand on the disc.
@export_range(0.0, 1.0, 0.01) var group_alpha := 0.88
## How much the group and the seal that are pointed at grow.
@export_range(1.0, 1.5, 0.01) var pointed_scale := 1.1
## Pixels, at 1080p, from the ring of kinds to the text block on its right:
## room for a card standing on the ring there.
@export_range(0.0, 400.0, 5.0) var caption_gap := 125.0

@export_group("Colours")
@export var ink := Color(0.169, 0.129, 0.094)
@export var parchment := Color(0.957, 0.925, 0.839)
## Laid over the part of the disc that is pointed at.
@export var pointed_colour := Color(1.0, 0.72, 0.29, 0.5)
## Laid over the group whose kinds show while nothing is pointed at.
@export var shown_colour := Color(1.0, 0.72, 0.29, 0.18)
## The seal while letting go would choose a kind: it steps back.
@export var seal_resting := Color(0.8, 0.78, 0.76, 0.92)

@export_group("Motion")
## Seconds the wheel takes to appear and to go.
@export_range(0.0, 1.0, 0.01) var open_seconds := 0.09
## How small the wheel starts, as a share of its size.
@export_range(0.5, 1.0, 0.01) var open_scale := 0.9
## Seconds a group's kinds take to fan out.
@export_range(0.0, 1.0, 0.01) var fan_seconds := 0.12
## How far in the kinds start, as a share of the way to their ring.
@export_range(0.3, 1.0, 0.01) var fan_from := 0.78

var ctx: RefCounted
var scherm: Node

var _amount := 0.0
var _seen: Dictionary = {}  # the service's state while the wheel was last open
var _groups: Array = []
var _fan_group := ""
var _fan_age := 0.0
var _group_nodes: Array[Control] = []
var _cards: Array[Torenvak] = []

@onready var _wheel: Control = %Wiel
@onready var _disc: TextureRect = %Schijf
@onready var _pie: Control = %Taart
@onready var _group_layer: Control = %Groepen
@onready var _seal: Control = %Naaf
@onready var _card_layer: Control = %Vakken
@onready var _needle: Control = %Wijzer
@onready var _caption: Control = %Uitleg
@onready var _title: Label = %Naam
@onready var _why: Label = %Waarom
@onready var _text: Label = %Tekst
@onready var _deed: Label = %Doen


func setup(context: RefCounted, owner_module: Node) -> void:
	ctx = context
	scherm = owner_module
	visible = false
	_pie.draw.connect(_draw_pie)
	_needle.draw.connect(_draw_needle)
	ctx.bus.on(&"buildmenu.opened", _on_opened)
	ctx.bus.on(&"buildmenu.closed", _on_closed)
	ctx.bus.on(&"buildmenu.group", func(_data: Dictionary) -> void: scherm.call(&"sound", "klik"))


func _process(delta: float) -> void:
	if ctx == null:
		return
	var open := bool(Dienst.ask(ctx, &"buildmenu", &"wheel_open", [], false))
	_amount = move_toward(_amount, 1.0 if open else 0.0, delta / maxf(open_seconds, 0.001))
	visible = _amount > 0.0
	if not visible:
		return
	modulate.a = _amount
	_wheel.scale = Vector2.ONE * lerpf(open_scale, 1.0, ease(_amount, 0.4))
	# Closed, it fades with what it last showed.
	if open:
		var state: Variant = Dienst.ask(ctx, &"buildmenu", &"state", [], {})
		_seen = state if state is Dictionary else {}
		var groups: Variant = Dienst.ask(ctx, &"buildmenu", &"groups", [], [])
		_groups = groups if groups is Array else []
		_fan_age += delta
		_lay_out()


## Where `distance` pixels out at `angle` (radians, 0 up, clockwise) is, from
## the middle of the wheel.
func _at(angle: float, distance: float) -> Vector2:
	return Vector2(sin(angle), -cos(angle)) * distance


func _lay_out() -> void:
	var seal_radius := float(_seen.get("dead", 0.17)) * radius
	var rim := float(_seen.get("ring", 0.5)) * radius
	var hover_group := str(_seen.get("hover_group", ""))
	var hover := str(_seen.get("hover", ""))
	var shown := str(_seen.get("shown", ""))
	_disc.size = Vector2.ONE * rim * 2.0 / DISC_RIM
	_disc.position = -_disc.size * 0.5
	_seal.size = Vector2.ONE * seal_radius * 2.0 / SEAL_RIM
	_seal.position = -_seal.size * 0.5
	_seal.pivot_offset = _seal.size * 0.5
	_seal.scale = Vector2.ONE * (pointed_scale if hover == "" else 1.0)
	_seal.modulate = Color.WHITE if hover == "" else seal_resting

	while _group_nodes.size() < _groups.size():
		var made: Control = GROEP.instantiate()
		_group_layer.add_child(made)
		_group_nodes.append(made)
	while _group_nodes.size() > _groups.size():
		_group_nodes.pop_back().queue_free()
	var kinds: Array = []
	for index in _groups.size():
		var group: Dictionary = _groups[index]
		var id := str(group.get("id", ""))
		var node := _group_nodes[index]
		var picture := node.get_node(^"Beeld") as TextureRect
		picture.texture = group.get("icon") as Texture2D
		picture.visible = picture.texture != null
		(node.get_node(^"Naam") as Label).text = str(group.get("label", id))
		node.size = node.get_combined_minimum_size()
		node.position = _at(float(group.get("angle", 0.0)), lerpf(seal_radius, rim, group_at)) - node.size * 0.5
		node.pivot_offset = node.size * 0.5
		node.scale = Vector2.ONE * (pointed_scale if id == hover_group else 1.0)
		node.modulate.a = 1.0 if id == hover_group or id == shown else group_alpha
		if id == shown:
			kinds = group.get("kinds", [])

	if shown != _fan_group:
		_fan_group = shown
		_fan_age = 0.0
	while _cards.size() < kinds.size():
		var card: Torenvak = VAK.instantiate()
		_card_layer.add_child(card)
		_cards.append(card)
	while _cards.size() > kinds.size():
		_cards.pop_back().queue_free()
	var out := ease(clampf(_fan_age / maxf(fan_seconds, 0.001), 0.0, 1.0), 0.4)
	var coins := int(Dienst.ask(ctx, &"treasury", &"coins", [], 1 << 30))
	for slot in kinds.size():
		var kind: Dictionary = kinds[slot]
		var id := str(kind.get("id", ""))
		var card := _cards[slot]
		card.show_kind(kind, str(kind.get("key", "")), coins, id == hover)
		card.size = card.get_combined_minimum_size()
		card.position = _at(float(kind.get("angle", 0.0)), radius * lerpf(fan_from, 1.0, out)) - card.size * 0.5
		card.modulate.a = out
		card.z_index = 1 if id == hover else 0

	_write_caption(kinds)
	_pie.queue_redraw()
	_needle.queue_redraw()


## The text block, from what the service says: the kind pointed at, or with
## nothing pointed at the group whose kinds show (`kinds`), and what letting
## go of the wheel key does now.
func _write_caption(kinds: Array) -> void:
	var aimed: Variant = _seen.get("aimed", {})
	var kind: Dictionary = aimed if aimed is Dictionary else {}
	var wheel_key := str(Dienst.ask(ctx, &"buildmenu", &"wheel_key", [], ""))
	var release := "Laat %s los" % wheel_key if wheel_key != "" else "Laat los"
	var why := ""
	var number := ""
	if not kind.is_empty():
		var id := str(kind.get("id", ""))
		_title.text = "%s  ·  %s" % [str(kind.get("label", id)), Dienst.count(int(kind.get("cost", 0)), "duit", "duiten")]
		if not bool(kind.get("unlocked", true)):
			var unlock := str(kind.get("unlock", ""))
			why = "Op slot  ·  %s" % unlock if unlock != "" else "Op slot"
		elif not bool(kind.get("affordable", true)):
			why = "Te weinig duiten"
		_text.text = str(kind.get("description", ""))
		number = str(Dienst.ask(ctx, &"buildmenu", &"key_of", [id], ""))
	else:
		_title.text = ""
		for group: Variant in _groups:
			if group is Dictionary and str(group.get("id", "")) == str(_seen.get("shown", "")):
				_title.text = str(group.get("label", ""))
		var keys: Array = kinds.map(func(entry: Dictionary) -> String: return str(entry.get("key", ""))).filter(func(key: String) -> bool: return key != "")
		var press := ""
		if keys.size() == 1:
			press = ", of druk %s" % keys[0]
		elif keys.size() > 1:
			press = ", of druk %s tot\u00a0%s" % [keys[0], keys[-1]]
		_text.text = "Stuur de wijzer naar een kaart%s." % press
	_why.text = why
	_why.visible = why != ""
	_text.visible = _text.text != ""
	match str(_seen.get("let_go", "")):
		"take":
			_deed.text = "%s om te kiezen%s" % [release, ", of druk %s" % number if number != "" else ""]
		"refuse":
			_deed.text = "%s: niets, het is nog op slot" % release
		"step":
			_deed.text = "%s: volgende groep" % release
		_:
			_deed.text = "%s: niets  ·  RMB of Esc: dicht" % release
	_caption.reset_size()
	_caption.position = Vector2(radius + caption_gap, -_caption.size.y * 0.5)


## The parts of the disc: the one pointed at coloured in, a line between each.
func _draw_pie() -> void:
	var inner := float(_seen.get("dead", 0.17)) * radius * 0.9
	var outer := float(_seen.get("ring", 0.5)) * radius * 0.93
	var hover_group := str(_seen.get("hover_group", ""))
	var shown := str(_seen.get("shown", ""))
	for entry: Variant in _groups:
		var group: Dictionary = entry
		var id := str(group.get("id", ""))
		var angle := float(group.get("angle", 0.0))
		var half := float(group.get("half", PI))
		if id == hover_group:
			_pie.draw_colored_polygon(_part(angle, half, inner, outer), pointed_colour)
		elif id == shown and hover_group == "":
			_pie.draw_colored_polygon(_part(angle, half, inner, outer), shown_colour)
		if _groups.size() > 1:
			_pie.draw_line(_at(angle - half, inner), _at(angle - half, outer), Color(ink, 0.55), 2.0, true)


## One part of the disc as a polygon, `half` radians to either side of `angle`.
func _part(angle: float, half: float, inner: float, outer: float) -> PackedVector2Array:
	var steps := maxi(int(ceilf(half * 2.0 / deg_to_rad(6.0))), 2)
	var points := PackedVector2Array()
	for step in steps + 1:
		points.append(_at(angle - half + half * 2.0 * step / steps, outer))
	for step in steps + 1:
		points.append(_at(angle + half - half * 2.0 * step / steps, inner))
	return points


## Where the mouse has steered: a needle from the seal with a bead at its end,
## and while it is still on the seal a ring.
func _draw_needle() -> void:
	var pointer: Variant = _seen.get("pointer", Vector2.ZERO)
	var at: Vector2 = (pointer as Vector2) * radius if pointer is Vector2 else Vector2.ZERO
	at = at.limit_length(radius - needle_short)
	var seal_radius := float(_seen.get("dead", 0.17)) * radius
	if at.length() <= seal_radius:
		# On the seal a ring, and none in the very middle, so its word stays readable.
		if at.length() > 9.0:
			_needle.draw_arc(at, 9.0, 0.0, TAU, 24, Color(parchment, 0.85), 2.5, true)
		return
	var from := at.normalized() * seal_radius * 0.8
	_needle.draw_line(from, at, Color(parchment, 0.9), 7.0, true)
	_needle.draw_line(from, at, ink, 3.0, true)
	_needle.draw_circle(at, 10.0, Color(parchment, 0.95))
	_needle.draw_circle(at, 7.0, ink)
	if str(_seen.get("hover", "")) != "":
		_needle.draw_circle(at, 3.5, Color(pointed_colour, 1.0))


func _on_opened(_data: Dictionary) -> void:
	_fan_group = ""
	scherm.call(&"sound", "open")


func _on_closed(data: Dictionary) -> void:
	if str(data.get("picked", "")) != "":
		scherm.call(&"sound", "klik")
	elif not bool(data.get("tap", false)):
		scherm.call(&"sound", "dicht")
