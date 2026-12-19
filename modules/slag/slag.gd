extends "res://core/module.gd"
## The stroke. Hold to wind up, release to strike. The client asks; the host
## decides which ball is hit, or tees a new one, and sets its velocity.
##
## Uses services "kolvers" (aim, position) and "balls" (find, strike, spawn).
## Service "stroke": request_strike(kind, power), kinds(), current_kind().
## Bus: emits "stroke.struck" {peer, ball, kind, power} on every peer.

const InputUtil = preload("res://core/input_util.gd")

const KIND_ORDER: Array[String] = ["drijf", "boog", "rol"]

var _kind_index := 0
var _charging := false
var _charge := 0.0
var _label: Label
var _bar: ProgressBar


func _module_setup() -> void:
	InputUtil.ensure_mouse(&"slag_strike", MOUSE_BUTTON_LEFT)
	InputUtil.ensure_key(&"slag_cycle", KEY_R)
	ctx.net.on_event(&"slag:strike", _host_on_strike)
	ctx.net.on_event(&"slag:struck", _on_struck)
	ctx.provide(&"stroke", self)
	if not ctx.headless:
		_build_ui()


# --- service ---------------------------------------------------------------

func kinds() -> Array[String]:
	return KIND_ORDER


func current_kind() -> String:
	return KIND_ORDER[_kind_index]


## Ask the host for a stroke along the local kolver's aim. `power` is 0 to 1.
func request_strike(kind: String, power: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return
	var aim: Dictionary = kolvers.local_aim()
	if aim.is_empty():
		return
	ctx.net.send_to_host(&"slag:strike", {
		"kind": kind, "power": power, "yaw": aim["yaw"], "pitch": aim["pitch"],
	})


# --- host ------------------------------------------------------------------

func _host_on_strike(sender: int, data: Variant) -> void:
	var kolvers := ctx.service(&"kolvers")
	var balls := ctx.service(&"balls")
	if kolvers == null or balls == null or not (data is Dictionary):
		return
	var request: Dictionary = data
	var kind := str(request.get("kind", "drijf"))
	var all_kinds: Dictionary = cfg.value("kinds", {})
	if not all_kinds.has(kind):
		return
	var found: Variant = kolvers.position_of(sender)
	if found == null:
		return
	var at: Vector3 = found
	var spec: Dictionary = all_kinds[kind]
	var power := clampf(float(request.get("power", 0.0)), 0.05, 1.0)
	var yaw := float(request.get("yaw", 0.0))
	var pitch := clampf(float(request.get("pitch", 0.0)), -1.45, 1.45)

	# Loft comes from the stroke kind; looking up or down trims it.
	var loft := deg_to_rad(float(spec.get("loft_deg", 10.0)))
	loft = clampf(loft + pitch * cfg.num("pitch_loft_gain", 0.5), 0.0, 1.4)
	var speed := lerpf(float(spec.get("min_speed", 5.0)), float(spec.get("max_speed", 40.0)), power)
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var velocity := (forward * cos(loft) + Vector3.UP * sin(loft)) * speed

	# Play the nearest ball in reach, or tee a new one.
	var reach_point := at + forward * 0.6 + Vector3.UP * 0.3
	var ball_id: int = balls.nearest_ball(reach_point, cfg.num("reach", 2.2))
	var spin := float(spec.get("spin", 0.0))
	if ball_id >= 0:
		balls.strike_ball(ball_id, velocity, spin)
	else:
		var tee := at + forward * cfg.num("tee_forward", 0.9) + Vector3.UP * cfg.num("tee_up", 0.3)
		ball_id = balls.spawn_ball(tee, velocity, str(cfg.value("tee_ball", "klei")), spin)
	ctx.net.broadcast(&"slag:struck", {"peer": sender, "ball": ball_id, "kind": kind, "power": power})


func _on_struck(_sender: int, data: Variant) -> void:
	var struck: Dictionary = data
	ctx.bus.emit(&"stroke.struck", struck)


# --- local input and display -----------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"slag_strike"):
		_charging = true
		_charge = 0.0
	elif event.is_action_released(&"slag_strike") and _charging:
		_charging = false
		request_strike(current_kind(), clampf(_charge, 0.05, 1.0))
		_charge = 0.0
	elif event.is_action_pressed(&"slag_cycle"):
		_cycle(1)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle(-1)


func _process(delta: float) -> void:
	if _charging:
		_charge = minf(_charge + delta / cfg.num("windup_seconds", 0.9), 1.0)
	if _label != null:
		var all_kinds: Dictionary = cfg.value("kinds", {})
		var spec: Dictionary = all_kinds.get(current_kind(), {})
		_label.text = str(spec.get("label", current_kind()))
		_bar.value = _charge


func _cycle(step: int) -> void:
	_kind_index = posmod(_kind_index + step, KIND_ORDER.size())


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.8)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.size = Vector2(4, 4)
	dot.position -= Vector2(2, 2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(dot)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.position.y -= 40
	box.custom_minimum_size = Vector2(240, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)

	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 20)
	box.add_child(_label)

	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(240, 14)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_bar)
