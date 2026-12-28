extends "res://modules/torens/toren.gd"
## A tower that turns its head to the spirit furthest along the road in reach
## and shoots at it: the pijltoren (fast darts) and the ijspegeltoren (a slow,
## heavy, chilling icicle), the donderbus (short and wide), the blijde (far and
## heavy, and helpless up close) and the weerlicht (lightning that jumps).
##
## Nodes, besides Vorm and Basis:
##   Kop          the head, at its pivot; turns around Y, its front is +Z
##   Kop/Loop     Marker3D where shots leave
##   Kop/Lading   optional: the dart or icicle that sits ready in the head;
##                hidden when it flies, grows back while reloading

@export_group("Shooting")
## Damage of one shot, before bonuses (schade).
@export var damage := 8.0
## Shots per second, before bonuses (tempo). Damage per second is damage * rate.
@export_range(0.05, 20.0, 0.05) var rate := 1.25
## Seconds the head winds up before a shot leaves. The shot still comes every
## 1 / rate seconds; this only moves it later.
@export_range(0.0, 5.0, 0.05) var charge_seconds := 0.0
## How fast the head turns, in radians per second.
@export_range(0.1, 30.0, 0.1) var turn_speed := 8.0
## It shoots only when the head is this many degrees or less off target.
@export_range(1.0, 180.0, 1.0) var aim_tolerance_deg := 20.0

## It cannot aim at a spirit nearer than this, in metres, seen from above.
@export_range(0.0, 60.0, 0.5) var min_range := 0.0

@export_group("Jump")
## The hit jumps on to this many other spirits, one after the other. The
## kind's .kracht bonus adds to it (1.0: one more).
@export_range(0, 20) var jumps := 0
## Metres it can jump.
@export_range(0.0, 20.0, 0.1) var jump_range := 5.5
## The share of the damage that is left after each jump.
@export_range(0.0, 1.0, 0.05) var jump_share := 0.75
## The colour of the flash between them.
@export var jump_color := Color("4fd6c8")

@export_group("Chill")
## Speed factor of a spirit that is hit. 1 is no chill; 0.6 is 60 % speed.
## A kind's .kracht bonus deepens it.
@export_range(0.05, 1.0, 0.01) var chill_factor := 1.0
## How long the chill lasts, in seconds.
@export_range(0.0, 20.0, 0.1) var chill_seconds := 0.0

@export_group("Shatter")
## The shot bursts where it lands: spirits within this many metres of the one
## that is hit are hurt too. 0: only the one that is hit.
@export_range(0.0, 10.0, 0.1) var splash_radius := 0.0
## The share of the damage those others take.
@export_range(0.0, 1.0, 0.05) var splash_share := 0.5

@export_group("Projectile")
## What flies: a scene whose front is +Z, origin in its middle. Only a visual;
## the damage lands when it arrives.
@export var projectile_scene: PackedScene
## Metres per second.
@export_range(1.0, 200.0, 0.5) var projectile_speed := 40.0
## How high it arcs above the straight line, in metres, at the middle of its flight.
@export_range(0.0, 10.0, 0.05) var arc_height := 0.2
## Size of the puff where it hits, in metres. 0 for none.
@export_range(0.0, 5.0, 0.05) var impact_size := 0.4
## Colour of that puff.
@export var impact_color := Color("e8dcc0")

@export_group("Feel")
## How far the head kicks back when it shoots, in metres.
@export_range(0.0, 1.0, 0.01) var recoil := 0.12
## Seconds before a new dart or icicle shows in the head.
@export_range(0.0, 10.0, 0.05) var reload_show_seconds := 0.3

var _cooldown := 0.0
var _target := -1
var _forced_target := -1
var _forced_left := 0.0
var _pending: Array[Dictionary] = []  # {left, target, pos}
var _charge_left := 0.0
var _reload_left := 0.0

@onready var _head: Node3D = get_node_or_null(^"Kop")
@onready var _muzzle: Node3D = get_node_or_null(^"Kop/Loop")
@onready var _loaded: Node3D = get_node_or_null(^"Kop/Lading")
var _loaded_rest := Vector3.ZERO
var _head_rest := Vector3.ZERO


func _on_finished() -> void:
	_cooldown = 0.3
	if _head != null:
		_head_rest = _head.position
	if _loaded != null:
		_loaded_rest = _loaded.position


