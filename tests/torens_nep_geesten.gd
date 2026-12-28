extends RefCounted
## A stand-in for the "mobs" service, for the tower tests: a few spirits that
## walk the level's Pad and write down every damage, push and slow they get.
## Call tick(delta) every physics frame.

var pad: Node
## id -> {d, speed, hp, max, side, slow, slow_left}
var spirits: Dictionary = {}
var damage_log: Array[Dictionary] = []
var push_log: Array[Dictionary] = []
var slow_log: Array[Dictionary] = []
var _next := 1


func _init(road: Node) -> void:
	pad = road


func add(distance: float, hp: float = 30.0, speed: float = 2.6) -> int:
	var id := _next
	_next += 1
	spirits[id] = {"d": distance, "speed": speed, "hp": hp, "max": hp, "slow": 1.0, "slow_left": 0.0}
	return id


func tick(delta: float) -> void:
	for id: int in spirits.keys():
		var spirit: Dictionary = spirits[id]
		spirit["slow_left"] = float(spirit["slow_left"]) - delta
		var factor: float = spirit["slow"] if float(spirit["slow_left"]) > 0.0 else 1.0
		spirit["d"] = float(spirit["d"]) + float(spirit["speed"]) * factor * delta
		if float(spirit["d"]) >= pad.length():
			spirits.erase(id)


# --- the service ---------------------------------------------------------------

func kinds() -> Array[String]:
	return ["nep"]


func info(_kind: String) -> Dictionary:
	return {"id": "nep", "label": "Nep", "hp": 30.0, "speed": 2.6, "reward": 0, "steals": 1, "icon": ""}


func spawn(_kind: String, _lane: int = 0, hp_scale: float = 1.0) -> int:
	return add(0.0, 30.0 * hp_scale)


func ids() -> Array[int]:
	var out: Array[int] = []
	for id: int in spirits:
		out.append(id)
	return out


func alive_count() -> int:
	return spirits.size()


func position_of(id: int) -> Variant:
	if not spirits.has(id):
		return null
	return pad.point_at(float(spirits[id]["d"])) + Vector3.UP * 1.0


func progress_of(id: int) -> float:
	return float(spirits[id]["d"]) if spirits.has(id) else -1.0


func hp_of(id: int) -> float:
	return float(spirits[id]["hp"]) if spirits.has(id) else 0.0


func max_hp_of(id: int) -> float:
	return float(spirits[id]["max"]) if spirits.has(id) else 0.0


func in_range(center: Vector3, radius: float) -> Array[int]:
	var out: Array[int] = []
	for id: int in spirits:
		var at: Vector3 = position_of(id)
		if Vector2(at.x - center.x, at.z - center.z).length() <= radius:
			out.append(id)
	return out


func first_in_range(center: Vector3, radius: float) -> int:
	var best := -1
	var furthest := -INF
	for id in in_range(center, radius):
		if float(spirits[id]["d"]) > furthest:
			furthest = float(spirits[id]["d"])
			best = id
	return best


func damage(id: int, amount: float, by: int = 0, source: StringName = &"", _from: Variant = null) -> void:
	if not spirits.has(id):
		return
	damage_log.append({"id": id, "amount": amount, "by": by, "source": source, "frame": Engine.get_physics_frames()})
	spirits[id]["hp"] = float(spirits[id]["hp"]) - amount
	if float(spirits[id]["hp"]) <= 0.0:
		spirits.erase(id)


func push(id: int, metres: float, by: int = 0) -> void:
	if not spirits.has(id):
		return
	push_log.append({"id": id, "metres": metres, "by": by})
	spirits[id]["d"] = maxf(float(spirits[id]["d"]) - metres, 0.0)


func slow(id: int, factor: float, seconds: float) -> void:
	if not spirits.has(id):
		return
	slow_log.append({"id": id, "factor": factor, "seconds": seconds})
	spirits[id]["slow"] = minf(factor, float(spirits[id]["slow"])) if float(spirits[id]["slow_left"]) > 0.0 else factor
	spirits[id]["slow_left"] = maxf(seconds, float(spirits[id]["slow_left"]))


func clear() -> void:
	spirits.clear()
