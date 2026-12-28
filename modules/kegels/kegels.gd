extends "res://core/module.gd"
## Pins: the stand-in for enemies until there are enemies. They exist to
## answer one question: is bowling a crowd fun?
##
## Where pins stand is decided by the level: this module asks the arena for
## its "kegelveld" markers and stands a pin on every position they give.
## What a pin is lives in kegel.tscn.
##
## Service "pins": pin_count(), standing_count(), request_reset().
## Bus: reacts to "arena.loaded".

const InputUtil = preload("res://core/input_util.gd")
const SyncedBodies = preload("res://core/net/synced_bodies.gd")

const FIELD_GROUP := &"kegelveld"

## The scene of one pin: a RigidBody3D with its origin at its foot.
@export var pin_scene: PackedScene
## Position updates per second. Read once, when the match starts.
@export var send_hz := 20.0

var _sync: SyncedBodies


func _module_setup() -> void:
	InputUtil.ensure_key(&"kegels_reset", KEY_T)
	InputUtil.ensure_pad(&"kegels_reset", JOY_BUTTON_RIGHT_STICK)
	_sync = SyncedBodies.new()
	_sync.name = "Sync"
	add_child(_sync)
	_sync.configure(ctx.net, self, &"kegels", _make, send_hz, true)
	ctx.net.on_event(&"kegels:reset", _host_on_reset)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.provide(&"pins", self)


# --- service ---------------------------------------------------------------

func pin_count() -> int:
	return _sync.bodies.size()


func standing_count() -> int:
	var standing := 0
	for id: int in _sync.bodies:
		var pin: Node3D = _sync.bodies[id]
		if pin.global_transform.basis.y.dot(Vector3.UP) > 0.7:
			standing += 1
	return standing


func request_reset() -> void:
	ctx.net.send_to_host(&"kegels:reset")


func debug_text() -> String:
	return "pins: %d of %d standing" % [standing_count(), pin_count()]


# --- host ------------------------------------------------------------------

func _on_arena_loaded(_data: Dictionary) -> void:
	if ctx.net.is_host():
		_stand_up()


func _host_on_reset(_sender: int, _data: Variant) -> void:
	_stand_up()


func _stand_up() -> void:
	_sync.despawn_all()
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return
	var fields: Array = arena.markers(FIELD_GROUP)
	for field: Node in fields:
		if not field.has_method("positions"):
			continue
		var spots: Array = field.positions()
		for spot: Vector3 in spots:
			_sync.spawn({"pos": spot + Vector3.UP * 0.02})


func _unhandled_input(event: InputEvent) -> void:
	if ctx != null and event.is_action_pressed(&"kegels_reset"):
		request_reset()


# --- factory ---------------------------------------------------------------

func _make(_id: int, _data: Dictionary) -> Node3D:
	if pin_scene == null:
		push_error("[kegels] pin_scene is not set")
		return null
	return pin_scene.instantiate() as Node3D
