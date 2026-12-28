extends "res://core/module.gd"
## Does the camera stay out of the walls? Takes the camera of kolver.tscn and
## places it by hand, once per tick, on a small room far above the real level.
## After every placing it checks what would be drawn: nothing solid between
## the eyes and the camera, and nothing solid right around the camera.
##
##   godot --headless --path . -- --solo --ruleset=speelgoed --with=kijker:res://tests/kijker_module.gd
##
## Prints KIJKER PASS or KIJKER FAIL and exits 0 or 1.

const Layers = preload("res://core/layers.gd")
const Kolver = preload("res://modules/kolvers/kolver.tscn")

const BASE := Vector3(0.0, 400.0, 0.0)
const EYES := 1.5
const DISTANCE := 4.5
## As near a wall as a kolver's body can stand, and a hair.
const AT_WALL := 0.36
## Half the inner width of the room.
const ROOM := 6.0
## The near plane's corners lie within this of the camera.
const NEAR := 0.12

var _rig: SpringArm3D
var _camera: Camera3D
var _failed := false


func _module_start() -> void:
	_run()


func _run() -> void:
	# Thin walls: a probe that starts past one finds nothing.
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(side * (ROOM + 0.05), 2.0, 0.0), Vector3(0.1, 6.0, ROOM * 2.0 + 0.2))
		_wall(Vector3(0.0, 2.0, side * (ROOM + 0.05)), Vector3(ROOM * 2.0 + 0.2, 6.0, 0.1))
	_wall(Vector3(0.0, -0.05, 0.0), Vector3(ROOM * 2.0, 0.1, ROOM * 2.0))
	var kolver := Kolver.instantiate()
	_rig = kolver.get_node("CameraRig")
	kolver.remove_child(_rig)
	kolver.free()
	add_child(_rig)
	_rig.spring_length = DISTANCE
	_camera = _rig.get_node("Camera")
	await get_tree().physics_frame

	var near := ROOM - AT_WALL
	await _turns("in the open", Vector3.ZERO, 0.05)
	_expect("in the open the camera is at full distance",
			absf(_rig.global_position.distance_to(_camera.global_position) - DISTANCE) < 0.05,
			_rig.global_position.distance_to(_camera.global_position))
	await _turns("turning slowly at a wall", Vector3(near, 0.0, 0.0), 0.05)
	await _turns("turning fast at a wall", Vector3(near, 0.0, 0.0), 0.9)
	await _turns("turning slowly in a corner", Vector3(near, 0.0, near), 0.05)
	await _turns("turning fast in a corner", Vector3(near, 0.0, near), 0.9)
	await _walk()

	print("KIJKER FAIL" if _failed else "KIJKER PASS")
	get_tree().quit(1 if _failed else 0)


## Look all around from `feet`, at several pitches, `step` radians per tick.
func _turns(what: String, feet: Vector3, step: float) -> void:
	var bad := 0
	var seen := 0
	for pitch: float in [-1.2, -0.4, 0.0, 0.5, 1.2]:
		_rig.pitch = pitch
		var yaw := 0.0
		while yaw < TAU * 2.0:
			bad += 0 if await _place(feet, yaw) else 1
			seen += 1
			yaw += step
	_rig.pitch = 0.0
	for tick in 90:
		await _place(feet, 0.0)
	_expect(what, bad == 0, "%d of %d views through a wall" % [bad, seen])


## Run along a wall with the shoulder to it, then away from it.
func _walk() -> void:
	var bad := 0
	for tick in 90:
		var along := lerpf(ROOM - AT_WALL, -ROOM + AT_WALL, tick / 89.0)
		bad += 0 if await _place(Vector3(ROOM - AT_WALL, 0.0, along), 0.0) else 1
	for tick in 90:
		var away := lerpf(ROOM - AT_WALL, -ROOM + AT_WALL, tick / 89.0)
		bad += 0 if await _place(Vector3(away, 0.0, -ROOM + AT_WALL), PI * 0.5) else 1
	_expect("running along walls", bad == 0, "%d of 180 views through a wall" % bad)


func _place(feet: Vector3, yaw: float) -> bool:
	await get_tree().physics_frame
	_rig.place(BASE + feet, yaw)
	return _clear(BASE + feet + Vector3.UP * EYES, _camera.global_position)


func _clear(eyes: Vector3, at: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eyes, at, Layers.WORLD)).is_empty():
		return false
	var ball := SphereShape3D.new()
	ball.radius = NEAR
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = at
	query.collision_mask = Layers.WORLD
	return space.intersect_shape(query, 1).is_empty()


func _wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	body.add_child(shape)
	body.position = BASE + at
	add_child(body)


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[kijker] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true
