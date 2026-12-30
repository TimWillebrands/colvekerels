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


func rule() -> String:
	return "Staar"


func told(what: StringName, place: Vector3, a: float, b: float) -> Dictionary:
	match what:
		&"gaze":
			return {"tower": int(b), "to": place, "seconds": a}
		&"end":
			return {"done": a > 0.0}
	return {}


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
