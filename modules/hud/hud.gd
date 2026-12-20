extends "res://core/module.gd"
## Debug overlay. Shows the network state and one line from every service that
## offers `debug_text()`. It knows no module by name. The layout and the help
## line are in hud.tscn.

const REFRESH_SECONDS := 0.2

var _elapsed := 0.0

@onready var _label: Label = %Regels


func _process(delta: float) -> void:
	if ctx == null:
		return
	_elapsed += delta
	if _elapsed < REFRESH_SECONDS:
		return
	_elapsed = 0.0
	var lines: Array[String] = [
		"TORENGOLF  %d fps" % Engine.get_frames_per_second(),
		ctx.net.debug_text(),
	]
	for service_name: StringName in ctx.service_names():
		var provider := ctx.service(service_name)
		if provider != null and provider.has_method("debug_text"):
			lines.append(str(provider.debug_text()))
	_label.text = "\n".join(lines)
