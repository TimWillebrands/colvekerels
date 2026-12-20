extends PanelContainer
## One thing the guild can buy for the whole team: a tower to unlock or an
## improvement. Indented under the node it needs, so the list reads as a tree.

const Plaatje = preload("res://modules/scherm/plaatje.gd")

signal buy_requested(node: String)

## Pixels of indent per step down the tree.
@export var indent := 40

var node_id := ""

@onready var _indent: Control = %Inspringing
@onready var _branch: TextureRect = %Tak
@onready var _picture: Plaatje = %Plaatje
@onready var _name: Label = %Naam
@onready var _about: Label = %Over
@onready var _needs: Label = %Vereist
@onready var _button: Button = %Koop


func _ready() -> void:
	_button.pressed.connect(func() -> void: buy_requested.emit(node_id))


## `info` is one entry of progress.team_nodes(); `depth` its place in the tree;
## `needs_label` the name of the node it requires ("" when it requires none or
## that one is bought); `points` the team's points.
func show_node(info: Dictionary, depth: int, needs_label: String, points: int) -> void:
	node_id = str(info.get("id", ""))
	var label := str(info.get("label", node_id.capitalize()))
	var tower := str(info.get("unlocks", ""))
	var cost := int(info.get("cost", 0))
	var bought := bool(info.get("bought", false))
	var available := bool(info.get("available", true))
	_indent.custom_minimum_size.x = indent * depth
	_branch.visible = depth > 0
	_name.text = label
	_about.text = str(info.get("description", ""))
	_picture.show_for(null, [tower] if tower != "" else [], label, Color(0.76, 0.6, 0.38) if tower != "" else Color(0.37, 0.65, 0.54))
	var points_text := "%d %s" % [cost, "punt" if cost == 1 else "punten"]
	if bought:
		theme_type_variation = &"VakGekozen"
		_needs.text = ""
		_button.text = "Gekocht"
		_button.disabled = true
	elif needs_label != "":
		theme_type_variation = &"VakDicht"
		_needs.text = "Eerst: %s" % needs_label
		_button.text = points_text
		_button.disabled = true
	else:
		# "available" from the service also says whether the team can pay;
		# the points are checked here so the reason can be told.
		theme_type_variation = &"Vak"
		_needs.text = "Kost %s" % points_text
		if points < cost:
			_button.text = "Te weinig punten"
		elif not available:
			_button.text = "Nog niet te koop"
		else:
			_button.text = "Koop  (%s)" % points_text
		_button.disabled = points < cost or not available
	_needs.visible = _needs.text != ""