func _work(delta: float) -> void:
	_animate(delta)
	_advance_pending(delta)
	var service := mobs()
	if service == null:
		return
	var center := ground_point()
	var radius := reach()

	if _forced_left > 0.0:
		_forced_left -= delta
		_target = _forced_target
	elif min_range > 0.0 and service.has_method("in_range"):
		_target = _first_beyond(service, center, radius)
	elif service.has_method("first_in_range"):
		_target = int(service.first_in_range(center, radius))
	else:
		_target = -1

	var off := PI
	if _target >= 0 and _head != null:
		var seen: Variant = service.position_of(_target)
		if seen is Vector3:
			off = turn_toward(_head, seen, turn_speed, delta)
	elif _target >= 0:
		off = 0.0

	if not is_host():
		return
	# The cooldown may run a tick below zero, and the next one is added on
	# top, so the average rate is exact without bursts after a quiet spell.
	_cooldown = maxf(_cooldown - delta * stat("tempo", 1.0), -delta)
	if _cooldown > 0.0 or _target < 0 or not _pending.is_empty():
		return
	if off > deg_to_rad(aim_tolerance_deg):
		return
	_cooldown += 1.0 / maxf(rate, 0.01)
	torens.host_act(self, _target, charge_seconds)


## The spirit furthest along its road that is not too near, or -1.
func _first_beyond(service: Object, center: Vector3, radius: float) -> int:
	var best := -1
	var best_way := -1.0
	for id: int in service.in_range(center, radius):
		var at: Variant = service.position_of(id)
		if not (at is Vector3) or Vector2((at as Vector3).x - center.x, (at as Vector3).z - center.z).length() < min_range:
			continue
		var way := float(service.progress_of(id))
		if way > best_way:
			best_way = way
			best = id
	return best


func play_act(target: int, target_pos: Vector3, delay: float) -> void:
	_forced_target = target
	_forced_left = delay + 0.2
	_pending.append({"left": delay, "target": target, "pos": target_pos})
	_charge_left = delay


func _advance_pending(delta: float) -> void:
	var index := 0
	while index < _pending.size():
		var item := _pending[index]
		item["left"] = float(item["left"]) - delta
		if float(item["left"]) <= 0.0:
			_pending.remove_at(index)
			_release(int(item["target"]), item["pos"])
		else:
			index += 1


func _release(target: int, fallback: Vector3) -> void:
	var from := _muzzle.global_position if _muzzle != null else global_position + Vector3.UP * height
	torens.launch_shot(self, target, from, fallback)
	if headless():
		return
	_reload_left = reload_show_seconds
	if _loaded != null:
		_loaded.visible = false
	if _head != null and recoil > 0.0:
		var back := _head.basis.z * -recoil
		_head.position = _head_rest + back


## Charge pull-back, recoil settling and the next shot growing back in the head.
## Without a Lading node the whole head leans back while it charges.
func _animate(delta: float) -> void:
	if headless():
		return
	var pulled := 0.0
	if _charge_left > 0.0 and charge_seconds > 0.0:
		_charge_left -= delta
		pulled = 1.0 - clampf(_charge_left / charge_seconds, 0.0, 1.0)
	if _head != null:
		var rest := _head_rest
		if _loaded == null:
			rest += _head.basis.z * -0.25 * pulled
		_head.position = _head.position.lerp(rest, 1.0 - exp(-10.0 * delta))
	if _loaded == null:
		return
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_loaded.visible = true
			_loaded.scale = Vector3.ONE * 0.2
	_loaded.scale = _loaded.scale.lerp(Vector3.ONE, 1.0 - exp(-6.0 * delta))
	if pulled > 0.0:
		_loaded.position = _loaded_rest + Vector3.BACK * -0.35 * pulled
		_loaded.scale = Vector3.ONE * (1.0 + 0.15 * pulled)
	else:
		_loaded.position = _loaded.position.lerp(_loaded_rest, 1.0 - exp(-12.0 * delta))


## Host, at launch: what the shot will do when it lands. The module applies
## it, even when this tower is sold while the shot is in the air.
func shot_numbers() -> Dictionary:
	var factor := 1.0
	if chill_factor < 1.0:
		var depth := (1.0 - chill_factor) * maxf(1.0 + torens.kind_bonus(self, "kracht"), 0.0)
		factor = clampf(1.0 - depth, 0.05, 1.0)
	# The old oath (toren.eed): every tower a bit of everything.
	var oath: float = torens.team_bonus(&"toren.eed")
	if oath > 0.0:
		factor = minf(factor, clampf(1.0 - oath, 0.05, 1.0))
	return {
		"damage": stat("schade", damage),
		"chill": factor,
		"chill_seconds": maxf(chill_seconds, 1.0) if oath > 0.0 else chill_seconds,
		"splash": maxf(splash_radius, 1.3) if oath > 0.0 else splash_radius,
		"splash_share": splash_share,
	}


## Every peer: how far the hit jumps on, for the module.
func jump_numbers() -> Dictionary:
	var more := roundi(torens.kind_bonus(self, "kracht")) if jumps > 0 else 0
	return {"jumps": jumps + more, "range": jump_range, "share": jump_share, "color": jump_color}
