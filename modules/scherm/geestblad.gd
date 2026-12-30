extends PanelContainer
## The panel for a mind that is out of its body (kolvers.mind_board()): what it is in,
## what it may still throw, as pots and as a number, how long it still has, and its keys.
## It stands where the hand panel stands otherwise; speelbeeld.gd shows one of the two.

const Knallen = preload("res://modules/scherm/knallen.gd")
const Toetsregel = preload("res://sfeer/papier/toetsregel.gd")

## Below this share of its time the bar turns red.
@export_range(0.0, 1.0, 0.01) var hurry := 0.25
## With more than this many shots the pots are small.
@export_range(1, 40) var many := 12
## The size of a pot and the room between two, with few and with many.
@export var few_pots := Vector2(7.0, 7.0)
@export var many_pots := Vector2(4.0, 3.0)

@onready var _title: Label = %Titel
@onready var _shots: Label = %Schoten
@onready var _pots: Knallen = %Potten
@onready var _time: ProgressBar = %Tijd
@onready var _keys: Toetsregel = %Toetsen


func show_board(board: Dictionary) -> void:
	visible = not board.is_empty()
	if not visible:
		return
	var most := int(board.get("shots_total", 0))
	var pot := many_pots if most > many else few_pots
	_title.text = str(board.get("title", ""))
	_shots.text = str(int(board.get("shots", 0)))
	_pots.radius = pot.x
	_pots.spacing = pot.y
	_pots.maximum = most
	_pots.charges = float(board.get("shots", 0))
	_time.value = clampf(float(board.get("left", 0.0)) / maxf(float(board.get("total", 0.0)), 0.01), 0.0, 1.0)
	_time.theme_type_variation = &"BalkGoud" if _time.value > hurry else &"Balk"
	_keys.text = str(board.get("keys", ""))
