extends Node3D
## Something on legs that walks through what is solid in `physics`: an upright
## cylinder on its origin, `body_width` wide and `body_height` high. The core moves
## it (slarp/natuur/loper.slarp). It has the calls of Godot's CharacterBody3D that
## SUCC (addons/SUCC) uses, and they do the same.

const Natuur = preload("res://core/natuur.gd")

## The room it keeps to what is solid, as the core does.
const MARGIN := 0.001

## What a push met: see test_move() and move_and_collide().
class Push extends RefCounted:
	var travel := Vector3.ZERO
	var remainder := Vector3.ZERO
	var position := Vector3.ZERO
	var normal := Vector3.ZERO

## Set it before it moves.
var physics: Natuur
var velocity := Vector3.ZERO
var body_width := 0.7
var body_height := 1.8
## The steepest slope it can stand on, in radians.
var floor_max_angle := deg_to_rad(45.0)
## How far below its feet it looks for the floor, in metres.
var floor_snap_length := 0.1
## Which way the sides face that stopped it in the last move_and_slide().
var slide_normals := PackedVector3Array()

var _on_floor := false
var _floor_normal := Vector3.ZERO


func is_on_floor() -> bool:
	return _on_floor


func get_floor_normal() -> Vector3:
	return _floor_normal


func get_floor_angle() -> float:
	return _floor_normal.angle_to(Vector3.UP)


## Goes as fast as `velocity` for one physics tick, and slides along what it meets.
func move_and_slide() -> void:
	var answer: PackedFloat64Array = physics.solid().slide(_told())
	_take(answer)
	slide_normals.clear()
	for k in range(10, answer.size(), 3):
		slide_normals.append(Vector3(answer[k], answer[k + 1], answer[k + 2]))


## Sets it on the floor when that is at most floor_snap_length below.
func apply_floor_snap() -> void:
	if not _on_floor:
		_take(physics.solid().snap(_told()))


## Lets go of the floor and of what it met.
func leave_floor() -> void:
	_on_floor = false
	_floor_normal = Vector3.ZERO
	slide_normals.clear()


## Would something stop it on this way from there? `met` gets what.
func test_move(from: Transform3D, motion: Vector3, met: Push = null) -> bool:
	return _push(from.origin, motion, false, met if met != null else Push.new())


## Moves it until something stops it: what did, or null.
func move_and_collide(motion: Vector3) -> Push:
	var met := Push.new()
	var stopped := _push(global_position, motion, true, met)
	global_position += met.travel
	return met if stopped else null


func _push(from: Vector3, motion: Vector3, straight: bool, met: Push) -> bool:
	var row: PackedFloat64Array = physics.solid().push(Kern.row({
		"x": from.x, "y": from.y, "z": from.z, "dx": motion.x, "dy": motion.y, "dz": motion.z,
		"radius": body_width * 0.5, "height": body_height,
	}, physics.core.shove_names()), straight)
	met.travel = Vector3(row[1], row[2], row[3])
	met.remainder = Vector3(row[4], row[5], row[6])
	met.position = Vector3(row[7], row[8], row[9])
	met.normal = Vector3(row[10], row[11], row[12])
	return row[0] > 0.0


func _told() -> PackedFloat64Array:
	var at := global_position
	return Kern.row({
		"x": at.x, "y": at.y, "z": at.z, "vx": velocity.x, "vy": velocity.y, "vz": velocity.z,
		"radius": body_width * 0.5, "height": body_height, "floor": _on_floor,
		"steep": floor_max_angle, "snap": floor_snap_length, "dt": get_physics_process_delta_time(),
	}, physics.core.stride_names())


func _take(row: PackedFloat64Array) -> void:
	global_position = Vector3(row[0], row[1], row[2])
	velocity = Vector3(row[3], row[4], row[5])
	_on_floor = row[6] > 0.0
	_floor_normal = Vector3(row[7], row[8], row[9])
