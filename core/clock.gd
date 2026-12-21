extends RefCounted
## The time of the game, in seconds. It counts physics ticks, so it follows
## --fixed-fps and Engine.time_scale; the wall clock follows neither. Use it
## for anything the game times: a cooldown, a pause between sounds, a sway.


## Whole ticks while the physics run, and between two frames the point the
## picture is drawn at. It never goes back.
static func now() -> float:
	var ticks := float(Engine.get_physics_frames() - 1)
	if not Engine.is_in_physics_frame():
		ticks += Engine.get_physics_interpolation_fraction()
	return ticks / float(Engine.physics_ticks_per_second)
