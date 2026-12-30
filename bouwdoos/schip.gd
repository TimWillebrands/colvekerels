@tool
class_name Schip
extends Path3D
## A ship that brings the enemy. It lies far out, a dark sail, until the wave
## in which its road opens, and then sails in along its own line: the first
## point is out at sea, the last its berth. The bow follows the line.
##
## It reads the service "waves" of the match (`phase`, `wave`, `seconds_left`),
## which is the same on every peer, so nothing is sent for it:
##   - in the eb before its wave it comes in during the last `sail_seconds`;
##   - calling the flood early makes it hurry: in at most `hurry_seconds`;
##   - the ship of the first wave waits at `waits_at` until the match begins;
##   - after the match is won it goes back out;
##   - who joins late sees it where it should be.
## At its berth it is solid: one can stand on deck.
##
## In group "schip". A module or test asks at_berth() and way_done().

const Kit = preload("res://bouwdoos/kit.gd")
const GROUP := &"schip"
const MARK := &"bouwsel"

@export var model: PackedScene:
	set(value):
		model = value
		_queue_rebuild()
## The road it brings its crew to. Its wave is the first that uses that road.
@export var lane := 0
## The wave it comes in for. 0: see `lane`. -1: the last wave.
@export_range(-1, 50) var opens_wave := 0
@export var ship_size := 1.0:
	set(value):
		ship_size = value
		_queue_rebuild()

@export_group("Sailing")
## Seconds it takes to come in during the eb.
@export_range(1.0, 120.0, 1.0) var sail_seconds := 26.0
## Seconds the whole way takes at most when the flood is already running.
@export_range(1.0, 60.0, 0.5) var hurry_seconds := 9.0
## Where the ship of wave 1 waits for the match to begin: a share of the way.
@export_range(0.0, 1.0, 0.01) var waits_at := 0.55
## Metres it rises and falls, and degrees it rolls, on the swell.
@export_range(0.0, 3.0, 0.05) var heave := 0.22
@export_range(0.0, 30.0, 0.5) var roll := 4.0

@export_group("Lamp")
## A light it carries, such as the skipper's. Empty: it sails without one.
@export var lamp: PackedScene:
	set(value):
		lamp = value
		_queue_rebuild()
## Where, in metres of the model.
@export var lamp_at := Vector3(0.0, 3.2, -6.2):
	set(value):
		lamp_at = value
		_queue_rebuild()

## In the editor: where on its way it is shown.
@export_range(0.0, 1.0, 0.01) var show_at := 1.0:
	set(value):
		show_at = value
		if Engine.is_editor_hint():
			_way = value

var _way := 0.0
var _fresh := true
var _pending := false
var _hull: StaticBody3D
var _shape: CollisionShape3D
var _arena: Node
var _wave_known := 0
var _clock := 0.0


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_rebuild()
	if Engine.is_editor_hint():
		_way = show_at


## 0 far out, 1 at its berth.
func way_done() -> float:
	return _way


func at_berth() -> bool:
	return _way >= 0.999


## The wave this ship comes in for.
func its_wave() -> int:
	if opens_wave > 0:
		return opens_wave
	var waves := _waves()
	if waves == null:
		return 1
	if opens_wave < 0:
		return waves.wave_count()
	if _wave_known == 0:
		_wave_known = 1
		var list: Variant = waves.get(&"waves")
		if list is Array:
			for index in (list as Array).size():
				if (list[index].groups as Array).any(func(group: Object) -> bool: return group.lane == lane):
					_wave_known = index + 1
					break
	return _wave_known


func _process(delta: float) -> void:
	_clock += delta
	if _hull == null or curve == null or curve.point_count < 2:
		return
	if not Engine.is_editor_hint():
		_sail(delta)
	_put()


func _sail(delta: float) -> void:
	var waves := _waves()
	if waves == null:
		return
	var goal := _goal(waves)
	if _fresh:
		_fresh = false
		_way = goal
	var pace := delta / (sail_seconds if goal < _way else hurry_seconds)
	_way = move_toward(_way, goal, pace)
	var ashore := at_berth()
	if _shape != null and _shape.disabled == ashore:
		Kit.switch(_shape, ashore)


func _goal(waves: Object) -> float:
	var mine := its_wave()
	var now: int = waves.wave()
	match waves.phase():
		&"gewonnen":
			return 0.0
		&"wacht":
			return waits_at if mine <= 1 else 0.0
		&"eb":
			if now > mine:
				return 1.0
			if now == mine:
				return clampf(1.0 - float(waves.seconds_left()) / sail_seconds, 0.0, 1.0)
			return 0.0
	return 1.0 if now >= mine else 0.0


func _put() -> void:
	var total := curve.get_baked_length()
	# It slows down as it comes alongside.
	var eased := 1.0 - pow(1.0 - _way, 1.7)
	var at := curve.sample_baked(eased * total, true)
	var back := curve.sample_baked(maxf(eased * total - 1.0, 0.0), true)
	var ahead := curve.sample_baked(minf(eased * total + 1.0, total), true)
	var way := ahead - back
	way.y = 0.0
	if way.length_squared() < 0.0001:
		way = Vector3.BACK
	# A ship that is boarded lies still, or whoever stands on it would shake.
	var swell := 0.0 if at_berth() else 1.0
	var beat := _clock * 0.9 + lane * 1.7
	var pose := Basis.looking_at(-way.normalized(), Vector3.UP)
	pose *= Basis(Vector3.BACK, deg_to_rad(roll) * swell * sin(beat)) * Basis(Vector3.RIGHT, deg_to_rad(roll * 0.6) * swell * sin(beat * 0.73 + 1.0))
	_hull.transform = Transform3D(pose.scaled(Vector3.ONE * ship_size), at + Vector3.UP * heave * swell * sin(beat * 0.81))


func _queue_rebuild() -> void:
	if not _pending and is_inside_tree():
		_pending = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	for child in get_children(true):
		if child.has_meta(MARK):
			remove_child(child)
			child.queue_free()
	_hull = null
	_shape = null
	if model == null:
		return
	_hull = StaticBody3D.new()
	_hull.set_meta(MARK, true)
	var visual := model.instantiate()
	_hull.add_child(visual)
	var faces := PackedVector3Array()
	_collect(visual, Transform3D.IDENTITY, faces)
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = true
	solid.set_faces(faces)
	_shape = CollisionShape3D.new()
	_shape.shape = solid
	_shape.disabled = true
	_hull.add_child(_shape)
	if lamp != null:
		var light := lamp.instantiate() as Node3D
		light.position = lamp_at
		_hull.add_child(light)
	add_child(_hull, false, Node.INTERNAL_MODE_BACK)


func _collect(node: Node, space: Transform3D, faces: PackedVector3Array) -> void:
	if node is Node3D:
		space = space * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		faces.append_array(space * (node as MeshInstance3D).mesh.get_faces())
	for child in node.get_children():
		_collect(child, space, faces)


## The match's service "waves", asked of the module that holds this level.
func _waves() -> Object:
	if _arena == null:
		var node := get_parent()
		while node != null and not &"ctx" in node:
			node = node.get_parent()
		_arena = node
	if _arena == null or _arena.get(&"ctx") == null:
		return null
	return _arena.get(&"ctx").service(&"waves")
