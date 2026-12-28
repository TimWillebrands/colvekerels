extends "res://core/module.gd"
## Debug overlay. Shows the network state and one line from every service that
## offers `debug_text()`. It knows no module by name. The layout and the help
## line are in hud.tscn. F3 shows and hides it.

const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")

const REFRESH_SECONDS := 0.2

## Off: the overlay starts hidden and F3 brings it up.
@export var start_visible := true
## The line of keys at the bottom. Off in a ruleset that explains itself.
@export var show_help := true
## That line for a player with a controller.
@export_multiline var pad_help := "Sticks lopen en kijken   A of LB springen   B bukken   L3 sprinten   RT laden en loslaten   D-pad slag kiezen   LT knal   R3 polsstok   D-pad neer kegels recht"

var _elapsed := 0.0

@onready var _screen: CanvasLayer = $Scherm
@onready var _label: Label = %Regels
@onready var _help: Label = $Scherm/Hulp
@onready var _key_help := _help.text


func _module_setup() -> void:
	InputUtil.ensure_key(&"hud_toggle", KEY_F3)
	_screen.visible = start_visible
	_help.visible = show_help


func _unhandled_input(event: InputEvent) -> void:
	if ctx != null and event.is_action_pressed(&"hud_toggle"):
		_screen.visible = not _screen.visible


func _process(delta: float) -> void:
	if ctx == null or not _screen.visible:
		return
	_elapsed += delta
	if _elapsed < REFRESH_SECONDS:
		return
	_elapsed = 0.0
	_help.text = pad_help if Pad.active else _key_help
	var lines: Array[String] = [
		"COLVEKERELS  %d fps" % Engine.get_frames_per_second(),
		ctx.net.debug_text(),
	]
	for service_name: StringName in ctx.service_names():
		var provider := ctx.service(service_name)
		if provider != null and provider.has_method("debug_text"):
			lines.append(str(provider.debug_text()))
	_label.text = "\n".join(lines)
