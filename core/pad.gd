extends Node
## The game controller. One node under boot, on every peer with a window.
##
## Which button does what is an input action, registered by the module that
## uses it (core/input_util.gd), as for the keys. This node does the rest:
##  - it turns the analog triggers into buttons (TRIGGER_LEFT, TRIGGER_RIGHT).
##    A trigger sends an event for every bit it moves, and each of those would
##    count as a new press of its action;
##  - it lets A and B confirm and cancel in menus, which Godot leaves out;
##  - it knows whether the player's hands are on the controller (`active`), so
##    the screens can show the right button: sfeer/papier/toets.gd draws it,
##    word() names it.

const Clock = preload("res://core/clock.gd")

## Buttons no controller has, for the triggers.
const TRIGGER_LEFT := 100 as JoyButton
const TRIGGER_RIGHT := 101 as JoyButton

const TRIGGERS := {JOY_AXIS_TRIGGER_LEFT: TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT: TRIGGER_RIGHT}
const PRESS_AT := 0.4
const RELEASE_AT := 0.25
## A stick that moves this far means the player took up the controller.
const STICK_WAKES := 0.5
## Showing or capturing the pointer moves the mouse by itself, so for this
## long after the controller was used a moving mouse says nothing.
const MOUSE_WAITS := 0.3

const NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad op", JOY_BUTTON_DPAD_DOWN: "D-pad neer",
	JOY_BUTTON_DPAD_LEFT: "D-pad", JOY_BUTTON_DPAD_RIGHT: "D-pad",
	TRIGGER_LEFT: "LT", TRIGGER_RIGHT: "RT",
}
const NAMES_SONY := {
	JOY_BUTTON_A: "Kruis", JOY_BUTTON_B: "Rondje", JOY_BUTTON_X: "Vierkant", JOY_BUTTON_Y: "Driehoek",
	JOY_BUTTON_BACK: "Share", JOY_BUTTON_START: "Options",
	JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
	TRIGGER_LEFT: "L2", TRIGGER_RIGHT: "R2",
}

## The last thing the player touched was a controller.
static var active := false
## The controller in hand is a PlayStation's.
static var sony := false
## Goes up when one of these two changes, so what shows a key knows to look again.
static var changes := 0

var _held := {}  # Vector2i(device, axis) -> true
var _used_at := -INF


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for pair: Array in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], event):
			InputMap.action_add_event(pair[0], event)
	Input.joy_connection_changed.connect(_on_connection)
	get_window().window_input.connect(_on_window_input)


## From the window and not from _input(): an open screen keeps the buttons it
## uses to itself, and those count too.
func _on_window_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if event.pressed:
			_wake(event.device)
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if TRIGGERS.has(motion.axis):
			_pull(motion.device, motion.axis, motion.axis_value)
		elif absf(motion.axis_value) >= STICK_WAKES:
			_wake(motion.device)
	elif event is InputEventKey or event is InputEventMouseButton:
		_tell(false, sony)
	elif event is InputEventMouseMotion and Clock.now() - _used_at > MOUSE_WAITS \
			and event.screen_relative.length() > 2.0:
		_tell(false, sony)


func _wake(device: int) -> void:
	_used_at = Clock.now()
	var brand := Input.get_joy_name(device).to_lower()
	_tell(true, ["sony", "playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5"].any(
			func(part: String) -> bool: return brand.contains(part)))


static func _tell(is_active: bool, is_sony: bool) -> void:
	if active != is_active or sony != is_sony:
		active = is_active
		sony = is_sony
		changes += 1


func _pull(device: int, axis: JoyAxis, value: float) -> void:
	var key := Vector2i(device, axis)
	var held := _held.has(key)
	if held == (value > (RELEASE_AT if held else PRESS_AT)):
		return
	if held:
		_held.erase(key)
	else:
		_held[key] = true
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = TRIGGERS[axis]
	event.pressed = not held
	event.pressure = value
	Input.parse_input_event(event)


## A controller that drops out lets go of its triggers, and the keyboard's
## names come back.
func _on_connection(device: int, connected: bool) -> void:
	if connected:
		return
	for axis: JoyAxis in TRIGGERS:
		_pull(device, axis, 0.0)
	_tell(false, sony)


## What to call the control of `action`: the name of its button while the
## player holds a controller, else `key`, the words for keyboard and mouse.
static func word(action: StringName, key: String) -> String:
	if not active or not InputMap.has_action(action):
		return key
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			return button_name(event.button_index)
	return key


static func button_name(button: JoyButton) -> String:
	if sony and NAMES_SONY.has(button):
		return NAMES_SONY[button]
	return NAMES.get(button, "?")
