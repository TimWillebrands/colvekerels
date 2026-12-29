extends "res://core/module.gd"
## The team's purse: one heap of duiten for everyone. Spirits that fall drop
## their reward as a coin on the road; a kolver who comes near picks it up for
## the team. Coins still lying when a wave is beaten are swept up, but only
## part of them, so running around pays and nothing is lost outright.
##
## Coins near each other merge into one bigger coin, so a busy road does not
## turn into a carpet of them.
##
## The rules are in the core: slarp/schatkist/ (`_core`). This script tells it
## the numbers of the editor and where the kolvers are, looks for the ground, and
## does what its events say.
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

const ReplicatedSet = preload("res://core/net/replicated_set.gd")

## What the core tells: one of these, three whole numbers and a place.
enum Event { LAY, GROWN, TAKEN, GONE, PICKED, SWEPT, RESET }
const EVENT_WIDTH := 7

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

var _core := Kern.make(&"SlarpPurse")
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
	_core.set_coins(start_coins)


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_on_joined)
	ctx.net.broadcast(&"schatkist:coins", [coins(), 0, ""])


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func coins() -> int:
	return _core.coins()


func add(amount: int, reason: StringName = &"", _pos: Variant = null) -> void:
	if ctx.net.is_host() and amount != 0:
		_send_coins(_core.add(amount), reason)


func spend(amount: int) -> bool:
	if not ctx.net.is_host() or not _core.spend(amount):
		return false
	if amount > 0:
		_send_coins(-amount, &"uitgave")
	return true


func drop(pos: Vector3, amount: int) -> void:
	if ctx.net.is_host():
		_tell_rules()
		_act(_core.drop(_ground(pos), amount))


func pickup_count() -> int:
	return _core.lying_count()


func pickups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rows: PackedFloat64Array = _core.lying()
	for at in range(0, rows.size(), 5):
		out.append({"id": int(rows[at]), "pos": _place(rows, at + 2), "amount": int(rows[at + 1])})
	return out


func debug_text() -> String:
	var lying := 0
	for pickup in pickups():
		lying += int(pickup["amount"])
	return "schatkist: %d duiten, %d on the ground in %d coin(s)" % [coins(), lying, pickup_count()]


# --- host ------------------------------------------------------------------

func _tell_rules() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))


## Does what the core says, in order.
func _act(events: PackedFloat64Array) -> void:
	for at in range(0, events.size(), EVENT_WIDTH):
		var a := int(events[at + 1])
		var b := int(events[at + 2])
		var c := int(events[at + 3])
		var pos := _place(events, at + 4)
		match int(events[at]) as Event:
			Event.LAY:
				var id := _set.spawn({"pos": pos, "amount": b})
				ctx.net.broadcast(&"schatkist:dropped", {"id": id, "pos": pos, "amount": b})
			Event.GROWN:
				ctx.net.broadcast(&"schatkist:grow", [a, c])
				ctx.net.broadcast(&"schatkist:dropped", {"id": a, "pos": pos, "amount": b})
			Event.TAKEN:
				ctx.net.broadcast(&"schatkist:picked", {"id": a, "pos": pos, "amount": b, "peer": c})
				_set.despawn(a)
			Event.GONE:
				_set.despawn(a)
			Event.PICKED:
				add(b, &"raap")
			Event.SWEPT:
				add(b, &"veeg")
			Event.RESET:
				_send_coins(b, &"reset")


func _send_coins(delta: int, reason: StringName) -> void:
	ctx.net.broadcast(&"schatkist:coins", [coins(), delta, String(reason)])


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"schatkist:coins", [coins(), 0, ""])


func _host_on_died(data: Dictionary) -> void:
	var at: Variant = data.get("pos")
	if at is Vector3:
		drop(at, int(data.get("reward", 0)))


func _host_on_cleared(_data: Dictionary) -> void:
	if ctx.net.is_host():
		_tell_rules()
		_act(_core.sweep())


func _host_on_reset(_data: Dictionary) -> void:
	if ctx.net.is_host():
		_tell_rules()
		_act(_core.reset())


func _physics_process(_delta: float) -> void:
	if ctx == null or not ctx.net.is_host() or pickup_count() == 0:
		return
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method("position_of"):
		return
	var peers: Array = kolvers.peer_ids() if kolvers.has_method("peer_ids") else ctx.net.ready_peers()
	var mods := ctx.service(&"mods")
	var rows := PackedFloat64Array()
	for peer_id: int in peers:
		var feet: Variant = kolvers.position_of(peer_id)
		if feet is Vector3:
			var raap := float(mods.total(peer_id, &"loop.raap")) if mods != null and mods.has_method("total") else 0.0
			rows.append_array([peer_id, feet.x, feet.y, feet.z, raap])
	_tell_rules()
	_act(_core.gather(rows))


func _ground(pos: Vector3) -> Vector3:
	var hit := ctx.physics.ray(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 30.0)
	if hit.is_empty():
		return pos
	return (hit["position"] as Vector3) + Vector3.UP * hover


## For who comes later: a coin as it is now.
func _refresh(id: int, data: Dictionary) -> Dictionary:
	return {"pos": data["pos"], "amount": _core.worth_of(id)}


# --- every peer ------------------------------------------------------------

func _on_coins(_sender: int, payload: Variant) -> void:
	var values: Array = payload
	_core.set_coins(values[0])
	ctx.bus.emit(&"treasury.changed", {"coins": coins(), "delta": int(values[1]), "reason": StringName(str(values[2]))})


func _on_grow(_sender: int, payload: Variant) -> void:
	var id: int = payload[0]
	var amount: int = payload[1]
	if not _core.grow(id, amount):
		return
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
	_core.lay(id, data["pos"], data["amount"])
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
	_core.lift(id)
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


func _place(row: PackedFloat64Array, at: int) -> Vector3:
	return Vector3(row[at], row[at + 1], row[at + 2])
