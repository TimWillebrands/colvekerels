extends VBoxContainer
## One path in the book: its name, its steps (taken, next, later), what the
## next step gives, and a button to take it.


const NUMERALS: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

signal step_requested(path: String)

var path := ""

@onready var _name: Label = %Naam
@onready var _about: Label = %Over
@onready var _steps: HBoxContainer = %Stappen
@onready var _next: Label = %Volgende
@onready var _button: Button = %Leer


func _ready() -> void:
	_button.pressed.connect(func() -> void: step_requested.emit(path))


## `info` is one entry of progress.paths(); `taken` how many steps this player
## has on it; `points` how many they can spend.
func show_path(info: Dictionary, taken: int, points: int) -> void:
	path = str(info.get("id", ""))
	_name.text = str(info.get("label", path.capitalize()))
	_about.text = str(info.get("description", ""))
	var steps: Array = info.get("steps", []) if info.get("steps") is Array else []
	while _steps.get_child_count() < steps.size():
		_steps.add_child(_make_step())
	while _steps.get_child_count() > steps.size():
		_steps.get_child(_steps.get_child_count() - 1).free()
	for index in steps.size():
		var step: Dictionary = steps[index] if steps[index] is Dictionary else {}
		var box: PanelContainer = _steps.get_child(index)
		var number: Label = box.get_child(0).get_child(0)
		var label: Label = box.get_child(0).get_child(1)
		number.text = NUMERALS[index] if index < NUMERALS.size() else str(index + 1)
		label.text = str(step.get("label", ""))
		box.tooltip_text = "%s\n%s" % [label.text, str(step.get("description", ""))]
		if index < taken:
			box.theme_type_variation = &"VakGekozen"
			box.modulate = Color.WHITE
		elif index == taken:
			box.theme_type_variation = &"Paneel"
			box.modulate = Color.WHITE
		else:
			box.theme_type_variation = &"VakDicht"
			box.modulate = Color(1, 1, 1, 0.8)
	if taken >= steps.size():
		_next.text = "Alle stappen gezet."
		_button.text = "Voltooid"
		_button.disabled = true
	else:
		var step: Dictionary = steps[taken] if steps[taken] is Dictionary else {}
		_next.text = "Volgende: %s. %s" % [str(step.get("label", "")), str(step.get("description", ""))]
		_button.text = "Leer  (1 punt)" if points > 0 else "Geen punten"
		_button.disabled = points <= 0


func _make_step() -> PanelContainer:
	var box := PanelContainer.new()
	box.theme_type_variation = &"VakDicht"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	var number := Label.new()
	number.theme_type_variation = &"ToetsTekst"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var label := Label.new()
	label.theme_type_variation = &"Klein"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(120, 0)
	column.add_child(number)
	column.add_child(label)
	box.add_child(column)
	return box
