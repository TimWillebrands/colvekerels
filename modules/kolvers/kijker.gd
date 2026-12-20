extends SUCCCamera
## SUCC's camera, moved over the shoulder in third person. The distance behind
## the kolver is `third_person_distance` in the kolver's config.

## Sideways and up from the eyes, in metres.
@export var shoulder := Vector3(0.6, 0.3, 0.0)


func place(origin: Vector3, facing: float) -> void:
	super(origin, facing)
	if spring_length > 0.0:
		global_position += global_basis * shoulder
