@tool
class_name Golving
extends Landvorm
## Uneven land: a circle in which the ground rolls gently, so that nothing
## between the hills is flat as a table. It needs no curve and is best laid
## with "Meets" on Add, after the big shapes. A level place (`Heuvel` that
## meets with Level) or a road that comes after it stays level.

## Metres from the middle to where it dies out.
@export_range(2.0, 200.0, 1.0) var radius := 40.0:
	set(value):
		radius = value
		_changed()
## Metres from the lowest place to the highest. The ground only rises, so that
## nothing sinks into the water beside it.
@export_range(0.0, 5.0, 0.05) var height := 0.6:
	set(value):
		height = value
		_changed()
## Metres from one top to the next.
@export_range(3.0, 80.0, 0.5) var wave := 15.0:
	set(value):
		wave = value
		_changed()
## Another number, another pattern.
@export var random_seed := 1:
	set(value):
		random_seed = value
		_changed()


func shape_at(point: Vector3) -> Vector2:
	var away := Vector2(point.x - global_position.x, point.z - global_position.z).length()
	if away >= radius:
		return Vector2.ZERO
	var k := TAU / wave
	var s := float(random_seed) * 1.7
	# Four slow waves that never line up.
	var up := sin((point.x * 0.92 + point.z * 0.39) * k + s) \
			+ sin((point.z * 0.88 - point.x * 0.47) * k * 0.83 + s * 2.3) \
			+ 0.6 * sin((point.x * 0.31 - point.z * 0.95) * k * 1.71 + s * 3.1) \
			+ 0.5 * sin((point.x * 0.83 + point.z * 0.56) * k * 2.13 + s * 0.7)
	return Vector2((up / 6.2 + 0.5) * height, smoothstep(radius, radius * 0.75, away))


func bounds() -> Rect2:
	return Rect2(Vector2(global_position.x, global_position.z) - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
