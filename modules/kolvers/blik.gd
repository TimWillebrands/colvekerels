extends RefCounted
## Where a kolver is drawn between two ticks. Its body moves in ticks, and a step of a
## stair or a crouch moves it at once; the eyes and the figure come after it smoothly,
## as in the Source engine and in SUCC.
##
## Call follow() with the place of the feet before each tick and each frame, and
## tick() after a tick. feet(), eyes() and figure() are for a frame, with how far it
## is between two ticks.

## How far ahead a kolver sees the next step: about one tread.
const TREAD := 0.2
## What counts as nothing, in metres.
const TINY := 0.001

var loop: KolverLoop

var _feet := Vector3.ZERO
var _feet_before := Vector3.ZERO
var _height: float          # of the eyes, on its way to where a crouch puts it
var _lag := 0.0             # how far the eyes are above where they belong
var _lag_before := 0.0
var _figure_lag := 0.0
var _figure_lag_before := 0.0
var _steepness: float       # of the last step, in metres up for each metre on


func _init(numbers: KolverLoop) -> void:
	loop = numbers
	_height = loop.standing_view_offset
	_steepness = loop.step_height / (loop.width + TREAD)


## A body that was moved from outside a tick is there at once.
func follow(feet_at: Vector3) -> void:
	if not feet_at.is_equal_approx(_feet):
		_feet = feet_at
		_feet_before = feet_at


## The feet are here now. `told` is what the core tells of a tick (slarp/kolver/).
func tick(feet_at: Vector3, told: Dictionary, crouched: bool, speed: float, delta: float) -> void:
	_feet_before = _feet
	_feet = feet_at
	_lag_before = _lag
	_figure_lag_before = _figure_lag
	var wanted := loop.crouch_view_offset if crouched else loop.standing_view_offset
	if told["lifted"] != 0.0:
		# In the air the feet come up to the eyes, which stay where they are.
		_feet_before.y += told["lifted"]
		_lag = _pushed(_lag, told["lifted"] + wanted - _height)
		_height = wanted
	if _lag < -TINY:
		_lag = minf(_lag + told["settle"], 0.0)
	if _figure_lag < -TINY:
		_figure_lag = minf(_figure_lag + told["settle"], 0.0)
	if absf(told["rise"]) >= TINY:
		_steepness = absf(told["rise"]) / (loop.width + TREAD)
		_lag = _pushed(_lag, told["rise"])
		_figure_lag = _pushed(_figure_lag, told["rise"])
	# As fast as it climbs, so that it does not go up in jerks.
	var pace := speed * _steepness
	if pace < TINY:
		pace = loop.step_smoothing_speed
	_figure_lag = move_toward(_figure_lag, 0.0, pace * delta)
	_lag = move_toward(_lag, 0.0, pace * delta) if _height == wanted else 0.0


## A frame: brings the eyes nearer to where a crouch puts them.
func ease_crouch(crouched: bool, delta: float) -> void:
	var wanted := loop.crouch_view_offset if crouched else loop.standing_view_offset
	var pace := loop.crouch_smoothing_speed if crouched else loop.uncrouch_smoothing_speed
	_height = move_toward(_height, wanted, pace * delta) if pace > 0.0 else wanted


func feet(share: float) -> Vector3:
	return _feet_before.lerp(_feet, share)


func eyes(share: float) -> Vector3:
	return feet(share) + Vector3.UP * (_height + lerpf(_lag_before, _lag, share))


func figure(share: float) -> Vector3:
	return feet(share) + Vector3.UP * lerpf(_figure_lag_before, _figure_lag, share)


func _pushed(lag: float, up: float) -> float:
	if not loop.smooth_vertical_step or absf(up) < TINY:
		return lag
	return clampf(lag - up, -loop.step_height * 2.0, loop.step_height * 2.0)
