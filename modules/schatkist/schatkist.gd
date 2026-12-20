extends "res://core/module.gd"
## The team's purse: one heap of duiten for everyone. Spirits that fall drop
## their reward as a coin on the road; a kolver who comes near picks it up for
## the team. Coins still lying when a wave is beaten are swept up, but only
## part of them, so running around pays and nothing is lost outright.
##
## Coins near each other merge into one bigger coin, so a busy road does not
## turn into a carpet of them.
##
## Uses services "kolvers" (position_of, peer_ids) and "mods" (loop.raap:
## pickup radius). Without them nobody picks anything up; the sweep still pays.
##
## Service "treasury":
##   coins() -> int
##   add(amount, reason = &"", pos = null)   (host)
##   spend(amount) -> bool                   (host) false, nothing taken, when short
##   drop(pos, amount)                       (host) a coin on the ground
##   pickup_count() -> int, pickups() -> Array[Dictionary] [{id, pos, amount}]
## Bus: emits "treasury.changed" {coins, delta, reason}, "treasury.dropped"
##   {id, pos, amount} and "treasury.picked" {pos, amount, peer} (peer 0: swept
##   up) on every peer. Reacts to "mob.died", "waves.cleared" and
##   "match.reset" (host).
## Net: set "schatkist" (the coins on the ground); events "schatkist:coins",
##   "schatkist:grow", "schatkist:dropped", "schatkist:picked" (host to all).
##   A late joiner gets the purse when it has loaded and the coins with the set.

const Layers = preload("res://core/layers.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")

## Duiten in the purse when a match begins.
@export var start_coins := 150

@export_group("Pickups")
## The coin on the ground. Its root is a Node3D; it is turned and bobbed here.
@export var coin_scene: PackedScene
## Metres from a kolver at which a coin flies to them, before loop.raap.
@export_range(0.2, 10.0, 0.1) var pickup_radius := 1.8
## The most loop.raap may add, as a fraction (3.0: four times the radius).
@export_range(0.0, 10.0, 0.1) var max_raap_bonus := 3.0
## A kolver this far above or below a coin is not near it.
@export_range(0.5, 10.0, 0.1) var pickup_height := 2.5
## Part of a coin's worth that is paid when it is swept up at a wave's end.
@export_range(0.0, 1.0, 0.05) var sweep_rate := 0.5
## A new coin this close to one already lying joins it.
@export_range(0.0, 10.0, 0.1) var merge_radius := 2.0
## With this many coins lying, a new one joins the nearest, however far.
@export_range(1, 500) var max_pickups := 60
## How high above the ground a coin floats.
@export_range(0.0, 2.0, 0.05) var hover := 0.45

@export_group("Look")
## Turns per second.
@export var spin_speed := 0.6
## Metres up and down.
@export var bob_height := 0.08
## Seconds a picked-up coin takes to fly to whoever took it.
@export var fly_seconds := 0.3

var _coins := 0
var _set: ReplicatedSet
var _visuals: Dictionary = {}  # pickup id -> Node3D
var _flying: Dictionary = {}   # pickup id -> peer who took it (0: swept)
var _time := 0.0


func _module_setup() -> void:
	_set = ctx.net.create_set(&"schatkist", _on_spawn, _on_despawn, _refresh)
	ctx.net.on_event(&"schatkist:coins", _on_coins)
	ctx.net.on_event(&"schatkist:grow", _on_grow)
	ctx.net.on_event(&"schatkist:dropped", _on_dropped)
	ctx.net.on_event(&"schatkist:picked", _on_picked)
	ctx.bus.on(&"mob.died", _host_on_died)
	ctx.bus.on(&"waves.cleared", _host_on_cleared)
	ctx.bus.on(&"match.reset", _host_on_reset)
	ctx.provide(&"treasury", self)
	_coins = start_coins


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_on_joined)
	ctx.net.broadcast(&"schatkist:coins", [_coins, 0, ""])


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func coins() -> int:
	return _coins


func add(amount: int, reason: StringName = &"", _pos: Variant = null) -> void:
	if not ctx.net.is_host() or amount == 0:
		return
	_set_coins(maxi(_coins + amount, 0), reason)


