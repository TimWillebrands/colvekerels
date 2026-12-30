extends "res://modules/torens/toren.gd"
## A tower that turns its head to the spirit furthest along the road in reach
## and shoots at it: the pijltoren (fast darts) and the ijspegeltoren (a slow,
## heavy, chilling icicle), the donderbus (short and wide), the blijde (far and
## heavy, and helpless up close) and the weerlicht (lightning that jumps). How it
## chooses, aims and shoots is in slarp/torens/torens.slarp.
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
## What it weighs in kilos: a kolver in its way is pushed by it (modules/stoot), and
## it flies on. 0: it goes by, as light does.
@export_range(0.0, 200.0, 0.1) var shot_mass := 0.0
## Size of the puff where it hits, in metres. 0 for none.
@export_range(0.0, 5.0, 0.05) var impact_size := 0.4
## Colour of that puff.
@export var impact_color := Color("e8dcc0")

@export_group("Feel")
## How far the head kicks back when it shoots, in metres.
@export_range(0.0, 1.0, 0.01) var recoil := 0.12
## Seconds before a new dart or icicle shows in the head.
@export_range(0.0, 10.0, 0.05) var reload_show_seconds := 0.3

var _reload_left := 0.0

@onready var _head: Node3D = get_node_or_null(^"Kop")
@onready var _loaded: Node3D = get_node_or_null(^"Kop/Lading")
@onready var _loaded_rest: Vector3 = _loaded.position if _loaded != null else Vector3.ZERO
@onready var _head_rest: Vector3 = _head.position if _head != null else Vector3.ZERO


func craft() -> Craft:
	return Craft.SHOOTS


## A shot leaves: the head kicks back and is empty for a while.
func play_effect(_reach: float) -> void:
	if headless():
		return
	_reload_left = reload_show_seconds
	if _loaded != null:
		_loaded.visible = false
	if _head != null and recoil > 0.0:
		_head.position = _head_rest + _head.basis.z * -recoil


## The head where the core aims it, the charge pull-back, recoil settling and the
## next shot growing back in the head. Without a Lading node the whole head
## leans back while it charges.
func _work(heading: float, wound: float, delta: float) -> void:
	var pulled := maxf(wound, 0.0)
	if _head != null:
		_head.rotation.y = heading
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
