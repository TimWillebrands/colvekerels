extends Camera3D
## How somebody looks around in the workshop, as in the editors that people know.
##
##   right button held   look with the mouse; W A S D to go, E and Q up and down, Shift
##                       faster, the wheel for the speed
##   middle button       turn around `around`, with Shift to shift the view. Alt with the
##                       left button does the same
##   wheel, pinch        nearer to and further from what lies under the pointer
##   two fingers         turn around `around`; with Shift shift the view, with Ctrl or Cmd
##                       nearer and further
##
## The panels cover parts of the window. `free` is the part that they leave, and what the
## eye looks at is in the middle of that: the picture itself is shifted. `towards()` knows of
## that; project_ray_normal() of Godot does not.

@export_range(0.5, 100.0, 0.5, "suffix:m/s") var speed := 12.0
@export_range(1.0, 20.0, 0.5) var faster := 4.0
## Radians for each pixel of the mouse.
@export_range(0.0005, 0.01, 0.0005) var turn := 0.003
## What one notch of the wheel takes off the distance.
@export_range(0.01, 0.5, 0.01) var nearer := 0.14

## So many pixels the mouse goes before the right button is for looking and not for a menu.
const SHAKE := 4.0
## Pixels of the mouse for one step of two fingers.
const FINGERS := 25.0
const GO: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_E, KEY_Q]

## What it turns around: a place in the world, straight ahead.
var around := Vector3.ZERO
## What is not under a panel, in pixels of the window. Without a size: all of it.
var free := Rect2():
	set(value):
		free = value
		_settle()
## The right button is down, and may still be for a menu.
var held := false
var flying := false
var circling := false
var shifting := false

var _yaw := 0.0
var _pitch := -0.6
var _moved := 0.0


func _init() -> void:
	near = 0.1
	far = 1200.0
	fov = 65.0


func _ready() -> void:
	get_viewport().size_changed.connect(_settle)
	_settle()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		stop()


## Shifts the picture so that what is straight ahead is in the middle of `free`.
func _settle() -> void:
	if not is_inside_tree():
		return
	var window := get_viewport().get_visible_rect().size
	if window.y <= 0.0:
		return
	var high := 2.0 * near * tan(deg_to_rad(fov) * 0.5)
	var off := middle() - window * 0.5
	set_frustum(high, Vector2(-off.x, off.y) * high / window.y, near, far)


## The place in the window that it looks at.
func middle() -> Vector2:
	return free.get_center() if free.has_area() else get_viewport().get_visible_rect().size * 0.5


## Which way the ray through this pixel goes, from where the eye is.
func towards(at: Vector2) -> Vector3:
	var beside := (at - middle()) * 2.0 * tan(deg_to_rad(fov) * 0.5) / get_viewport().get_visible_rect().size.y
	return (global_basis * Vector3(beside.x, -beside.y, -1.0)).normalized()


func look(from: Vector3, to: Vector3) -> void:
	var way := (to - from).normalized()
	position = from
	around = to
	_yaw = atan2(-way.x, -way.z)
	_pitch = clampf(asin(clampf(way.y, -1.0, 1.0)), -1.55, 1.55)
	rotation = Vector3(_pitch, _yaw, 0.0)


## So far away that a ball of this radius fits in the free part, from the side it looks
## from now.
func frame(at: Vector3, radius: float) -> void:
	var window := get_viewport().get_visible_rect().size
	var room := free.size if free.has_area() else window
	var share := minf(room.x, room.y) / window.y
	var away := maxf(radius, 0.5) / (tan(deg_to_rad(fov) * 0.5) * share) * 1.2
	look(at + global_basis.z * away, at)


## What it turns around lies this far ahead.
func aim(far_: float) -> void:
	around = position - basis.z * far_


## True when the event was for the eye. `under` is what lies under the pointer.
func take(event: InputEvent, under: Vector3) -> bool:
	if event is InputEventMouseButton:
		return _button(event, under)
	if event is InputEventMouseMotion:
		var by := (event as InputEventMouseMotion).relative
		if held and not flying:
			_moved += by.length()
			if _moved > SHAKE:
				_fly()
		if flying or circling:
			_turn(by)
		elif shifting:
			_shift(by)
		return held or circling or shifting
	if event is InputEventPanGesture:
		var by := -(event as InputEventPanGesture).delta * FINGERS
		if (event as InputEventPanGesture).is_command_or_control_pressed():
			_nearer(-by.y / FINGERS * 0.3, under)
		elif (event as InputEventPanGesture).shift_pressed:
			_shift(by)
		else:
			circling = true
			_turn(by)
			circling = false
		return true
	if event is InputEventMagnifyGesture:
		_to(under, 1.0 / maxf((event as InputEventMagnifyGesture).factor, 0.05))
		return true
	return false


func stop() -> void:
	circling = false
	shifting = false
	held = false
	if flying:
		flying = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _fly() -> void:
	flying = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _button(event: InputEventMouseButton, under: Vector3) -> bool:
	match event.button_index:
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				held = true
				_moved = 0.0
			else:
				stop()
			return true
		MOUSE_BUTTON_MIDDLE:
			circling = event.pressed and not event.shift_pressed
			shifting = event.pressed and event.shift_pressed
			return true
		MOUSE_BUTTON_LEFT:
			if event.pressed and event.alt_pressed:
				circling = not event.shift_pressed
				shifting = event.shift_pressed
				return true
			if not event.pressed and (circling or shifting):
				circling = false
				shifting = false
				return true
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var way := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
				if flying or held:
					speed = clampf(speed * pow(1.2, -way), 0.5, 100.0)
				else:
					_nearer(way * (event.factor if event.factor > 0.0 else 1.0), under)
			return true
	return false


func _turn(by: Vector2) -> void:
	var away := position.distance_to(around)
	_yaw = wrapf(_yaw - by.x * turn, -PI, PI)
	_pitch = clampf(_pitch - by.y * turn, -1.55, 1.55)
	rotation = Vector3(_pitch, _yaw, 0.0)
	if circling:
		position = around + basis.z * away
	else:
		aim(away)


## What lies as far as `around` stays under the hand.
func _shift(by: Vector2) -> void:
	var metres := position.distance_to(around) * 2.0 * tan(deg_to_rad(fov) * 0.5) / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var step := (basis.y * by.y - basis.x * by.x) * metres
	position += step
	around += step


func _nearer(steps: float, under: Vector3) -> void:
	_to(under, pow(1.0 - nearer, -steps))


## Goes to this place until it is `share` as far as it was. It stays where it is in the
## window. Past it one goes on, so that nobody gets stuck there.
func _to(under: Vector3, share: float) -> void:
	var away := position.distance_to(around)
	var way := under - position
	if share < 1.0 and way.length() < 1.0:
		way = way.normalized() * 1.0 if way.length() > 0.01 else -basis.z
	position += way * (1.0 - share)
	aim(clampf(away * share, 0.5, 600.0))


func _process(delta: float) -> void:
	if held and not flying and GO.any(func(key: Key) -> bool: return Input.is_physical_key_pressed(key)):
		_fly()
	if not flying:
		return
	var way := Vector3(_held(KEY_D) - _held(KEY_A), _held(KEY_E) - _held(KEY_Q), _held(KEY_S) - _held(KEY_W))
	if way != Vector3.ZERO:
		var step := basis * way.normalized() * speed * (faster if Input.is_key_pressed(KEY_SHIFT) else 1.0) * delta
		position += step
		around += step


static func _held(key: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) else 0.0
