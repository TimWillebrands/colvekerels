extends "res://core/module.gd"
## The stroke. Hold to wind up, release to strike. The client asks; the host
## decides which ball is hit, or tees a new one, and sets its velocity.
##
## The kinds of stroke are resources in `kinds`; the wind-up display is the
## Scherm node of slag.tscn.
##
## Uses services "kolvers" (aim, position) and "balls" (find, strike, spawn).
## Service "stroke": request_strike(kind, power), kind_ids(), current_kind().
## Bus: emits "stroke.struck" {peer, ball, kind, power} on every peer.

const InputUtil = preload("res://core/input_util.gd")
const Soort = preload("res://modules/slag/slag_soort.gd")

## The strokes a kolver can choose from, in the order they cycle.
@export var kinds: Array[Soort] = []
## Seconds of holding for a full stroke.
@export var windup_seconds := 0.9
@export_group("Reach and tee")
## A ball within this distance is played; otherwise a new one is teed.
@export var reach := 2.2
@export var tee_forward := 0.9
@export var tee_up := 0.3
## The kind of ball that is teed, by its name in the balls module.
@export var tee_ball := "klei"
@export_group("Aim")
## How much looking up or down adds to the loft: radians per radian.
@export var pitch_loft_gain := 0.5

var _kind_index := 0
var _charging := false
var _charge := 0.0

@onready var _label: Label = %Naam
@onready var _bar: ProgressBar = %Kracht


func _module_setup() -> void:
	InputUtil.ensure_mouse(&"slag_strike", MOUSE_BUTTON_LEFT)
	InputUtil.ensure_key(&"slag_cycle", KEY_R)
	ctx.net.on_event(&"slag:strike", _host_on_strike)
	ctx.net.on_event(&"slag:struck", _on_struck)
	ctx.provide(&"stroke", self)


# --- service ---------------------------------------------------------------

func kind_ids() -> Array[String]:
	var ids: Array[String] = []
	for soort in kinds:
		if soort != null:
			ids.append(soort.id)
	return ids


func current_kind() -> String:
	var soort := _current()
	return soort.id if soort != null else ""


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
	var soort := _find(str(request.get("kind", "")))
	if soort == null:
		return
	var found: Variant = kolvers.position_of(sender)
	if found == null:
		return
	var at: Vector3 = found
	var power := clampf(float(request.get("power", 0.0)), 0.05, 1.0)
	var yaw := float(request.get("yaw", 0.0))
	var pitch := clampf(float(request.get("pitch", 0.0)), -1.45, 1.45)

	# Loft comes from the stroke kind; looking up or down trims it.
	var loft := clampf(deg_to_rad(soort.loft_deg) + pitch * pitch_loft_gain, 0.0, 1.4)
	var speed := lerpf(soort.min_speed, soort.max_speed, power)
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var velocity := (forward * cos(loft) + Vector3.UP * sin(loft)) * speed

	# Play the nearest ball in reach, or tee a new one.
	var reach_point := at + forward * 0.6 + Vector3.UP * 0.3
	var ball_id: int = balls.nearest_ball(reach_point, reach)
	if ball_id >= 0:
		balls.strike_ball(ball_id, velocity, soort.spin)
	else:
		var tee := at + forward * tee_forward + Vector3.UP * tee_up
		ball_id = balls.spawn_ball(tee, velocity, tee_ball, soort.spin)
	ctx.net.broadcast(&"slag:struck", {"peer": sender, "ball": ball_id, "kind": soort.id, "power": power})


func _on_struck(_sender: int, data: Variant) -> void:
	var struck: Dictionary = data
	ctx.bus.emit(&"stroke.struck", struck)


# --- local input and display -----------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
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
		_charge = minf(_charge + delta / maxf(windup_seconds, 0.05), 1.0)
	var soort := _current()
	_label.text = soort.label if soort != null else ""
	_bar.value = _charge


func _cycle(step: int) -> void:
	if not kinds.is_empty():
		_kind_index = posmod(_kind_index + step, kinds.size())


func _current() -> Soort:
	if kinds.is_empty():
		return null
	return kinds[posmod(_kind_index, kinds.size())]


func _find(id: String) -> Soort:
	for soort in kinds:
		if soort != null and soort.id == id:
			return soort
	return null
