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


func _kind() -> Kind:
	return Kind.ROLL
