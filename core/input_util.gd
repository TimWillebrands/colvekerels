extends RefCounted
## Input actions are registered in code by the module that uses them,
## so removing a module also removes its bindings.


static func ensure_key(action: StringName, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)


static func ensure_mouse(action: StringName, button: MouseButton) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


## Adds a controller button (or two) to an action, on any controller. The keyboard and
## mouse keep theirs. An action that has a controller button already (from the
## project's Input Map) keeps that one. The triggers are buttons too: see
## core/pad.gd.
static func ensure_pad(action: StringName, button: JoyButton, second := JOY_BUTTON_INVALID) -> void:
	var events: Array[InputEvent] = []
	for index: JoyButton in [button, second]:
		if index != JOY_BUTTON_INVALID:
			var event := InputEventJoypadButton.new()
			event.button_index = index
			events.append(event)
	_add_pad(action, events)


## The same for one direction of a stick; `side` is -1 or 1.
static func ensure_stick(action: StringName, axis: JoyAxis, side: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = side
	_add_pad(action, [event])


static func _add_pad(action: StringName, events: Array[InputEvent]) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for known in InputMap.action_get_events(action):
		if known is InputEventJoypadButton or known is InputEventJoypadMotion:
			return
	for event in events:
		event.device = -1
		InputMap.action_add_event(action, event)
