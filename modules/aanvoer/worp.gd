extends RefCounted
## The mathematics of a ball that must come down on a chosen place. A ball in
## the air is slowed by its damping, so an ordinary parabola falls short; this
## solves the path with the damping in it. Choose how long the flight takes and
## the velocity follows: long is a high lob, short is a flat drive.


## The velocity at which a ball that leaves `from` is at `to` after `seconds`.
## `damp` is its linear damping per second, `gravity` in m/s2.
static func velocity(from: Vector3, to: Vector3, seconds: float, damp: float, gravity: float) -> Vector3:
	var way := to - from
	var time := maxf(seconds, 0.05)
	if damp < 0.0001:
		return way / time + Vector3.UP * 0.5 * gravity * time
	var gone := (1.0 - exp(-damp * time)) / damp
	var flat := Vector3(way.x, 0.0, way.z) / gone
	return flat + Vector3.UP * ((way.y + gravity * time / damp) / gone - gravity / damp)


## Where that ball is `t` seconds after it left.
static func point(from: Vector3, leaving: Vector3, t: float, damp: float, gravity: float) -> Vector3:
	if damp < 0.0001:
		return from + leaving * t + Vector3.DOWN * 0.5 * gravity * t * t
	var gone := (1.0 - exp(-damp * t)) / damp
	var fall := gravity / damp
	return from + Vector3(leaving.x * gone, (leaving.y + fall) * gone - fall * t, leaving.z * gone)
