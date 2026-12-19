extends "res://core/module.gd"
## Debug overlay. Shows the network state and one line from every service that
## offers `debug_text()`. It knows no module by name.

const REFRESH_SECONDS := 0.2
const HELP := "WASD move   Space jump   hold LMB wind up, release to strike   R or wheel: stroke   RMB blast   T reset pins   Esc free mouse"

var _label: Label
var _elapsed := 0.0


func _module_setup() -> void:
	if ctx.headless:
		return
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)

	var help := Label.new()
	help.text = HELP
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.position += Vector2(12, -8)
	help.add_theme_font_size_override("font_size", 12)
	help.modulate = Color(1, 1, 1, 0.7)
	layer.add_child(help)


func _process(delta: float) -> void:
	if _label == null:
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
