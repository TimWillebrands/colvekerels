extends RefCounted
## A short history of timestamped transforms. Remote things are drawn a little
## in the past and interpolated between the two samples around that moment.

const MAX_SAMPLES := 16
const TICKS_PER_SECOND := 60.0

var _ticks: Array[float] = []
var _positions: Array[Vector3] = []
var _rotations: Array[Quaternion] = []
var _velocities: Array[Vector3] = []


func is_empty() -> bool:
	return _ticks.is_empty()


func push(tick: float, position: Vector3, rotation: Quaternion, velocity: Vector3) -> void:
	var count := _ticks.size()
	if count > 0:
		var newest := _ticks[count - 1]
		if tick < newest:
			return  # stale packet
		if tick == newest:
			_positions[count - 1] = position
			_rotations[count - 1] = rotation
			_velocities[count - 1] = velocity
			return
	_ticks.append(tick)
	_positions.append(position)
	_rotations.append(rotation)
	_velocities.append(velocity)
	if _ticks.size() > MAX_SAMPLES:
		_ticks.pop_front()
		_positions.pop_front()
		_rotations.pop_front()
		_velocities.pop_front()


func latest_position() -> Vector3:
	return _positions[_positions.size() - 1]


## Returns [position, rotation], or an empty Array when nothing was pushed.
func sample(tick: float, max_extrapolate_ticks: float = 9.0) -> Array:
	var count := _ticks.size()
	if count == 0:
		return []
	var last := count - 1
	if tick >= _ticks[last]:
		var ahead := minf(tick - _ticks[last], max_extrapolate_ticks) / TICKS_PER_SECOND
		return [_positions[last] + _velocities[last] * ahead, _rotations[last]]
	if tick <= _ticks[0]:
		return [_positions[0], _rotations[0]]
	for index in range(last, 0, -1):
		if _ticks[index - 1] <= tick:
			var span := _ticks[index] - _ticks[index - 1]
			var weight := 1.0
			if span > 0.0:
				weight = (tick - _ticks[index - 1]) / span
			return [
				_positions[index - 1].lerp(_positions[index], weight),
				_rotations[index - 1].slerp(_rotations[index], weight),
			]
	return [_positions[0], _rotations[0]]
