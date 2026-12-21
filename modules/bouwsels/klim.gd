extends RefCounted
## One climb up or down a ladder by the local kolver: a carrier for the
## "kolvers" service's carry_local(). The bouwsels module makes one when its
## kolver walks toward a ladder in the ladder's Klim area and drops it when
## the climb ends.
##
## The climb runs along the ladder's column: the ladder taken hold of and the
## ladders straight above and below it, hung one under the other. The feet
## are held `hold_distance` in front of it and drawn to its middle. Forward
## climbs, back goes down, and gravity does not pull. At the top of the column
## forward lifts the feet just clear of the edge and steps over onto what the
## top ladder hangs from. Going down, the ground ends the climb (something
## solid in the way ends any carry); with nothing below, the kolver lets go
## `hang_below` under the lowest ladder. Jump lets go with a hop away from the
## ladder, crouch lets go and drops.

const Ladder = preload("res://modules/bouwsels/ladder.gd")

## Metres: ladders this close to the next place in the column belong to it.
const SAME := 0.05

## The ids of the ladders in the column, bottom first.
var ids: Array[int] = []
## The numbers of the ladder taken hold of.
var tuning: Ladder

var _out := Vector3.BACK  # out of the ladder, level
var _line := Vector3.ZERO  # a point on the vertical line the feet climb on
var _bottom := 0.0  # height of the column's foot
var _top := 0.0  # height of the column's top
var _over := false  # stepping over the top
var _jump_armed := false
var _crouch_armed := false


## A climb on the ladder `id`, one of `ladders` (id -> its Transform3D in the
## world), with that ladder's numbers.
func _init(id: int, ladders: Dictionary, ladder: Ladder) -> void:
	tuning = ladder
	var xf: Transform3D = ladders[id]
	_out = Vector3(xf.basis.z.x, 0.0, xf.basis.z.z).normalized()
	_line = xf.origin + _out * tuning.hold_distance
	ids.append(id)
	_bottom = xf.origin.y
	_top = xf.origin.y + Ladder.HEIGHT
	var up := Vector3.UP * Ladder.HEIGHT
	var next := _in_column(ladders, xf, up)
	while next >= 0 and not ids.has(next):
		ids.append(next)
		_top += Ladder.HEIGHT
		next = _in_column(ladders, ladders[next], up)
	next = _in_column(ladders, xf, -up)
	while next >= 0 and not ids.has(next):
		ids.push_front(next)
		_bottom -= Ladder.HEIGHT
		next = _in_column(ladders, ladders[next], -up)


## The ladder that stands `step` from `from`, turned the same way, or -1.
func _in_column(ladders: Dictionary, from: Transform3D, step: Vector3) -> int:
	for other: int in ladders:
		var xf: Transform3D = ladders[other]
		if xf.origin.distance_to(from.origin + step) < SAME and xf.basis.z.dot(from.basis.z) > 0.99:
			return other
	return -1


func carry(state: Dictionary, delta: float) -> Dictionary:
	var feet: Vector3 = state["pos"]
	# A jump or crouch already held when the kolver took hold does not count.
	var jump: bool = state.get("jump", false)
	var crouch: bool = state.get("crouch", false)
	_jump_armed = _jump_armed or not jump
	_crouch_armed = _crouch_armed or not crouch
	if jump and _jump_armed:
		return {"pos": feet, "vel": _out * tuning.release_away + Vector3.UP * tuning.release_up, "done": true}
	if crouch and _crouch_armed:
		return {"pos": feet, "vel": Vector3.ZERO, "done": true}

	var move: Vector2 = state.get("move", Vector2.ZERO)
	var high := _top + tuning.over_height
	if _over:
		var step := tuning.climb_speed * delta
		var target := Vector3(feet.x, move_toward(feet.y, high, step), feet.z) - _out * step
		var past := (_line - target).dot(_out) - tuning.hold_distance
		return {"pos": target, "vel": -_out * tuning.climb_speed, "done": past >= tuning.over_distance}

	var speed := 0.0
	if move.y > 0.1:
		speed = tuning.climb_speed
	elif move.y < -0.1:
		speed = -tuning.descend_speed
	var y := minf(feet.y + speed * delta, maxf(high, feet.y))
	if speed > 0.0 and y >= high - 0.001:
		_over = true
	if speed < 0.0 and y < _bottom - tuning.hang_below:
		return {"pos": feet, "vel": Vector3.ZERO, "done": true}
	var flat := Vector3(feet.x, 0.0, feet.z)
	var held := flat.move_toward(Vector3(_line.x, 0.0, _line.z), tuning.pull_speed * delta)
	return {"pos": Vector3(held.x, y, held.z), "vel": Vector3.UP * speed, "done": false}
