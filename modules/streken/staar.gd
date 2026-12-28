extends "res://modules/streken/streek.gd"
## The mare's stare. She picks the nearest tower that is awake, slows down and
## looks at it: a thread of zeevonk runs from her to it. When she has stared
## long enough the tower sleeps. A good hit with a ball breaks the thread.
## Off when service "towers" cannot put a tower to sleep (sleep(id, seconds)).

## She reaches towers within this many metres, seen from above.
@export var reach := 14.0
## Seconds she has to stare.
@export var stare_seconds := 2.4
## Seconds the tower sleeps.
@export var sleep_seconds := 9.0
## Seconds before she looks for the next.
@export var rest_seconds := 3.0
## Her pace while she stares, against her own.
@export_range(0.0, 1.0, 0.05) var stare_pace := 0.35
## A ball that takes this share of her full health breaks the thread.
@export_range(0.0, 1.0, 0.05) var foil_share := 0.15
## How high up the tower the thread ends, in metres.
@export var tower_height := 2.6
## Half the thickness of the thread, in metres.
@export var thread_radius := 0.035

var _threads: Dictionary = {}  # every peer: spirit id -> {node, to, left}


func fresh() -> Dictionary:
	return {"tower": -1, "left": 0.5, "at": Vector3.ZERO}


func host_step(spirit: int, mine: Dictionary, mobs: Object, delta: float) -> void:
	var towers := streken.ctx.service(&"towers")
	var at: Variant = mobs.position_of(spirit)
	if towers == null or not towers.has_method("sleep") or at == null:
		return
	mine["left"] = float(mine["left"]) - delta
	if int(mine["tower"]) < 0:
		if float(mine["left"]) <= 0.0:
			mine["left"] = 0.3
			_look_for(spirit, mine, mobs, towers, at)
		return
	mobs.pace(spirit, stare_pace, 0.2)
	mobs.face(spirit, mine["at"])
	var tower: Dictionary = towers.info(mine["tower"])
	if tower.is_empty() or _far(at, mine["at"]) > reach + 1.5:
		_stop(spirit, mine, mobs, false)
	elif float(mine["left"]) <= 0.0:
		towers.sleep(mine["tower"], sleep_seconds)
		_stop(spirit, mine, mobs, true)


func _look_for(spirit: int, mine: Dictionary, mobs: Object, towers: Object, at: Vector3) -> void:
	var best := -1
	var best_far := reach
	for tower: int in towers.ids():
		var known: Dictionary = towers.info(tower)
		if known.is_empty() or not known.get("ready", true) or _asleep(known) or _stared_at(tower):
			continue
		var far := _far(at, known["pos"])
		if far < best_far:
			best_far = far
			best = tower
			mine["at"] = known["pos"]
	if best < 0:
		return
	mine["tower"] = best
	mine["left"] = stare_seconds
	mobs.act(spirit, &"staar")
	tell(&"gaze", spirit, {"tower": best, "to": (mine["at"] as Vector3) + Vector3.UP * tower_height, "seconds": stare_seconds})


## `asleep` is a flag or the seconds left.
func _asleep(tower: Dictionary) -> bool:
	var found: Variant = tower.get("asleep", false)
	return found if found is bool else float(found) > 0.0


func _stared_at(tower: int) -> bool:
	for mine: Dictionary in mind.values():
		if mine["tower"] == tower:
			return true
	return false


func _far(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _stop(spirit: int, mine: Dictionary, mobs: Object, done: bool) -> void:
	mine["tower"] = -1
	mine["left"] = rest_seconds
	mobs.act(spirit, &"")
	mobs.face(spirit, null)
	tell(&"end", spirit, {"done": done})


func host_hit(spirit: int, amount: float, source: StringName) -> void:
	var mine := mind_of(spirit)
	var mobs := streken.mobs()
	if int(mine["tower"]) < 0 or source != &"bal" or mobs == null or mobs.hp_of(spirit) <= 0.0:
		return
	if amount >= mobs.max_hp_of(spirit) * foil_share:
		_stop(spirit, mine, mobs, false)
		tell(&"foiled", spirit)


func hear(what: StringName, data: Dictionary) -> void:
	match what:
		&"gaze":
			_drop(data["id"])
			if not streken.ctx.headless:
				_threads[data["id"]] = {"node": _thread(), "to": data["to"], "for": data["seconds"], "left": data["seconds"]}
			emit(&"mob.gaze", data)
		&"end":
			_drop(data["id"])
			emit(&"mob.gaze_end", data)
		&"foiled":
			emit(&"mob.foiled", data)


func forget_all() -> void:
	super.forget_all()
	for spirit: int in _threads.keys():
		_drop(spirit)


func draw(spirits: Array[int], delta: float) -> void:
	var mobs := streken.mobs()
	for spirit: int in _threads.keys():
		var thread: Dictionary = _threads[spirit]
		thread["left"] = float(thread["left"]) - delta
		var at: Variant = mobs.position_of(spirit) if spirits.has(spirit) else null
		if at == null or float(thread["left"]) < -0.5:
			_drop(spirit)
			continue
		var from: Vector3 = (at as Vector3) + Vector3.UP * 0.35
		var to: Vector3 = thread["to"]
		var along := to - from
		var share := 1.0 - clampf(float(thread["left"]) / maxf(float(thread["for"]), 0.1), 0.0, 1.0)
		var node: MeshInstance3D = thread["node"]
		# It creeps to the tower first, then swells until the tower sleeps.
		var shown := along * minf(share * 5.0, 1.0)
		if shown.length() < 0.05:
			continue
		var thick := thread_radius * (1.0 + 2.5 * share) * (1.0 + 0.25 * sin(share * 90.0))
		var up := shown.normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		node.global_transform = Transform3D(Basis(side * thick, shown, side.cross(up) * thick), from + shown * 0.5)
		(node.material_override as StandardMaterial3D).albedo_color.a = 0.35 + 0.6 * share


func _thread() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 1.0
	mesh.radial_segments = 5
	mesh.rings = 0
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.material_override = streken.glow_material(0.4)
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	made.scale = Vector3.ONE * 0.001
	streken.add_child(made)
	return made


func _drop(spirit: int) -> void:
	if _threads.has(spirit):
		(_threads[spirit]["node"] as Node).queue_free()
		_threads.erase(spirit)
