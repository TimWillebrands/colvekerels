extends Node3D
## The fleet behind the start menu: every child is a ship that rides the swell
## and sails slowly past. One that leaves the view on one side comes back in
## on the other. A ship lies in the scene as it does at rest.

## Metres a second the ships sail, and how much one may differ from the next.
@export var sail := Vector3(0.7, 0.0, 0.0)
@export_range(0.0, 1.0, 0.05) var sail_varies := 0.4
## Metres they rise and fall, and degrees they roll and pitch.
@export_range(0.0, 3.0, 0.01) var heave := 0.22
@export_range(0.0, 30.0, 0.1) var roll := 3.0
@export_range(0.0, 30.0, 0.1) var pitch := 1.6
## How fast the swell goes, in radians a second.
@export_range(0.0, 5.0, 0.01) var swell_speed := 0.8
## Metres beyond the edge of the view where a ship turns back in.
@export_range(0.0, 100.0, 1.0) var margin := 14.0

var _ships: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _pace: PackedFloat32Array = []
var _time := 0.0


func _ready() -> void:
	for child in get_children():
		if child is Node3D:
			_pace.append(1.0 + sail_varies * sin(_ships.size() * 2.4))
			_ships.append(child)
			_rest.append((child as Node3D).transform)


func _process(delta: float) -> void:
	_time += delta
	var camera := get_viewport().get_camera_3d()
	for i in _ships.size():
		_rest[i].origin += sail * _pace[i] * delta
		if camera != null:
			_turn_back(i, camera)
		var beat := _time * swell_speed + i * 1.7
		var heel := deg_to_rad(roll) * sin(beat)
		var posed := _rest[i]
		posed.basis *= Basis(Vector3.BACK, heel) * Basis(Vector3.RIGHT, deg_to_rad(pitch) * sin(beat * 0.73 + 1.0))
		posed.origin.y += heave * sin(beat * 0.81)
		_ships[i].transform = posed


func _turn_back(index: int, camera: Camera3D) -> void:
	var seen := camera.global_transform.affine_inverse() * (global_transform * _rest[index].origin)
	var view := camera.get_viewport().get_visible_rect().size
	# The camera keeps its field of view across, whatever the window.
	var edge := absf(seen.z) * tan(deg_to_rad(camera.fov) * 0.5)
	if camera.keep_aspect == Camera3D.KEEP_HEIGHT:
		edge *= view.x / maxf(view.y, 1.0)
	edge += margin
	var course := (camera.global_basis.inverse() * (global_basis * sail)).x
	if seen.x * course > 0.0 and absf(seen.x) > edge:
		_rest[index].origin -= sail.normalized() * edge * 2.0