func spend(amount: int) -> bool:
	if not ctx.net.is_host() or amount < 0 or amount > _coins:
		return false
	if amount > 0:
		_set_coins(_coins - amount, &"uitgave")
	return true


func drop(pos: Vector3, amount: int) -> void:
	if not ctx.net.is_host() or amount <= 0:
		return
	var at := _ground(pos)
	var join := _nearest(at, merge_radius)
	if join < 0 and _set.items.size() >= max_pickups:
		join = _nearest(at, INF)
	if join >= 0:
		var grown := int(_set.items[join]["amount"]) + amount
		ctx.net.broadcast(&"schatkist:grow", [join, grown])
		ctx.net.broadcast(&"schatkist:dropped", {"id": join, "pos": _set.items[join]["pos"], "amount": amount})
		return
	var id := _set.spawn({"pos": at, "amount": amount})
	ctx.net.broadcast(&"schatkist:dropped", {"id": id, "pos": at, "amount": amount})


func pickup_count() -> int:
	return _set.items.size()


func pickups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in _set.items:
		var data: Dictionary = _set.items[id]
		out.append({"id": id, "pos": data["pos"], "amount": data["amount"]})
	return out


func debug_text() -> String:
	var lying := 0
	for id: int in _set.items:
		lying += int(_set.items[id]["amount"])
	return "schatkist: %d duiten, %d on the ground in %d coin(s)" % [_coins, lying, _set.items.size()]


# --- host ------------------------------------------------------------------

func _set_coins(value: int, reason: StringName) -> void:
	ctx.net.broadcast(&"schatkist:coins", [value, value - _coins, String(reason)])


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"schatkist:coins", [_coins, 0, ""])


