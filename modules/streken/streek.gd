extends Node
## One trick of a kind of spirit. A child of the streken module, which calls it:
## host_* on the host, hear() and draw() on every peer.
##
## `mind` holds what the host remembers of each spirit that has this trick, a
## Dictionary per spirit; mind_of() makes one the first time (from fresh()) and
## a spirit that is gone is forgotten.

const Streken = preload("res://modules/streken/streken.gd")

## What a GeestSoort calls this trick in its `trick`.
@export var id: StringName = &""

var streken: Streken
var mind: Dictionary = {}  # spirit id -> Dictionary


## Host, every physics tick: the living spirits that have this trick.
func host_tick(spirits: Array[int], delta: float) -> void:
	for spirit: int in mind.keys():
		if not spirits.has(spirit):
			mind.erase(spirit)
	var mobs := streken.mobs()
	for spirit in spirits:
		host_step(spirit, mind_of(spirit), mobs, delta)


## Host, every physics tick, for each of them.
func host_step(_spirit: int, _mine: Dictionary, _mobs: Object, _delta: float) -> void:
	pass


## Host: one of them was hurt.
func host_hit(_spirit: int, _amount: float, _source: StringName) -> void:
	pass


## Host: one of them was beaten, or reached the end of its road.
func host_gone(_spirit: int, _at: Vector3, _beaten: bool) -> void:
	pass


## Every peer: what the host told with tell().
func hear(_what: StringName, _data: Dictionary) -> void:
	pass


## Every peer that shows a picture, every frame.
func draw(_spirits: Array[int], _delta: float) -> void:
	pass


## What a spirit starts with.
func fresh() -> Dictionary:
	return {}


func forget_all() -> void:
	mind.clear()


func mind_of(spirit: int) -> Dictionary:
	if not mind.has(spirit):
		mind[spirit] = fresh()
	return mind[spirit]


## Host: say it to every peer, with the spirit's id, kind and place added.
func tell(what: StringName, spirit: int, more: Dictionary = {}) -> void:
	var mobs := streken.mobs()
	var data := {"id": spirit, "kind": mobs.kind_of(spirit), "pos": mobs.position_of(spirit)}
	data.merge(more, true)
	streken.tell(self, what, data)


func emit(event: StringName, data: Dictionary) -> void:
	streken.ctx.bus.emit(event, data)


## Host: one step back to its road over the ground, at `speed`. True when there.
func step_home(spirit: int, mobs: Object, speed: float, delta: float) -> bool:
	var off: Vector3 = mobs.stray_of(spirit)
	var flat := Vector3(off.x, 0.0, off.z)
	var way := speed * delta
	if flat.length() <= way:
		mobs.stray(spirit, Vector3.ZERO)
		mobs.face(spirit, null)
		return true
	step_to(spirit, mobs, mobs.road_position_of(spirit), speed, delta)
	return false


## Host: one step over the ground toward a point, at `speed`.
func step_to(spirit: int, mobs: Object, to: Vector3, speed: float, delta: float) -> void:
	var home: Vector3 = mobs.road_position_of(spirit)
	var at: Vector3 = home + mobs.stray_of(spirit)
	var next := Vector3(at.x, 0.0, at.z).move_toward(Vector3(to.x, 0.0, to.z), speed * delta)
	next.y = at.y
	mobs.face(spirit, to)
	mobs.stray(spirit, streken.ground_at(next, 1.2, 4.0) - home)