func _host_on_died(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var reward := int(data.get("reward", 0))
	var at: Variant = data.get("pos")
	if reward > 0 and at is Vector3:
		drop(at, reward)


func _host_on_cleared(_data: Dictionary) -> void:
	if not ctx.net.is_host() or _set.items.is_empty():
		return
	var total := 0
	for id: int in _set.items.keys():
		var data: Dictionary = _set.items[id]
		var worth := int(data["amount"])
		var paid := maxi(roundi(float(worth) * sweep_rate), 1) if sweep_rate > 0.0 else 0
		total += paid
		ctx.net.broadcast(&"schatkist:picked", {"id": id, "pos": data["pos"], "amount": paid, "peer": 0})
		_set.despawn(id)
	add(total, &"veeg")


func _host_on_reset(_data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	for id: int in _set.items.keys():
		_set.despawn(id)
	_set_coins(start_coins, &"reset")


func _physics_process(_delta: float) -> void:
	if ctx == null or not ctx.net.is_host() or _set.items.is_empty():
		return
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method("position_of"):
		return
	var peers: Array = kolvers.peer_ids() if kolvers.has_method("peer_ids") else ctx.net.ready_peers()
	var mods := ctx.service(&"mods")
	for peer_id: int in peers:
		var found: Variant = kolvers.position_of(peer_id)
		if not (found is Vector3):
			continue
		var feet: Vector3 = found
		var reach := pickup_radius
		if mods != null and mods.has_method("total"):
			reach *= 1.0 + clampf(float(mods.total(peer_id, &"loop.raap")), -0.9, max_raap_bonus)
		for id: int in _set.items.keys():
			var at: Vector3 = _set.items[id]["pos"]
			var flat := Vector2(at.x - feet.x, at.z - feet.z).length()
			if flat <= reach and absf(at.y - feet.y) <= pickup_height:
				_host_collect(id, peer_id)


func _host_collect(id: int, peer_id: int) -> void:
	var data: Dictionary = _set.items[id]
	var amount := int(data["amount"])
	ctx.net.broadcast(&"schatkist:picked", {"id": id, "pos": data["pos"], "amount": amount, "peer": peer_id})
	_set.despawn(id)
	add(amount, &"raap")


func _ground(pos: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 30.0, Layers.WORLD)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return pos
	return (hit["position"] as Vector3) + Vector3.UP * hover


func _nearest(at: Vector3, within: float) -> int:
	var best := -1
	var best_distance := within
	for id: int in _set.items:
		var distance := at.distance_to(_set.items[id]["pos"])
		if distance <= best_distance:
			best = id
			best_distance = distance
	return best


func _refresh(_id: int, data: Dictionary) -> Dictionary:
	return data


# --- every peer ------------------------------------------------------------

func _on_coins(_sender: int, payload: Variant) -> void:
	var values: Array = payload
	_coins = values[0]
	ctx.bus.emit(&"treasury.changed", {"coins": _coins, "delta": int(values[1]), "reason": StringName(str(values[2]))})


func _on_grow(_sender: int, payload: Variant) -> void:
	var id: int = payload[0]
	var amount: int = payload[1]
	if not _set.items.has(id):
		return
	_set.items[id]["amount"] = amount
	var coin := _visuals.get(id) as Node3D
	if coin != null:
		var tween := coin.create_tween()
		tween.tween_property(coin, "scale", Vector3.ONE * _size_of(amount) * 1.3, 0.08)
		tween.tween_property(coin, "scale", Vector3.ONE * _size_of(amount), 0.15)


func _on_dropped(_sender: int, payload: Variant) -> void:
	var data: Dictionary = payload
	ctx.bus.emit(&"treasury.dropped", {"id": data["id"], "pos": data["pos"], "amount": data["amount"]})


func _on_picked(_sender: int, payload: Variant) -> void:
	var data: Dictionary = payload
	_flying[int(data["id"])] = int(data["peer"])
	ctx.bus.emit(&"treasury.picked", {"pos": data["pos"], "amount": data["amount"], "peer": data["peer"]})


func _on_spawn(id: int, data: Dictionary) -> void:
	if ctx.headless or coin_scene == null:
		return
	var coin := coin_scene.instantiate() as Node3D
	if coin == null:
		return
	coin.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var at: Vector3 = data["pos"]
	coin.position = at + Vector3.UP * 0.9
	coin.rotation.y = randf() * TAU
	coin.scale = Vector3.ONE * 0.2
	coin.set_meta(&"phase", randf() * TAU)
	add_child(coin)
	_visuals[id] = coin
	# It pops out where the spirit fell and drops onto the road.
	var size := _size_of(int(data["amount"]))
	var tween := coin.create_tween().set_parallel(true)
	tween.tween_property(coin, "scale", Vector3.ONE * size, 0.2)
	tween.tween_property(coin, "position:y", at.y, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(coin.set_meta.bind(&"landed", true))


func _on_despawn(id: int) -> void:
	var peer_id: int = _flying.get(id, -1)
	_flying.erase(id)
	var coin := _visuals.get(id) as Node3D
	_visuals.erase(id)
	if coin == null:
		return
	if peer_id < 0:
		coin.queue_free()
		return
	coin.set_meta(&"landed", false)
	var target := coin.position + Vector3.UP * 3.0
	var kolvers := ctx.service(&"kolvers")
	if peer_id > 0 and kolvers != null and kolvers.has_method("position_of"):
		var found: Variant = kolvers.position_of(peer_id)
		if found is Vector3:
			target = (found as Vector3) + Vector3.UP * 1.1
	var tween := coin.create_tween().set_parallel(true)
	tween.tween_property(coin, "position", target, fly_seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(coin, "scale", Vector3.ONE * 0.15, fly_seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(coin.queue_free)


func _process(delta: float) -> void:
	if ctx == null or ctx.headless or _visuals.is_empty():
		return
	_time += delta
	for id: int in _visuals:
		var coin: Node3D = _visuals[id]
		coin.rotation.y += TAU * spin_speed * delta
		if coin.get_meta(&"landed", false) and _set.items.has(id):
			var at: Vector3 = _set.items[id]["pos"]
			var phase: float = coin.get_meta(&"phase", 0.0)
			coin.position.y = at.y + sin(_time * 2.6 + phase) * bob_height


## Bigger amounts make a bigger coin, but not without end.
func _size_of(amount: int) -> float:
	return clampf(0.9 + 0.2 * sqrt(float(amount)), 1.25, 2.4)
